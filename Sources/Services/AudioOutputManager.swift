import CoreAudio
import Foundation
import os

struct AudioOutputDevice: Sendable, Equatable, Hashable {
    var id: AudioDeviceID
    var uid: String?
    var name: String
}

struct AudioOutputState: Sendable, Equatable {
    var devices: [AudioOutputDevice]
    var defaultDeviceID: AudioDeviceID?

    var currentDevice: AudioOutputDevice? {
        guard let defaultDeviceID else { return nil }
        return devices.first { $0.id == defaultDeviceID }
    }
}

enum AudioOutputError: LocalizedError, Equatable {
    case deviceUnavailable
    case operationFailed(OSStatus)

    var errorDescription: String? {
        switch self {
        case .deviceUnavailable: "Audio output device is no longer available"
        case let .operationFailed(status): "Audio output change failed (error \(status))"
        }
    }
}

enum AudioOutputCatalog {
    /// Returns the total output channel count across an `AudioBufferList` pointer.
    nonisolated static func outputChannelCount(from bufferList: UnsafePointer<AudioBufferList>) -> Int {
        let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: bufferList))
        return buffers.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    /// Cycles through `devices` relative to `currentDeviceID`, wrapping around.
    static func steppedDevice(
        from currentDeviceID: AudioDeviceID?,
        step: Int,
        in devices: [AudioOutputDevice]
    ) -> AudioOutputDevice? {
        guard !devices.isEmpty else { return nil }
        if let currentDeviceID,
           let index = devices.firstIndex(where: { $0.id == currentDeviceID })
        {
            return devices[(index + step + devices.count) % devices.count]
        }
        return devices[0]
    }

    static func resolveDevice(
        for saved: SavedAudioPreference,
        in devices: [AudioOutputDevice]
    ) -> AudioOutputDevice? {
        if let uid = saved.uid, let match = devices.first(where: { $0.uid == uid }) {
            return match
        }
        return devices.first { $0.name == saved.name }
    }
}

/// Enumerates and switches CoreAudio hardware output devices.
///
/// All CoreAudio HAL calls run off the main actor; only Sendable snapshots cross back to `@MainActor`.
@MainActor
final class AudioOutputManager {
    private static let logger = Logger(subsystem: "com.nxnative.launch", category: "AudioOutputManager")

    var onOutputChanged: (() -> Void)?

    private(set) var isBusy = false
    private(set) var snapshotDeviceID: AudioDeviceID?
    private let listenerQueue = DispatchQueue(label: "com.nxnative.launch.audio-listener")
    private let listenerBlocks = OSAllocatedUnfairLock<ListenerBlocks>(initialState: ListenerBlocks())
    private var changeDebounceTask: Task<Void, Never>?

    private struct ListenerBlocks {
        var devicesBlock: AudioObjectPropertyListenerBlock?
        var defaultDeviceBlock: AudioObjectPropertyListenerBlock?
    }

    deinit {
        changeDebounceTask?.cancel()
        Self.removeListeners(from: listenerBlocks)
    }

    var hasSnapshot: Bool {
        snapshotDeviceID != nil
    }

    // MARK: - Monitoring

