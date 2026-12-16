import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, InputRouterDelegate {
    private var window: LauncherWindow!
    var launcherView: LauncherView!
    var settingsView: SettingsView!
    var gameOptionsView: GameOptionsView!
    var onboardingView: OnboardingView!
    var folderPickerView: FolderPickerView!
    var screensaverView: ScreensaverView!

    private var config = LauncherConfig.loadOrCreate()
    private var state = LauncherState.load()
    private let controller = ControllerInput()
    private let returnHotKey = GlobalReturnHotKey()
    private let launchCoordinator = GameLaunchCoordinator()
    private let displayAndAudio = DisplayAndAudioCoordinator()
    private let scanCoordinator = LibraryScanCoordinator()
    private let idleCoordinator = IdleScreensaverCoordinator()
    private let midGameSession = MidGameSessionCoordinator()
    private var inputRouter: InputRouter!

    private(set) var isQuitPromptOpen = false
    private(set) var isSettingsOpen = false
    private(set) var isGameOptionsOpen = false
    private(set) var isOnboardingOpen = false
    private(set) var isFolderPickerOpen = false
    private var returnToSettingsAfterScreensaver = false
    private var hasRevealedLauncherUI = false
    private var saveStateTask: Task<Void, Never>?
    private var windowedFrame: NSRect?
    private let launcherWindowLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1)

    var isLaunchActive: Bool {
        launchCoordinator.isLaunchPending || launchCoordinator.isLaunchingProcess
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        state.gridLayout = state.gridLayout.normalized(onlineMetadataEnabled: config.onlineMetadataEnabled)
        applyConfigSideEffects()
        setupMenu()
        setupWindow()
        bindCoordinators()
        setupDisplayAndAudio()
        controller.start()
        rescanGames(playFeedback: false)
        if !state.hasCompletedOnboarding {
            setOnboardingOpen(true)
        }
        idleCoordinator.updateSleepAssertion(keepScreenAwake: config.keepScreenAwake)

        let wsCenter = NSWorkspace.shared.notificationCenter
        wsCenter.addObserver(
            self, selector: #selector(activeSpaceDidChange(_:)),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil
        )
        wsCenter.addObserver(
            self, selector: #selector(otherAppDidActivate(_:)),
            name: NSWorkspace.didActivateApplicationNotification, object: nil
        )
        wsCenter.addObserver(
            self, selector: #selector(volumeMountDidChange(_:)),
            name: NSWorkspace.didMountNotification, object: nil
        )
        wsCenter.addObserver(
            self, selector: #selector(volumeMountDidChange(_:)),
            name: NSWorkspace.didUnmountNotification, object: nil
        )
    }

    @objc private func volumeMountDidChange(_ notification: Notification) {
        rescanGames(playFeedback: false)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard launchCoordinator.isGameRunning else { return .terminateNow }
        Task { @MainActor [weak self] in
            await self?.launchCoordinator.terminateActiveGame()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        saveStateTask?.cancel()
        returnHotKey.unregister()
        launchCoordinator.unpauseActiveGame()
        launchCoordinator.cancelPendingTask()
        idleCoordinator.stopAll()
        screensaverView?.stop()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        displayAndAudio.stopAndCleanup(
            restoreDisplayOnQuit: config.restoreDisplayOnQuit,
            isConfirmationActive: settingsView.isConfirmationActive
        )
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationDidResignActive(_ notification: Notification) {
        if launchCoordinator.isGameRunning {
            controller.setBackgroundChordOnly(true)
            launcherView.releaseIconCaches()
        } else {
            controller.pause()
        }
        launcherView.pauseClock()
        idleCoordinator.pauseIdleTimer()
        returnToSettingsAfterScreensaver = false
        dismissScreensaver()
        window.level = .normal
        NSApp.presentationOptions = []
        idleCoordinator.updateSleepAssertion(keepScreenAwake: false)
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if launchCoordinator.isGameRunning, !midGameSession.isReturnedMidGame {
            launchCoordinator.gameLauncher.refocusActiveGame()
            return
        }
        if launchCoordinator.isLaunchPending {
            return
        }
        applyLauncherPresentation()
        launcherView.reloadIconCaches()
        launcherView.resumeClock()
        launcherView.setLaunchingGame(nil)
        launcherView.setStatusMessage(nil)
        launcherView.updateControllerStatus(
            controller.currentStatus(), sortMode: state.sortMode, gridLayout: state.gridLayout
        )
        controller.setBackgroundChordOnly(false)
        controller.resume()
        if launchCoordinator.isGameRunning, midGameSession.isReturnedMidGame, config.pauseGameInBackground {
            launchCoordinator.pauseActiveGame()
        }
        launcherView.setActiveGameBar(
            midGameSession.isReturnedMidGame ? launchCoordinator.activeGame : nil,
            isPaused: launchCoordinator.isGamePaused
        )
        idleCoordinator.recordUserActivity()
        idleCoordinator.startIdleTimer(timeoutSeconds: config.screensaverTimeout.seconds)
        idleCoordinator.updateSleepAssertion(keepScreenAwake: config.keepScreenAwake)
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
            contentRect: initialFrame, styleMask: styleMask, backing: .buffered, defer: false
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
        launcherView.setBatteryDisplayMode(config.batteryDisplayMode)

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
        screensaverView.onDismiss = { [weak self] in self?.dismissScreensaver() }
        screensaverView.onLaunchGame = { [weak self] game in
            guard let self else { return }
            returnToSettingsAfterScreensaver = false
            idleCoordinator.recordUserActivity()
            launcherView.selectGame(game)
            launch(game, fullscreenDirect: true, fromScreensaver: true)
        }
        launcherView.addSubview(screensaverView)

        idleCoordinator.canStartIdleScreensaver = { [weak self] in
            guard let self else { return false }
            return !screensaverView.isActive && !launchCoordinator.isGameRunning &&
                !isLaunchActive && !isSettingsOpen && !isGameOptionsOpen &&
                !isOnboardingOpen && !isFolderPickerOpen && !isQuitPromptOpen &&
                !launcherView.isModalOpen
        }
        idleCoordinator.onIdleTimeout = { [weak self] in self?.presentScreensaver() }
        idleCoordinator.installActivityMonitor()
        idleCoordinator.startIdleTimer(timeoutSeconds: config.screensaverTimeout.seconds)

        window.contentView = launcherView
        window.setFrame(initialFrame, display: true)
        window.makeKeyAndOrderFront(nil)
        if config.fullscreen {
            NSApp.presentationOptions = [.hideDock, .hideMenuBar]
            CursorActivity.hideUntilMouseMoves()
        } else {
            NSApp.presentationOptions = []
        }
        NSApp.activate()
        if config.savedDisplayPreferences.isEmpty {
            revealLauncherUI()
        }
    }

    private func revealLauncherUI() {
        guard !hasRevealedLauncherUI else { return }
        hasRevealedLauncherUI = true
        launcherView.layoutSubtreeIfNeeded()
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
        return NSRect(
            x: floor(visible.minX + (visible.width - w) / 2),
            y: floor(visible.minY + (visible.height - h) / 2),
            width: w,
            height: h
        )
    }

    private func setupDisplayAndAudio() {
        displayAndAudio.onToast = { [weak self] message, symbol, duration in
            self?.launcherView.showToast(message, symbol: symbol, style: .info, duration: duration)
        }
        displayAndAudio.onConfigUpdated = { [weak self] update in
            guard let self else { return }
            update(&config)
            config.save()
        }
        displayAndAudio.onStartupDisplayReady = { [weak self] in
            guard let self else { return }
            if config.fullscreen, NSApp.isActive {
                applyLauncherPresentation()
            }
            revealLauncherUI()
        }
        displayAndAudio.onDisplayReconfigured = { [weak self] in
            guard let self,
                  !(launchCoordinator.isGameRunning && !midGameSession.isReturnedMidGame),
                  !launchCoordinator.isLaunchPending
            else { return }
            if config.fullscreen, NSApp.isActive {
                applyLauncherPresentation()
            }
            settingsView.displayConfigurationDidChange()
        }
        displayAndAudio.configure(
            videoOptionsView: settingsView.videoOptionsView,
            settingsView: settingsView,
            screenProvider: { [weak self] in self?.window?.screen ?? NSScreen.main },
            initialConfig: config
        )
    }

    private func bindCoordinators() {
        midGameSession.configure(
            MidGameSessionCoordinator.Context(
                launchCoordinator: launchCoordinator,
                controller: controller,
                displayAndAudio: displayAndAudio,
                idleCoordinator: idleCoordinator,
                launcherView: { [unowned self] in launcherView },
                window: { [weak self] in self?.window },
                isGamePaused: { [weak self] in
                    guard let self else { return false }
                    return launchCoordinator.isGamePaused || config.pauseGameInBackground
                },
                screensaverTimeoutSeconds: { [weak self] in self?.config.screensaverTimeout.seconds },
                isQuitPromptOpen: { [weak self] in self?.isQuitPromptOpen ?? false },
                setQuitPromptOpen: { [weak self] open in self?.isQuitPromptOpen = open },
                dismissModals: { [weak self] in
                    guard let self else { return }
                    if isSettingsOpen {
                        setSettingsOpen(false)
                    }
                },
                activateLauncher: { [weak self] in self?.activateLauncher() },
                launchGame: { [weak self] game in self?.launch(game, fullscreenDirect: true) }
            )
        )
        inputRouter = InputRouter(delegate: self)
        inputRouter.bind(controller: controller, window: window)
        controller.onReturnChord = { [weak self] in
            self?.midGameSession.handleReturnChord()
        }
        returnHotKey.onTriggered = { [weak self] in
            self?.midGameSession.handleReturnChord()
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
        launcherView.onCardActivated = { [weak self] in self?.launchSelected(fullscreenDirect: true) }
        launcherView.onGameOptionsAction = { [weak self] in
            guard let self, !isOnboardingOpen, !isQuitPromptOpen, !isSettingsOpen, !isGameOptionsOpen else { return }
            setGameOptionsOpen(true)
        }
        launcherView.onRescanAction = { [weak self] in
            guard let self, !isQuitPromptOpen, !isSettingsOpen else { return }
            rescanGames(playFeedback: true)
        }
        launcherView.onToggleSortAction = { [weak self] in
            guard let self, !isQuitPromptOpen, !isSettingsOpen else { return }
            toggleSortMode()
        }
        launcherView.onToggleViewAction = { [weak self] in
            guard let self, !isQuitPromptOpen, !isSettingsOpen else { return }
            toggleGridLayout()
        }
        launcherView.onOpenSettingsAction = { [weak self] in
            guard let self, !isOnboardingOpen, !isQuitPromptOpen else { return }
            setSettingsOpen(true)
        }
        launcherView.onChooseFolderAction = { [weak self] in
            guard let self, !isOnboardingOpen, !isQuitPromptOpen, !isSettingsOpen else { return }
            setFolderPickerOpen(true)
        }
        launcherView.onQuitAction = { [weak self] in
            guard let self, !isOnboardingOpen, !isSettingsOpen else { return }
            setQuitPrompt(true)
        }
        launcherView.onConfirmQuitAction = { [weak self] in
            self?.midGameSession.confirmQuitOrSwitch()
        }
        launcherView.onCancelQuitAction = { [weak self] in
            self?.midGameSession.clearPendingSwitch()
            self?.setQuitPrompt(false)
        }
        launcherView.onCancelLaunchAction = { [weak self] in self?.cancelActiveLaunch() }
        launcherView.onResumeActiveGameAction = { [weak self] in self?.midGameSession.resumeActiveGame() }
        launcherView.onQuitActiveGameAction = { [weak self] in self?.midGameSession.quitActiveGame() }

        bindOverlayCallbacks()
        bindLaunchLifecycle()
    }

    private func bindOverlayCallbacks() {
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
                rescanGames(playFeedback: false)
            }
        }
        settingsView.onChooseCustomFolder = { [weak self] in self?.setFolderPickerOpen(true) }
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
        settingsView.onClose = { [weak self] in self?.setSettingsOpen(false) }

        gameOptionsView.onPlay = { [weak self] _ in
            self?.setGameOptionsOpen(false)
            self?.launchSelected(fullscreenDirect: true)
        }
        gameOptionsView.onClose = { [weak self] in self?.setGameOptionsOpen(false) }
        gameOptionsView.onRevealInFinder = { url in
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }

        onboardingView.onConfigChanged = { [weak self] updated, needsRescan in
            guard let self else { return }
            config = updated
            config.save()
            applyConfigSideEffects()
            if needsRescan {
                rescanGames(playFeedback: false)
            }
        }
        onboardingView.onChooseCustomFolder = { [weak self] in self?.setFolderPickerOpen(true) }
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
            let path = url.path.hasPrefix(home) ? "~" + String(url.path.dropFirst(home.count)) : url.path
            if isOnboardingOpen {
                onboardingView.updateCustomFolder(path)
            } else if isSettingsOpen {
                settingsView.updateGamesDir(path)
            } else {
                config.gamesDir = [path]
                config.save()
                rescanGames(playFeedback: true)
            }
        }
        folderPickerView.onCancel = { [weak self] in self?.setFolderPickerOpen(false) }
    }

    private func bindLaunchLifecycle() {
        launchCoordinator.bindLifecycle(
            onStarted: { [weak self] in
                guard let self else { return }
                idleCoordinator.pauseIdleTimer()
                dismissScreensaver()
                displayAndAudio.displayManager.stopMonitoring()
                displayAndAudio.audioOutputManager.stopMonitoring()
                midGameSession.reset()
                controller.setBackgroundChordOnly(true)
                returnHotKey.register()
                launcherView.setActiveGameBar(nil)
                launcherView.fadeLaunchContentToBlack()
                launcherView.setStatusMessage(nil)
            },
            onExited: { [weak self] key, elapsed in
                guard let self else { return }
                if let key, elapsed > 0 {
                    state.playTimeSeconds[key, default: 0] += elapsed
                    state.save()
                    launcherView.updateLastPlayed(state.lastPlayed, playTime: state.playTimeSeconds)
                }
                let wasQuittingFromLauncher = midGameSession.isQuittingActiveGame
                midGameSession.reset()
                launcherView.setActiveGameBar(nil)
                returnHotKey.unregister()
                controller.setBackgroundChordOnly(false)
                if midGameSession.isSwitchingGame {
                    return
                }
                displayAndAudio.displayManager.startMonitoring()
                displayAndAudio.audioOutputManager.startMonitoring()
                SoundFX.play(wasQuittingFromLauncher ? .sleep : .stop)
                launcherView.resumeClock()
                applyLauncherPresentation()
                activateLauncher()
                idleCoordinator.recordUserActivity()
                idleCoordinator.startIdleTimer(timeoutSeconds: config.screensaverTimeout.seconds)
                Task { @MainActor [weak self] in
                    for delayNs in [250_000_000 as UInt64, 350_000_000 as UInt64, 600_000_000 as UInt64] {
                        try? await Task.sleep(nanoseconds: delayNs)
                        guard let self, !launchCoordinator.isGameRunning, !launchCoordinator.isLaunchPending else { return }
                        if NSApp.isActive {
                            applyLauncherPresentation()
                        } else {
                            activateLauncher()
                        }
                    }
                }
            },
            onFailed: { [weak self] msg in
                guard let self else { return }
                SoundFX.play(.error)
                displayAndAudio.displayManager.startMonitoring()
                displayAndAudio.audioOutputManager.startMonitoring()
                launcherView.setLaunchingGame(nil)
                launcherView.showToast(msg, symbol: "exclamationmark.triangle.fill", style: .error, duration: 3.4)
                idleCoordinator.recordUserActivity()
                idleCoordinator.startIdleTimer(timeoutSeconds: config.screensaverTimeout.seconds)
            },
            onCancelledLaunchAborted: { [weak self] in
                guard let self, !launchCoordinator.isGameRunning, !launchCoordinator.isLaunchPending else { return }
                applyLauncherPresentation()
                activateLauncher()
            }
        )
    }

    // MARK: - InputRouterDelegate & Overlays

    func recordUserActivity() {
        idleCoordinator.recordUserActivity()
    }

    func handleControllerStatusChanged(_ status: ControllerStatus) {
        launcherView.updateControllerStatus(status, sortMode: state.sortMode, gridLayout: state.gridLayout)
        settingsView.updateHints(controllerStatus: status)
        gameOptionsView.updateControllerStatus(status)
        onboardingView.updateControllerStatus(status)
        folderPickerView.updateControllerStatus(status)
        screensaverView.updateControllerHint(status: status)
    }

    func setQuitPrompt(_ open: Bool) {
        if !open {
            midGameSession.clearPendingSwitch()
        }
        SoundFX.play(open ? .checkpoint : .back)
        Haptics.play(.tick)
        isQuitPromptOpen = open
        launcherView.setQuitPromptVisible(open, title: midGameSession.quitPromptTitle(open: open))
    }

    func confirmQuitPrompt() {
        midGameSession.confirmQuitOrSwitch()
    }

    @objc private func openSettingsMenuAction() {
        guard !launchCoordinator.isGameRunning, !launchCoordinator.isLaunchPending, !isOnboardingOpen else { return }
        if isQuitPromptOpen {
            setQuitPrompt(false)
        }
        setSettingsOpen(!isSettingsOpen)
    }

    private func setOnboardingOpen(_ open: Bool) {
        guard open != isOnboardingOpen else { return }
        isOnboardingOpen = open
        if open {
            CursorActivity.clearAllHoverStates()
            onboardingView.present(with: config, controllerStatus: controller.currentStatus())
        } else {
            onboardingView.dismiss()
        }
    }

    func setSettingsOpen(_ open: Bool) {
        setSettingsOpen(open, initialRow: .gamesDir)
    }

    private func setSettingsOpen(_ open: Bool, initialRow: SettingsView.Row) {
        guard open != isSettingsOpen else { return }
        isSettingsOpen = open
        SoundFX.play(open ? .open : .back)
        Haptics.play(.tick)
        if open {
            CursorActivity.clearAllHoverStates()
            settingsView.present(with: config, controllerStatus: controller.currentStatus(), initialRow: initialRow)
        } else {
            settingsView.dismiss()
            launcherView.clearSettingsFocus()
        }
    }

    func setGameOptionsOpen(_ open: Bool) {
        guard open != isGameOptionsOpen else { return }
        if open {
            guard !launchCoordinator.isGameRunning, !launchCoordinator.isLaunchPending,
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
                for: game, icon: launcherView.selectedGameIcon, controllerStatus: controller.currentStatus()
            )
        } else {
            isGameOptionsOpen = false
            SoundFX.play(.back)
            Haptics.play(.tick)
            gameOptionsView.dismiss()
        }
    }

    private func setFolderPickerOpen(_ open: Bool) {
        guard open != isFolderPickerOpen else { return }
        isFolderPickerOpen = open
        if open {
            CursorActivity.clearAllHoverStates()
            SoundFX.play(.open)
            Haptics.play(.tick)
            folderPickerView.present(
                initialURL: config.expandedDirectories().first, controllerStatus: controller.currentStatus()
            )
        } else {
            folderPickerView.dismiss()
        }
    }

    private func applyConfigSideEffects() {
        SoundFX.isEnabled = config.soundsEnabled
        Haptics.isEnabled = config.hapticsEnabled
        controller.returnChordMode = config.returnChordMode
        if !config.pauseGameInBackground {
            launchCoordinator.unpauseActiveGame()
        }
        if midGameSession.isReturnedMidGame, launchCoordinator.isGameRunning {
            launcherView?.setActiveGameBar(launchCoordinator.activeGame, isPaused: launchCoordinator.isGamePaused)
        }
        launcherView?.setBackgroundStyle(config.backgroundStyle, animated: true)
        launcherView?.setBatteryDisplayMode(config.batteryDisplayMode)
        launcherView?.setOnlineMetadataEnabled(config.onlineMetadataEnabled)
        launcherView?.setHeroBackdropEnabled(config.heroBackdropEnabled)
        applyWindowMode()
        idleCoordinator.updateSleepAssertion(keepScreenAwake: config.keepScreenAwake)
        idleCoordinator.restartIdleTimer(timeoutSeconds: config.screensaverTimeout.seconds)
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

    @objc private func activeSpaceDidChange(_ notification: Notification) {
        guard config.fullscreen, !launchCoordinator.isGameRunning, !launchCoordinator.isLaunchPending else { return }
        if NSApp.isActive {
            applyLauncherPresentation()
        } else {
            activateLauncher()
        }
    }

    @objc private func otherAppDidActivate(_ notification: Notification) {
        guard let activated = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
            return
        }
        if launchCoordinator.isGameRunning, !midGameSession.isReturnedMidGame,
           activated.bundleIdentifier != Bundle.main.bundleIdentifier
        {
            window.level = .normal
            window.orderBack(nil)
            return
        }
        guard !launchCoordinator.isGameRunning, !launchCoordinator.isLaunchPending else { return }
        if activated.bundleIdentifier != Bundle.main.bundleIdentifier,
           Date().timeIntervalSince(launchCoordinator.lastGameExitAt) > 0.5
        {
            window.level = .normal
        }
    }

    private func applyLauncherPresentation() {
        if config.fullscreen {
            if !launchCoordinator.isGameRunning, !launchCoordinator.isLaunchPending {
                window.level = launcherWindowLevel
            }
            if NSApp.isActive, NSApp.presentationOptions != [.hideDock, .hideMenuBar] {
                NSApp.presentationOptions = [.hideDock, .hideMenuBar]
            }
            if let screen = window.screen ?? NSScreen.main {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                window.setFrame(screen.frame, display: false)
                window.contentView?.needsLayout = true
                window.contentView?.layoutSubtreeIfNeeded()
                CATransaction.commit()
                window.displayIfNeeded()
            }
            CursorActivity.hideUntilMouseMoves()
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
            launcherView.updateControllerStatus(
                controller.currentStatus(), sortMode: state.sortMode, gridLayout: state.gridLayout
            )
            controller.resume()
        }
    }

    func rescanGames(playFeedback: Bool) {
        rescanGames(playFeedback: playFeedback, forceMetadataRefresh: false)
    }

    private func rescanGames(playFeedback: Bool, forceMetadataRefresh: Bool) {
        scanCoordinator.rescan(
            config: config,
            state: state,
            controllerStatusProvider: { [controller] in controller.currentStatus() },
            launcherView: launcherView,
            playFeedback: playFeedback,
            forceMetadataRefresh: forceMetadataRefresh,
            beforeScan: { [weak self] in self?.applyConfigSideEffects() }
        )
    }

    func toggleSortMode() {
        SoundFX.play(.check)
        Haptics.play(.tick)
        state.sortMode = state.sortMode.toggled()
        state.lastSelectedKey = nil
        state.save()
        rescanGames(playFeedback: false)
        launcherView.pulseStatusBadge()
    }

    func toggleGridLayout() {
        SoundFX.play(.expand)
        Haptics.play(.tick)
        state.gridLayout = state.gridLayout.toggled(onlineMetadataEnabled: config.onlineMetadataEnabled)
        state.save()
        launcherView.setGridLayout(state.gridLayout)
    }

    private func launchSelected(fullscreenDirect: Bool) {
        launchCoordinator.launchSelected(
            selectedGame: launcherView.selectedGame,
            fullscreenDirect: fullscreenDirect,
            onConfirmSwitchGame: { [weak self] running, next in
                self?.midGameSession.handleSwitchGameRequest(runningGame: running, nextGame: next)
            },
            onBeforeLaunch: { [weak self] _, key in self?.prepareForLaunch(key: key, fromScreensaver: false) },
            onShowLaunching: { [weak self] game in self?.launcherView.setLaunchingGame(game) },
            onLaunchProcess: { [weak self] _ in self?.window.level = .normal }
        )
    }

    private func launch(_ game: GameEntry, fullscreenDirect: Bool, fromScreensaver: Bool = false) {
        launchCoordinator.launch(
            game,
            fullscreenDirect: fullscreenDirect,
            onConfirmSwitchGame: { [weak self] running, next in
                self?.midGameSession.handleSwitchGameRequest(runningGame: running, nextGame: next)
            },
            onBeforeLaunch: { [weak self] _, key in self?.prepareForLaunch(key: key, fromScreensaver: fromScreensaver) },
            onShowLaunching: { [weak self] game in
                self?.launcherView.setLaunchingGame(game)
                if fromScreensaver {
                    self?.screensaverView.stop(animated: true)
                }
            },
            onLaunchProcess: { [weak self] _ in self?.window.level = .normal }
        )
    }

    private func prepareForLaunch(key: String, fromScreensaver: Bool) {
        if !fromScreensaver {
            dismissScreensaver()
        }
        idleCoordinator.pauseIdleTimer()
        launcherView.playLaunchPressIn()
        state.lastSelectedKey = key
        state.lastPlayed[key] = Date().timeIntervalSince1970
        state.save()
        launcherView.updateLastPlayed(state.lastPlayed, playTime: state.playTimeSeconds)
    }

    func cancelActiveLaunch() {
        launchCoordinator.cancelActiveLaunch { [weak self] in
            guard let self else { return }
            applyLauncherPresentation()
            launcherView.setLaunchingGame(nil)
            idleCoordinator.startIdleTimer(timeoutSeconds: config.screensaverTimeout.seconds)
        }
    }

    func presentScreensaver() {
        guard let screensaverView, !screensaverView.isActive, !launchCoordinator.isGameRunning, !isLaunchActive else {
            return
        }
        let items = launcherView.screensaverItems(state: state)
        screensaverView.start(
            games: items,
            style: config.screensaverStyle,
            allowNetwork: config.onlineMetadataEnabled,
            controllerStatus: controller.currentStatus()
        )
    }

    func dismissScreensaver() {
        guard let screensaverView, screensaverView.isActive else { return }
        screensaverView.stop()
        idleCoordinator.recordUserActivity()
        if returnToSettingsAfterScreensaver {
            returnToSettingsAfterScreensaver = false
            setSettingsOpen(true, initialRow: .screensaverStyle)
        }
    }
}
