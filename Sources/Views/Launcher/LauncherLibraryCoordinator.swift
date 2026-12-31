import AppKit

/// Manages library population, metadata updates, and Home <-> All Games transitions for `LauncherView`.
@MainActor
final class LauncherLibraryCoordinator {
    struct Hooks {
        let homeShelf: () -> HomeShelfCoordinator
        let heroStage: () -> HeroStageCoordinator
        let allGamesTransition: () -> AllGamesTransitionCoordinator
        let scrollController: () -> LauncherScrollController
        let emptyStateView: () -> LauncherEmptyStateView
        let pageIndicator: () -> PageIndicatorView
        let activeRunningGame: () -> GameEntry?
        let isActiveGamePaused: () -> Bool
        let lastPlayedTimestamps: () -> [String: Double]
        let setLastPlayedTimestamps: ([String: Double]) -> Void
        let backgroundStyle: () -> LauncherBackgroundStyle
        let currentGlyphs: () -> ControllerGlyphs
        let isControllerConnected: () -> Bool
        let isSettingsFocused: () -> Bool
        let setSettingsFocused: (Bool) -> Void
        let isAllGamesTileSelected: () -> Bool
        let selectedGame: () -> GameEntry?
        let onSelectIndex: (Int) -> Void
        let onUpdateSelection: (_ animated: Bool) -> Void
        let onUpdateAmbientColor: (_ color: NSColor?, _ animated: Bool) -> Void
        let onUpdateCardActiveBadges: () -> Void
        let onLayoutGrid: () -> Void
        let onRebuildFooter: () -> Void
        let onRefreshStatusLabel: () -> Void
        let onSelectionChanged: (GameEntry) -> Void
        let onCardActivated: () -> Void
        let onGameOptions: () -> Void
    }

    private let hooks: Hooks
    private var sortMode: SortMode = .recent
    private var gridLayout: GridLayout = .cozy
    private var lastConfig = LauncherConfig.defaultConfig

    init(hooks: Hooks) {
        self.hooks = hooks
    }

