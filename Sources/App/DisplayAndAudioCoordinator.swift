import AppKit

@MainActor
final class DisplayAndAudioCoordinator {
    let displayManager = DisplayManager()
    let audioOutputManager = AudioOutputManager()

    var onToast: ((_ message: String, _ symbol: String, _ duration: TimeInterval) -> Void)?
    var onConfigUpdated: ((_ update: (inout LauncherConfig) -> Void) -> Void)?
    var onDisplayReconfigured: (() -> Void)?
    var onStartupDisplayReady: (() -> Void)?

    func configure(
        videoOptionsView: VideoOptionsView,
        settingsView: SettingsView,
        screenProvider: @escaping () -> NSScreen?,
        initialConfig: LauncherConfig
    ) {
        videoOptionsView.displayManager = displayManager
        videoOptionsView.audioOutputManager = audioOutputManager
        videoOptionsView.screenProvider = screenProvider

        videoOptionsView.onDisplayPreferenceConfirmed = { [weak self] pref in
            self?.onConfigUpdated? { config in
                config.savedDisplayPreferences.removeAll { $0.identity == pref.identity }
                config.savedDisplayPreferences.append(pref)
            }
        }
        videoOptionsView.onAudioPreferenceConfirmed = { [weak self] pref in
            self?.onConfigUpdated? { config in
                config.savedAudioPreference = pref
            }
        }
        videoOptionsView.onPreferencesCleared = { [weak self] identity in
            self?.onConfigUpdated? { config in
                if let identity {
                    config.savedDisplayPreferences.removeAll { $0.identity == identity }
                }
                config.savedAudioPreference = nil
            }
        }

        displayManager.onDisplayChanged = { [weak self] in
            self?.onDisplayReconfigured?()
        }
        audioOutputManager.onOutputChanged = { [weak settingsView] in
            settingsView?.audioConfigurationDidChange()
        }
        displayManager.startMonitoring()
        audioOutputManager.startMonitoring()

        let shouldRestore = initialConfig.restoreDisplayOnQuit
        let launchInSafeMode = NSEvent.modifierFlags.contains(.shift)
        Task { @MainActor [weak self] in
            guard let self else { return }
            let recovered = await displayManager.recoverFromUncleanExit(restore: shouldRestore)
            if recovered {
                onStartupDisplayReady?()
                onToast?(
                    "Restored desktop display settings after unexpected exit",
                    "display",
                    3.4
                )
                return
            }
            if launchInSafeMode {
                onStartupDisplayReady?()
                if !initialConfig.savedDisplayPreferences.isEmpty || initialConfig.savedAudioPreference != nil {
                    onToast?(
                        "Safe mode: using desktop display & audio settings",
                        "shield.lefthalf.filled",
                        3.4
                    )
                }
                return
            }
            await applySavedPreferences(config: initialConfig, screen: screenProvider())
        }
    }

    func stopAndCleanup(restoreDisplayOnQuit: Bool, isConfirmationActive: Bool) {
        displayManager.stopMonitoring()
        audioOutputManager.stopMonitoring()
        // An unconfirmed change mid-countdown is always reverted, even if restore-on-quit is off.
        if restoreDisplayOnQuit || isConfirmationActive {
            displayManager.restoreSnapshotBlocking()
            audioOutputManager.restoreSnapshotBlocking()
        } else {
            displayManager.discardSnapshot()
            audioOutputManager.discardSnapshot()
        }
    }

    private func applySavedPreferences(config: LauncherConfig, screen: NSScreen?) async {
        if let displayID = DisplayManager.displayID(for: screen) {
            let identity = DisplayManager.displayIdentity(for: displayID)
            let mirrorMembers = DisplayManager.mirrorSetMemberIdentities(for: displayID)
            if let savedDisplay = DisplayManager.matchingPreference(
                for: identity,
                mirrorMemberIdentities: mirrorMembers,
                in: config.savedDisplayPreferences
            ) {
                let state = await displayManager.loadState(for: displayID)
                if let option = DisplayManager.resolveOption(for: savedDisplay, in: state.options) {
                    if state.current != option {
                        do {
                            try await displayManager.apply(option, on: displayID)
                        } catch {
                            onToast?(
                                "Saved display mode could not be applied",
                                "display.trianglebadge.exclamationmark",
                                3.0
                            )
                        }
                    }
                    if let wantHDR = savedDisplay.hdrEnabled, state.hdrSupported, state.hdrEnabled != wantHDR {
                        try? await displayManager.setHDR(wantHDR, on: displayID)
                    }
                } else {
                    onToast?(
                        "Saved display mode unavailable on this screen",
                        "display.trianglebadge.exclamationmark",
                        3.0
                    )
                }
            }
        }

        onStartupDisplayReady?()

        if let savedAudio = config.savedAudioPreference {
            let audioState = await audioOutputManager.loadState()
            if let target = AudioOutputCatalog.resolveDevice(for: savedAudio, in: audioState.devices) {
                if audioState.defaultDeviceID != target.id {
                    try? await audioOutputManager.apply(target.id)
                }
            } else {
                onToast?(
                    "Saved audio device \"\(savedAudio.name)\" unavailable",
                    "speaker.slash",
                    3.0
                )
            }
        }
    }
}
