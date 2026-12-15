import AppKit
import CoreAudio

/// Manages display/audio state loading, staging, confirmation, and revert actions for `VideoOptionsView`.
@MainActor
final class VideoOptionsController {
    enum Phase: Equatable {
        case loading
        case loaded(DisplayState)
        case failed(String)
    }

    private struct DisplayChangeRequest {
        let row: VideoOptionsView.Row
        let title: String
        let detail: String
        let change: (DisplayManager, CGDirectDisplayID) async throws -> Void
        let revert: (DisplayManager, CGDirectDisplayID) async throws -> Void
        let confirmedPreference: (CGDirectDisplayID) -> SavedDisplayPreference?
    }

    var displayManager: DisplayManager?
    var audioOutputManager: AudioOutputManager?
    var screenProvider: (() -> NSScreen?)?
    var onDisplayPreferenceConfirmed: ((SavedDisplayPreference) -> Void)?
    var onAudioPreferenceConfirmed: ((SavedAudioPreference) -> Void)?
    var onPreferencesCleared: ((DisplayIdentity?) -> Void)?
    var onRequestConfirmation: ((_ title: String, _ detail: String, _ completion: @escaping (Bool) -> Void) -> Void)?
    var onStateChanged: ((_ animated: Bool) -> Void)?
    var onHintsChanged: (() -> Void)?

    private(set) var phase: Phase = .loading
    private(set) var displayName = ""
    private(set) var pendingOption: DisplayModeOption?
    private(set) var audioState: AudioOutputState?
    private(set) var pendingAudioDevice: AudioOutputDevice?
    private(set) var activity: VideoOptionsView.Row?
    private(set) var errorMessage: String?

    private var loadGeneration = 0
    private var audioLoadGeneration = 0

    var loadedState: DisplayState? {
        if case let .loaded(state) = phase {
            return state
        }
        return nil
    }

    var effectiveOption: DisplayModeOption? {
        pendingOption ?? loadedState?.current
    }

    var hasSnapshot: Bool {
        (displayManager?.hasSnapshot ?? false) || (audioOutputManager?.hasSnapshot ?? false)
    }

    func resetForActivation() {
        pendingOption = nil
        pendingAudioDevice = nil
        errorMessage = nil
        reload()
    }

    func discardPendingChanges() {
        pendingOption = nil
        pendingAudioDevice = nil
        onStateChanged?(false)
    }

    /// Re-reads the display and audio output state; keeps the last values on screen while refreshing.
    func reload() {
        reloadAudio()
        let screen = screenProvider?()
        guard let manager = displayManager, let displayID = DisplayManager.displayID(for: screen) else {
            phase = .failed("No display detected")
            onStateChanged?(false)
            onHintsChanged?()
            return
        }
        displayName = screen?.localizedName ?? "Display"
        loadGeneration += 1
        let generation = loadGeneration
        Task { [weak self] in
            let state = await manager.loadState(for: displayID)
            guard let self, generation == loadGeneration else { return }
            phase = state.options.isEmpty ? .failed("No display modes available") : .loaded(state)
            if let pending = pendingOption, !state.options.contains(pending) {
                pendingOption = nil
            }
            onStateChanged?(true)
            onHintsChanged?()
        }
    }

    func reloadAudio() {
        guard let audioOutputManager else { return }
        audioLoadGeneration += 1
        let generation = audioLoadGeneration
        Task { [weak self] in
            let state = await audioOutputManager.loadState()
            guard let self, generation == audioLoadGeneration else { return }
            audioState = state
            if let pending = pendingAudioDevice, !state.devices.contains(pending) {
                pendingAudioDevice = nil
            }
            onStateChanged?(true)
            onHintsChanged?()
        }
    }

    // MARK: - Staging