    func startMonitoring() {
        let alreadyInstalled = listenerBlocks.withLock { $0.devicesBlock != nil || $0.defaultDeviceBlock != nil }
        guard !alreadyInstalled else { return }

        let devicesBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.scheduleChangeNotification()
            }
        }
        let defaultBlock: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.scheduleChangeNotification()
            }
        }

        var devicesAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var defaultAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        let systemObject = AudioObjectID(kAudioObjectSystemObject)
        let devicesStatus = AudioObjectAddPropertyListenerBlock(
            systemObject, &devicesAddress, listenerQueue, devicesBlock
        )
        let defaultStatus = AudioObjectAddPropertyListenerBlock(
            systemObject, &defaultAddress, listenerQueue, defaultBlock
        )

        listenerBlocks.withLock { state in
            state.devicesBlock = devicesStatus == noErr ? devicesBlock : nil
            state.defaultDeviceBlock = defaultStatus == noErr ? defaultBlock : nil
        }

        if devicesStatus != noErr || defaultStatus != noErr {
            Self.logger.error(
                "Failed to register CoreAudio listeners (devices: \(devicesStatus), default: \(defaultStatus))"
            )
        }
    }

    func stopMonitoring() {
        changeDebounceTask?.cancel()
        changeDebounceTask = nil
        Self.removeListeners(from: listenerBlocks)
    }

    private nonisolated static func removeListeners(from lock: OSAllocatedUnfairLock<ListenerBlocks>) {
        let blocks = lock.withLock { state -> ListenerBlocks in
            let current = state
            state.devicesBlock = nil
            state.defaultDeviceBlock = nil
            return current
        }

        let systemObject = AudioObjectID(kAudioObjectSystemObject)
        if let devicesBlock = blocks.devicesBlock {
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDevices,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(
                systemObject, &address, DispatchQueue.global(qos: .utility), devicesBlock
            )
        }
        if let defaultBlock = blocks.defaultDeviceBlock {
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectRemovePropertyListenerBlock(
                systemObject, &address, DispatchQueue.global(qos: .utility), defaultBlock
            )
        }
    }

    private func scheduleChangeNotification() {
        changeDebounceTask?.cancel()
        changeDebounceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard !Task.isCancelled, let self else { return }
            changeDebounceTask = nil
            onOutputChanged?()
        }
    }

    // MARK: - Reading & Changing

    func loadState() async -> AudioOutputState {
        await Task.detached(priority: .userInitiated) {
            Self.readState()
        }.value
    }

    func apply(_ deviceID: AudioDeviceID) async throws {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }

        if snapshotDeviceID == nil {
            let currentID = await Task.detached(priority: .userInitiated) {
                Self.readDefaultOutputDeviceID()
            }.value
            if let currentID {
                snapshotDeviceID = currentID
            }
        }

        try await Task.detached(priority: .userInitiated) {
            try Self.setDefaultOutputDevice(deviceID)
        }.value
    }

    func restoreSnapshot() async throws {
        guard let target = snapshotDeviceID, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }

        try await Task.detached(priority: .userInitiated) {
            try Self.setDefaultOutputDevice(target)
        }.value
        snapshotDeviceID = nil
    }

    /// Synchronous restore for `applicationWillTerminate`.
    func restoreSnapshotBlocking() {
        guard let target = snapshotDeviceID else { return }
        do {
            try Self.setDefaultOutputDevice(target)
        } catch {
            Self.logger.error("Audio output restore failed on quit: \(error.localizedDescription, privacy: .public)")
        }
        snapshotDeviceID = nil
    }

    func discardSnapshot() {
        snapshotDeviceID = nil
    }

    // MARK: - CoreAudio HAL (nonisolated)

    private nonisolated static func readState() -> AudioOutputState {
        let deviceIDs = readAllDeviceIDs()
        let devices = deviceIDs.compactMap { id -> AudioOutputDevice? in
            guard !isDeviceHidden(id), hasOutputStreams(id), let name = readDeviceName(id) else { return nil }
            let uid = readDeviceUID(id)
            if isInternalAggregateDevice(name: name, uid: uid) {
                return nil
            }
            return AudioOutputDevice(id: id, uid: uid, name: name)
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        let defaultID = readDefaultOutputDeviceID()
        return AudioOutputState(devices: devices, defaultDeviceID: defaultID)
    }

    private nonisolated static func readAllDeviceIDs() -> [AudioDeviceID] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let systemObject = AudioObjectID(kAudioObjectSystemObject)
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(systemObject, &address, 0, nil, &dataSize) == noErr,
              dataSize > 0
        else { return [] }

        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.stride
        var ids = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(systemObject, &address, 0, nil, &dataSize, &ids) == noErr else {
            return []
        }
        return ids
    }

    private nonisolated static func isDeviceHidden(_ deviceID: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyIsHidden,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &address) else { return false }
        var hidden: UInt32 = 0
        var dataSize = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &dataSize, &hidden) == noErr else {
            return false
        }
        return hidden != 0
    }

    private nonisolated static func isInternalAggregateDevice(name: String, uid: String?) -> Bool {
        if name.hasPrefix("CAudioDeviceAggregate") || name.hasPrefix("CADefaultDeviceAggregate") {
            return true
        }
        if let uid, uid.hasPrefix("CADefaultDeviceAggregate") || uid.hasPrefix("CAudioDeviceAggregate") {
            return true
        }
        return false
    }

    private nonisolated static func hasOutputStreams(_ deviceID: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &dataSize) == noErr,
              dataSize >= UInt32(MemoryLayout<AudioBufferList>.size)
        else { return false }

        let rawBuffer = UnsafeMutableRawPointer.allocate(
            byteCount: Int(dataSize),
            alignment: MemoryLayout<AudioBufferList>.alignment
        )
        defer { rawBuffer.deallocate() }
        let bufferList = rawBuffer.bindMemory(to: AudioBufferList.self, capacity: 1)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &dataSize, bufferList) == noErr else {
            return false
        }
        return AudioOutputCatalog.outputChannelCount(from: bufferList) > 0
    }

    private nonisolated static func readDeviceName(_ deviceID: AudioDeviceID) -> String? {
        readCFStringProperty(deviceID, selector: kAudioDevicePropertyDeviceNameCFString)
    }

    private nonisolated static func readDeviceUID(_ deviceID: AudioDeviceID) -> String? {
        readCFStringProperty(deviceID, selector: kAudioDevicePropertyDeviceUID)
    }

    private nonisolated static func readCFStringProperty(
        _ deviceID: AudioDeviceID,
        selector: AudioObjectPropertySelector
    ) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var unmanagedValue: Unmanaged<CFString>?
        let status = withUnsafeMutablePointer(to: &unmanagedValue) { ptr in
            AudioObjectGetPropertyData(deviceID, &address, 0, nil, &dataSize, ptr)
        }
        guard status == noErr, let cfString = unmanagedValue?.takeRetainedValue() else {
            return nil
        }
        let value = (cfString as String).trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    private nonisolated static func readDefaultOutputDeviceID() -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var deviceID: AudioDeviceID = 0
        var dataSize = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &dataSize,
            &deviceID
        )
        guard status == noErr, deviceID != kAudioObjectUnknown else { return nil }
        return deviceID
    }

    private nonisolated static func setDefaultOutputDevice(_ deviceID: AudioDeviceID) throws {
        guard hasOutputStreams(deviceID) else {
            throw AudioOutputError.deviceUnavailable
        }
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var target = deviceID
        let dataSize = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            dataSize,
            &target
        )
        guard status == noErr else {
            throw AudioOutputError.operationFailed(status)
        }
    }

    struct TemporaryAudioMute: Sendable {
        let deviceID: AudioDeviceID
        let previousVolume: Float32?
    }

    static func muteDefaultOutputTemporarily() async -> TemporaryAudioMute? {
        await Task.detached(priority: .userInitiated) {
            guard let deviceID = readDefaultOutputDeviceID() else { return nil }
            var muteAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            if isPropertySettable(deviceID, address: &muteAddr) {
                var wasMuted: UInt32 = 0
                var size = UInt32(MemoryLayout<UInt32>.size)
                if AudioObjectGetPropertyData(deviceID, &muteAddr, 0, nil, &size, &wasMuted) == noErr {
                    guard wasMuted == 0 else { return nil }
                    var muted: UInt32 = 1
                    if AudioObjectSetPropertyData(deviceID, &muteAddr, 0, nil, size, &muted) == noErr {
                        return TemporaryAudioMute(deviceID: deviceID, previousVolume: nil)
                    }
                }
            }
            var volAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            if isPropertySettable(deviceID, address: &volAddr) {
                var prevVol: Float32 = 0
                var size = UInt32(MemoryLayout<Float32>.size)
                if AudioObjectGetPropertyData(deviceID, &volAddr, 0, nil, &size, &prevVol) == noErr, prevVol > 0 {
                    var zero: Float32 = 0
                    if AudioObjectSetPropertyData(deviceID, &volAddr, 0, nil, size, &zero) == noErr {
                        return TemporaryAudioMute(deviceID: deviceID, previousVolume: prevVol)
                    }
                }
            }
            return nil
        }.value
    }

    nonisolated static func restoreTemporaryMute(_ token: TemporaryAudioMute) {
        if let previous = token.previousVolume {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            var value = previous
            _ = AudioObjectSetPropertyData(
                token.deviceID, &addr, 0, nil, UInt32(MemoryLayout<Float32>.size), &value
            )
        } else {
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            var unmuted: UInt32 = 0
            _ = AudioObjectSetPropertyData(
                token.deviceID, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &unmuted
            )
        }
    }

    private nonisolated static func isPropertySettable(
        _ deviceID: AudioDeviceID,
        address: inout AudioObjectPropertyAddress
    ) -> Bool {
        guard AudioObjectHasProperty(deviceID, &address) else { return false }
        var settable: DarwinBoolean = false
        let status = AudioObjectIsPropertySettable(deviceID, &address, &settable)
        return status == noErr && settable.boolValue
    }
}