    func setGames(
        _ games: [GameEntry],
        config: LauncherConfig,
        selectedKey: String?,
        sortMode: SortMode,
        gridLayout: GridLayout,
        animateEntrance: Bool = true
    ) {
        if hooks.isSettingsFocused() {
            hooks.setSettingsFocused(false)
        }
        self.sortMode = sortMode
        self.gridLayout = gridLayout.normalized()
        lastConfig = config

        let homeShelf = hooks.homeShelf()
        let heroStage = hooks.heroStage()
        let allGamesTransition = hooks.allGamesTransition()
        let scrollController = hooks.scrollController()

        heroStage.setAllGamesPool(games)

        let activeKey = hooks.activeRunningGame().map { LauncherState.key(for: $0) }
        let homeGames = LauncherState.recentHomeGames(
            from: games, lastPlayed: hooks.lastPlayedTimestamps(), activeKey: activeKey
        )
        let shouldShowAllGamesTile = games.count > LauncherState.homeShelfLimit
        let hadAllGamesTile = allGamesTransition.tile != nil
        let homeSelectedKey = hooks.isAllGamesTileSelected() ? nil : selectedKey

        let outcome = homeShelf.syncCards(
            homeGames: homeGames,
            selectedKey: homeSelectedKey,
            layoutChanged: shouldShowAllGamesTile != hadAllGamesTile,
            useNeutralBorder: hooks.backgroundStyle().usesNeutralBorder,
            onSelect: { [weak self] card in
                guard let self else { return }
                let cards = hooks.homeShelf().cards
                guard let idx = cards.firstIndex(where: { $0 === card }), idx != homeShelf.selectedIndex else { return }
                hooks.onSelectIndex(idx)
            },
            onActivate: hooks.onCardActivated,
            onOptions: hooks.onGameOptions,
            onIconLoaded: { [weak self] card in
                guard let self, !allGamesTransition.isOpen else { return }
                let cards = homeShelf.cards
                guard cards.indices.contains(homeShelf.selectedIndex), cards[homeShelf.selectedIndex] === card else {
                    return
                }
                hooks.onUpdateAmbientColor(card.currentAverageColor, true)
            }
        )

        let tileChanged = allGamesTransition.updateGames(
            games,
            lastPlayed: hooks.lastPlayedTimestamps(),
            selectedKey: selectedKey,
            sortMode: sortMode,
            gridLayout: self.gridLayout,
            useNeutralBorder: hooks.backgroundStyle().usesNeutralBorder,
            activeKey: activeKey,
            isActivePaused: hooks.isActiveGamePaused(),
            shelfContainer: scrollController.gridContainer,
            onSelectTile: { [weak self] in
                guard let self else { return }
                let idx = homeShelf.cards.count
                if idx != homeShelf.selectedIndex {
                    hooks.onSelectIndex(idx)
                }
            },
            onActivateTile: { [weak self] in
                self?.enterAllGames(animated: true)
            }
        )
        if !shouldShowAllGamesTile, homeShelf.selectedIndex >= homeGames.count {
            homeShelf.selectedIndex = max(0, homeGames.count - 1)
        }

        if allGamesTransition.isOpen, !shouldShowAllGamesTile {
            exitAllGames(animated: true, restoreFocusToAllGames: false)
        }

        switch homeShelf.applyOutcome(
            outcome,
            tileChanged: tileChanged,
            isAllGamesTileSelected: hooks.isAllGamesTileSelected(),
            allGamesTile: allGamesTransition.tile
        ) {
        case let .unchanged(needsLayout):
            if needsLayout {
                hooks.onLayoutGrid()
            }
            hooks.onRebuildFooter()
            hooks.onRefreshStatusLabel()
        case .reordered:
            hooks.onLayoutGrid()
            hooks.onRebuildFooter()
            hooks.onRefreshStatusLabel()
            if !allGamesTransition.isOpen, homeShelf.cards.indices.contains(homeShelf.selectedIndex) {
                let card = homeShelf.cards[homeShelf.selectedIndex]
                hooks.onUpdateAmbientColor(card.currentAverageColor, true)
                hooks.onSelectionChanged(card.entry)
                LauncherGridLayout.animateSortTransition(container: scrollController.gridContainer)
            }
        case .empty:
            hooks.emptyStateView().configure(
                config: config, glyphs: hooks.currentGlyphs(), isControllerConnected: hooks.isControllerConnected()
            )
            hooks.emptyStateView().isHidden = false
            scrollController.scrollView.isHidden = true
            scrollController.hideTrack()
            hooks.onUpdateAmbientColor(nil, false)
            hooks.onRebuildFooter()
            hooks.onRefreshStatusLabel()
        case let .rebuilt(_, wasEmpty):
            hooks.emptyStateView().isHidden = true
            if !allGamesTransition.isOpen {
                scrollController.scrollView.isHidden = false
            }
            hooks.onLayoutGrid()
            hooks.onRebuildFooter()
            hooks.onRefreshStatusLabel()
            hooks.onUpdateCardActiveBadges()
            if !allGamesTransition.isOpen, homeShelf.cards.indices.contains(homeShelf.selectedIndex) {
                hooks.onUpdateAmbientColor(homeShelf.cards[homeShelf.selectedIndex].currentAverageColor, false)
            }
            if wasEmpty, animateEntrance, !allGamesTransition.isOpen {
                LauncherGridLayout.animateGridEntrance(cards: homeShelf.cards)
            }
        }
    }

