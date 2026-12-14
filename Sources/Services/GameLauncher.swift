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
final class GameLauncher {
    private var activeApp: NSRunningApplication?
    private var activeAppURL: URL?
    private let processMonitor = ProcessExitMonitor()
    private var isLaunching = false
    private var launchTask: Task<Void, Never>?

    var onGameStarted: (() -> Void)?
    var onGameExited: (() -> Void)?
    var onLaunchFailed: ((String) -> Void)?

    var isLaunchingProcess: Bool {
        isLaunching
    }

    init() {
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(appDidTerminate(_:)),
            name: NSWorkspace.didTerminateApplicationNotification,
            object: nil
        )
    }

    deinit {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    var isGameRunning: Bool {
        if let app = activeApp, !app.isTerminated {
            return true
        }
        return isLaunching
    }

    func launch(_ game: GameEntry, fullscreenDirect: Bool) {
        guard !isGameRunning else { return }
        isLaunching = true
        activeAppURL = game.appURL

        launchTask?.cancel()
        launchTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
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
                let app = try await NSWorkspace.shared.openApplication(at: game.appURL, configuration: config)
                guard !Task.isCancelled, isLaunching else { return }
                launchTask = nil
                isLaunching = false
                activeApp = app
                watchProcessExit(pid: app.processIdentifier)
                app.activate()
                onGameStarted?()
            } catch {
                guard !Task.isCancelled, isLaunching else { return }
                launchTask = nil
                isLaunching = false
                activeApp = nil
                activeAppURL = nil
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
    }

    /// Re-activates the currently running game if it is still alive, or re-binds to a matching running instance.
    func refocusActiveGame() {
        if let app = activeApp, !app.isTerminated {
            app.activate()
            return
        }
        if let replacement = findRunningGameInstance(excludingPID: nil) {
            attach(to: replacement)
            replacement.activate()
        }
    }

    private func attach(to app: NSRunningApplication) {
        activeApp = app
        watchProcessExit(pid: app.processIdentifier)
    }

    private func matchesActiveGame(_ app: NSRunningApplication) -> Bool {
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
        onGameExited?()
    }
}
