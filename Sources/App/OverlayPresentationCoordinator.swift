import AppKit

@MainActor
final class OverlayPresentationCoordinator {
    var isQuitPromptOpen = false
    private(set) var isSettingsOpen = false
    private(set) var isGameOptionsOpen = false
    private(set) var isOnboardingOpen = false
    private(set) var isFolderPickerOpen = false
    private(set) var isProfileOpen = false
    private(set) var isSavesOpen = false

    func setQuitPrompt(
        _ open: Bool,
        midGameSession: MidGameSessionCoordinator,
        launcherView: LauncherView
    ) {
        if !open {
            midGameSession.clearPendingSwitch()
        }
        SoundFX.play(open ? .checkpoint : .back)
        Haptics.play(.tick)
        isQuitPromptOpen = open
        launcherView.setQuitPromptVisible(open, title: midGameSession.quitPromptTitle(open: open))
    }

    func setOnboardingOpen(
        _ open: Bool,
        config: LauncherConfig,
        controllerStatus: ControllerStatus,
        profile: PlayerProfile = .defaultProfile(),
        onboardingView: OnboardingView
    ) {
        guard open != isOnboardingOpen else { return }
        isOnboardingOpen = open
        if open {
            CursorActivity.clearAllHoverStates()
            onboardingView.present(with: config, controllerStatus: controllerStatus, profile: profile)
        } else {
            onboardingView.dismiss()
        }
    }

    func setSettingsOpen(
        _ open: Bool,
        initialRow: SettingsView.Row = .gamesDir,
        config: LauncherConfig,
        controllerStatus: ControllerStatus,
        settingsView: SettingsView,
        launcherView: LauncherView,
        playSound: Bool = true
    ) {
        guard open != isSettingsOpen else { return }
        isSettingsOpen = open
        if playSound {
            SoundFX.play(open ? .open : .back)
        }
        Haptics.play(.tick)
        if open {
            CursorActivity.clearAllHoverStates()
            settingsView.present(with: config, controllerStatus: controllerStatus, initialRow: initialRow)
        } else {
            settingsView.dismiss()
            launcherView.clearSettingsFocus()
        }
    }

    func setGameOptionsOpen(
        _ open: Bool,
        launchCoordinator: GameLaunchCoordinator,
        launcherView: LauncherView,
        controllerStatus: ControllerStatus,
        activeProfileName: String? = nil,
        activeProfileSlot: Int = 1,
        activeProfile: PlayerProfile? = nil,
        customBackupDir: String? = nil,
        gameOptionsView: GameOptionsView,
        playSound: Bool = true
    ) {
        guard open != isGameOptionsOpen else { return }
        if open {
            guard !launchCoordinator.isLaunchPending,
                  !launcherView.isActiveGameSelected,
                  let game = launcherView.selectedGame
            else {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
                return
            }
            isGameOptionsOpen = true
            CursorActivity.clearAllHoverStates()
            SoundFX.play(.open)
            Haptics.play(.tick)
            gameOptionsView.present(
                for: game,
                icon: launcherView.selectedGameIcon,
                controllerStatus: controllerStatus,
                profileName: activeProfileName,
                profileSlot: activeProfileSlot,
                profile: activeProfile,
                customBackupDir: customBackupDir
            )
        } else {
            isGameOptionsOpen = false
            if playSound {
                SoundFX.play(.back)
            }
            Haptics.play(.tick)
            gameOptionsView.dismiss()
        }
    }

    func setFolderPickerOpen(
        _ open: Bool,
        config: LauncherConfig,
        controllerStatus: ControllerStatus,
        folderPickerView: FolderPickerView
    ) {
        guard open != isFolderPickerOpen else { return }
        isFolderPickerOpen = open
        if open {
            CursorActivity.clearAllHoverStates()
            SoundFX.play(.open)
            Haptics.play(.tick)
            folderPickerView.present(
                initialURL: config.expandedDirectories().first, controllerStatus: controllerStatus
            )
        } else {
            folderPickerView.dismiss()
        }
    }

    func setProfileOpen(
        _ open: Bool,
        store: ProfileStore,
        controllerStatus: ControllerStatus,
        isGameRunning: Bool = false,
        createNew: Bool = false,
        editSlot: Int? = nil,
        playSound: Bool = true,
        profileModalView: ProfileModalView,
        launcherView: LauncherView
    ) {
        guard open != isProfileOpen else { return }
        isProfileOpen = open
        if playSound {
            SoundFX.play(open ? .open : .back)
            Haptics.play(.tick)
        }
        if open {
            CursorActivity.clearAllHoverStates()
            if let editSlot {
                profileModalView.presentEditProfile(
                    slot: editSlot, store: store, controllerStatus: controllerStatus
                )
            } else if createNew {
                profileModalView.presentNewProfile(store: store, controllerStatus: controllerStatus)
            } else {
                profileModalView.present(
                    store: store,
                    controllerStatus: controllerStatus,
                    isGameRunning: isGameRunning
                )
            }
        } else {
            profileModalView.dismiss()
            launcherView.clearProfileFocus()
        }
    }

    func setSavesOpenForGame(
        _ game: GameEntry,
        profiles: [PlayerProfile],
        customBackupDir: String?,
        controllerStatus: ControllerStatus,
        isGameRunning: Bool,
        savesModalView: GameSavesModalView
    ) {
        isSavesOpen = true
        CursorActivity.clearAllHoverStates()
        SoundFX.play(.open)
        Haptics.play(.tick)
        savesModalView.present(
            for: game,
            profiles: profiles,
            customBackupDir: customBackupDir,
            controllerStatus: controllerStatus,
            isGameRunning: isGameRunning
        )
    }

    func setSavesOpenForAllPlayers(
        profiles: [PlayerProfile],
        games: [GameEntry],
        customBackupDir: String?,
        controllerStatus: ControllerStatus,
        isGameRunning: Bool,
        savesModalView: GameSavesModalView
    ) {
        isSavesOpen = true
        CursorActivity.clearAllHoverStates()
        SoundFX.play(.open)
        Haptics.play(.tick)
        savesModalView.presentAllPlayers(
            profiles: profiles,
            games: games,
            customBackupDir: customBackupDir,
            controllerStatus: controllerStatus,
            isGameRunning: isGameRunning
        )
    }

    func setSavesOpenForProfile(
        _ profile: PlayerProfile,
        games: [GameEntry],
        allProfiles: [PlayerProfile] = [],
        customBackupDir: String?,
        controllerStatus: ControllerStatus,
        isGameRunning: Bool,
        savesModalView: GameSavesModalView
    ) {
        isSavesOpen = true
        CursorActivity.clearAllHoverStates()
        SoundFX.play(.open)
        Haptics.play(.tick)
        savesModalView.present(
            for: profile,
            games: games,
            allProfiles: allProfiles,
            customBackupDir: customBackupDir,
            controllerStatus: controllerStatus,
            isGameRunning: isGameRunning
        )
    }

    func closeSaves(savesModalView: GameSavesModalView) {
        guard isSavesOpen else { return }
        isSavesOpen = false
        SoundFX.play(.back)
        Haptics.play(.tick)
        savesModalView.dismiss()
    }
}
