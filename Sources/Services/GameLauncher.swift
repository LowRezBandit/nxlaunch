import AppKit

private final class ProcessExitMonitor {
    private var source: DispatchSourceProcess?

    deinit {
        source?.cancel()
    }

    func watch(pid: pid_t, onExit: @escaping @MainActor () -> Void) {
        source?.cancel()
        let src = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
        src.setEventHandler {
            Task { @MainActor in
                onExit()
            }
        }
        source = src
        src.resume()
    }

    func cancel() {
        source?.cancel()
        source = nil
    }
}

@MainActor
protocol RunningApplicationHandle: AnyObject {
    var processIdentifier: pid_t { get }
    var isTerminated: Bool { get }
    var bundleIdentifier: String? { get }
    var bundleURL: URL? { get }
    var executableURL: URL? { get }
    @discardableResult func activate(options: NSApplication.ActivationOptions) -> Bool
    @discardableResult func terminate() -> Bool
    @discardableResult func forceTerminate() -> Bool
}

extension NSRunningApplication: RunningApplicationHandle {}

@MainActor
final class GameLauncher {
    typealias OpenApplicationHandler = @MainActor (URL, NSWorkspace.OpenConfiguration) async throws -> any RunningApplicationHandle

    private var activeApp: (any RunningApplicationHandle)?
    private var activeAppURL: URL?
    private(set) var activeGame: GameEntry?
    private(set) var activeProfileSlot: Int?
    private(set) var isGamePaused = false
    private var pendingMuteRestore: AudioOutputManager.TemporaryAudioMute?
    private let processMonitor = ProcessExitMonitor()
    private var isLaunching = false
    private var launchTask: Task<Void, Never>?
    private var exitWaiters: [UUID: CheckedContinuation<Void, Never>] = [:]
    private let openApplication: OpenApplicationHandler
    private let abortGraceSeconds: Double

    var onGameStarted: (() -> Void)?
    var onGameExited: (() -> Void)?
    var onLaunchFailed: ((String) -> Void)?
    var onCancelledLaunchAborted: (() -> Void)?

    var isLaunchingProcess: Bool {
        isLaunching
    }