    func stageResolution(step: Int) {
        guard canEditMode(), let state = loadedState else { return }
        let resolutions = Array(DisplayModeCatalog.consoleResolutions(in: state.options).reversed())
        guard !resolutions.isEmpty else { return }
        let currentRefresh = effectiveOption?.refreshRate ?? DisplayModeCatalog.fallbackRefreshRate
        let nextIndex: Int = if let resolution = effectiveOption?.resolution, let index = resolutions.firstIndex(of: resolution) {
            (index + step + resolutions.count) % resolutions.count
        } else {
            0
        }
        let candidate = DisplayModeCatalog.closestOption(
            for: resolutions[nextIndex], preferredRefreshRate: currentRefresh, in: state.options
        )
        stage(candidate, current: state.current)
    }

    func stageRefreshRate(step: Int) {
        guard canEditMode(), let state = loadedState, let base = effectiveOption else { return }
        let variants = Array(DisplayModeCatalog.refreshOptions(for: base.resolution, in: state.options).reversed())
        guard variants.count > 1 else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        let index = variants.firstIndex(of: base) ?? 0
        stage(variants[(index + step + variants.count) % variants.count], current: state.current)
    }

    func stageSoundOutput(step: Int) {
        guard let audioState, activity == nil, audioOutputManager?.isBusy != true, !audioState.devices.isEmpty else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        let baseID = pendingAudioDevice?.id ?? audioState.defaultDeviceID
        guard let candidate = AudioOutputCatalog.steppedDevice(from: baseID, step: step, in: audioState.devices) else {
            return
        }
        pendingAudioDevice = candidate.id == audioState.defaultDeviceID ? nil : candidate
        errorMessage = nil
        SoundFX.play(.check)
        Haptics.play(.tick)
        onStateChanged?(true)
    }

    // MARK: - Applying

