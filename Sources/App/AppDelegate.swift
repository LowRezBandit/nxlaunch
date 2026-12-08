import AppKit
import IOKit.pwr_mgt

final class LauncherWindow: NSWindow {
    var onKeyAction: ((UInt16, String?, Bool) -> Void)?

    override var canBecomeKey: Bool {
        true
    }

    override var canBecomeMain: Bool {
        true
    }

    override func keyDown(with event: NSEvent) {
        onKeyAction?(event.keyCode, event.charactersIgnoringModifiers?.lowercased(), event.isARepeat)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: LauncherWindow!
    private var launcherView: LauncherView!
    private var settingsView: SettingsView!
    private var gameOptionsView: GameOptionsView!
    private var onboardingView: OnboardingView!
    private var folderPickerView: FolderPickerView!
    private var screensaverView: ScreensaverView!
    private var config = LauncherConfig.loadOrCreate()
    private var state = LauncherState.load()
    private let controller = ControllerInput()
    private let gameLauncher = GameLauncher()
    private var sleepAssertionID: IOPMAssertionID = 0
    private var isQuitPromptOpen = false
    private var isSettingsOpen = false
    private var isGameOptionsOpen = false
    private var isOnboardingOpen = false
    private var isFolderPickerOpen = false
    private var isScanning = false
    private var pendingRescan = false
    private var pendingRescanFeedback = false
    private var isLaunchPending = false
    private var pendingLaunchTask: Task<Void, Never>?
    private var activeGameKey: String?
    private var activeGameStartedAt: Date?
    private var lastGameExitAt: Date = .distantPast
    private var lastActivityAt = Date()
    private var idleCheckTimer: DispatchSourceTimer?
    private var activityMonitor: Any?
    private var returnToSettingsAfterScreensaver = false
    private var knownGameCount: Int?
    private var saveStateTask: Task<Void, Never>?
    private var windowedFrame: NSRect?
    private let launcherWindowLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1)