    /// Loads visible Home shelf icons and disk-cached hero artwork before revealing the shelf
    /// so there are no blank icons, pop-in fades, or delayed hero screenshots on landing.
    func prepareHomeShelfForReveal() async {
        let homeShelf = hooks.homeShelf()
        let cards = homeShelf.cards
        let heroStage = hooks.heroStage()
        let selectedGame = hooks.selectedGame()

        async let preloadIcons: [(Int, GameVisualAssets)] = withTaskGroup(of: (Int, GameVisualAssets)?.self) { group in
            for (index, card) in cards.enumerated() {
                let appURL = card.entry.appURL
                let iconURL = card.entry.iconURL
                group.addTask {
                    guard let asset = await GameAssetStore.shared.assets(for: appURL, iconURL: iconURL) else {
                        return nil
                    }
                    return (index, asset)
                }
            }
            var loaded: [(Int, GameVisualAssets)] = []
            for await item in group {
                if let item {
                    loaded.append(item)
                }
            }
            return loaded
        }

        async let preloadHero: Void = heroStage.preloadSelectedArtworkFromCache(selectedGame: selectedGame)
        let loadedIcons = await preloadIcons
        await preloadHero

        for (index, asset) in loadedIcons where cards.indices.contains(index) {
            cards[index].applyPreloadedAssets(asset)
        }
        if cards.indices.contains(homeShelf.selectedIndex) {
            hooks.onUpdateAmbientColor(cards[homeShelf.selectedIndex].currentAverageColor, false)
        }
    }

    func enterAllGames(animated: Bool) {
        let allGamesTransition = hooks.allGamesTransition()
        let homeShelf = hooks.homeShelf()
        let heroStage = hooks.heroStage()
        let scrollController = hooks.scrollController()
        guard !allGamesTransition.isOpen, !allGamesTransition.isTransitioning,
              allGamesTransition.allGames.count > LauncherState.homeShelfLimit
        else { return }
        if hooks.isSettingsFocused() {
            hooks.setSettingsFocused(false)
        }
        heroStage.collapseDeepDive(cards: homeShelf.cards, selectedIndex: homeShelf.selectedIndex, animated: false)
        heroStage.backdropView.setVisible(false, image: nil, animated: animated)

        allGamesTransition.enter(
            animated: animated,
            context: AllGamesTransitionCoordinator.EnterContext(
                fromTile: hooks.isAllGamesTileSelected(),
                homeViews: [
                    scrollController.scrollView, heroStage.detailsView,
                    allGamesTransition.sideLabelView, hooks.pageIndicator(),
                ],
                allGamesStage: allGamesTransition.stage,
                onPrepare: { [weak self] in
                    guard let self else { return }
                    hooks.onUpdateAmbientColor(allGamesTransition.stage.selectedCard?.currentAverageColor, animated)
                    hooks.onRebuildFooter()
                    hooks.onRefreshStatusLabel()
                },
                onComplete: {}
            )
        )
    }

    func exitAllGames(animated: Bool, restoreFocusToAllGames: Bool? = nil) {
        let allGamesTransition = hooks.allGamesTransition()
        let homeShelf = hooks.homeShelf()
        let heroStage = hooks.heroStage()
        let scrollController = hooks.scrollController()
        let shouldFocusAllGames = restoreFocusToAllGames ?? allGamesTransition.enteredFromTile
        allGamesTransition.exit(
            animated: animated,
            context: AllGamesTransitionCoordinator.ExitContext(
                homeViews: [scrollController.scrollView, heroStage.detailsView, allGamesTransition.sideLabelView],
                allGamesStage: allGamesTransition.stage,
                onPrepare: { [weak self] in
                    guard let self else { return }
                    if shouldFocusAllGames, allGamesTransition.tile != nil {
                        homeShelf.selectedIndex = homeShelf.cards.count
                    } else if homeShelf.selectedIndex >= homeShelf.cards.count {
                        homeShelf.selectedIndex = max(0, homeShelf.cards.count - 1)
                    }
                    scrollController.scrollView.isHidden = false
                    hooks.onUpdateSelection(false)
                    hooks.onRebuildFooter()
                    hooks.onRefreshStatusLabel()
                    let avg = homeShelf.cards.indices.contains(homeShelf.selectedIndex)
                        ? homeShelf.cards[homeShelf.selectedIndex].currentAverageColor : nil
                    hooks.onUpdateAmbientColor(avg, animated)
                },
                onComplete: {}
            )
        )
    }

