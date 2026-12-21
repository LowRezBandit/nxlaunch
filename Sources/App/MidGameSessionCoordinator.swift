import AppKit

/// Coordinates mid-game return to nxLaunch, active game resume/quit, and game-switching prompts.
@MainActor
final class MidGameSessionCoordinator {
    struct Context {
        let launchCoordinator: GameLaunchCoordinator
        let controller: ControllerInput
        let displayAndAudio: DisplayAndAudioCoordinator
        let idleCoordinator: IdleScreensaverCoordinator
        let launcherView: () -> LauncherView
        let window: () -> LauncherWindow?
        let isGamePaused: () -> Bool
        let lastPlayed: () -> [String: Double]
        let playTime: () -> [String: Double]
        let screensaverTimeoutSeconds: () -> TimeInterval?
        let isQuitPromptOpen: () -> Bool
        let setQuitPromptOpen: (Bool) -> Void
        let dismissModals: () -> Void
        let activateLauncher: () -> Void
        let launchGame: (GameEntry) -> Void
    }

    private(set) var isReturnedMidGame = false
    private(set) var pendingSwitchGame: GameEntry?
    private(set) var isSwitchingGame = false
    private(set) var isQuittingActiveGame = false
    private(set) var isConfirmingQuitActiveGame = false
    private var context: Context?

    func configure(_ context: Context) {
        self.context = context
    }

    func reset() {
        isReturnedMidGame = false
        pendingSwitchGame = nil
        isQuittingActiveGame = false
        isConfirmingQuitActiveGame = false
    }

    func clearPendingSwitch() {
        pendingSwitchGame = nil
        isConfirmingQuitActiveGame = false
    }

    func quitPromptTitle(open: Bool) -> String {
        guard open, pendingSwitchGame == nil,
              let context,
              context.launchCoordinator.isGameRunning,
              let running = context.launchCoordinator.activeGame
        else {
            return "Quit nxLaunch?"
        }
        if isConfirmingQuitActiveGame {
            return "Quit \(running.title)?"
        }
        return "Quit \(running.title) and nxLaunch?"
    }

    func handleReturnChord() {
        guard let context, context.launchCoordinator.isGameRunning else { return }
        if isReturnedMidGame {
            resumeActiveGame()
            return
        }
        isReturnedMidGame = true
        SoundFX.play(.collapse)
        Haptics.play(.tick)
        context.controller.setBackgroundChordOnly(false)
        context.displayAndAudio.displayManager.startMonitoring()
        context.displayAndAudio.audioOutputManager.startMonitoring()
        let launcherView = context.launcherView()
        if launcherView.isAllGamesOpen {
            launcherView.exitAllGames(animated: false, restoreFocusToAllGames: false)
        }
        let activeGame = context.launchCoordinator.activeGame
        let isPaused = context.isGamePaused()
        launcherView.setActiveGameBar(activeGame, isPaused: isPaused)
        if let activeGame {
            launcherView.updateLastPlayed(
                context.lastPlayed(),
                playTime: context.playTime(),
                reorderShelf: true
            )
            launcherView.selectGame(activeGame)
            launcherView.setActiveGameBar(activeGame, isPaused: isPaused)
        }
        context.activateLauncher()
        context.idleCoordinator.recordUserActivity()
        context.idleCoordinator.startIdleTimer(timeoutSeconds: context.screensaverTimeoutSeconds())
    }

    func resumeActiveGame() {
        guard let context, context.launchCoordinator.isGameRunning else { return }
        if context.isQuitPromptOpen() {
            pendingSwitchGame = nil
            isConfirmingQuitActiveGame = false
            context.setQuitPromptOpen(false)
            context.launcherView().setQuitPromptVisible(false)
        }
        context.dismissModals()
        isReturnedMidGame = false
        SoundFX.play(.expand)
        Haptics.play(.tick)
        context.idleCoordinator.pauseIdleTimer()
        context.displayAndAudio.displayManager.stopMonitoring()
        context.displayAndAudio.audioOutputManager.stopMonitoring()
        context.controller.setBackgroundChordOnly(true)
        context.launcherView().setActiveGameBar(nil)
        context.window()?.level = .normal
        NSApp.presentationOptions = []
        context.launchCoordinator.resumeActiveGame()
    }

