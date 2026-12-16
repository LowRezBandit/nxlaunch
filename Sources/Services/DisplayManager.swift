import AppKit
import CoreGraphics
import os

/// Point-in-time view of the target display, read off the main actor.
struct DisplayState: Sendable, Equatable {
    var displayID: CGDirectDisplayID
    var options: [DisplayModeOption]
    var current: DisplayModeOption?
    var hdrSupported: Bool
    var hdrEnabled: Bool
}

enum DisplayManagerError: LocalizedError, Equatable {
    case noDisplay
    case busy
    case modeUnavailable
    case configurationFailed(Int32)
    case hdrUnavailable
    case hdrDidNotChange

    var errorDescription: String? {
        switch self {
        case .noDisplay: "Display not found"
        case .busy: "Another display change is in progress"
        case .modeUnavailable: "Display mode is no longer available"
        case let .configurationFailed(code): "Display change failed (error \(code))"
        case .hdrUnavailable: "HDR is not supported on this display"
        case .hdrDidNotChange: "The display did not switch HDR mode"
        }
    }
}

/// Reads and changes the resolution, refresh rate, and HDR state of the display hosting nxLaunch.
///
/// All CoreGraphics / CoreDisplay calls that can block (mode enumeration, reconfiguration, HDR
/// switching) run in detached tasks; only Sendable values (display IDs, `DisplayModeOption`s)
/// cross the actor boundary, and `CGDisplayMode` objects are re-resolved on the worker side.
/// Changes are applied `.forSession`, so logging out always reverts them.
@MainActor
final class DisplayManager {
    private static let logger = Logger(subsystem: "com.nxnative.launch", category: "DisplayManager")
    private nonisolated static let nativeModeFlag: UInt32 = 0x0200_0000 // kDisplayModeNativeFlag
    private nonisolated static let defaultModeFlag: UInt32 = 0x0000_0004 // kDisplayModeDefaultFlag

    /// Called (debounced) after macOS reports a screen-parameter change.
    var onDisplayChanged: (() -> Void)?

    private(set) var isBusy = false
    private(set) var snapshot: DisplaySnapshot?
    private let snapshotURL: URL
    private var screenObserver: NSObjectProtocol?
    private var changeDebounceTask: Task<Void, Never>?
    private var screenChangeContinuation: CheckedContinuation<Void, Never>?
    private var screenChangeTimeoutTask: Task<Void, Never>?

    init(snapshotURL: URL = DisplaySnapshot.defaultURL) {
        self.snapshotURL = snapshotURL
    }

    deinit {
        changeDebounceTask?.cancel()
        screenChangeTimeoutTask?.cancel()
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
    }

    var hasSnapshot: Bool {
        snapshot != nil
    }

    // MARK: - Target display

    /// The display hosting `screen`; for mirror sets, the primary display of the set.
    static func displayID(for screen: NSScreen?) -> CGDirectDisplayID? {
        guard let screen,
              let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        else { return nil }
        let id = CGDirectDisplayID(number.uint32Value)
        return CGDisplayIsInMirrorSet(id) != 0 ? CGDisplayPrimaryDisplay(id) : id
    }

    static func displayIdentity(for displayID: CGDirectDisplayID) -> DisplayIdentity {
        DisplayIdentity(
            vendorNumber: CGDisplayVendorNumber(displayID),
            modelNumber: CGDisplayModelNumber(displayID),
            serialNumber: CGDisplaySerialNumber(displayID),
            isMirrored: CGDisplayIsInMirrorSet(displayID) != 0
        )
    }

    static func mirrorSetMemberIdentities(for displayID: CGDirectDisplayID) -> [DisplayIdentity] {
        guard CGDisplayIsInMirrorSet(displayID) != 0 else { return [] }
        let primaryID = CGDisplayPrimaryDisplay(displayID)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { return [] }

        return ids.prefix(Int(count)).compactMap { memberID in
            guard memberID != primaryID,
                  CGDisplayIsInMirrorSet(memberID) != 0,
                  CGDisplayPrimaryDisplay(memberID) == primaryID
            else { return nil }
            return DisplayIdentity(
                vendorNumber: CGDisplayVendorNumber(memberID),
                modelNumber: CGDisplayModelNumber(memberID),
                serialNumber: CGDisplaySerialNumber(memberID),
                isMirrored: false
            )
        }
    }

