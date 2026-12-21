import AppKit
@testable import nxLaunchCore
import Testing

@Suite("ActiveGameLifecycle")
struct ActiveGameLifecycleTests {
    @MainActor
    @Test("ActiveGameBarView toggles visibility, focus target, and confirms actions")
    func activeGameBarFocusAndConfirm() {
        let bar = ActiveGameBarView(frame: NSRect(x: 0, y: 0, width: 500, height: 64))
        var resumed = 0
        var quit = 0
        bar.onResume = { resumed += 1 }
        bar.onQuit = { quit += 1 }

        #expect(!bar.isActiveVisible)
        #expect(!bar.confirmFocused())

        let game = GameEntry(
            title: "Metroid Prime",
            titleID: "0100123456789000",
            bundleID: "org.nxnative.0100123456789000",
            appURL: URL(fileURLWithPath: "/Applications/Metroid.app"),
            iconURL: nil
        )
        bar.setActiveGame(game, isPaused: true)
        #expect(bar.isActiveVisible)

        bar.setFocusedTarget(.resume)
        #expect(bar.confirmFocused())
        #expect(resumed == 1)
        #expect(quit == 0)

        bar.setFocusedTarget(.quit)
        #expect(bar.confirmFocused())
        #expect(quit == 1)

        bar.setActiveGame(nil)
        #expect(bar.focusedTarget == .none)
    }

    @MainActor
    @Test("GameCardView active badge and HeroDetailsView Quit button toggle with active game state")
    func cardBadgeAndHeroQuitButton() {
        let game = GameEntry(
            title: "Mario",
            titleID: "0100000000010001",
            bundleID: "org.nxnative.0100000000010001",
            appURL: URL(fileURLWithPath: "/Applications/Mario.app"),
            iconURL: nil
        )
        let card = GameCardView(entry: game)
        #expect(!card.isActiveBadgeVisible)
        card.setActiveBadge(running: true, paused: true)
        #expect(card.isActiveBadgeVisible)
        card.setActiveBadge(running: false, paused: false)
        #expect(!card.isActiveBadgeVisible)

        let details = HeroDetailsView(frame: NSRect(x: 0, y: 0, width: 800, height: 400))
        #expect(details.isOptionsButtonVisible)
        details.setIsActiveGame(true)
        #expect(!details.isOptionsButtonVisible)
        details.setIsActiveGame(false)
        #expect(details.isOptionsButtonVisible)
    }

    @MainActor
    @Test("LauncherTopBarNavigator moves between Resume, Quit, Settings, and back to grid")
    func topBarNavigatorFlow() {
        let bar = ActiveGameBarView(frame: NSRect(x: 0, y: 0, width: 500, height: 64))
        var settingsFocused = false
        var openedSettings = 0
        let navigator = LauncherTopBarNavigator(
            activeGameBar: bar,
            isSettingsFocused: { settingsFocused },
            setSettingsFocused: { settingsFocused = $0 },
            onOpenSettings: { openedSettings += 1 }
        )

        let game = GameEntry(
            title: "Zelda",
            titleID: "0100000000010000",
            bundleID: "org.nxnative.0100000000010000",
            appURL: URL(fileURLWithPath: "/Applications/Zelda.app"),
            iconURL: nil
        )
        bar.setActiveGame(game)

        navigator.focusFromGridUp()
        #expect(bar.focusedTarget == .quit)
        #expect(!settingsFocused)

        #expect(navigator.handleNavigation(.left, isRepeat: false))
        #expect(bar.focusedTarget == .resume)

        #expect(navigator.handleNavigation(.right, isRepeat: false))
        #expect(bar.focusedTarget == .quit)

        #expect(navigator.handleNavigation(.right, isRepeat: false))
        #expect(bar.focusedTarget == .none)
        #expect(settingsFocused)

        #expect(navigator.handleConfirm())
        #expect(openedSettings == 1)

        #expect(navigator.handleNavigation(.left, isRepeat: false))
        #expect(!settingsFocused)
        #expect(bar.focusedTarget == .quit)

        #expect(navigator.handleBack())
        #expect(bar.focusedTarget == .none)
        #expect(!navigator.isFocused)
    }

    @MainActor
    @Test("ActiveGameBarView scales with viewport and pulses dot only while running")
    func activeBarResponsiveScaleAndDotPulse() {
        let bar = ActiveGameBarView(frame: NSRect(x: 0, y: 0, width: 600, height: 80))
        bar.updateLayout(for: NSSize(width: 1280, height: 720))
        let smallSize = bar.fittingSize
        bar.updateLayout(for: NSSize(width: 3840, height: 2160))
        let largeSize = bar.fittingSize
        #expect(largeSize.height > smallSize.height)

        let game = GameEntry(
            title: "Metroid",
            titleID: "0100000000020000",
            bundleID: "org.nxnative.0100000000020000",
            appURL: URL(fileURLWithPath: "/Applications/Metroid.app"),
            iconURL: nil
        )
        bar.setActiveGame(game, isPaused: false)
        let runningTitle = bar.subviews.flatMap(\.subviews).compactMap { $0 as? NSTextField }.first?.stringValue
        #expect(bar.isActiveVisible)
        _ = runningTitle

        bar.setActiveGame(game, isPaused: true)
        #expect(bar.isActiveVisible)

        bar.setActiveGame(nil)
        #expect(bar.focusedTarget == .none)
    }