    func requestQuitActiveGame() {
        guard let context,
              context.launchCoordinator.isGameRunning,
              context.launchCoordinator.activeGame != nil
        else { return }
        SoundFX.play(.checkpoint)
        Haptics.play(.tick)
        pendingSwitchGame = nil
        isConfirmingQuitActiveGame = true
        context.setQuitPromptOpen(true)
        context.launcherView().setQuitPromptVisible(true, title: quitPromptTitle(open: true))
    }

    func quitActiveGame() {
        guard let context,
              context.launchCoordinator.isGameRunning,
              let running = context.launchCoordinator.activeGame
        else { return }
        Haptics.play(.tick)
        isReturnedMidGame = false
        isQuittingActiveGame = true
        context.launcherView().setActiveGameBar(nil)
        Task { @MainActor [weak self] in
            guard let self, let context = self.context else { return }
            let exited = await context.launchCoordinator.terminateActiveGame()
            if exited {
                context.launcherView().showToast(
                    "Closed \(running.title)", symbol: "checkmark.circle.fill", style: .info, duration: 2.2
                )
            } else {
                isQuittingActiveGame = false
                context.launcherView().showToast(
                    "Could not close \(running.title)", symbol: "exclamationmark.triangle.fill", style: .error
                )
            }
        }
    }

    func handleSwitchGameRequest(
        runningGame: GameEntry,
        nextGame: GameEntry,
        currentProfile: PlayerProfile? = nil,
        runningProfileName: String? = nil
    ) {
        guard let context else { return }
        if LauncherState.key(for: runningGame) == LauncherState.key(for: nextGame) {
            if let runningSlot = context.launchCoordinator.activeProfileSlot,
               let currentProfile,
               runningSlot != currentProfile.slot
            {
                SoundFX.play(.info)
                Haptics.play(.tick)
                pendingSwitchGame = nextGame
                isConfirmingQuitActiveGame = false
                context.setQuitPromptOpen(true)
                context.launcherView().setRestartForProfilePromptVisible(
                    game: runningGame,
                    fromProfileName: runningProfileName,
                    toProfileName: currentProfile.name
                )
                return
            }
            resumeActiveGame()
            return
        }
        SoundFX.play(.info)
        Haptics.play(.tick)
        pendingSwitchGame = nextGame
        isConfirmingQuitActiveGame = false
        context.setQuitPromptOpen(true)
        context.launcherView().setSwitchPromptVisible(runningGame: runningGame, nextGame: nextGame)
    }

    func confirmQuitOrSwitch() {
        guard let context else { return }
        if isConfirmingQuitActiveGame {
            isConfirmingQuitActiveGame = false
            context.setQuitPromptOpen(false)
            context.launcherView().setQuitPromptVisible(false)
            quitActiveGame()
            return
        }
        guard let nextGame = pendingSwitchGame else {
            SoundFX.play(.stop)
            if context.launchCoordinator.isGameRunning {
                context.setQuitPromptOpen(false)
                context.launcherView().setQuitPromptVisible(false)
                isSwitchingGame = true
                Task { @MainActor [weak self] in
                    await self?.context?.launchCoordinator.terminateActiveGame()
                    NSApp.terminate(nil)
                }
            } else {
                NSApp.terminate(nil)
            }
            return
        }
        pendingSwitchGame = nil
        context.setQuitPromptOpen(false)
        context.launcherView().setSwitchPromptVisible(runningGame: nil, nextGame: nil)
        isSwitchingGame = true
        Task { @MainActor [weak self] in
            guard let self, let context = self.context else { return }
            let exited = await context.launchCoordinator.terminateActiveGame()
            isSwitchingGame = false
            guard exited else {
                context.launcherView().showToast(
                    "Could not close running game", symbol: "exclamationmark.triangle.fill", style: .error
                )
                return
            }
            context.launchGame(nextGame)
        }
    }
}
