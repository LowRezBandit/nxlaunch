import AppKit
import IOKit.pwr_mgt

final class LauncherWindow: NSWindow {
    var onKeyAction: ((UInt16, String?, Bool) -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func keyDown(with event: NSEvent) {
        onKeyAction?(event.keyCode, event.charactersIgnoringModifiers?.lowercased(), event.isARepeat)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: LauncherWindow!
    private var launcherView: LauncherView!
    private var settingsView: SettingsView!
    private var config = LauncherConfig.loadOrCreate()
    private var state = LauncherState.load()
    private let controller = ControllerInput()
    private let gameLauncher = GameLauncher()
    private var sleepAssertionID: IOPMAssertionID = 0
    private var isQuitPromptOpen = false
    private var isSettingsOpen = false
    private var isScanning = false
    private var pendingRescan = false
    private var pendingRescanFeedback = false
    private var isLaunchPending = false
    private var lastGameExitAt: Date = .distantPast
    private var knownGameCount: Int?
    private var saveStateTask: Task<Void, Never>?
    private let launcherWindowLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1)

    func applicationDidFinishLaunching(_ notification: Notification) {
        applyConfigSideEffects()
        setupMenu()
        setupWindow()
        bindInputs()
        rescanGames()
        controller.start()
        if config.keepScreenAwake {
            acquireSleepAssertion()
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(activeSpaceDidChange(_:)),
            name: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(otherAppDidActivate(_:)),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(volumeMountDidChange(_:)),
            name: NSWorkspace.didMountNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(volumeMountDidChange(_:)),
            name: NSWorkspace.didUnmountNotification,
            object: nil
        )
    }

    @objc private func volumeMountDidChange(_ notification: Notification) {
        rescanGames()
    }

    func applicationWillTerminate(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        releaseSleepAssertion()
    }

    func applicationDidResignActive(_ notification: Notification) {
        controller.pause()
        launcherView.pauseClock()
        if gameLauncher.isGameRunning {
            launcherView.releaseIconCaches()
        }
        window.level = .normal
        NSApp.presentationOptions = []
        releaseSleepAssertion()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if gameLauncher.isGameRunning {
            gameLauncher.refocusActiveGame()
            return
        }
        if isLaunchPending {
            return
        }
        applyLauncherPresentation()
        launcherView.reloadIconCaches()
        launcherView.resumeClock()
        launcherView.setLaunchingGame(nil)
        launcherView.setStatusMessage(nil)
        launcherView.updateControllerStatus(controller.currentStatus(), sortMode: state.sortMode, gridLayout: state.gridLayout)
        controller.resume()
        if config.keepScreenAwake {
            acquireSleepAssertion()
        }
    }

    private func setupMenu() {
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Settings…", action: #selector(openSettingsMenuAction), keyEquivalent: ",")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit nxLaunch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        NSApp.mainMenu = mainMenu
    }

    private func setupWindow() {
        let screenFrame = NSScreen.main?.frame ?? NSRect(x: 0, y: 0, width: 1280, height: 720)
        window = LauncherWindow(
            contentRect: screenFrame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.title = "nxLaunch"
        window.level = .normal
        window.backgroundColor = NSColor(srgbRed: 0.055, green: 0.055, blue: 0.063, alpha: 1.0)

        launcherView = LauncherView(frame: screenFrame)
        launcherView.autoresizingMask = [.width, .height]
        launcherView.alphaValue = 0
        launcherView.setBackgroundStyle(config.backgroundStyle, animated: false)
        launcherView.setShowBatteryPercentage(config.showBatteryPercentage)

        settingsView = SettingsView(frame: launcherView.bounds)
        settingsView.autoresizingMask = [.width, .height]
        launcherView.addSubview(settingsView)

        window.contentView = launcherView
        window.setFrame(screenFrame, display: true)
        window.makeKeyAndOrderFront(nil)
        NSApp.presentationOptions = [.hideDock, .hideMenuBar]
        NSCursor.setHiddenUntilMouseMoves(true)
        NSApp.activate()
        SoundFX.play(.reward)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.25
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            launcherView.animator().alphaValue = 1
        }
    }

    private func bindInputs() {
        controller.onNavigate = { [weak self] dir, isRepeat in
            guard let self else { return }
            NSCursor.setHiddenUntilMouseMoves(true)
            if self.isSettingsOpen {
                switch dir {
                case .up: self.settingsView.moveSelection(-1)
                case .down: self.settingsView.moveSelection(1)
                case .left: self.settingsView.cycleCurrentRow(step: -1, isRepeat: isRepeat)
                case .right: self.settingsView.cycleCurrentRow(step: 1, isRepeat: isRepeat)
                }
                return
            }
            guard !self.isQuitPromptOpen else { return }
            self.launcherView.moveSelection(dir, isRepeat: isRepeat)
        }
        controller.onPlay = { [weak self] in
            guard let self else { return }
            if self.isSettingsOpen {
                self.settingsView.confirmCurrentRow()
            } else if self.isQuitPromptOpen {
                SoundFX.play(.stop)
                NSApp.terminate(nil)
            } else {
                self.launchSelected(fullscreenDirect: true)
            }
        }
        controller.onBack = { [weak self] in
            guard let self else { return }
            if self.isSettingsOpen {
                self.setSettingsOpen(false)
            } else {
                self.setQuitPrompt(!self.isQuitPromptOpen)
            }
        }
        controller.onMenu = { [weak self] in
            guard let self else { return }
            if self.isQuitPromptOpen {
                self.setQuitPrompt(false)
            }
            self.setSettingsOpen(!self.isSettingsOpen)
        }
        controller.onRescan = { [weak self] in
            guard let self, !self.isQuitPromptOpen, !self.isSettingsOpen else { return }
            self.rescanGames(playFeedback: true)
        }
        controller.onToggleSort = { [weak self] in
            guard let self, !self.isQuitPromptOpen, !self.isSettingsOpen else { return }
            self.toggleSortMode()
        }
        controller.onToggleGrid = { [weak self] in
            guard let self, !self.isQuitPromptOpen, !self.isSettingsOpen else { return }
            self.toggleGridLayout()
        }
        controller.onPageUp = { [weak self] in
            guard let self, !self.isQuitPromptOpen, !self.isSettingsOpen else { return }
            NSCursor.setHiddenUntilMouseMoves(true)
            self.launcherView.pageSelection(-1)
        }
        controller.onPageDown = { [weak self] in
            guard let self, !self.isQuitPromptOpen, !self.isSettingsOpen else { return }
            NSCursor.setHiddenUntilMouseMoves(true)
            self.launcherView.pageSelection(1)
        }
        controller.onStatusChanged = { [weak self] status in
            guard let self else { return }
            self.launcherView.updateControllerStatus(status, sortMode: self.state.sortMode, gridLayout: self.state.gridLayout)
            self.settingsView.updateHints(controllerStatus: status)
        }
        controller.onConnectionEvent = { [weak self] connected in
            guard let self else { return }
            if connected {
                self.launcherView.showToast("Controller connected", symbol: "gamecontroller.fill", style: .success)
            } else {
                self.launcherView.showToast("Controller disconnected", symbol: "gamecontroller", style: .info)
            }
        }
        launcherView.onSelectionChanged = { [weak self] game in
            guard let self else { return }
            self.state.lastSelectedKey = LauncherState.key(for: game)
            self.saveStateTask?.cancel()
            self.saveStateTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 350_000_000)
                guard let self, !Task.isCancelled else { return }
                self.state.save()
            }
        }
        launcherView.onCardActivated = { [weak self] in
            self?.launchSelected(fullscreenDirect: true)
        }
        launcherView.onRescanAction = { [weak self] in
            guard let self, !self.isQuitPromptOpen, !self.isSettingsOpen else { return }
            self.rescanGames(playFeedback: true)
        }
        launcherView.onToggleSortAction = { [weak self] in
            guard let self, !self.isQuitPromptOpen, !self.isSettingsOpen else { return }
            self.toggleSortMode()
        }
        launcherView.onToggleViewAction = { [weak self] in
            guard let self, !self.isQuitPromptOpen, !self.isSettingsOpen else { return }
            self.toggleGridLayout()
        }
        launcherView.onOpenSettingsAction = { [weak self] in
            guard let self, !self.isQuitPromptOpen else { return }
            self.setSettingsOpen(true)
        }
        launcherView.onQuitAction = { [weak self] in
            guard let self, !self.isSettingsOpen else { return }
            self.setQuitPrompt(true)
        }
        launcherView.onConfirmQuitAction = {
            SoundFX.play(.stop)
            NSApp.terminate(nil)
        }
        launcherView.onCancelQuitAction = { [weak self] in
            self?.setQuitPrompt(false)
        }

