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
    private let libraryStore = LibraryStore()
    private let controller = ControllerInput()
    private let returnHotKey = GlobalReturnHotKey()
    private let launchCoordinator = GameLaunchCoordinator()
    private let displayAndAudio = DisplayAndAudioCoordinator()
    private let scanCoordinator = LibraryScanCoordinator()
    private let idleCoordinator = IdleScreensaverCoordinator()
    private let midGameSession = MidGameSessionCoordinator()
    private let windowPresentation = WindowPresentationCoordinator()
    private let overlayPresentation = OverlayPresentationCoordinator()
    private var inputRouter: InputRouter!

    var isQuitPromptOpen: Bool {
        overlayPresentation.isQuitPromptOpen
    }

    var isSettingsOpen: Bool {
        overlayPresentation.isSettingsOpen
    }

    var isGameOptionsOpen: Bool {
        overlayPresentation.isGameOptionsOpen
    }

    var isOnboardingOpen: Bool {
        overlayPresentation.isOnboardingOpen
    }

    var isFolderPickerOpen: Bool {
        overlayPresentation.isFolderPickerOpen
    }

    private var returnToSettingsAfterScreensaver = false
    private var hasRevealedLauncherUI = false
    private var saveStateTask: Task<Void, Never>?

    var isLaunchActive: Bool {
        launchCoordinator.isLaunchPending || launchCoordinator.isLaunchingProcess
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        applyConfigSideEffects()
        setupMenu()
        setupWindow()
        bindCoordinators()
        setupDisplayAndAudio()
        controller.start()
        rescanGames(playFeedback: false)
        if !libraryStore.state.hasCompletedOnboarding {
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
            controller.currentStatus(), sortMode: libraryStore.state.sortMode, gridLayout: libraryStore.state.gridLayout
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
            : windowPresentation.defaultWindowedFrame(on: NSScreen.main)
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
                lastPlayed: { [weak self] in self?.libraryStore.state.lastPlayed ?? [:] },
                playTime: { [weak self] in self?.libraryStore.state.playTimeSeconds ?? [:] },
                screensaverTimeoutSeconds: { [weak self] in self?.config.screensaverTimeout.seconds },
                isQuitPromptOpen: { [weak self] in self?.isQuitPromptOpen ?? false },
                setQuitPromptOpen: { [weak self] open in self?.overlayPresentation.isQuitPromptOpen = open },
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
            let key = LauncherState.key(for: game)
            saveStateTask?.cancel()
            saveStateTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 350_000_000)
                guard let self, !Task.isCancelled else { return }
                libraryStore.updateLastSelected(key: key)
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
            toggleAllGames()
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
        launcherView.onQuitActiveGameAction = { [weak self] in self?.midGameSession.requestQuitActiveGame() }

        bindOverlayCallbacks()
        bindLaunchLifecycle()
    }

    private func bindOverlayCallbacks() {
        settingsView.onConfigChanged = { [weak self] updated, needsRescan in
            guard let self else { return }
            config = updated
            config.save()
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
            libraryStore.completeOnboarding()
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
                    libraryStore.recordPlayTime(key: key, elapsed: elapsed)
                }
                let wasQuittingFromLauncher = midGameSession.isQuittingActiveGame
                midGameSession.reset()
                launcherView.setActiveGameBar(nil)
                launcherView.updateLastPlayed(
                    libraryStore.state.lastPlayed,
                    playTime: libraryStore.state.playTimeSeconds,
                    reorderShelf: true
                )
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
        launcherView.updateControllerStatus(status, sortMode: libraryStore.state.sortMode, gridLayout: libraryStore.state.gridLayout)
        settingsView.updateHints(controllerStatus: status)
        gameOptionsView.updateControllerStatus(status)
        onboardingView.updateControllerStatus(status)
        folderPickerView.updateControllerStatus(status)
        screensaverView.updateControllerHint(status: status)
    }

    func setQuitPrompt(_ open: Bool) {
        overlayPresentation.setQuitPrompt(open, midGameSession: midGameSession, launcherView: launcherView)
    }

    func confirmQuitPrompt() {
        midGameSession.confirmQuitOrSwitch()
    }

    var isGameRunning: Bool {
        launchCoordinator.isGameRunning
    }

    func quitActiveGame() {
        midGameSession.requestQuitActiveGame()
    }

    @objc private func openSettingsMenuAction() {
        guard !launchCoordinator.isGameRunning, !launchCoordinator.isLaunchPending, !isOnboardingOpen else { return }
        if isQuitPromptOpen {
            setQuitPrompt(false)
        }
        setSettingsOpen(!isSettingsOpen)
    }

    private func setOnboardingOpen(_ open: Bool) {
        overlayPresentation.setOnboardingOpen(
            open, config: config, controllerStatus: controller.currentStatus(), onboardingView: onboardingView
        )
    }

    func setSettingsOpen(_ open: Bool) {
        setSettingsOpen(open, initialRow: .gamesDir)
    }

    private func setSettingsOpen(_ open: Bool, initialRow: SettingsView.Row) {
        overlayPresentation.setSettingsOpen(
            open,
            initialRow: initialRow,
            config: config,
            controllerStatus: controller.currentStatus(),
            settingsView: settingsView,
            launcherView: launcherView
        )
    }

    func setGameOptionsOpen(_ open: Bool) {
        overlayPresentation.setGameOptionsOpen(
            open,
            launchCoordinator: launchCoordinator,
            launcherView: launcherView,
            controllerStatus: controller.currentStatus(),
            gameOptionsView: gameOptionsView
        )
    }

    private func setFolderPickerOpen(_ open: Bool) {
        overlayPresentation.setFolderPickerOpen(
            open, config: config, controllerStatus: controller.currentStatus(), folderPickerView: folderPickerView
        )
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
        windowPresentation.applyWindowMode(
            window: window,
            fullscreen: config.fullscreen,
            isGameActive: launchCoordinator.isGameRunning || launchCoordinator.isLaunchPending
        )
        idleCoordinator.updateSleepAssertion(keepScreenAwake: config.keepScreenAwake)
        idleCoordinator.restartIdleTimer(timeoutSeconds: config.screensaverTimeout.seconds)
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
            windowPresentation.sendToBack(window: window)
            return
        }
        guard !launchCoordinator.isGameRunning, !launchCoordinator.isLaunchPending else { return }
        if activated.bundleIdentifier != Bundle.main.bundleIdentifier,
           Date().timeIntervalSince(launchCoordinator.lastGameExitAt) > 0.5
        {
            windowPresentation.setNormalLevel(window: window)
        }
    }

    private func applyLauncherPresentation() {
        windowPresentation.applyLauncherPresentation(
            window: window,
            fullscreen: config.fullscreen,
            isGameActive: launchCoordinator.isGameRunning || launchCoordinator.isLaunchPending
        )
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
                controller.currentStatus(), sortMode: libraryStore.state.sortMode, gridLayout: libraryStore.state.gridLayout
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
            libraryStore: libraryStore,
            controllerStatusProvider: { [controller] in controller.currentStatus() },
            launcherView: launcherView,
            playFeedback: playFeedback,
            forceMetadataRefresh: forceMetadataRefresh,
            beforeScan: { [weak self] in self?.applyConfigSideEffects() }
        )
    }

    func toggleSortMode() {
        guard launcherView.isAllGamesOpen else { return }
        SoundFX.play(.check)
        Haptics.play(.tick)
        libraryStore.toggleSortMode()
        rescanGames(playFeedback: false)
        launcherView.pulseStatusBadge()
    }

    func toggleAllGames() {
        if launcherView.isAllGamesOpen {
            launcherView.exitAllGames(animated: true)
            return
        }
        guard launcherView.canOpenAllGames else { return }
        launcherView.enterAllGames(animated: true)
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
        libraryStore.recordLaunch(key: key)
        launcherView.updateLastPlayed(libraryStore.state.lastPlayed, playTime: libraryStore.state.playTimeSeconds)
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
        let rawItems = launcherView.screensaverItems(libraryStore: libraryStore)
        Task { @MainActor [weak self] in
            let hydrated = await GameAssetStore.shared.hydratedScreensaverItems(rawItems)
            guard let self,
                  let screensaverView = self.screensaverView,
                  !screensaverView.isActive,
                  !launchCoordinator.isGameRunning,
                  !isLaunchActive
            else { return }
            screensaverView.start(
                games: hydrated,
                style: config.screensaverStyle,
                allowNetwork: config.onlineMetadataEnabled,
                controllerStatus: controller.currentStatus()
            )
        }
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