    init(
        abortGraceSeconds: Double = 1.5,
        openApplication: @escaping OpenApplicationHandler = { url, config in
            try await NSWorkspace.shared.openApplication(at: url, configuration: config)
        }
    ) {
        self.abortGraceSeconds = abortGraceSeconds
        self.openApplication = openApplication
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(appDidTerminate(_:)),
            name: NSWorkspace.didTerminateApplicationNotification,
            object: nil
        )
    }

    deinit {
        launchTask?.cancel()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    var isGameRunning: Bool {
        if let app = activeApp, !app.isTerminated {
            return true
        }
        return isLaunching
    }

    func launch(
        _ game: GameEntry,
        fullscreenDirect: Bool,
        activeProfileSlot: Int = 1,
        profiles: [PlayerProfile] = []
    ) {
        guard !isGameRunning else { return }
        isLaunching = true
        activeGame = game
        self.activeProfileSlot = activeProfileSlot
        activeAppURL = game.appURL

        launchTask?.cancel()
        launchTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            await Task.detached(priority: .userInitiated) {
                GameOptionsLoader.syncAccountUsersRegistry(profiles: profiles, for: game)
                GameOptionsLoader.syncAccountUser(slot: activeProfileSlot, for: game)
            }.value
            guard !Task.isCancelled, isLaunching else { return }
            if fullscreenDirect {
                config.arguments = ["--no-launcher"]
                let override = await Task.detached(priority: .userInitiated) {
                    GameOptionsLoader.effectiveFullscreenOverride(for: game)
                }.value
                guard !Task.isCancelled, isLaunching else { return }
                if override == nil {
                    config.environment = ["DM_FULLSCREEN": "1"]
                }
            }
            do {
                let app = try await openApplication(game.appURL, config)
                guard !Task.isCancelled, isLaunching else {
                    await Self.abortCancelledLaunch(app, graceSeconds: abortGraceSeconds)
                    if !isGameRunning {
                        onCancelledLaunchAborted?()
                    }
                    return
                }
                launchTask = nil
                isLaunching = false
                activeApp = app
                watchProcessExit(pid: app.processIdentifier)
                _ = app.activate(options: [])
                onGameStarted?()
            } catch {
                guard !Task.isCancelled, isLaunching else { return }
                launchTask = nil
                isLaunching = false
                activeApp = nil
                activeAppURL = nil
                activeGame = nil
                self.activeProfileSlot = nil
                onLaunchFailed?(error.localizedDescription)
            }
        }
    }

    func cancelLaunch() {
        guard isLaunching else { return }
        launchTask?.cancel()
        launchTask = nil
        isLaunching = false
        activeApp = nil
        activeAppURL = nil
        activeGame = nil
        activeProfileSlot = nil
        isGamePaused = false
    }

    func pauseActiveGame() {
        guard isGameRunning, !isGamePaused else { return }
        let target = (activeApp.flatMap { $0.isTerminated ? nil : $0 })
            ?? findRunningGameInstance(excludingPID: nil)
        guard let pid = target?.processIdentifier, pid > 0 else { return }
        if kill(pid, SIGSTOP) == 0 {
            isGamePaused = true
        }
    }

    func unpauseActiveGame() {
        guard isGamePaused else { return }
        let target = (activeApp.flatMap { $0.isTerminated ? nil : $0 })
            ?? findRunningGameInstance(excludingPID: nil)
        if let pid = target?.processIdentifier, pid > 0 {
            _ = kill(pid, SIGCONT)
        }
        isGamePaused = false
    }

    /// Terminates the running game gracefully (`terminate()`), falling back to `forceTerminate()` after 2s.
    @discardableResult
    func terminateActiveGame() async -> Bool {
        if isGamePaused, pendingMuteRestore == nil {
            pendingMuteRestore = await AudioOutputManager.muteDefaultOutputTemporarily()
        }
        defer { restorePendingMuteIfNeeded() }
        unpauseActiveGame()
        if isLaunching {
            cancelLaunch()
            return true
        }
        guard isGameRunning else { return true }

        let targetApp: (any RunningApplicationHandle)? = if let app = activeApp, !app.isTerminated {
            app
        } else {
            findRunningGameInstance(excludingPID: nil)
        }

        guard let targetApp else {
            processMonitor.cancel()
            activeApp = nil
            activeAppURL = nil
            activeGame = nil
            activeProfileSlot = nil
            resumeExitWaiters()
            onGameExited?()
            return true
        }

        targetApp.terminate()
        let exitedGracefully = await waitForActiveGameExit(timeoutSeconds: 2.0)
        if exitedGracefully || !isGameRunning {
            return true
        }

        let liveApp = (activeApp.flatMap { $0.isTerminated ? nil : $0 })
            ?? findRunningGameInstance(excludingPID: nil)
            ?? targetApp
        liveApp.forceTerminate()
        return await waitForActiveGameExit(timeoutSeconds: 2.0)
    }

    private func waitForActiveGameExit(timeoutSeconds: Double) async -> Bool {
        guard isGameRunning else { return true }
        let waiterID = UUID()
        return await withTaskGroup(of: Bool.self) { group in
            group.addTask { @MainActor [weak self] in
                guard let self, isGameRunning else { return true }
                await withCheckedContinuation { continuation in
                    self.exitWaiters[waiterID] = continuation
                }
                return true
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(timeoutSeconds * 1_000_000_000))
                return false
            }
            let result = await group.next() ?? false
            group.cancelAll()
            if let pending = exitWaiters.removeValue(forKey: waiterID) {
                pending.resume()
            }
            return result
        }
    }

    private func resumeExitWaiters() {
        let waiters = exitWaiters.values
        exitWaiters.removeAll()
        for waiter in waiters {
            waiter.resume()
        }
    }

    /// Terminates a spawned application whose launch was cancelled while `openApplication` was in flight.
    private static func abortCancelledLaunch(_ app: any RunningApplicationHandle, graceSeconds: Double) async {
        guard !app.isTerminated else { return }
        _ = app.terminate()
        if app.isTerminated {
            return
        }

        if app.processIdentifier > 0 {
            let monitor = ProcessExitMonitor()
            _ = await withTaskGroup(of: Bool.self) { group in
                group.addTask { @MainActor in
                    await withCheckedContinuation { continuation in
                        var resumed = false
                        monitor.watch(pid: app.processIdentifier) {
                            guard !resumed else { return }
                            resumed = true
                            continuation.resume()
                        }
                        if app.isTerminated, !resumed {
                            resumed = true
                            continuation.resume()
                        }
                    }
                    return true
                }
                group.addTask {
                    try? await Task.sleep(nanoseconds: UInt64(max(0, graceSeconds) * 1_000_000_000))
                    return false
                }
                let exited = await group.next() ?? false
                group.cancelAll()
                monitor.cancel()
                return exited
            }
        } else {
            try? await Task.sleep(nanoseconds: UInt64(max(0, graceSeconds) * 1_000_000_000))
        }

        if !app.isTerminated {
            _ = app.forceTerminate()
        }
    }

    /// Re-activates the currently running game if it is still alive, or re-binds to a matching running instance.
    func refocusActiveGame() {
        let target: (any RunningApplicationHandle)? = if let app = activeApp, !app.isTerminated {
            app
        } else if let replacement = findRunningGameInstance(excludingPID: nil) {
            {
                attach(to: replacement)
                return replacement
            }()
        } else {
            nil
        }
        guard let target else { return }
        unpauseActiveGame()

        if let runningApp = target as? NSRunningApplication {
            NSApp.yieldActivation(to: runningApp)
        }
        _ = target.activate(options: .activateAllWindows)

        if let bundleURL = target.bundleURL ?? activeAppURL {
            let openCfg = NSWorkspace.OpenConfiguration()
            openCfg.activates = true
            openCfg.createsNewApplicationInstance = false
            Task { @MainActor in
                _ = try? await NSWorkspace.shared.openApplication(at: bundleURL, configuration: openCfg)
                if let runningApp = target as? NSRunningApplication {
                    NSApp.yieldActivation(to: runningApp)
                }
                _ = target.activate(options: .activateAllWindows)
            }
        }
    }

    private func attach(to app: any RunningApplicationHandle) {
        activeApp = app
        watchProcessExit(pid: app.processIdentifier)
    }

    private func matchesActiveGame(_ app: any RunningApplicationHandle) -> Bool {
        let samePID = activeApp.map { app.processIdentifier == $0.processIdentifier } ?? false
        let sameBundle = activeApp?.bundleIdentifier.map { app.bundleIdentifier == $0 } ?? false
        let sameURL = activeAppURL.map { url in
            app.bundleURL == url || (app.executableURL?.path.hasPrefix(url.path) ?? false)
        } ?? false
        return samePID || sameBundle || sameURL
    }

    private func findRunningGameInstance(excludingPID excludedPID: pid_t?) -> NSRunningApplication? {
        NSWorkspace.shared.runningApplications.first { app in
            guard !app.isTerminated else { return false }
            if let excludedPID, app.processIdentifier == excludedPID {
                return false
            }
            return matchesActiveGame(app)
        }
    }

    private func watchProcessExit(pid: pid_t) {
        guard pid > 0 else { return }
        processMonitor.watch(pid: pid) { [weak self] in
            self?.handleGameExited(exitingPID: pid)
        }
    }

    @objc private func appDidTerminate(_ note: Notification) {
        guard let terminated = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
            return
        }

        if matchesActiveGame(terminated) {
            handleGameExited(exitingPID: terminated.processIdentifier)
        }
    }

    private func handleGameExited(exitingPID: pid_t) {
        guard activeApp != nil || activeAppURL != nil else { return }

        // Handle two-stage / relaunching apps where the bootstrapper exits after spawning the main process.
        if let replacement = findRunningGameInstance(excludingPID: exitingPID) {
            attach(to: replacement)
            replacement.activate()
            return
        }

        processMonitor.cancel()
        activeApp = nil
        activeAppURL = nil
        activeGame = nil
        activeProfileSlot = nil
        isGamePaused = false
        restorePendingMuteIfNeeded()
        resumeExitWaiters()
        onGameExited?()
    }

    private func restorePendingMuteIfNeeded() {
        guard let token = pendingMuteRestore else { return }
        pendingMuteRestore = nil
        AudioOutputManager.restoreTemporaryMute(token)
    }
}