        window.onKeyAction = { [weak self] keyCode, chars, isRepeat in
            guard let self else { return }
            if self.isSettingsOpen {
                switch keyCode {
                case 126: self.settingsView.moveSelection(-1)
                case 125: self.settingsView.moveSelection(1)
                case 123: self.settingsView.cycleCurrentRow(step: -1, isRepeat: isRepeat)
                case 124: self.settingsView.cycleCurrentRow(step: 1, isRepeat: isRepeat)
                case 36, 76: self.settingsView.confirmCurrentRow()
                case 53: self.setSettingsOpen(false)
                default:
                    if chars == "," { self.setSettingsOpen(false) }
                }
                return
            }
            if self.isQuitPromptOpen {
                if keyCode == 36 || keyCode == 76 {
                    SoundFX.play(.stop)
                    NSApp.terminate(nil)
                } else if keyCode == 53 {
                    self.setQuitPrompt(false)
                }
                return
            }
            switch keyCode {
            case 123: self.launcherView.moveSelection(.left, isRepeat: isRepeat)      // Left Arrow
            case 124: self.launcherView.moveSelection(.right, isRepeat: isRepeat)     // Right Arrow
            case 125: self.launcherView.moveSelection(.down, isRepeat: isRepeat)      // Down Arrow
            case 126: self.launcherView.moveSelection(.up, isRepeat: isRepeat)        // Up Arrow
            case 116: self.launcherView.pageSelection(-1)         // Page Up
            case 121: self.launcherView.pageSelection(1)          // Page Down
            case 115: self.launcherView.jumpToEdge(top: true)     // Home
            case 119: self.launcherView.jumpToEdge(top: false)    // End
            case 48:                                              // Tab
                self.toggleSortMode()
            case 36, 76: self.launchSelected(fullscreenDirect: true) // Return / Enter
            case 53: self.setQuitPrompt(true)                     // Escape
            default:
                if chars == "r" { self.rescanGames(playFeedback: true) }
                else if chars == "g" { self.toggleGridLayout() }
                else if chars == "[" { self.launcherView.pageSelection(-1) }
                else if chars == "]" { self.launcherView.pageSelection(1) }
                else if chars == "," { self.setSettingsOpen(true) }
            }
        }