    func setOnlineMetadataEnabled(_ enabled: Bool) {
        let heroStage = hooks.heroStage()
        let homeShelf = hooks.homeShelf()
        guard heroStage.onlineMetadataEnabled != enabled else { return }
        heroStage.onlineMetadataEnabled = enabled
        heroStage.resetActiveTitle()
        if !enabled {
            heroStage.collapseDeepDive(cards: homeShelf.cards, selectedIndex: homeShelf.selectedIndex, animated: false)
            hooks.onRebuildFooter()
        }
        refreshHeroStage(animated: true)
    }

    func setHeroBackdropEnabled(_ enabled: Bool) {
        let heroStage = hooks.heroStage()
        let homeShelf = hooks.homeShelf()
        guard heroStage.backdropEnabled != enabled else { return }
        heroStage.backdropEnabled = enabled
        if !enabled, !hooks.isAllGamesTileSelected() {
            if heroStage.awaitingInitialBackdrop {
                heroStage.awaitingInitialBackdrop = false
                let avgColor = homeShelf.cards.indices.contains(homeShelf.selectedIndex)
                    ? homeShelf.cards[homeShelf.selectedIndex].currentAverageColor : nil
                hooks.onUpdateAmbientColor(avgColor, true)
            }
            heroStage.backdropView.setVisible(false, image: nil, animated: true)
        } else {
            refreshHeroStage(animated: true)
        }
    }

    func resolveInitialHeroBackdropIfNeeded() {
        let heroStage = hooks.heroStage()
        let homeShelf = hooks.homeShelf()
        guard heroStage.awaitingInitialBackdrop, !heroStage.hasActiveArtworkTask else { return }
        heroStage.awaitingInitialBackdrop = false
        let avgColor = homeShelf.cards.indices.contains(homeShelf.selectedIndex)
            ? homeShelf.cards[homeShelf.selectedIndex].currentAverageColor : nil
        hooks.onUpdateAmbientColor(avgColor, true)
    }

    func updateMetadata(_ metadata: [String: GameMetadata]) {
        hooks.heroStage().mergeMetadata(metadata, resetActive: false)
        refreshHeroStage(animated: true)
    }

    func applyRefreshedMetadata(_ metadata: [String: GameMetadata]) {
        hooks.heroStage().mergeMetadata(metadata, resetActive: true)
        refreshHeroStage(animated: true)
    }

    func updateLastPlayed(
        _ lastPlayed: [String: Double],
        playTime: [String: Double]? = nil,
        reorderShelf: Bool = false
    ) {
        hooks.setLastPlayedTimestamps(lastPlayed)
        let heroStage = hooks.heroStage()
        heroStage.lastPlayedByKey = lastPlayed
        if let playTime {
            heroStage.playTimeByKey = playTime
        }
        let allGames = hooks.allGamesTransition().allGames
        if reorderShelf, !allGames.isEmpty {
            let key = hooks.selectedGame().map { LauncherState.key(for: $0) }
            setGames(allGames, config: lastConfig, selectedKey: key, sortMode: sortMode, gridLayout: gridLayout)
            return
        }
        refreshHeroStage(animated: false)
    }

    func clearMetadata() {
        hooks.heroStage().clearAll(cards: hooks.homeShelf().cards)
        refreshHeroStage(animated: false)
    }

    func resetHomeToFirstSlot() {
        let allGamesTransition = hooks.allGamesTransition()
        if allGamesTransition.isOpen {
            exitAllGames(animated: false, restoreFocusToAllGames: false)
        }
        hooks.setSettingsFocused(false)
        hooks.homeShelf().selectedIndex = 0
        hooks.onUpdateSelection(false)
        refreshHeroStage(animated: false)
    }

    func refreshHeroStage(animated: Bool) {
        let allGamesTransition = hooks.allGamesTransition()
        let homeShelf = hooks.homeShelf()
        allGamesTransition.setSideLabelVisible(!allGamesTransition.isOpen && hooks.isAllGamesTileSelected(), animated: animated)
        hooks.heroStage().refresh(
            isHero: !allGamesTransition.isOpen,
            isAllGamesTileSelected: hooks.isAllGamesTileSelected(),
            selectedGame: hooks.selectedGame(),
            cards: homeShelf.cards,
            selectedIndex: homeShelf.selectedIndex,
            animated: animated
        )
    }
}