    func applyPendingChanges(from row: VideoOptionsView.Row) {
        if let targetMode = pendingOption, let targetAudio = pendingAudioDevice {
            applyCombinedChanges(mode: targetMode, audio: targetAudio, row: row)
        } else if pendingOption != nil {
            applyPendingMode(for: row)
        } else if pendingAudioDevice != nil {
            applyPendingAudioDevice()
        } else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
        }
    }

    private func applyCombinedChanges(
        mode targetMode: DisplayModeOption,
        audio targetAudio: AudioOutputDevice,
        row: VideoOptionsView.Row
    ) {
        guard let displayManager, let displayID = loadedState?.displayID,
              let audioOutputManager,
              activity == nil,
              !displayManager.isBusy,
              !audioOutputManager.isBusy
        else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        let previousMode = loadedState?.current
        let previousAudioID = audioState?.defaultDeviceID
        let hdrEnabled = loadedState?.hdrSupported == true ? loadedState?.hdrEnabled : nil
        SoundFX.play(.check)
        Haptics.play(.tick)
        activity = row
        errorMessage = nil
        onStateChanged?(true)
        onHintsChanged?()

        Task { [weak self] in
            do {
                try await displayManager.apply(targetMode, on: displayID)
                try await audioOutputManager.apply(targetAudio.id)
            } catch {
                guard let self else { return }
                activity = nil
                fail(error)
                reload()
                return
            }
            guard let self else { return }
            activity = nil
            pendingOption = nil
            pendingAudioDevice = nil
            reload()
            guard let onRequestConfirmation else { return }
            onRequestConfirmation(
                "Keep these video & sound settings?",
                "\(targetMode.consoleLabel) · \(targetAudio.name)"
            ) { [weak self] keep in
                guard let self else { return }
                if keep {
                    SoundFX.play(.success)
                    onDisplayPreferenceConfirmed?(
                        SavedDisplayPreference(
                            identity: DisplayManager.displayIdentity(for: displayID),
                            width: targetMode.resolution.width,
                            height: targetMode.resolution.height,
                            pixelWidth: targetMode.resolution.pixelWidth,
                            pixelHeight: targetMode.resolution.pixelHeight,
                            refreshRate: targetMode.refreshRate,
                            hdrEnabled: hdrEnabled
                        )
                    )
                    onAudioPreferenceConfirmed?(SavedAudioPreference(uid: targetAudio.uid, name: targetAudio.name))
                } else {
                    revertCombinedChanges(
                        row: row, displayID: displayID, previousMode: previousMode, previousAudioID: previousAudioID
                    )
                }
            }
        }
    }

    private func revertCombinedChanges(
        row: VideoOptionsView.Row,
        displayID: CGDirectDisplayID,
        previousMode: DisplayModeOption?,
        previousAudioID: AudioDeviceID?
    ) {
        guard let displayManager, let audioOutputManager else { return }
        activity = row
        onStateChanged?(true)
        Task { [weak self] in
            do {
                if let previousMode {
                    try await displayManager.apply(previousMode, on: displayID)
                } else {
                    try await displayManager.restoreSnapshot()
                }
                if let previousAudioID {
                    try await audioOutputManager.apply(previousAudioID)
                } else {
                    try await audioOutputManager.restoreSnapshot()
                }
            } catch {
                self?.fail(error)
            }
            guard let self else { return }
            activity = nil
            reload()
        }
    }

    func applyPendingMode(for row: VideoOptionsView.Row) {
        guard let target = pendingOption else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        let previous = loadedState?.current
        let hdrEnabled = loadedState?.hdrSupported == true ? loadedState?.hdrEnabled : nil
        runDisplayChange(
            DisplayChangeRequest(
                row: row,
                title: "Keep these display settings?",
                detail: target.consoleLabel,
                change: { manager, displayID in
                    try await manager.apply(target, on: displayID)
                },
                revert: { manager, displayID in
                    if let previous {
                        try await manager.apply(previous, on: displayID)
                    } else {
                        try await manager.restoreSnapshot()
                    }
                },
                confirmedPreference: { displayID in
                    SavedDisplayPreference(
                        identity: DisplayManager.displayIdentity(for: displayID),
                        width: target.resolution.width,
                        height: target.resolution.height,
                        pixelWidth: target.resolution.pixelWidth,
                        pixelHeight: target.resolution.pixelHeight,
                        refreshRate: target.refreshRate,
                        hdrEnabled: hdrEnabled
                    )
                }
            )
        )
    }

    func toggleHDR() {
        guard let state = loadedState, state.hdrSupported else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        let wasEnabled = state.hdrEnabled
        let currentMode = state.current
        runDisplayChange(
            DisplayChangeRequest(
                row: .hdr,
                title: wasEnabled ? "Keep HDR off?" : "Keep HDR on?",
                detail: displayName,
                change: { manager, displayID in
                    try await manager.setHDR(!wasEnabled, on: displayID)
                },
                revert: { manager, displayID in
                    try await manager.setHDR(wasEnabled, on: displayID)
                },
                confirmedPreference: { displayID in
                    guard let currentMode else { return nil }
                    return SavedDisplayPreference(
                        identity: DisplayManager.displayIdentity(for: displayID),
                        width: currentMode.resolution.width,
                        height: currentMode.resolution.height,
                        pixelWidth: currentMode.resolution.pixelWidth,
                        pixelHeight: currentMode.resolution.pixelHeight,
                        refreshRate: currentMode.refreshRate,
                        hdrEnabled: !wasEnabled
                    )
                }
            )
        )
    }

    func applyPendingAudioDevice() {
        guard let target = pendingAudioDevice,
              let audioOutputManager,
              activity == nil,
              !audioOutputManager.isBusy
        else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        let previousID = audioState?.defaultDeviceID
        SoundFX.play(.check)
        Haptics.play(.tick)
        activity = .soundOutput
        errorMessage = nil
        onStateChanged?(true)
        onHintsChanged?()

        Task { [weak self] in
            do {
                try await audioOutputManager.apply(target.id)
            } catch {
                guard let self else { return }
                activity = nil
                fail(error)
                reloadAudio()
                return
            }
            guard let self else { return }
            activity = nil
            pendingAudioDevice = nil
            reloadAudio()
            guard let onRequestConfirmation else { return }
            onRequestConfirmation("Keep this audio output?", target.name) { [weak self] keep in
                guard let self else { return }
                if keep {
                    SoundFX.play(.success)
                    onAudioPreferenceConfirmed?(SavedAudioPreference(uid: target.uid, name: target.name))
                } else {
                    revertAudioOutput(to: previousID, manager: audioOutputManager)
                }
            }
        }
    }

    func revertToDesktop() {
        let hasDisplaySnapshot = displayManager?.hasSnapshot ?? false
        let hasAudioSnapshot = audioOutputManager?.hasSnapshot ?? false
        guard hasDisplaySnapshot || hasAudioSnapshot,
              activity == nil,
              displayManager?.isBusy != true,
              audioOutputManager?.isBusy != true
        else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        SoundFX.play(.check)
        Haptics.play(.tick)
        activity = .revertNow
        errorMessage = nil
        pendingOption = nil
        pendingAudioDevice = nil
        onStateChanged?(true)
        let identity = loadedState.map { DisplayManager.displayIdentity(for: $0.displayID) }
        Task { [weak self, displayManager, audioOutputManager] in
            do {
                if hasDisplaySnapshot, let displayManager {
                    try await displayManager.restoreSnapshot()
                }
                if hasAudioSnapshot, let audioOutputManager {
                    try await audioOutputManager.restoreSnapshot()
                }
                SoundFX.play(.success)
                self?.onPreferencesCleared?(identity)
            } catch {
                self?.fail(error)
            }
            guard let self else { return }
            activity = nil
            reload()
        }
    }

    // MARK: - Private Helpers

    private func canEditMode() -> Bool {
        guard loadedState != nil, activity == nil, displayManager?.isBusy != true else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return false
        }
        return true
    }

    private func stage(_ candidate: DisplayModeOption?, current: DisplayModeOption?) {
        pendingOption = candidate == current ? nil : candidate
        errorMessage = nil
        SoundFX.play(.check)
        Haptics.play(.tick)
        onStateChanged?(true)
    }

    private func revertAudioOutput(to previousID: AudioDeviceID?, manager: AudioOutputManager) {
        activity = .soundOutput
        onStateChanged?(true)
        Task { [weak self] in
            do {
                if let previousID {
                    try await manager.apply(previousID)
                } else {
                    try await manager.restoreSnapshot()
                }
            } catch {
                self?.fail(error)
            }
            guard let self else { return }
            activity = nil
            reloadAudio()
        }
    }

    private func runDisplayChange(_ request: DisplayChangeRequest) {
        guard let manager = displayManager, let displayID = loadedState?.displayID,
              activity == nil, !manager.isBusy
        else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        SoundFX.play(.check)
        Haptics.play(.tick)
        activity = request.row
        errorMessage = nil
        onStateChanged?(true)
        onHintsChanged?()

        Task { [weak self] in
            do {
                try await request.change(manager, displayID)
            } catch {
                guard let self else { return }
                activity = nil
                fail(error)
                reload()
                return
            }
            guard let self else { return }
            activity = nil
            pendingOption = nil
            reload()
            guard let onRequestConfirmation else { return }
            onRequestConfirmation(request.title, request.detail) { [weak self] keep in
                guard let self else { return }
                if keep {
                    SoundFX.play(.success)
                    if let preference = request.confirmedPreference(displayID) {
                        onDisplayPreferenceConfirmed?(preference)
                    }
                } else {
                    runRevert(row: request.row, displayID: displayID, manager: manager, revert: request.revert)
                }
            }
        }
    }

    private func runRevert(
        row: VideoOptionsView.Row,
        displayID: CGDirectDisplayID,
        manager: DisplayManager,
        revert: @escaping (DisplayManager, CGDirectDisplayID) async throws -> Void
    ) {
        activity = row
        onStateChanged?(true)
        Task { [weak self] in
            do {
                try await revert(manager, displayID)
            } catch {
                self?.fail(error)
            }
            guard let self else { return }
            activity = nil
            reload()
        }
    }

    private func fail(_ error: Error) {
        errorMessage = error.localizedDescription
        SoundFX.play(.error)
        Haptics.play(.bump)
        onStateChanged?(true)
    }
}