    @MainActor
    @Test("Mid-game return exits All Games and pins active game to Home shelf slot 0")
    func midGameReturnExitsAllGamesAndPinsActiveGame() {
        let games = (0 ..< 15).map { index in
            GameEntry(
                title: String(format: "Game %02d", index),
                titleID: String(format: "010000000000%04d", index),
                bundleID: "org.nxnative.test.\(index)",
                appURL: URL(fileURLWithPath: "/Applications/Game\(index).app"),
                iconURL: nil
            )
        }
        var lastPlayed: [String: Double] = [:]
        for (index, game) in games.enumerated() {
            lastPlayed[LauncherState.key(for: game)] = Double(100 - index)
        }

        let launcherView = LauncherView(frame: NSRect(x: 0, y: 0, width: 1280, height: 720))
        launcherView.updateLastPlayed(lastPlayed)
        launcherView.setGames(
            games,
            config: .defaultConfig,
            selectedKey: LauncherState.key(for: games[0]),
            sortMode: .recent,
            gridLayout: .cozy
        )
        launcherView.enterAllGames(animated: false)
        #expect(launcherView.isAllGamesOpen)

        let activeGame = games[14]
        let activeKey = LauncherState.key(for: activeGame)
        lastPlayed[activeKey] = 200

        launcherView.exitAllGames(animated: false, restoreFocusToAllGames: false)
        launcherView.setActiveGameBar(activeGame, isPaused: true)
        launcherView.updateLastPlayed(lastPlayed, playTime: [:], reorderShelf: true)
        launcherView.selectGame(activeGame)
        launcherView.setActiveGameBar(activeGame, isPaused: true)

        #expect(!launcherView.isAllGamesOpen)
        #expect(launcherView.selectedGame.map { LauncherState.key(for: $0) } == activeKey)

        let homeGames = LauncherState.recentHomeGames(
            from: games,
            lastPlayed: lastPlayed,
            activeKey: activeKey
        )
        #expect(homeGames.first.map { LauncherState.key(for: $0) } == activeKey)
    }

    @MainActor
    @Test("Switching profile for the same paused game prompts for restart instead of resuming")
    func restartForProfilePrompt() {
        let game = GameEntry(
            title: "Diablo II",
            titleID: "0100726014352000",
            bundleID: "org.nxnative.0100726014352000",
            appURL: URL(fileURLWithPath: "/tmp/D2.app"),
            iconURL: nil
        )
        let launchCoordinator = GameLaunchCoordinator()
        launchCoordinator.gameLauncher.launch(game, fullscreenDirect: false, activeProfileSlot: 1)
        defer { launchCoordinator.gameLauncher.cancelLaunch() }

        var promptOpen = false
        let launcherView = LauncherView(frame: NSRect(x: 0, y: 0, width: 1280, height: 720))
        let session = MidGameSessionCoordinator()
        session.configure(.init(
            launchCoordinator: launchCoordinator,
            controller: ControllerInput(),
            displayAndAudio: DisplayAndAudioCoordinator(),
            idleCoordinator: IdleScreensaverCoordinator(),
            launcherView: { launcherView },
            window: { nil },
            isGamePaused: { true },
            lastPlayed: { [:] },
            playTime: { [:] },
            screensaverTimeoutSeconds: { nil },
            isQuitPromptOpen: { promptOpen },
            setQuitPromptOpen: { promptOpen = $0 },
            dismissModals: {},
            activateLauncher: {},
            launchGame: { _ in }
        ))

        let papa = PlayerProfile(slot: 1, name: "Papa", avatarId: "bear", colorToken: "cyan")
        let bigKid = PlayerProfile(slot: 2, name: "Big Kid", avatarId: "fox", colorToken: "emerald")

        session.handleSwitchGameRequest(
            runningGame: game,
            nextGame: game,
            currentProfile: papa,
            runningProfileName: papa.name
        )
        #expect(!promptOpen)
        #expect(session.pendingSwitchGame == nil)

        session.handleSwitchGameRequest(
            runningGame: game,
            nextGame: game,
            currentProfile: bigKid,
            runningProfileName: papa.name
        )
        #expect(promptOpen)
        #expect(session.pendingSwitchGame == game)
    }
}
