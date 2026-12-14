import AppKit

@MainActor
final class GameLaunchCoordinator {
    let gameLauncher = GameLauncher()

    private(set) var isLaunchPending = false
    private var pendingLaunchTask: Task<Void, Never>?
    private var activeGameKey: String?
    private var activeGameStartedAt: Date?
    private(set) var lastGameExitAt: Date = .distantPast

    var isGameRunning: Bool {
        gameLauncher.isGameRunning
    }

    var isLaunchingProcess: Bool {
        gameLauncher.isLaunchingProcess
    }

    deinit {
        pendingLaunchTask?.cancel()
    }

    func cancelPendingTask() {
        pendingLaunchTask?.cancel()
        pendingLaunchTask = nil
    }

    func bindLifecycle(
        onStarted: @escaping () -> Void,
        onExited: @escaping (_ key: String?, _ elapsed: TimeInterval) -> Void,
        onFailed: @escaping (_ message: String) -> Void
    ) {
        gameLauncher.onGameStarted = { [weak self] in
            guard let self else { return }
            activeGameStartedAt = Date()
            onStarted()
        }
        gameLauncher.onGameExited = { [weak self] in
            guard let self else { return }
            let now = Date()
            lastGameExitAt = now
            let key = activeGameKey
            let elapsed = activeGameStartedAt.map { max(0, now.timeIntervalSince($0)) } ?? 0
            activeGameKey = nil
            activeGameStartedAt = nil
            onExited(key, elapsed)
        }
        gameLauncher.onLaunchFailed = { [weak self] msg in
            guard let self else { return }
            activeGameKey = nil
            activeGameStartedAt = nil
            onFailed(msg)
        }
    }

    func launchSelected(
        selectedGame: GameEntry?,
        fullscreenDirect: Bool,
        onBeforeLaunch: (_ game: GameEntry, _ key: String) -> Void,
        onShowLaunching: @escaping (_ game: GameEntry) -> Void,
        onLaunchProcess: @escaping (_ game: GameEntry) -> Void
    ) {
        guard !isLaunchPending, !gameLauncher.isGameRunning else { return }
        guard let game = selectedGame else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        launch(
            game,
            fullscreenDirect: fullscreenDirect,
            onBeforeLaunch: onBeforeLaunch,
            onShowLaunching: onShowLaunching,
            onLaunchProcess: onLaunchProcess
        )
    }

    func launch(
        _ game: GameEntry,
        fullscreenDirect: Bool,
        onBeforeLaunch: (_ game: GameEntry, _ key: String) -> Void,
        onShowLaunching: @escaping (_ game: GameEntry) -> Void,
        onLaunchProcess: @escaping (_ game: GameEntry) -> Void
    ) {
        guard !isLaunchPending, !gameLauncher.isGameRunning else { return }
        isLaunchPending = true
        SoundFX.play(.processing)
        Haptics.play(.launch)

        let key = LauncherState.key(for: game)
        activeGameKey = key
        activeGameStartedAt = Date()
        onBeforeLaunch(game, key)

        pendingLaunchTask?.cancel()
        pendingLaunchTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 60_000_000)
            guard let self, !Task.isCancelled else { return }
            onShowLaunching(game)
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            pendingLaunchTask = nil
            isLaunchPending = false
            onLaunchProcess(game)
            gameLauncher.launch(game, fullscreenDirect: fullscreenDirect)
        }
    }

    func cancelActiveLaunch(onCancelled: () -> Void) {
        guard isLaunchPending || gameLauncher.isLaunchingProcess else { return }
        pendingLaunchTask?.cancel()
        pendingLaunchTask = nil
        isLaunchPending = false
        gameLauncher.cancelLaunch()
        activeGameKey = nil
        activeGameStartedAt = nil
        SoundFX.play(.back)
        Haptics.play(.tick)
        onCancelled()
    }
}