    static func matchingPreference(
        for primaryIdentity: DisplayIdentity,
        mirrorMemberIdentities: [DisplayIdentity],
        in preferences: [SavedDisplayPreference]
    ) -> SavedDisplayPreference? {
        if let exact = preferences.first(where: { $0.identity == primaryIdentity }) {
            return exact
        }
        guard primaryIdentity.isMirrored else { return nil }
        for memberIdentity in mirrorMemberIdentities {
            if let match = preferences.first(where: { $0.identity == memberIdentity }) {
                return match
            }
        }
        return nil
    }

    static func resolveOption(
        for saved: SavedDisplayPreference,
        in options: [DisplayModeOption]
    ) -> DisplayModeOption? {
        let resolution = DisplayResolution(
            width: saved.width,
            height: saved.height,
            pixelWidth: saved.pixelWidth,
            pixelHeight: saved.pixelHeight
        )
        return DisplayModeCatalog.closestOption(
            for: resolution,
            preferredRefreshRate: saved.refreshRate,
            in: options
        )
    }

    // MARK: - Monitoring

    func startMonitoring() {
        guard screenObserver == nil else { return }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.scheduleChangeNotification()
            }
        }
    }

    func stopMonitoring() {
        changeDebounceTask?.cancel()
        changeDebounceTask = nil
        screenChangeTimeoutTask?.cancel()
        screenChangeTimeoutTask = nil
        if let pending = screenChangeContinuation {
            screenChangeContinuation = nil
            pending.resume()
        }
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
            self.screenObserver = nil
        }
    }

    private func scheduleChangeNotification() {
        changeDebounceTask?.cancel()
        changeDebounceTask = nil
        if let pending = screenChangeContinuation {
            screenChangeContinuation = nil
            screenChangeTimeoutTask?.cancel()
            screenChangeTimeoutTask = nil
            onDisplayChanged?()
            pending.resume()
            return
        }
        changeDebounceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled, let self else { return }
            changeDebounceTask = nil
            onDisplayChanged?()
        }
    }

    // MARK: - Reading

    func loadState(for displayID: CGDirectDisplayID) async -> DisplayState {
        await Task.detached(priority: .userInitiated) {
            Self.readState(displayID)
        }.value
    }

    // MARK: - Changing

    func apply(_ option: DisplayModeOption, on displayID: CGDirectDisplayID) async throws {
        try beginWork()
        defer { isBusy = false }
        try await captureSnapshotIfNeeded(displayID)
        let fadeToken = Self.beginDisplayFade()
        defer { Self.endDisplayFade(fadeToken) }
        let waitTask = Task { @MainActor [weak self] in
            await self?.waitForScreenParametersAndNotify()
        }
        do {
            try await Task.detached(priority: .userInitiated) {
                try Self.configure(displayID, to: option, manageFade: false)
            }.value
            await waitTask.value
        } catch {
            waitTask.cancel()
            screenChangeTimeoutTask?.cancel()
            screenChangeTimeoutTask = nil
            if let pending = screenChangeContinuation {
                screenChangeContinuation = nil
                pending.resume()
            }
            throw error
        }
    }

    private func waitForScreenParametersAndNotify() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            screenChangeContinuation = continuation
            screenChangeTimeoutTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 400_000_000)
                guard !Task.isCancelled, let self, let pending = screenChangeContinuation else { return }
                screenChangeContinuation = nil
                onDisplayChanged?()
                pending.resume()
            }
        }
        screenChangeTimeoutTask?.cancel()
        screenChangeTimeoutTask = nil
    }

    func setHDR(_ enabled: Bool, on displayID: CGDirectDisplayID) async throws {
        try beginWork()
        defer { isBusy = false }
        try await captureSnapshotIfNeeded(displayID)
        try await Task.detached(priority: .userInitiated) {
            try Self.applyHDR(displayID, enabled: enabled)
        }.value
    }

    /// Restores the original desktop configuration (HDR first, then mode) and forgets the snapshot.
    func restoreSnapshot() async throws {
        guard let snapshot else { return }
        try beginWork()
        defer { isBusy = false }
        try await Task.detached(priority: .userInitiated) {
            try Self.restore(snapshot)
        }.value
        discardSnapshot()
    }

    /// Synchronous restore for `applicationWillTerminate`, where blocking briefly is acceptable.
    func restoreSnapshotBlocking() {
        guard let snapshot else { return }
        do {
            try Self.restore(snapshot)
            discardSnapshot()
        } catch {
            Self.logger.error("Restoring desktop display on quit failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Forgets the snapshot (memory and disk) without touching the display.
    func discardSnapshot() {
        snapshot = nil
        do {
            try DisplaySnapshot.remove(at: snapshotURL)
        } catch {
            Self.logger.error("Removing display snapshot failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Handles a snapshot left on disk by a crash or force-quit. Returns `true` when the original
    /// configuration was restored.
    func recoverFromUncleanExit(restore: Bool) async -> Bool {
        guard snapshot == nil, let stale = DisplaySnapshot.load(from: snapshotURL) else { return false }
        guard restore else {
            discardSnapshot()
            return false
        }
        snapshot = stale
        do {
            try await restoreSnapshot()
            Self.logger.notice("Restored desktop display configuration after unclean exit")
            return true
        } catch {
            Self.logger.error("Display recovery after unclean exit failed: \(error.localizedDescription, privacy: .public)")
            discardSnapshot()
            return false
        }
    }

    private func beginWork() throws {
        guard !isBusy else { throw DisplayManagerError.busy }
        isBusy = true
    }

    private func captureSnapshotIfNeeded(_ displayID: CGDirectDisplayID) async throws {
        guard snapshot == nil else { return }
        let captured = await Task.detached(priority: .userInitiated) {
            Self.makeSnapshot(displayID)
        }.value
        guard let captured else { throw DisplayManagerError.modeUnavailable }
        snapshot = captured
        do {
            try captured.save(to: snapshotURL)
        } catch {
            // Keep the in-memory snapshot so quit-time restore still works.
            Self.logger.error("Saving display snapshot failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - CoreGraphics workers (nonisolated, may block)

    private nonisolated static func copyModes(_ displayID: CGDirectDisplayID) -> [CGDisplayMode] {
        let options = [kCGDisplayShowDuplicateLowResolutionModes as String: true] as CFDictionary
        return (CGDisplayCopyAllDisplayModes(displayID, options) as? [CGDisplayMode]) ?? []
    }

    private nonisolated static func descriptor(_ mode: CGDisplayMode) -> DisplayModeDescriptor {
        DisplayModeDescriptor(
            modeID: mode.ioDisplayModeID,
            width: mode.width,
            height: mode.height,
            pixelWidth: mode.pixelWidth,
            pixelHeight: mode.pixelHeight,
            refreshRate: mode.refreshRate,
            isUsableForDesktopGUI: mode.isUsableForDesktopGUI(),
            isNative: mode.ioFlags & nativeModeFlag != 0,
            isDefault: mode.ioFlags & defaultModeFlag != 0
        )
    }

    private nonisolated static func readState(_ displayID: CGDirectDisplayID) -> DisplayState {
        let options = DisplayModeCatalog.options(from: copyModes(displayID).map(descriptor))
        let current = CGDisplayCopyDisplayMode(displayID).flatMap {
            DisplayModeCatalog.option(matching: descriptor($0), in: options)
        }
        let hdr = CoreDisplayHDR.shared
        let supported = hdr.supportsHDR(displayID)
        return DisplayState(
            displayID: displayID,
            options: options,
            current: current,
            hdrSupported: supported,
            hdrEnabled: supported && (hdr.isHDREnabled(displayID) ?? false)
        )
    }

    private nonisolated static func makeSnapshot(_ displayID: CGDirectDisplayID) -> DisplaySnapshot? {
        guard let mode = CGDisplayCopyDisplayMode(displayID) else { return nil }
        let hdr = CoreDisplayHDR.shared
        return DisplaySnapshot(
            displayID: displayID,
            vendorNumber: CGDisplayVendorNumber(displayID),
            modelNumber: CGDisplayModelNumber(displayID),
            serialNumber: CGDisplaySerialNumber(displayID),
            modeID: mode.ioDisplayModeID,
            width: mode.width,
            height: mode.height,
            pixelWidth: mode.pixelWidth,
            pixelHeight: mode.pixelHeight,
            refreshRate: DisplayModeCatalog.normalizedRefreshRate(mode.refreshRate),
            hdrEnabled: hdr.supportsHDR(displayID) ? hdr.isHDREnabled(displayID) : nil
        )
    }

    private nonisolated static func beginDisplayFade() -> CGDisplayFadeReservationToken? {
        var fadeToken: CGDisplayFadeReservationToken = 0
        guard CGAcquireDisplayFadeReservation(2.0, &fadeToken) == .success else { return nil }
        CGDisplayFade(
            fadeToken, 0.14,
            CGDisplayBlendFraction(kCGDisplayBlendNormal),
            CGDisplayBlendFraction(kCGDisplayBlendSolidColor),
            0, 0, 0,
            boolean_t(1)
        )
        return fadeToken
    }

    private nonisolated static func endDisplayFade(_ fadeToken: CGDisplayFadeReservationToken?) {
        guard let fadeToken else { return }
        CGDisplayFade(
            fadeToken, 0.22,
            CGDisplayBlendFraction(kCGDisplayBlendSolidColor),
            CGDisplayBlendFraction(kCGDisplayBlendNormal),
            0, 0, 0,
            boolean_t(0)
        )
        CGReleaseDisplayFadeReservation(fadeToken)
    }

    private nonisolated static func configure(
        _ displayID: CGDirectDisplayID,
        to option: DisplayModeOption,
        manageFade: Bool = true
    ) throws {
        let modes = copyModes(displayID)
        let exact = modes.first { DisplayModeCatalog.descriptor(descriptor($0), matches: option, requireModeID: true) }
        guard let mode = exact ?? modes.first(where: {
            DisplayModeCatalog.descriptor(descriptor($0), matches: option, requireModeID: false)
        }) else {
            throw DisplayManagerError.modeUnavailable
        }

        var configRef: CGDisplayConfigRef?
        let beginResult = CGBeginDisplayConfiguration(&configRef)
        guard beginResult == .success, let configRef else {
            throw DisplayManagerError.configurationFailed(beginResult.rawValue)
        }
        let configureResult = CGConfigureDisplayWithDisplayMode(configRef, displayID, mode, nil)
        guard configureResult == .success else {
            CGCancelDisplayConfiguration(configRef)
            throw DisplayManagerError.configurationFailed(configureResult.rawValue)
        }
        let fadeToken = manageFade ? beginDisplayFade() : nil
        defer { endDisplayFade(fadeToken) }

        let completeResult = CGCompleteDisplayConfiguration(configRef, .forSession)
        guard completeResult == .success else {
            throw DisplayManagerError.configurationFailed(completeResult.rawValue)
        }
    }

    private nonisolated static func applyHDR(_ displayID: CGDirectDisplayID, enabled: Bool) throws {
        let hdr = CoreDisplayHDR.shared
        guard hdr.supportsHDR(displayID) else { throw DisplayManagerError.hdrUnavailable }
        if hdr.isHDREnabled(displayID) == enabled {
            return
        }
        guard hdr.setHDREnabled(displayID, enabled: enabled) else { throw DisplayManagerError.hdrUnavailable }
        // The switch completes asynchronously in WindowServer; poll briefly to confirm.
        for _ in 0 ..< 20 {
            if hdr.isHDREnabled(displayID) == enabled {
                return
            }
            usleep(100_000)
        }
        throw DisplayManagerError.hdrDidNotChange
    }

    private nonisolated static func resolveDisplay(for snapshot: DisplaySnapshot) -> CGDirectDisplayID? {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return nil }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { return nil }
        ids = Array(ids.prefix(Int(count)))
        if ids.contains(snapshot.displayID) {
            return snapshot.displayID
        }
        return ids.first {
            CGDisplayVendorNumber($0) == snapshot.vendorNumber
                && CGDisplayModelNumber($0) == snapshot.modelNumber
                && CGDisplaySerialNumber($0) == snapshot.serialNumber
        }
    }

    private nonisolated static func restore(_ snapshot: DisplaySnapshot) throws {
        guard let displayID = resolveDisplay(for: snapshot) else { throw DisplayManagerError.noDisplay }
        if let wantsHDR = snapshot.hdrEnabled, CoreDisplayHDR.shared.supportsHDR(displayID) {
            try applyHDR(displayID, enabled: wantsHDR)
        }
        let target = snapshot.option
        if let current = CGDisplayCopyDisplayMode(displayID),
           DisplayModeCatalog.descriptor(descriptor(current), matches: target, requireModeID: false)
        {
            return
        }
        try configure(displayID, to: target)
    }
}
