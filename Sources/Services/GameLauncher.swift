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
private final class DirectProcessHandle: RunningApplicationHandle {
    private let process: Process
    let processIdentifier: pid_t
    let bundleURL: URL?
    let executableURL: URL?

    var bundleIdentifier: String? {
        NSRunningApplication(processIdentifier: processIdentifier)?.bundleIdentifier
            ?? bundleURL.flatMap { Bundle(url: $0)?.bundleIdentifier }
    }

    var isTerminated: Bool {
        !process.isRunning
    }

    init(process: Process, bundleURL: URL, executableURL: URL) {
        self.process = process
        processIdentifier = process.processIdentifier
        self.bundleURL = bundleURL
        self.executableURL = executableURL
    }

    @discardableResult
    func activate(options: NSApplication.ActivationOptions) -> Bool {
        NSRunningApplication(processIdentifier: processIdentifier)?.activate(options: options) ?? false
    }

    @discardableResult
    func terminate() -> Bool {
        guard process.isRunning else { return true }
        process.terminate()
        return true
    }

    @discardableResult
    func forceTerminate() -> Bool {
        guard process.isRunning else { return true }
        return kill(processIdentifier, SIGKILL) == 0
    }
}

@MainActor
final class GameLauncher {
    typealias OpenApplicationHandler = @MainActor (URL, NSWorkspace.OpenConfiguration) async throws -> any RunningApplicationHandle

    private var activeApp: (any RunningApplicationHandle)?
    private var activeAppURL: URL?
    private(set) var activeGame: GameEntry?
    private(set) var activeProfileSlot: Int?
    private(set) var isGamePaused = false
    private var pausedPID: pid_t?
    private var isTerminating = false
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
            try GameLauncher.launchBundleDirectly(at: url, configuration: config)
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
        pausedPID = nil
        isTerminating = false
    }

    func pauseActiveGame() {
        guard isGameRunning, !isGamePaused, let target = preferredActiveTarget(), target.processIdentifier > 0 else { return }
        let pid = target.processIdentifier
        if kill(pid, SIGSTOP) == 0 {
            pausedPID = pid
            isGamePaused = true
        }
    }

    func unpauseActiveGame() {
        guard isGamePaused else { return }
        let targetPID = pausedPID ?? preferredActiveTarget()?.processIdentifier
        if let pid = targetPID, pid > 0 {
            _ = kill(pid, SIGCONT)
        }
        pausedPID = nil
        isGamePaused = false
    }

    /// Terminates the running game gracefully (`terminate()`), falling back to `forceTerminate()` after 2s.
    @discardableResult
    func terminateActiveGame() async -> Bool {
        isTerminating = true
        defer { isTerminating = false }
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

        let targets = liveGameTargets()
        guard !targets.isEmpty else {
            processMonitor.cancel()
            activeApp = nil
            activeAppURL = nil
            activeGame = nil
            activeProfileSlot = nil
            pausedPID = nil
            resumeExitWaiters()
            onGameExited?()
            return true
        }

        for target in targets {
            _ = target.terminate()
        }
        let exitedGracefully = await waitForActiveGameExit(timeoutSeconds: 2.0)
        if exitedGracefully || !isGameRunning {
            return true
        }

        let remaining = liveGameTargets()
        let toKill = remaining.isEmpty ? targets : remaining
        for target in toKill {
            _ = target.forceTerminate()
        }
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

    private static func launchBundleDirectly(
        at appURL: URL,
        configuration: NSWorkspace.OpenConfiguration
    ) throws -> any RunningApplicationHandle {
        let bundle = Bundle(url: appURL)
        let executableURL = bundle?.executableURL
            ?? appURL.appendingPathComponent("Contents/MacOS/dmhost")

        let process = Process()
        process.executableURL = executableURL
        process.arguments = configuration.arguments
        process.currentDirectoryURL = appURL.appendingPathComponent("Contents/MacOS")

        if !configuration.environment.isEmpty {
            var env = ProcessInfo.processInfo.environment
            env.merge(configuration.environment) { _, new in new }
            process.environment = env
        }

        try process.run()
        let pid = process.processIdentifier

        if let runningApp = NSRunningApplication(processIdentifier: pid) {
            return runningApp
        }
        return DirectProcessHandle(process: process, bundleURL: appURL, executableURL: executableURL)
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

    /// Re-activates the currently running game if it is still alive, preferring `dmhost` over the `nxnative` wrapper.
    func refocusActiveGame() {
        guard let target = preferredActiveTarget() else { return }
        if activeApp?.processIdentifier != target.processIdentifier {
            attach(to: target)
        }
        unpauseActiveGame()

        let runningApp = (target as? NSRunningApplication)
            ?? NSRunningApplication(processIdentifier: target.processIdentifier)
        if let runningApp {
            NSApp.yieldActivation(to: runningApp)
            _ = runningApp.activate(options: .activateAllWindows)
        } else {
            _ = target.activate(options: .activateAllWindows)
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

    private func preferredActiveTarget() -> (any RunningApplicationHandle)? {
        if let preferred = findRunningGameInstance(excludingPID: nil) {
            return preferred
        }
        if let app = activeApp, !app.isTerminated {
            return app
        }
        return nil
    }

    private func liveGameTargets() -> [any RunningApplicationHandle] {
        var targets: [any RunningApplicationHandle] = []
        var seenPIDs = Set<pid_t>()
        for app in allRunningGameInstances(excludingPID: nil)
            where seenPIDs.insert(app.processIdentifier).inserted
        {
            targets.append(app)
        }
        if let app = activeApp, !app.isTerminated, !seenPIDs.contains(app.processIdentifier) {
            targets.append(app)
        }
        return targets
    }

    private func allRunningGameInstances(excludingPID excludedPID: pid_t?) -> [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter { app in
            guard !app.isTerminated else { return false }
            if let excludedPID, app.processIdentifier == excludedPID {
                return false
            }
            return matchesActiveGame(app)
        }
    }

    private func findRunningGameInstance(excludingPID excludedPID: pid_t?) -> NSRunningApplication? {
        let matches = allRunningGameInstances(excludingPID: excludedPID)
        return matches.first { $0.executableURL?.lastPathComponent == "dmhost" } ?? matches.first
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
            if !isTerminating {
                replacement.activate()
            }
            return
        }

        processMonitor.cancel()
        activeApp = nil
        activeAppURL = nil
        activeGame = nil
        activeProfileSlot = nil
        isGamePaused = false
        pausedPID = nil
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
