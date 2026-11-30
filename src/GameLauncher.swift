import AppKit
import Foundation

final class GameLauncher {
    private var activeApp: NSRunningApplication?
    private var activeAppURL: URL?
    private var procSource: DispatchSourceProcess?
    private var isLaunching = false

    var onGameStarted: (() -> Void)?
    var onGameExited: (() -> Void)?
    var onLaunchFailed: ((String) -> Void)?

    init() {
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(appDidTerminate(_:)),
            name: NSWorkspace.didTerminateApplicationNotification,
            object: nil
        )
    }

    deinit {
        procSource?.cancel()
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

        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        if fullscreenDirect {
            config.arguments = ["--no-launcher"]
            config.environment = ["DM_FULLSCREEN": "1"]
        }

        NSWorkspace.shared.openApplication(at: game.appURL, configuration: config) { [weak self] app, error in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isLaunching = false
                if let app {
                    self.activeApp = app
                    self.watchProcessExit(pid: app.processIdentifier)
                    app.activate()
                    self.onGameStarted?()
                } else {
                    self.activeApp = nil
                    self.activeAppURL = nil
                    self.onLaunchFailed?(error?.localizedDescription ?? "Failed to launch \(game.title)")
                }
            }
        }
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
        procSource?.cancel()
        let src = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
        src.setEventHandler { [weak self] in
            self?.handleGameExited(exitingPID: pid)
        }
        procSource = src
        src.resume()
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

        procSource?.cancel()
        procSource = nil
        activeApp = nil
        activeAppURL = nil
        onGameExited?()
    }
}