        settingsView.onConfigChanged = { [weak self] updated, needsRescan in
            guard let self else { return }
            self.config = updated
            self.config.save()
            self.applyConfigSideEffects()
            if needsRescan {
                self.rescanGames()
            }
        }
        settingsView.onChooseCustomFolder = { [weak self] in
            self?.chooseCustomFolder()
        }
        settingsView.onClose = { [weak self] in
            self?.setSettingsOpen(false)
        }

        gameLauncher.onGameStarted = { [weak self] in
            self?.launcherView.fadeLaunchContentToBlack()
            self?.launcherView.setStatusMessage(nil)
        }
        gameLauncher.onGameExited = { [weak self] in
            guard let self else { return }
            self.lastGameExitAt = Date()
            SoundFX.play(.wake)
            self.applyLauncherPresentation()
            self.activateLauncher()
            // Re-assert presentation after macOS finishes any fullscreen Space teardown animation
            Task { @MainActor [weak self] in
                for delayNs in [250_000_000 as UInt64, 350_000_000 as UInt64, 600_000_000 as UInt64] {
                    try? await Task.sleep(nanoseconds: delayNs)
                    guard let self, !self.gameLauncher.isGameRunning, !self.isLaunchPending else { return }
                    if NSApp.isActive {
                        self.applyLauncherPresentation()
                    } else {
                        self.activateLauncher()
                    }
                }
            }
        }
        gameLauncher.onLaunchFailed = { [weak self] msg in
            SoundFX.play(.error)
            self?.launcherView.setLaunchingGame(nil)
            self?.launcherView.showToast(msg, symbol: "exclamationmark.triangle.fill", style: .error, duration: 3.4)
        }
    }

    private func setQuitPrompt(_ open: Bool) {
        SoundFX.play(open ? .checkpoint : .back)
        Haptics.play(.tick)
        isQuitPromptOpen = open
        launcherView.setQuitPromptVisible(open)
    }

    @objc private func openSettingsMenuAction() {
        guard !gameLauncher.isGameRunning, !isLaunchPending else { return }
        if isQuitPromptOpen {
            setQuitPrompt(false)
        }
        setSettingsOpen(!isSettingsOpen)
    }

    private func setSettingsOpen(_ open: Bool) {
        guard open != isSettingsOpen else { return }
        isSettingsOpen = open
        SoundFX.play(open ? .open : .back)
        Haptics.play(.tick)
        if open {
            settingsView.present(with: config, controllerStatus: controller.currentStatus())
        } else {
            settingsView.dismiss()
        }
    }

    private func applyConfigSideEffects() {
        SoundFX.isEnabled = config.soundsEnabled
        Haptics.isEnabled = config.hapticsEnabled
        launcherView?.setBackgroundStyle(config.backgroundStyle, animated: true)
        launcherView?.setShowBatteryPercentage(config.showBatteryPercentage)
        if config.keepScreenAwake {
            acquireSleepAssertion()
        } else {
            releaseSleepAssertion()
        }
    }

    private func chooseCustomFolder() {
        window.level = .normal
        NSCursor.unhide()
        let panel = NSOpenPanel()
        panel.title = "Choose Games Folder"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        if let firstDir = config.expandedDirectories().first {
            panel.directoryURL = firstDir
        }
        let response = panel.runModal()
        applyLauncherPresentation()
        guard response == .OK, let url = panel.url else {
            SoundFX.play(.cancel)
            return
        }
        SoundFX.play(.select)
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let path = url.path.hasPrefix(home)
            ? "~" + String(url.path.dropFirst(home.count))
            : url.path
        settingsView.updateGamesDir(path)
    }

    @objc private func activeSpaceDidChange(_ notification: Notification) {
        guard !gameLauncher.isGameRunning, !isLaunchPending else { return }
        if NSApp.isActive {
            applyLauncherPresentation()
        } else {
            activateLauncher()
        }
    }

    @objc private func otherAppDidActivate(_ notification: Notification) {
        guard !gameLauncher.isGameRunning, !isLaunchPending else { return }
        guard let activated = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
            return
        }
        if activated.bundleIdentifier != Bundle.main.bundleIdentifier,
           Date().timeIntervalSince(lastGameExitAt) > 0.5 {
            window.level = .normal
        }
    }

    private func applyLauncherPresentation() {
        if !gameLauncher.isGameRunning && !isLaunchPending {
            window.level = launcherWindowLevel
        }
        if NSApp.isActive, NSApp.presentationOptions != [.hideDock, .hideMenuBar] {
            NSApp.presentationOptions = [.hideDock, .hideMenuBar]
        }
        if let screen = window.screen ?? NSScreen.main {
            window.setFrame(screen.frame, display: true)
        }
        NSCursor.setHiddenUntilMouseMoves(true)
        window.orderFrontRegardless()
        window.makeKeyAndOrderFront(nil)
    }

    private func activateLauncher() {
        NSRunningApplication.current.activate(options: .activateAllWindows)
        let openCfg = NSWorkspace.OpenConfiguration()
        openCfg.activates = true
        Task { @MainActor [weak self] in
            _ = try? await NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: openCfg)
            guard let self else { return }
            NSRunningApplication.current.activate(options: .activateAllWindows)
            NSApp.activate()
            self.applyLauncherPresentation()
            self.launcherView.setLaunchingGame(nil)
            self.launcherView.reloadIconCaches()
            self.launcherView.updateControllerStatus(self.controller.currentStatus(), sortMode: self.state.sortMode, gridLayout: self.state.gridLayout)
            self.controller.resume()
        }
    }

    private func rescanGames(playFeedback: Bool = false) {
        if isScanning {
            pendingRescan = true
            pendingRescanFeedback = pendingRescanFeedback || playFeedback
            return
        }
        isScanning = true
        let previousCount = knownGameCount
        let activeConfig = config
        applyConfigSideEffects()
        if playFeedback || previousCount == nil {
            launcherView.setScanning(true)
        }
        if playFeedback {
            SoundFX.play(.loading)
        }

        let scanStartedAt = Date()
        Task {
            let scannedGames = await Task.detached(priority: .userInitiated) {
                GameScanner.scan(config: activeConfig)
            }.value

            if playFeedback {
                let elapsed = Date().timeIntervalSince(scanStartedAt)
                let minDisplay: TimeInterval = 0.45
                if elapsed < minDisplay {
                    try? await Task.sleep(nanoseconds: UInt64((minDisplay - elapsed) * 1_000_000_000))
                }
            }

            await MainActor.run {
                var games = scannedGames
                switch state.sortMode {
                case .recent:
                    games.sort { a, b in
                        let ta = state.lastPlayed[LauncherState.key(for: a)] ?? 0
                        let tb = state.lastPlayed[LauncherState.key(for: b)] ?? 0
                        if ta != tb { return ta > tb }
                        return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
                    }
                case .alphabetical:
                    break
                case .reverseAlphabetical:
                    games.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedDescending }
                }

                knownGameCount = games.count
                isScanning = false
                launcherView.setScanning(false)
                launcherView.setGames(games, config: config, selectedKey: state.lastSelectedKey, sortMode: state.sortMode, gridLayout: state.gridLayout)
                launcherView.updateControllerStatus(controller.currentStatus(), sortMode: state.sortMode, gridLayout: state.gridLayout)

                if playFeedback {
                    SoundFX.stop(.loading)
                    if let previousCount {
                        let delta = games.count - previousCount
                        if delta > 0 {
                            SoundFX.play(.success)
                            let noun = delta == 1 ? "new game" : "new games"
                            launcherView.showToast("+\(delta) \(noun) found", symbol: "plus.circle.fill", style: .success)
                        } else {
                            SoundFX.play(.info)
                            launcherView.showToast("No new games · \(games.count) total", symbol: "checkmark.circle", style: .info)
                        }
                    } else {
                        SoundFX.play(games.isEmpty ? .info : .success)
                    }
                }

                if pendingRescan {
                    let queuedFeedback = pendingRescanFeedback
                    pendingRescan = false
                    pendingRescanFeedback = false
                    rescanGames(playFeedback: queuedFeedback)
                }
            }
        }
    }

    private func toggleSortMode() {
        SoundFX.play(.check)
        Haptics.play(.tick)
        state.sortMode = state.sortMode.toggled()
        state.lastSelectedKey = nil
        state.save()
        rescanGames()
        launcherView.pulseStatusBadge()
    }

    private func toggleGridLayout() {
        SoundFX.play(.expand)
        Haptics.play(.tick)
        state.gridLayout = state.gridLayout.toggled()
        state.save()
        launcherView.setGridLayout(state.gridLayout)
    }

    private func launchSelected(fullscreenDirect: Bool) {
        guard !isLaunchPending, !gameLauncher.isGameRunning else { return }
        guard let game = launcherView.selectedGame else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        isLaunchPending = true
        SoundFX.play(.processing)
        Haptics.play(.launch)
        launcherView.playLaunchPressIn()
        let key = LauncherState.key(for: game)
        state.lastSelectedKey = key
        state.lastPlayed[key] = Date().timeIntervalSince1970
        state.save()
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 60_000_000)
            guard let self else { return }
            self.launcherView.setLaunchingGame(game)
            try? await Task.sleep(nanoseconds: 320_000_000)
            self.isLaunchPending = false
            self.window.level = .normal
            self.gameLauncher.launch(game, fullscreenDirect: fullscreenDirect)
        }
    }

    private func acquireSleepAssertion() {
        guard sleepAssertionID == 0 else { return }
        IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "nxLaunch TV mode active" as CFString,
            &sleepAssertionID
        )
    }

    private func releaseSleepAssertion() {
        guard sleepAssertionID != 0 else { return }
        IOPMAssertionRelease(sleepAssertionID)
        sleepAssertionID = 0
    }
}
