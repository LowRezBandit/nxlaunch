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
    private var onboardingView: OnboardingView!
    private var folderPickerView: FolderPickerView!
    private var config = LauncherConfig.loadOrCreate()
    private var state = LauncherState.load()
    private let controller = ControllerInput()
    private let gameLauncher = GameLauncher()
    private var sleepAssertionID: IOPMAssertionID = 0
    private var isQuitPromptOpen = false
    private var isSettingsOpen = false
    private var isOnboardingOpen = false
    private var isFolderPickerOpen = false
    private var isScanning = false
    private var pendingRescan = false
    private var pendingRescanFeedback = false
    private var isLaunchPending = false
    private var lastGameExitAt: Date = .distantPast
    private var knownGameCount: Int?
    private var saveStateTask: Task<Void, Never>?
    private var windowedFrame: NSRect?
    private let launcherWindowLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1)

    func applicationDidFinishLaunching(_ notification: Notification) {
        applyConfigSideEffects()
        setupMenu()
        setupWindow()
        bindInputs()
        rescanGames()
        controller.start()
        if !state.hasCompletedOnboarding {
            setOnboardingOpen(true)
        }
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

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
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
        let initialFrame = config.fullscreen
            ? (NSScreen.main?.frame ?? NSRect(x: 0, y: 0, width: 1280, height: 720))
            : defaultWindowedFrame(on: NSScreen.main)
        let styleMask: NSWindow.StyleMask = config.fullscreen
            ? [.borderless]
            : [.titled, .closable, .miniaturizable, .resizable]
        window = LauncherWindow(
            contentRect: initialFrame,
            styleMask: styleMask,
            backing: .buffered,
            defer: false
        )
        window.title = "nxLaunch"
        window.appearance = NSAppearance(named: .darkAqua)
        window.titlebarAppearsTransparent = true
        window.minSize = NSSize(width: 800, height: 540)
        window.level = .normal
        window.backgroundColor = NSColor(srgbRed: 0.055, green: 0.055, blue: 0.063, alpha: 1.0)

        launcherView = LauncherView(frame: NSRect(origin: .zero, size: initialFrame.size))
        launcherView.autoresizingMask = [.width, .height]
        launcherView.alphaValue = 0
        launcherView.setBackgroundStyle(config.backgroundStyle, animated: false)
        launcherView.setShowBatteryPercentage(config.showBatteryPercentage)

        settingsView = SettingsView(frame: launcherView.bounds)
        settingsView.autoresizingMask = [.width, .height]
        launcherView.addSubview(settingsView)

        onboardingView = OnboardingView(frame: launcherView.bounds)
        onboardingView.autoresizingMask = [.width, .height]
        launcherView.addSubview(onboardingView)

        folderPickerView = FolderPickerView(frame: launcherView.bounds)
        folderPickerView.autoresizingMask = [.width, .height]
        launcherView.addSubview(folderPickerView)

        window.contentView = launcherView
        window.setFrame(initialFrame, display: true)
        window.makeKeyAndOrderFront(nil)
        if config.fullscreen {
            NSApp.presentationOptions = [.hideDock, .hideMenuBar]
            NSCursor.setHiddenUntilMouseMoves(true)
        } else {
            NSApp.presentationOptions = []
        }
        NSApp.activate()
        SoundFX.play(.reward)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.25
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            launcherView.animator().alphaValue = 1
        }
    }

    private func defaultWindowedFrame(on screen: NSScreen?) -> NSRect {
        let visible = (screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let w = max(960, floor(visible.width * 0.82))
        let h = max(620, floor(visible.height * 0.82))
        let x = floor(visible.minX + (visible.width - w) / 2)
        let y = floor(visible.minY + (visible.height - h) / 2)
        return NSRect(x: x, y: y, width: w, height: h)
    }

    private func bindInputs() {
        controller.onNavigate = { [weak self] dir, isRepeat in
            guard let self else { return }
            NSCursor.setHiddenUntilMouseMoves(true)
            if self.isFolderPickerOpen {
                switch dir {
                case .up: self.folderPickerView.moveSelection(-1)
                case .down: self.folderPickerView.moveSelection(1)
                case .left: self.folderPickerView.goUp()
                case .right: self.folderPickerView.confirmCurrentRow()
                }
                return
            }
            if self.isOnboardingOpen {
                switch dir {
                case .up: self.onboardingView.moveSelection(-1)
                case .down: self.onboardingView.moveSelection(1)
                case .left: self.onboardingView.cycleCurrentRow(step: -1)
                case .right: self.onboardingView.cycleCurrentRow(step: 1)
                }
                return
            }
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
            if self.isFolderPickerOpen {
                self.folderPickerView.confirmCurrentRow()
            } else if self.isOnboardingOpen {
                self.onboardingView.confirmCurrentRow()
            } else if self.isSettingsOpen {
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
            if self.isFolderPickerOpen {
                self.folderPickerView.handleCancel()
            } else if self.isOnboardingOpen {
                self.onboardingView.goBackOrSkip()
            } else if self.isSettingsOpen {
                self.setSettingsOpen(false)
            } else {
                self.setQuitPrompt(!self.isQuitPromptOpen)
            }
        }
        controller.onMenu = { [weak self] in
            guard let self, !self.isFolderPickerOpen, !self.isOnboardingOpen else { return }
            if self.isQuitPromptOpen {
                self.setQuitPrompt(false)
            }
            self.setSettingsOpen(!self.isSettingsOpen)
        }
        controller.onRescan = { [weak self] in
            guard let self else { return }
            if self.isFolderPickerOpen {
                self.folderPickerView.goUp()
                return
            }
            guard !self.isOnboardingOpen, !self.isQuitPromptOpen, !self.isSettingsOpen else { return }
            self.rescanGames(playFeedback: true)
        }
        controller.onToggleSort = { [weak self] in
            guard let self else { return }
            if self.isFolderPickerOpen {
                self.folderPickerView.selectCurrentFolder()
                return
            }
            guard !self.isOnboardingOpen, !self.isQuitPromptOpen, !self.isSettingsOpen else { return }
            self.toggleSortMode()
        }
        controller.onToggleGrid = { [weak self] in
            guard let self, !self.isFolderPickerOpen, !self.isOnboardingOpen, !self.isQuitPromptOpen, !self.isSettingsOpen else { return }
            self.toggleGridLayout()
        }
        controller.onPageUp = { [weak self] in
            guard let self else { return }
            if self.isFolderPickerOpen {
                self.folderPickerView.pageSelection(-1)
                return
            }
            guard !self.isOnboardingOpen, !self.isQuitPromptOpen, !self.isSettingsOpen else { return }
            NSCursor.setHiddenUntilMouseMoves(true)
            self.launcherView.pageSelection(-1)
        }
        controller.onPageDown = { [weak self] in
            guard let self else { return }
            if self.isFolderPickerOpen {
                self.folderPickerView.pageSelection(1)
                return
            }
            guard !self.isOnboardingOpen, !self.isQuitPromptOpen, !self.isSettingsOpen else { return }
            NSCursor.setHiddenUntilMouseMoves(true)
            self.launcherView.pageSelection(1)
        }
        controller.onStatusChanged = { [weak self] status in
            guard let self else { return }
            self.launcherView.updateControllerStatus(status, sortMode: self.state.sortMode, gridLayout: self.state.gridLayout)
            self.settingsView.updateHints(controllerStatus: status)
            self.onboardingView.updateControllerStatus(status)
            self.folderPickerView.updateControllerStatus(status)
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
            guard let self, !self.isOnboardingOpen, !self.isQuitPromptOpen else { return }
            self.setSettingsOpen(true)
        }
        launcherView.onQuitAction = { [weak self] in
            guard let self, !self.isOnboardingOpen, !self.isSettingsOpen else { return }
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
            if self.isFolderPickerOpen {
                switch keyCode {
                case 126: self.folderPickerView.moveSelection(-1)
                case 125: self.folderPickerView.moveSelection(1)
                case 123, 51: self.folderPickerView.goUp()
                case 124, 36, 76: self.folderPickerView.confirmCurrentRow()
                case 48: self.folderPickerView.selectCurrentFolder()
                case 53: self.folderPickerView.handleCancel()
                case 116: self.folderPickerView.pageSelection(-1)
                case 121: self.folderPickerView.pageSelection(1)
                default: break
                }
                return
            }
            if self.isOnboardingOpen {
                switch keyCode {
                case 126: self.onboardingView.moveSelection(-1)
                case 125: self.onboardingView.moveSelection(1)
                case 123: self.onboardingView.cycleCurrentRow(step: -1)
                case 124: self.onboardingView.cycleCurrentRow(step: 1)
                case 36, 76: self.onboardingView.confirmCurrentRow()
                case 53: self.onboardingView.goBackOrSkip()
                default: break
                }
                return
            }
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

        onboardingView.onConfigChanged = { [weak self] updated, needsRescan in
            guard let self else { return }
            self.config = updated
            self.config.save()
            self.applyConfigSideEffects()
            if needsRescan {
                self.rescanGames()
            }
        }
        onboardingView.onChooseCustomFolder = { [weak self] in
            self?.chooseCustomFolder()
        }
        onboardingView.onComplete = { [weak self] updated in
            guard let self else { return }
            self.config = updated
            self.config.save()
            self.state.hasCompletedOnboarding = true
            self.state.save()
            self.applyConfigSideEffects()
            self.setOnboardingOpen(false)
            self.rescanGames(playFeedback: true)
        }

        folderPickerView.onSelectFolder = { [weak self] url in
            guard let self else { return }
            self.setFolderPickerOpen(false)
            let home = FileManager.default.homeDirectoryForCurrentUser.path
            let path = url.path.hasPrefix(home)
                ? "~" + String(url.path.dropFirst(home.count))
                : url.path
            if self.isOnboardingOpen {
                self.onboardingView.updateCustomFolder(path)
            } else {
                self.settingsView.updateGamesDir(path)
            }
        }
        folderPickerView.onCancel = { [weak self] in
            self?.setFolderPickerOpen(false)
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
        guard !gameLauncher.isGameRunning, !isLaunchPending, !isOnboardingOpen else { return }
        if isQuitPromptOpen {
            setQuitPrompt(false)
        }
        setSettingsOpen(!isSettingsOpen)
    }

    private func setOnboardingOpen(_ open: Bool) {
        guard open != isOnboardingOpen else { return }
        isOnboardingOpen = open
        if open {
            onboardingView.present(with: config, controllerStatus: controller.currentStatus())
        } else {
            onboardingView.dismiss()
        }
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
        applyWindowMode()
        if config.keepScreenAwake {
            acquireSleepAssertion()
        } else {
            releaseSleepAssertion()
        }
    }

    private func applyWindowMode() {
        guard let window else { return }
        let isBorderless = !window.styleMask.contains(.titled)
        guard isBorderless != config.fullscreen else { return }
        if config.fullscreen {
            windowedFrame = window.frame
            window.styleMask = [.borderless]
            window.title = "nxLaunch"
            applyLauncherPresentation()
        } else {
            window.level = .normal
            NSApp.presentationOptions = []
            NSCursor.unhide()
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.title = "nxLaunch"
            window.appearance = NSAppearance(named: .darkAqua)
            window.titlebarAppearsTransparent = true
            window.minSize = NSSize(width: 800, height: 540)
            let target = windowedFrame ?? defaultWindowedFrame(on: window.screen ?? NSScreen.main)
            window.setFrame(target, display: true)
            window.makeKeyAndOrderFront(nil)
        }
    }

    private func setFolderPickerOpen(_ open: Bool) {
        guard open != isFolderPickerOpen else { return }
        isFolderPickerOpen = open
        if open {
            folderPickerView.present(
                initialURL: config.expandedDirectories().first,
                controllerStatus: controller.currentStatus()
            )
        } else {
            folderPickerView.dismiss()
        }
    }

    private func chooseCustomFolder() {
        setFolderPickerOpen(true)
    }

    @objc private func activeSpaceDidChange(_ notification: Notification) {
        guard config.fullscreen, !gameLauncher.isGameRunning, !isLaunchPending else { return }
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
        if config.fullscreen {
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
        } else {
            window.level = .normal
            if NSApp.presentationOptions != [] {
                NSApp.presentationOptions = []
            }
            window.makeKeyAndOrderFront(nil)
        }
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