    func applicationDidFinishLaunching(_ notification: Notification) {
        state.gridLayout = state.gridLayout.normalized(onlineMetadataEnabled: config.onlineMetadataEnabled)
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
        pendingLaunchTask?.cancel()
        pendingLaunchTask = nil
        pauseIdleTimer()
        if let activityMonitor {
            NSEvent.removeMonitor(activityMonitor)
            self.activityMonitor = nil
        }
        screensaverView?.stop()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        releaseSleepAssertion()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationDidResignActive(_ notification: Notification) {
        controller.pause()
        launcherView.pauseClock()
        pauseIdleTimer()
        returnToSettingsAfterScreensaver = false
        dismissScreensaver()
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
        recordUserActivity()
        startIdleTimer()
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

        gameOptionsView = GameOptionsView(frame: launcherView.bounds)
        gameOptionsView.autoresizingMask = [.width, .height]
        launcherView.addSubview(gameOptionsView)

        onboardingView = OnboardingView(frame: launcherView.bounds)
        onboardingView.autoresizingMask = [.width, .height]
        launcherView.addSubview(onboardingView)

        folderPickerView = FolderPickerView(frame: launcherView.bounds)
        folderPickerView.autoresizingMask = [.width, .height]
        launcherView.addSubview(folderPickerView)

        screensaverView = ScreensaverView(frame: launcherView.bounds)
        screensaverView.autoresizingMask = [.width, .height]
        screensaverView.onDismiss = { [weak self] in
            self?.dismissScreensaver()
        }
        screensaverView.onLaunchGame = { [weak self] game in
            guard let self else { return }
            returnToSettingsAfterScreensaver = false
            recordUserActivity()
            launcherView.selectGame(game)
            launch(game, fullscreenDirect: true, fromScreensaver: true)
        }
        launcherView.addSubview(screensaverView)

        installActivityMonitor()
        startIdleTimer()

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
            recordUserActivity()
            if screensaverView.isActive {
                if !isRepeat {
                    dismissScreensaver()
                }
                return
            }
            NSCursor.setHiddenUntilMouseMoves(true)
            if isFolderPickerOpen {
                switch dir {
                case .up: folderPickerView.moveSelection(-1)
                case .down: folderPickerView.moveSelection(1)
                case .left: folderPickerView.goUp()
                case .right: folderPickerView.confirmCurrentRow()
                }
                return
            }
            if isOnboardingOpen {
                switch dir {
                case .up: onboardingView.moveSelection(-1)
                case .down: onboardingView.moveSelection(1)
                case .left: onboardingView.cycleCurrentRow(step: -1)
                case .right: onboardingView.cycleCurrentRow(step: 1)
                }
                return
            }
            if isSettingsOpen {
                switch dir {
                case .up: settingsView.moveSelection(-1)
                case .down: settingsView.moveSelection(1)
                case .left: settingsView.cycleCurrentRow(step: -1, isRepeat: isRepeat)
                case .right: settingsView.cycleCurrentRow(step: 1, isRepeat: isRepeat)
                }
                return
            }
            if isGameOptionsOpen {
                switch dir {
                case .up: gameOptionsView.moveSelection(-1)
                case .down: gameOptionsView.moveSelection(1)
                case .left: gameOptionsView.cycleCurrentRow(step: -1, isRepeat: isRepeat)
                case .right: gameOptionsView.cycleCurrentRow(step: 1, isRepeat: isRepeat)
                }
                return
            }
            guard !isQuitPromptOpen, !isLaunchPending else { return }
            launcherView.moveSelection(dir, isRepeat: isRepeat)
        }
        controller.onPlay = { [weak self] in
            guard let self else { return }
            recordUserActivity()
            if screensaverView.isActive {
                screensaverView.handleConfirm()
                return
            }
            if isFolderPickerOpen {
                folderPickerView.confirmCurrentRow()
            } else if isOnboardingOpen {
                onboardingView.confirmCurrentRow()
            } else if isSettingsOpen {
                settingsView.confirmCurrentRow()
            } else if isGameOptionsOpen {
                gameOptionsView.confirmCurrentRow()
            } else if isQuitPromptOpen {
                SoundFX.play(.stop)
                NSApp.terminate(nil)
            } else if !isLaunchPending {
                launcherView.handlePrimaryConfirm()
            }
        }
        controller.onBack = { [weak self] in
            guard let self else { return }
            recordUserActivity()
            if screensaverView.isActive {
                dismissScreensaver()
                return
            }
            if isLaunchPending || gameLauncher.isLaunchingProcess {
                cancelActiveLaunch()
            } else if isFolderPickerOpen {
                folderPickerView.handleCancel()
            } else if isOnboardingOpen {
                onboardingView.goBackOrSkip()
            } else if isSettingsOpen {
                setSettingsOpen(false)
            } else if isGameOptionsOpen {
                setGameOptionsOpen(false)
            } else if !isQuitPromptOpen, launcherView.handleSecondaryBack() {
                return
            } else {
                setQuitPrompt(!isQuitPromptOpen)
            }
        }
        controller.onMenu = { [weak self] in
            guard let self else { return }
            recordUserActivity()
            if screensaverView.isActive {
                dismissScreensaver()
                return
            }
            guard !isFolderPickerOpen, !isOnboardingOpen, !isGameOptionsOpen,
                  !launcherView.isModalOpen
            else { return }
            if isQuitPromptOpen {
                setQuitPrompt(false)
            }
            setSettingsOpen(!isSettingsOpen)
        }
        controller.onGameOptions = { [weak self] in
            guard let self else { return }
            recordUserActivity()
            if screensaverView.isActive {
                dismissScreensaver()
                return
            }
            if isGameOptionsOpen {
                gameOptionsView.triggerPlay()
                return
            }
            guard !isFolderPickerOpen, !isOnboardingOpen, !isQuitPromptOpen, !isSettingsOpen,
                  !launcherView.isModalOpen
            else { return }
            setGameOptionsOpen(true)
        }
        controller.onRescan = { [weak self] in
            guard let self else { return }
            if isFolderPickerOpen {
                folderPickerView.goUp()
                return
            }
            guard !isOnboardingOpen, !isQuitPromptOpen, !isSettingsOpen, !isGameOptionsOpen,
                  !launcherView.isModalOpen
            else { return }
            rescanGames(playFeedback: true)
        }
        controller.onToggleSort = { [weak self] in
            guard let self else { return }
            if isFolderPickerOpen {
                folderPickerView.selectCurrentFolder()
                return
            }
            if isGameOptionsOpen {
                gameOptionsView.resetFocusedOrAll()
                return
            }
            guard !isOnboardingOpen, !isQuitPromptOpen, !isSettingsOpen, !launcherView.isModalOpen else { return }
            toggleSortMode()
        }
        controller.onToggleGrid = { [weak self] in
            guard let self, !self.isFolderPickerOpen, !self.isOnboardingOpen, !self.isQuitPromptOpen,
                  !self.isSettingsOpen, !self.isGameOptionsOpen, !self.launcherView.isModalOpen
            else { return }
            toggleGridLayout()
        }
        controller.onPageUp = { [weak self] in
            guard let self else { return }
            if isFolderPickerOpen {
                folderPickerView.pageSelection(-1)
                return
            }
            guard !isOnboardingOpen, !isQuitPromptOpen, !isSettingsOpen, !isGameOptionsOpen,
                  !launcherView.isModalOpen
            else { return }
            NSCursor.setHiddenUntilMouseMoves(true)
            launcherView.pageSelection(-1)
        }
        controller.onPageDown = { [weak self] in
            guard let self else { return }
            if isFolderPickerOpen {
                folderPickerView.pageSelection(1)
                return
            }
            guard !isOnboardingOpen, !isQuitPromptOpen, !isSettingsOpen, !isGameOptionsOpen,
                  !launcherView.isModalOpen
            else { return }
            NSCursor.setHiddenUntilMouseMoves(true)
            launcherView.pageSelection(1)
        }
        controller.onStatusChanged = { [weak self] status in
            guard let self else { return }
            launcherView.updateControllerStatus(status, sortMode: state.sortMode, gridLayout: state.gridLayout)
            settingsView.updateHints(controllerStatus: status)
            gameOptionsView.updateControllerStatus(status)
            onboardingView.updateControllerStatus(status)
            folderPickerView.updateControllerStatus(status)
            screensaverView.updateControllerHint(status: status)
        }
        controller.onConnectionEvent = { [weak self] connected in
            guard let self else { return }
            if connected {
                launcherView.showToast("Controller connected", symbol: "gamecontroller.fill", style: .success)
            } else {
                launcherView.showToast("Controller disconnected", symbol: "gamecontroller", style: .info)
            }
        }
        launcherView.onSelectionChanged = { [weak self] game in
            guard let self else { return }
            state.lastSelectedKey = LauncherState.key(for: game)
            saveStateTask?.cancel()
            saveStateTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 350_000_000)
                guard let self, !Task.isCancelled else { return }
                state.save()
            }
        }
        launcherView.onCardActivated = { [weak self] in
            self?.launchSelected(fullscreenDirect: true)
        }
        launcherView.onGameOptionsAction = { [weak self] in
            guard let self, !self.isOnboardingOpen, !self.isQuitPromptOpen, !self.isSettingsOpen, !self.isGameOptionsOpen else { return }
            setGameOptionsOpen(true)
        }
        launcherView.onRescanAction = { [weak self] in
            guard let self, !self.isQuitPromptOpen, !self.isSettingsOpen else { return }
            rescanGames(playFeedback: true)
        }
        launcherView.onToggleSortAction = { [weak self] in
            guard let self, !self.isQuitPromptOpen, !self.isSettingsOpen else { return }
            toggleSortMode()
        }
        launcherView.onToggleViewAction = { [weak self] in
            guard let self, !self.isQuitPromptOpen, !self.isSettingsOpen else { return }
            toggleGridLayout()
        }
        launcherView.onOpenSettingsAction = { [weak self] in
            guard let self, !self.isOnboardingOpen, !self.isQuitPromptOpen else { return }
            setSettingsOpen(true)
        }
        launcherView.onQuitAction = { [weak self] in
            guard let self, !self.isOnboardingOpen, !self.isSettingsOpen else { return }
            setQuitPrompt(true)
        }
        launcherView.onConfirmQuitAction = {
            SoundFX.play(.stop)
            NSApp.terminate(nil)
        }
        launcherView.onCancelQuitAction = { [weak self] in
            self?.setQuitPrompt(false)
        }
        launcherView.onCancelLaunchAction = { [weak self] in
            self?.cancelActiveLaunch()
        }

        window.onKeyAction = { [weak self] keyCode, chars, isRepeat in
            guard let self else { return }
            recordUserActivity()
            if screensaverView.isActive {
                if !isRepeat {
                    if keyCode == 36 || keyCode == 76 {
                        screensaverView.handleConfirm()
                    } else {
                        dismissScreensaver()
                    }
                }
                return
            }
            if isLaunchPending || gameLauncher.isLaunchingProcess {
                if keyCode == 53 {
                    cancelActiveLaunch()
                }
                return
            }
            if isFolderPickerOpen {
                switch keyCode {
                case 126: folderPickerView.moveSelection(-1)
                case 125: folderPickerView.moveSelection(1)
                case 123, 51: folderPickerView.goUp()
                case 124, 36, 76: folderPickerView.confirmCurrentRow()
                case 48: folderPickerView.selectCurrentFolder()
                case 53: folderPickerView.handleCancel()
                case 116: folderPickerView.pageSelection(-1)
                case 121: folderPickerView.pageSelection(1)
                default: break
                }
                return
            }
            if isOnboardingOpen {
                switch keyCode {
                case 126: onboardingView.moveSelection(-1)
                case 125: onboardingView.moveSelection(1)
                case 123: onboardingView.cycleCurrentRow(step: -1)
                case 124: onboardingView.cycleCurrentRow(step: 1)
                case 36, 76: onboardingView.confirmCurrentRow()
                case 53: onboardingView.goBackOrSkip()
                default: break
                }
                return
            }
            if isSettingsOpen {
                switch keyCode {
                case 126: settingsView.moveSelection(-1)
                case 125: settingsView.moveSelection(1)
                case 123: settingsView.cycleCurrentRow(step: -1, isRepeat: isRepeat)
                case 124: settingsView.cycleCurrentRow(step: 1, isRepeat: isRepeat)
                case 36, 76: settingsView.confirmCurrentRow()
                case 53: setSettingsOpen(false)
                default:
                    if chars == "," {
                        setSettingsOpen(false)
                    }
                }
                return
            }
            if isGameOptionsOpen {
                switch keyCode {
                case 126: gameOptionsView.moveSelection(-1)
                case 125: gameOptionsView.moveSelection(1)
                case 123: gameOptionsView.cycleCurrentRow(step: -1, isRepeat: isRepeat)
                case 124: gameOptionsView.cycleCurrentRow(step: 1, isRepeat: isRepeat)
                case 36, 76:
                    if NSEvent.modifierFlags.contains(.command) {
                        gameOptionsView.triggerPlay()
                    } else {
                        gameOptionsView.confirmCurrentRow()
                    }
                case 53: setGameOptionsOpen(false)
                default:
                    if chars == "p" {
                        gameOptionsView.triggerPlay()
                    } else if chars == "r" {
                        gameOptionsView.resetFocusedOrAll()
                    } else if chars == "o" {
                        setGameOptionsOpen(false)
                    }
                }
                return
            }
            if isQuitPromptOpen {
                if keyCode == 36 || keyCode == 76 {
                    SoundFX.play(.stop)
                    NSApp.terminate(nil)
                } else if keyCode == 53 {
                    setQuitPrompt(false)
                }
                return
            }
            switch keyCode {
            case 123: launcherView.moveSelection(.left, isRepeat: isRepeat) // Left Arrow
            case 124: launcherView.moveSelection(.right, isRepeat: isRepeat) // Right Arrow
            case 125: launcherView.moveSelection(.down, isRepeat: isRepeat) // Down Arrow
            case 126: launcherView.moveSelection(.up, isRepeat: isRepeat) // Up Arrow
            case 36, 76: launcherView.handlePrimaryConfirm() // Return / Enter
            case 53: // Escape
                if !launcherView.handleSecondaryBack() {
                    setQuitPrompt(true)
                }
            default:
                if launcherView.isModalOpen {
                    return
                }
                switch keyCode {
                case 116: launcherView.pageSelection(-1) // Page Up
                case 121: launcherView.pageSelection(1) // Page Down
                case 115: launcherView.jumpToEdge(top: true) // Home
                case 119: launcherView.jumpToEdge(top: false) // End
                case 48: // Tab
                    toggleSortMode()
                case 49: // Space
                    setGameOptionsOpen(true)
                default:
                    if chars == "r" {
                        rescanGames(playFeedback: true)
                    } else if chars == "o" {
                        setGameOptionsOpen(true)
                    } else if chars == "g" {
                        toggleGridLayout()
                    } else if chars == "[" {
                        launcherView.pageSelection(-1)
                    } else if chars == "]" {
                        launcherView.pageSelection(1)
                    } else if chars == "," {
                        setSettingsOpen(true)
                    } else if chars == "s" {
                        presentScreensaver()
                    }
                }
            }
        }

        settingsView.onConfigChanged = { [weak self] updated, needsRescan in
            guard let self else { return }
            config = updated
            config.save()
            let normalizedLayout = state.gridLayout.normalized(onlineMetadataEnabled: config.onlineMetadataEnabled)
            if normalizedLayout != state.gridLayout {
                state.gridLayout = normalizedLayout
                state.save()
                launcherView?.setGridLayout(normalizedLayout)
            }
            applyConfigSideEffects()
            if needsRescan {
                rescanGames()
            }
        }
        settingsView.onChooseCustomFolder = { [weak self] in
            self?.chooseCustomFolder()
        }
        settingsView.onPreviewScreensaver = { [weak self] in
            guard let self else { return }
            returnToSettingsAfterScreensaver = true
            setSettingsOpen(false)
            presentScreensaver()
        }
        settingsView.onRescanLibrary = { [weak self] in
            guard let self else { return }
            setSettingsOpen(false)
            if config.onlineMetadataEnabled {
                rescanGames(playFeedback: true, forceMetadataRefresh: true)
            } else {
                Task {
                    await MetadataService.shared.clearCache()
                    await MainActor.run {
                        self.launcherView.clearMetadata()
                        self.rescanGames(playFeedback: true)
                    }
                }
            }
        }
        settingsView.onClose = { [weak self] in
            self?.setSettingsOpen(false)
        }

        gameOptionsView.onPlay = { [weak self] _ in
            guard let self else { return }
            setGameOptionsOpen(false)
            launchSelected(fullscreenDirect: true)
        }
        gameOptionsView.onClose = { [weak self] in
            self?.setGameOptionsOpen(false)
        }
        gameOptionsView.onRevealInFinder = { url in
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }

        onboardingView.onConfigChanged = { [weak self] updated, needsRescan in
            guard let self else { return }
            config = updated
            config.save()
            applyConfigSideEffects()
            if needsRescan {
                rescanGames()
            }
        }
        onboardingView.onChooseCustomFolder = { [weak self] in
            self?.chooseCustomFolder()
        }
        onboardingView.onComplete = { [weak self] updated in
            guard let self else { return }
            config = updated
            config.save()
            state.hasCompletedOnboarding = true
            state.save()
            applyConfigSideEffects()
            setOnboardingOpen(false)
            rescanGames(playFeedback: true)
        }

        folderPickerView.onSelectFolder = { [weak self] url in
            guard let self else { return }
            setFolderPickerOpen(false)
            let home = FileManager.default.homeDirectoryForCurrentUser.path
            let path = url.path.hasPrefix(home)
                ? "~" + String(url.path.dropFirst(home.count))
                : url.path
            if isOnboardingOpen {
                onboardingView.updateCustomFolder(path)
            } else {
                settingsView.updateGamesDir(path)
            }
        }
        folderPickerView.onCancel = { [weak self] in
            self?.setFolderPickerOpen(false)
        }

        gameLauncher.onGameStarted = { [weak self] in
            guard let self else { return }
            pauseIdleTimer()
            dismissScreensaver()
            activeGameStartedAt = Date()
            launcherView.fadeLaunchContentToBlack()
            launcherView.setStatusMessage(nil)
        }
        gameLauncher.onGameExited = { [weak self] in
            guard let self else { return }
            let now = Date()
            lastGameExitAt = now
            if let key = activeGameKey, let startedAt = activeGameStartedAt {
                let elapsed = max(0, now.timeIntervalSince(startedAt))
                if elapsed > 0 {
                    state.playTimeSeconds[key, default: 0] += elapsed
                    state.save()
                    launcherView.updateLastPlayed(state.lastPlayed, playTime: state.playTimeSeconds)
                }
            }
            activeGameKey = nil
            activeGameStartedAt = nil
            SoundFX.play(.wake)
            launcherView.resumeClock()
            applyLauncherPresentation()
            activateLauncher()
            recordUserActivity()
            startIdleTimer()
            // Re-assert presentation after macOS finishes any fullscreen Space teardown animation
            Task { @MainActor [weak self] in
                for delayNs in [250_000_000 as UInt64, 350_000_000 as UInt64, 600_000_000 as UInt64] {
                    try? await Task.sleep(nanoseconds: delayNs)
                    guard let self, !self.gameLauncher.isGameRunning, !self.isLaunchPending else { return }
                    if NSApp.isActive {
                        applyLauncherPresentation()
                    } else {
                        activateLauncher()
                    }
                }
            }
        }
        gameLauncher.onLaunchFailed = { [weak self] msg in
            guard let self else { return }
            SoundFX.play(.error)
            activeGameKey = nil
            activeGameStartedAt = nil
            launcherView.setLaunchingGame(nil)
            launcherView.showToast(msg, symbol: "exclamationmark.triangle.fill", style: .error, duration: 3.4)
            recordUserActivity()
            startIdleTimer()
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

    private func setSettingsOpen(_ open: Bool, initialRow: SettingsView.Row = .gamesDir) {
        guard open != isSettingsOpen else { return }
        isSettingsOpen = open
        SoundFX.play(open ? .open : .back)
        Haptics.play(.tick)
        if open {
            settingsView.present(with: config, controllerStatus: controller.currentStatus(), initialRow: initialRow)
        } else {
            settingsView.dismiss()
        }
    }

    private func setGameOptionsOpen(_ open: Bool) {
        guard open != isGameOptionsOpen else { return }
        if open {
            guard !gameLauncher.isGameRunning, !isLaunchPending, let game = launcherView.selectedGame else {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
                return
            }
            isGameOptionsOpen = true
            SoundFX.play(.open)
            Haptics.play(.tick)
            gameOptionsView.present(
                for: game,
                icon: launcherView.selectedGameIcon,
                controllerStatus: controller.currentStatus()
            )
        } else {
            isGameOptionsOpen = false
            SoundFX.play(.back)
            Haptics.play(.tick)
            gameOptionsView.dismiss()
        }
    }

    private func applyConfigSideEffects() {
        SoundFX.isEnabled = config.soundsEnabled
        Haptics.isEnabled = config.hapticsEnabled
        launcherView?.setBackgroundStyle(config.backgroundStyle, animated: true)
        launcherView?.setShowBatteryPercentage(config.showBatteryPercentage)
        launcherView?.setOnlineMetadataEnabled(config.onlineMetadataEnabled)
        launcherView?.setHeroBackdropEnabled(config.heroBackdropEnabled)
        applyWindowMode()
        if config.keepScreenAwake {
            acquireSleepAssertion()
        } else {
            releaseSleepAssertion()
        }
        restartIdleTimer()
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
        guard !gameLauncher.isGameRunning, !isLaunchPending, let activated = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
            return
        }
        if activated.bundleIdentifier != Bundle.main.bundleIdentifier,
           Date().timeIntervalSince(lastGameExitAt) > 0.5
        {
            window.level = .normal
        }
    }

    private func applyLauncherPresentation() {
        if config.fullscreen {
            if !gameLauncher.isGameRunning, !isLaunchPending {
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
            applyLauncherPresentation()
            launcherView.setLaunchingGame(nil)
            launcherView.reloadIconCaches()
            launcherView.resumeClock()
            launcherView.updateControllerStatus(controller.currentStatus(), sortMode: state.sortMode, gridLayout: state.gridLayout)
            controller.resume()
        }
    }

    private func rescanGames(playFeedback: Bool = false, forceMetadataRefresh: Bool = false) {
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
                        if ta != tb {
                            return ta > tb
                        }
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
                launcherView.updateLastPlayed(state.lastPlayed, playTime: state.playTimeSeconds)
                launcherView.updateControllerStatus(controller.currentStatus(), sortMode: state.sortMode, gridLayout: state.gridLayout)

                let titleIDs = games.map(\.titleID).filter { !$0.isEmpty }
                if !titleIDs.isEmpty {
                    let allowOnline = activeConfig.onlineMetadataEnabled
                    let targetLauncherView = launcherView
                    Task {
                        if !forceMetadataRefresh {
                            let cached = await MetadataService.shared.loadCachedMetadata(for: titleIDs)
                            if !cached.isEmpty {
                                await MainActor.run {
                                    targetLauncherView?.updateMetadata(cached)
                                }
                            }
                        }
                        guard allowOnline else {
                            await MainActor.run {
                                targetLauncherView?.resolveInitialHeroBackdropIfNeeded()
                            }
                            return
                        }
                        let synced = await MetadataService.shared.syncMissingMetadata(
                            for: titleIDs,
                            forceRefresh: forceMetadataRefresh
                        )
                        await MainActor.run {
                            if !synced.isEmpty {
                                if forceMetadataRefresh {
                                    targetLauncherView?.applyRefreshedMetadata(synced)
                                } else {
                                    targetLauncherView?.updateMetadata(synced)
                                }
                            }
                            targetLauncherView?.resolveInitialHeroBackdropIfNeeded()
                        }
                    }
                }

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
        state.gridLayout = state.gridLayout.toggled(onlineMetadataEnabled: config.onlineMetadataEnabled)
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
        launch(game, fullscreenDirect: fullscreenDirect)
    }

    private func launch(_ game: GameEntry, fullscreenDirect: Bool, fromScreensaver: Bool = false) {
        guard !isLaunchPending, !gameLauncher.isGameRunning else { return }
        if !fromScreensaver {
            dismissScreensaver()
        }
        pauseIdleTimer()
        isLaunchPending = true
        SoundFX.play(.processing)
        Haptics.play(.launch)
        launcherView.playLaunchPressIn()
        let key = LauncherState.key(for: game)
        activeGameKey = key
        activeGameStartedAt = Date()
        state.lastSelectedKey = key
        state.lastPlayed[key] = Date().timeIntervalSince1970
        state.save()
        launcherView.updateLastPlayed(state.lastPlayed, playTime: state.playTimeSeconds)
        pendingLaunchTask?.cancel()
        pendingLaunchTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 60_000_000)
            guard let self, !Task.isCancelled else { return }
            launcherView.setLaunchingGame(game)
            if fromScreensaver {
                screensaverView.stop(animated: true)
            }
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            pendingLaunchTask = nil
            isLaunchPending = false
            window.level = .normal
            gameLauncher.launch(game, fullscreenDirect: fullscreenDirect)
        }
    }

    private func cancelActiveLaunch() {
        guard isLaunchPending || gameLauncher.isLaunchingProcess else { return }
        pendingLaunchTask?.cancel()
        pendingLaunchTask = nil
        isLaunchPending = false
        gameLauncher.cancelLaunch()
        activeGameKey = nil
        activeGameStartedAt = nil
        SoundFX.play(.back)
        Haptics.play(.tick)
        applyLauncherPresentation()
        launcherView.setLaunchingGame(nil)
        startIdleTimer()
    }

    // MARK: - Screensaver & Idle Tracking

    private func installActivityMonitor() {
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDown, .rightMouseDown, .scrollWheel, .keyDown]
        activityMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            self?.recordUserActivity()
            return event
        }
    }

    private func recordUserActivity() {
        lastActivityAt = Date()
    }

    private func startIdleTimer() {
        guard idleCheckTimer == nil,
              config.screensaverTimeout.seconds != nil,
              !gameLauncher.isGameRunning,
              !gameLauncher.isLaunchingProcess,
              !isLaunchPending
        else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 5, repeating: 5.0, leeway: .seconds(1))
        timer.setEventHandler { [weak self] in
            self?.evaluateIdleTimeout()
        }
        idleCheckTimer = timer
        timer.resume()
    }

    private func pauseIdleTimer() {
        idleCheckTimer?.cancel()
        idleCheckTimer = nil
    }

    private func restartIdleTimer() {
        pauseIdleTimer()
        recordUserActivity()
        startIdleTimer()
    }

    private func evaluateIdleTimeout() {
        guard let timeout = config.screensaverTimeout.seconds,
              !screensaverView.isActive,
              !gameLauncher.isGameRunning,
              !gameLauncher.isLaunchingProcess,
              !isLaunchPending,
              !isSettingsOpen,
              !isGameOptionsOpen,
              !isOnboardingOpen,
              !isFolderPickerOpen,
              !isQuitPromptOpen,
              !launcherView.isModalOpen
        else { return }
        if Date().timeIntervalSince(lastActivityAt) >= timeout {
            presentScreensaver()
        }
    }

    private func presentScreensaver() {
        guard let screensaverView, !screensaverView.isActive, !gameLauncher.isGameRunning, !gameLauncher.isLaunchingProcess, !isLaunchPending else { return }
        let items = launcherView.screensaverItems(state: state)
        screensaverView.start(
            games: items,
            style: config.screensaverStyle,
            allowNetwork: config.onlineMetadataEnabled,
            controllerStatus: controller.currentStatus()
        )
    }

    private func dismissScreensaver() {
        guard let screensaverView, screensaverView.isActive else { return }
        screensaverView.stop()
        recordUserActivity()
        if returnToSettingsAfterScreensaver {
            returnToSettingsAfterScreensaver = false
            setSettingsOpen(true, initialRow: .screensaverStyle)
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
