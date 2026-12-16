import AppKit
import QuartzCore

final class LauncherView: NSView {
    private let ambientBackground = LauncherAmbientBackground()
    private let heroStage = HeroStageCoordinator()
    private let statusBar = LauncherStatusBarView()
    private let activeGameBar = ActiveGameBarView()
    private let homeShelf = HomeShelfCoordinator()
    private let allGamesTransition = AllGamesTransitionCoordinator()
    private let overlays = LauncherOverlayCoordinator()
    private let emptyStateView = LauncherEmptyStateView()
    private let footerView = LauncherFooterView()
    private let pageIndicator = PageIndicatorView()
    private var pageIndicatorVerticalConstraints: [NSLayoutConstraint] = []

    private var backgroundStyle: LauncherBackgroundStyle = .dynamic
    private var activeRunningGame: GameEntry?
    private var isActiveGamePaused = false
    private var lastPlayedTimestamps: [String: Double] = [:]
    private var currentGlyphs = ControllerGlyphs()
    private var lastControllerStatus: ControllerStatus?
    private var sortMode: SortMode = .recent
    private var gridLayout: GridLayout = .cozy

    private var scrollController: LauncherScrollController {
        homeShelf.scrollController
    }

    private var cards: [GameCardView] {
        get { homeShelf.cards }
        set { homeShelf.cards = newValue }
    }

    var selectedIndex: Int {
        get { homeShelf.selectedIndex }
        set { homeShelf.selectedIndex = newValue }
    }

    var isAllGamesOpen: Bool {
        allGamesTransition.isOpen
    }

    var canOpenAllGames: Bool {
        allGamesTile != nil
    }

    private var isAllGamesTransitioning: Bool {
        allGamesTransition.isTransitioning
    }

    private var allGamesStage: AllGamesStageView {
        allGamesTransition.stage
    }

    private var allGamesTile: AllGamesCardView? {
        allGamesTransition.tile
    }

    private var isSettingsFocused = false
    private lazy var topBarNavigator = LauncherTopBarNavigator(
        activeGameBar: activeGameBar,
        isSettingsFocused: { [weak self] in self?.isSettingsFocused ?? false },
        setSettingsFocused: { [weak self] focused in self?.setSettingsFocused(focused) },
        onOpenSettings: { [weak self] in self?.onOpenSettingsAction?() }
    )

    var onSelectionChanged: ((GameEntry) -> Void)?
    var onCardActivated: (() -> Void)?
    var onGameOptionsAction: (() -> Void)?
    var onRescanAction: (() -> Void)?
    var onToggleSortAction: (() -> Void)?
    var onToggleViewAction: (() -> Void)?
    var onOpenSettingsAction: (() -> Void)?
    var onChooseFolderAction: (() -> Void)?
    var onQuitAction: (() -> Void)?
    var onConfirmQuitAction: (() -> Void)?
    var onCancelQuitAction: (() -> Void)?
    var onCancelLaunchAction: (() -> Void)?
    var onResumeActiveGameAction: (() -> Void)?
    var onQuitActiveGameAction: (() -> Void)?

    private var homeItemCount: Int {
        homeShelf.itemCount(allGamesTile: allGamesTile)
    }

    private var isAllGamesTileSelected: Bool {
        homeShelf.isAllGamesTileSelected(allGamesTile: allGamesTile)
    }

    private var isPaginated: Bool {
        homeShelf.isPaginated(allGamesTile: allGamesTile)
    }

    private var isControllerConnected: Bool {
        lastControllerStatus?.connected ?? false
    }

    var isModalOpen: Bool {
        heroStage.isModalOpen
    }

    var selectedGame: GameEntry? {
        isAllGamesOpen ? allGamesStage.selectedGame
            : (cards.indices.contains(selectedIndex) ? cards[selectedIndex].entry : nil)
    }

    var selectedGameIcon: NSImage? {
        isAllGamesOpen ? allGamesStage.selectedCard?.currentImage
            : (cards.indices.contains(selectedIndex) ? cards[selectedIndex].currentImage : nil)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Setup & Layout

    private func setupUI() {
        wantsLayer = true
        layer?.backgroundColor = Theme.background.cgColor
        layer?.masksToBounds = true
        layer?.insertSublayer(ambientBackground, at: 0)

        heroStage.install(in: self, scrollView: scrollController.scrollView, footerView: footerView)

        scrollController.scrollView.onScrollWheel = { [weak self] event in
            self?.handleScrollWheel(event)
        }
        statusBar.onOpenSettings = { [weak self] in self?.onOpenSettingsAction?() }
        addSubview(statusBar)
        activeGameBar.onResume = { [weak self] in self?.onResumeActiveGameAction?() }
        activeGameBar.onQuit = { [weak self] in self?.onQuitActiveGameAction?() }
        addSubview(activeGameBar)

        emptyStateView.onChooseFolder = { [weak self] in self?.onChooseFolderAction?() }
        emptyStateView.onOpenSettings = { [weak self] in self?.onOpenSettingsAction?() }
        emptyStateView.onRescan = { [weak self] in self?.onRescanAction?() }
        addSubview(emptyStateView)

        setupFooterAndHero()
        homeShelf.install(in: self, statusBar: statusBar, footerView: footerView)
        allGamesTransition.install(
            in: self,
            scrollView: scrollController.scrollView,
            belowView: statusBar,
            onStageSelectionChanged: { [weak self] entry in
                guard let self else { return }
                updateAmbientColor(for: allGamesStage.selectedCard?.currentAverageColor, animated: true)
                refreshStatusLabel()
                onSelectionChanged?(entry)
            },
            onCardActivated: { [weak self] in self?.onCardActivated?() },
            onActivateAllGames: { [weak self] in self?.enterAllGames(animated: true) },
            onGameOptions: { [weak self] in self?.onGameOptionsAction?() }
        )

        overlays.onCancelLaunch = { [weak self] in self?.onCancelLaunchAction?() }
        overlays.onConfirmQuit = { [weak self] in self?.onConfirmQuitAction?() }
        overlays.onCancelQuit = { [weak self] in self?.onCancelQuitAction?() }

        let activeBarCenterY = activeGameBar.centerYAnchor.constraint(equalTo: statusBar.centerYAnchor)
        activeBarCenterY.priority = .defaultHigh

        NSLayoutConstraint.activate([
            statusBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            statusBar.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -48),
            statusBar.topAnchor.constraint(equalTo: topAnchor),
            statusBar.heightAnchor.constraint(equalToConstant: 82),

            activeGameBar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 48),
            activeBarCenterY,
            activeGameBar.topAnchor.constraint(greaterThanOrEqualTo: safeAreaLayoutGuide.topAnchor, constant: 12),

            emptyStateView.centerXAnchor.constraint(equalTo: centerXAnchor),
            emptyStateView.centerYAnchor.constraint(equalTo: centerYAnchor),
            emptyStateView.widthAnchor.constraint(lessThanOrEqualToConstant: 900),

            footerView.leadingAnchor.constraint(equalTo: leadingAnchor),
            footerView.trailingAnchor.constraint(equalTo: trailingAnchor),
            footerView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        pageIndicatorVerticalConstraints = [
            pageIndicator.centerXAnchor.constraint(equalTo: scrollController.scrollTrack.centerXAnchor),
            pageIndicator.centerYAnchor.constraint(equalTo: scrollController.scrollView.centerYAnchor),
        ]
        NSLayoutConstraint.activate(pageIndicatorVerticalConstraints)

        rebuildFooter()
        refreshStatusLabel()
    }

    private func setupFooterAndHero() {
        heroStage.bindCallbacks(
            onPlay: { [weak self] in self?.handlePrimaryConfirm() },
            onOptions: { [weak self] in self?.onGameOptionsAction?() },
            onQuit: { [weak self] in self?.onQuitActiveGameAction?() },
            onOpenDescription: { [weak self] in
                guard let self else { return }
                heroStage.openDescriptionModal(
                    entry: selectedGame, isHero: !isAllGamesTileSelected, status: lastControllerStatus
                )
            },
            onOpenScreenshot: { [weak self] index in
                guard let self else { return }
                heroStage.openScreenshotLightbox(
                    at: index, isHero: !isAllGamesTileSelected, status: lastControllerStatus
                )
            },
            onNeedsAmbientFallback: { [weak self] animated in
                guard let self else { return }
                let avg = cards.indices.contains(selectedIndex) ? cards[selectedIndex].currentAverageColor : nil
                updateAmbientColor(for: avg, animated: animated)
            },
            onFooterNeedsRebuild: { [weak self] in self?.rebuildFooter() },
            selectedTitleID: { [weak self] in self?.selectedGame?.titleID.uppercased() },
            isHeroLayout: { [weak self] in !(self?.isAllGamesOpen ?? true) }
        )

        footerView.onToggleSort = { [weak self] in self?.onToggleSortAction?() }
        footerView.onToggleView = { [weak self] in self?.onToggleViewAction?() }
        footerView.onPrimaryConfirm = { [weak self] in self?.handlePrimaryConfirm() }
        footerView.onSecondaryBack = { [weak self] in _ = self?.handleSecondaryBack() }
        footerView.onCardActivated = { [weak self] in self?.onCardActivated?() }
        footerView.onGameOptions = { [weak self] in self?.onGameOptionsAction?() }
        footerView.onPageForward = { [weak self] in self?.pageSelection(1) }
        footerView.onSelectPage = { [weak self] page in self?.jumpToPage(page) }
        footerView.onQuit = { [weak self] in self?.onQuitAction?() }
        addSubview(footerView)

        pageIndicator.translatesAutoresizingMaskIntoConstraints = false
        pageIndicator.isHidden = true
        pageIndicator.onSelectPage = { [weak self] page in self?.jumpToPage(page) }
        addSubview(pageIndicator)

        overlays.install(in: self, statusBar: statusBar)
        heroStage.installModals(in: self)
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ambientBackground.frame = bounds
        CATransaction.commit()
        overlays.updateLayout(for: bounds.size)
        activeGameBar.updateLayout(for: bounds.size)
        if layoutGrid() {
            needsLayout = true
            super.layout()
        }
    }

    @discardableResult
    private func layoutGrid() -> Bool {
        homeShelf.layoutGrid(
            allGamesTile: allGamesTile,
            heroStage: heroStage,
            onAllGamesLabelAnchor: { [weak self] leadingX, centerY in
                self?.allGamesTransition.updateSideLabelAnchor(leadingX: leadingX, centerY: centerY)
            },
            onSelectionUpdated: { [weak self] in
                self?.updateSelection(animated: false)
            }
        )
    }

    // MARK: - Library & Metadata

    func setGames(
        _ games: [GameEntry], config: LauncherConfig, selectedKey: String?, sortMode: SortMode,
        gridLayout: GridLayout
    ) {
        if isSettingsFocused {
            setSettingsFocused(false)
        }
        self.sortMode = sortMode
        self.gridLayout = gridLayout.normalized()
        heroStage.setAllGamesPool(games)

        let activeKey = activeRunningGame.map { LauncherState.key(for: $0) }
        let homeGames = LauncherState.recentHomeGames(
            from: games, lastPlayed: lastPlayedTimestamps, activeKey: activeKey
        )
        let shouldShowAllGamesTile = games.count > LauncherState.homeShelfLimit
        let hadAllGamesTile = allGamesTile != nil
        let homeSelectedKey = isAllGamesTileSelected ? nil : selectedKey

        let outcome = homeShelf.syncCards(
            homeGames: homeGames,
            selectedKey: homeSelectedKey,
            layoutChanged: shouldShowAllGamesTile != hadAllGamesTile,
            useNeutralBorder: backgroundStyle.usesNeutralBorder,
            onSelect: { [weak self] card in
                guard let self, let idx = cards.firstIndex(where: { $0 === card }) else { return }
                if idx != selectedIndex {
                    applyNewSelection(idx)
                }
            },
            onActivate: { [weak self] in self?.onCardActivated?() },
            onOptions: { [weak self] in self?.onGameOptionsAction?() },
            onIconLoaded: { [weak self] card in
                guard let self, !isAllGamesOpen, cards.indices.contains(selectedIndex),
                      cards[selectedIndex] === card
                else { return }
                updateAmbientColor(for: card.currentAverageColor, animated: true)
            }
        )

        let tileChanged = allGamesTransition.updateGames(
            games,
            lastPlayed: lastPlayedTimestamps,
            selectedKey: selectedKey,
            sortMode: sortMode,
            gridLayout: self.gridLayout,
            useNeutralBorder: backgroundStyle.usesNeutralBorder,
            activeKey: activeKey,
            isActivePaused: isActiveGamePaused,
            shelfContainer: scrollController.gridContainer,
            onSelectTile: { [weak self] in
                guard let self else { return }
                let idx = cards.count
                if idx != selectedIndex {
                    applyNewSelection(idx)
                }
            },
            onActivateTile: { [weak self] in
                self?.enterAllGames(animated: true)
            }
        )
        if !shouldShowAllGamesTile, selectedIndex >= homeGames.count {
            selectedIndex = max(0, homeGames.count - 1)
        }

        if isAllGamesOpen, !shouldShowAllGamesTile {
            exitAllGames(animated: true, restoreFocusToAllGames: false)
        }

        switch homeShelf.applyOutcome(
            outcome,
            tileChanged: tileChanged,
            isAllGamesTileSelected: isAllGamesTileSelected,
            allGamesTile: allGamesTile
        ) {
        case let .unchanged(needsLayout):
            if needsLayout {
                layoutGrid()
            }
            rebuildFooter()
            refreshStatusLabel()
        case .reordered:
            layoutGrid()
            rebuildFooter()
            refreshStatusLabel()
            if !isAllGamesOpen, cards.indices.contains(selectedIndex) {
                updateAmbientColor(for: cards[selectedIndex].currentAverageColor, animated: true)
                onSelectionChanged?(cards[selectedIndex].entry)
                LauncherGridLayout.animateSortTransition(container: scrollController.gridContainer)
            }
        case .empty:
            emptyStateView.configure(
                config: config, glyphs: currentGlyphs, isControllerConnected: isControllerConnected
            )
            emptyStateView.isHidden = false
            scrollController.scrollView.isHidden = true
            scrollController.hideTrack()
            updateAmbientColor(for: nil, animated: false)
            rebuildFooter()
            refreshStatusLabel()
        case let .rebuilt(_, wasEmpty):
            emptyStateView.isHidden = true
            if !isAllGamesOpen {
                scrollController.scrollView.isHidden = false
            }
            layoutGrid()
            rebuildFooter()
            refreshStatusLabel()
            updateCardActiveBadges()
            if !isAllGamesOpen, cards.indices.contains(selectedIndex) {
                updateAmbientColor(for: cards[selectedIndex].currentAverageColor, animated: false)
            }
            if wasEmpty, !isAllGamesOpen {
                LauncherGridLayout.animateGridEntrance(cards: cards)
            }
        }
    }

    func setGridLayout(_ layout: GridLayout) {
        let normalized = layout.normalized()
        guard normalized != gridLayout else { return }
        gridLayout = normalized
        allGamesStage.setGridLayout(normalized)
        rebuildFooter()
        refreshStatusLabel()
        pulseStatusBadge()
    }

    func enterAllGames(animated: Bool) {
        guard !isAllGamesOpen, !isAllGamesTransitioning,
              allGamesTransition.allGames.count > LauncherState.homeShelfLimit
        else { return }
        if isSettingsFocused {
            setSettingsFocused(false)
        }
        heroStage.collapseDeepDive(cards: cards, selectedIndex: selectedIndex, animated: false)
        heroStage.backdropView.setVisible(false, image: nil, animated: animated)

        allGamesTransition.enter(
            animated: animated,
            context: AllGamesTransitionCoordinator.EnterContext(
                fromTile: isAllGamesTileSelected,
                homeViews: [scrollController.scrollView, heroStage.detailsView, allGamesTransition.sideLabelView, pageIndicator],
                allGamesStage: allGamesStage,
                onPrepare: { [weak self] in
                    guard let self else { return }
                    updateAmbientColor(for: allGamesStage.selectedCard?.currentAverageColor, animated: animated)
                    rebuildFooter()
                    refreshStatusLabel()
                },
                onComplete: {}
            )
        )
    }

    func exitAllGames(animated: Bool, restoreFocusToAllGames: Bool? = nil) {
        let shouldFocusAllGames = restoreFocusToAllGames ?? allGamesTransition.enteredFromTile
        allGamesTransition.exit(
            animated: animated,
            context: AllGamesTransitionCoordinator.ExitContext(
                homeViews: [scrollController.scrollView, heroStage.detailsView, allGamesTransition.sideLabelView],
                allGamesStage: allGamesStage,
                onPrepare: { [weak self] in
                    guard let self else { return }
                    if shouldFocusAllGames, allGamesTile != nil {
                        selectedIndex = cards.count
                    } else if selectedIndex >= cards.count {
                        selectedIndex = max(0, cards.count - 1)
                    }
                    scrollController.scrollView.isHidden = false
                    updateSelection(animated: false)
                    rebuildFooter()
                    refreshStatusLabel()
                    let avg = cards.indices.contains(selectedIndex) ? cards[selectedIndex].currentAverageColor : nil
                    updateAmbientColor(for: avg, animated: animated)
                },
                onComplete: {}
            )
        )
    }

    func setOnlineMetadataEnabled(_ enabled: Bool) {
        heroStage.onlineMetadataEnabled = enabled
        heroStage.resetActiveTitle()
        if !enabled {
            heroStage.collapseDeepDive(cards: cards, selectedIndex: selectedIndex, animated: false)
            rebuildFooter()
        }
        refreshHeroStage(animated: true)
    }

    func setHeroBackdropEnabled(_ enabled: Bool) {
        guard heroStage.backdropEnabled != enabled else { return }
        heroStage.backdropEnabled = enabled
        if !enabled, !isAllGamesTileSelected {
            if heroStage.awaitingInitialBackdrop {
                heroStage.awaitingInitialBackdrop = false
                let avgColor = cards.indices.contains(selectedIndex) ? cards[selectedIndex].currentAverageColor : nil
                updateAmbientColor(for: avgColor, animated: true)
            }
            heroStage.backdropView.setVisible(false, image: nil, animated: true)
        } else {
            refreshHeroStage(animated: true)
        }
    }

    func resolveInitialHeroBackdropIfNeeded() {
        guard heroStage.awaitingInitialBackdrop, !heroStage.hasActiveArtworkTask else { return }
        heroStage.awaitingInitialBackdrop = false
        let avgColor = cards.indices.contains(selectedIndex) ? cards[selectedIndex].currentAverageColor : nil
        updateAmbientColor(for: avgColor, animated: true)
    }

    func updateMetadata(_ metadata: [String: GameMetadata]) {
        heroStage.mergeMetadata(metadata, resetActive: false)
        refreshHeroStage(animated: true)
    }

    func applyRefreshedMetadata(_ metadata: [String: GameMetadata]) {
        heroStage.mergeMetadata(metadata, resetActive: true)
        refreshHeroStage(animated: true)
    }

    func updateLastPlayed(_ lastPlayed: [String: Double], playTime: [String: Double]? = nil) {
        lastPlayedTimestamps = lastPlayed
        heroStage.lastPlayedByKey = lastPlayed
        if let playTime {
            heroStage.playTimeByKey = playTime
        }
        refreshHeroStage(animated: false)
    }

    func clearMetadata() {
        heroStage.clearAll(cards: cards)
        refreshHeroStage(animated: false)
    }

    private func refreshHeroStage(animated: Bool) {
        allGamesTransition.setSideLabelVisible(!isAllGamesOpen && isAllGamesTileSelected, animated: animated)
        heroStage.refresh(
            isHero: !isAllGamesOpen,
            isAllGamesTileSelected: isAllGamesTileSelected,
            selectedGame: selectedGame, cards: cards, selectedIndex: selectedIndex, animated: animated
        )
    }

    // MARK: - Navigation & Scrolling

    func handlePrimaryConfirm() {
        guard !isModalOpen, !isAllGamesTransitioning else { return }
        if topBarNavigator.handleConfirm() {
            return
        }
        if isAllGamesOpen {
            onCardActivated?()
            return
        }
        if heroStage.handleExpandedConfirm(
            entry: selectedGame, isHero: !isAllGamesTileSelected, status: lastControllerStatus,
            onPlay: onCardActivated, onOptions: onGameOptionsAction, onQuit: onQuitActiveGameAction
        ) {
            return
        }
        if isAllGamesTileSelected {
            enterAllGames(animated: true)
            return
        }
        if cards.isEmpty {
            onChooseFolderAction?()
            return
        }
        onCardActivated?()
    }

    func handleSecondaryBack() -> Bool {
        if topBarNavigator.handleBack() {
            return true
        }
        if isAllGamesOpen {
            exitAllGames(animated: true)
            return true
        }
        return heroStage.handleSecondaryBack(cards: cards, selectedIndex: selectedIndex, isHero: !isAllGamesTileSelected)
    }

    func moveSelection(_ dir: NavDirection, isRepeat: Bool = false) {
        guard !isAllGamesTransitioning else { return }
        if isAllGamesOpen {
            if topBarNavigator.handleNavigation(dir, isRepeat: isRepeat) {
                return
            }
            if allGamesStage.navigate(dir) {
                SoundFX.play(.hover)
                Haptics.play(.tick)
            } else if dir == .up, !isRepeat {
                topBarNavigator.focusFromGridUp()
            } else if !isRepeat {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
            }
            return
        }
        if heroStage.handleModalNavigation(dir) {
            return
        }
        guard homeItemCount > 0 else { return }
        if topBarNavigator.handleNavigation(dir, isRepeat: isRepeat) {
            return
        }
        if !isAllGamesTileSelected, heroStage.isExpanded {
            heroStage.handleExpandedNavigation(dir, cards: cards, selectedIndex: selectedIndex)
            return
        }
        if dir == .down, !isAllGamesTileSelected {
            if heroStage.onlineMetadataEnabled {
                heroStage.expandDeepDive(cards: cards, selectedIndex: selectedIndex, animated: true)
                SoundFX.play(.hover); Haptics.play(.tick)
            } else if !isRepeat {
                if cards.indices.contains(selectedIndex) {
                    cards[selectedIndex].bump(.down)
                }
                SoundFX.play(.blocked)
                Haptics.play(.bump)
            }
            return
        }
        let next = homeShelf.nextIndex(for: dir, allGamesTile: allGamesTile)
        if dir == .up, next == selectedIndex, !isRepeat {
            topBarNavigator.focusFromGridUp()
            return
        }
        applyNewSelection(next, direction: dir, isRepeat: isRepeat)
    }

    func pageSelection(_ deltaPages: Int) {
        guard !isModalOpen, !isAllGamesTransitioning, deltaPages != 0 else { return }
        if isAllGamesOpen {
            if allGamesStage.page(deltaPages: deltaPages) {
                SoundFX.play(.hover)
                Haptics.play(.tick)
            } else {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
            }
            return
        }
        guard let next = homeShelf.pageTarget(deltaPages: deltaPages, allGamesTile: allGamesTile) else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        if next != selectedIndex {
            Haptics.play(.tick)
        }
        applyNewSelection(next, direction: deltaPages < 0 ? .up : .down)
    }

    private func jumpToPage(_ page: Int) {
        if isAllGamesOpen {
            allGamesStage.jumpToPage(page)
            SoundFX.play(.hover)
            Haptics.play(.tick)
            refreshStatusLabel()
            return
        }
        guard let next = homeShelf.jumpToPageTarget(page, allGamesTile: allGamesTile) else { return }
        SoundFX.play(.hover)
        Haptics.play(.tick)
        applyNewSelection(next)
    }

    private func handleScrollWheel(_ event: NSEvent) {
        guard !isModalOpen, !isAllGamesOpen,
              let next = homeShelf.shelfScrollStep(for: event, allGamesTile: allGamesTile)
        else { return }
        applyNewSelection(next, direction: next > selectedIndex ? .right : .left, isRepeat: true)
    }

    func selectGame(_ game: GameEntry) {
        guard let idx = homeShelf.index(for: game), idx != selectedIndex else { return }
        let previousIndex = selectedIndex
        selectedIndex = idx
        heroStage.lastNavDirection = idx > previousIndex ? 1 : -1
        updateSelection(animated: false, previousIndex: previousIndex)
        refreshStatusLabel()
        updateAmbientColor(for: cards[selectedIndex].currentAverageColor, animated: false)
        onSelectionChanged?(cards[selectedIndex].entry)
    }

    func playLaunchPressIn() {
        if isAllGamesOpen {
            allGamesStage.selectedCard?.pressIn()
        } else if isAllGamesTileSelected {
            allGamesTile?.pressIn()
        } else if cards.indices.contains(selectedIndex) {
            cards[selectedIndex].pressIn()
        }
    }

    func jumpToEdge(top: Bool) {
        guard !isModalOpen, !isAllGamesOpen else { return }
        guard let target = homeShelf.jumpToEdge(top: top, allGamesTile: allGamesTile) else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        applyNewSelection(target, direction: top ? .up : .down)
    }

    private func applyNewSelection(_ next: Int, direction: NavDirection? = nil, isRepeat: Bool = false) {
        guard next != selectedIndex else {
            if !isRepeat {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
                if let direction {
                    if isAllGamesTileSelected {
                        allGamesTile?.bump(direction)
                    } else if cards.indices.contains(selectedIndex) {
                        cards[selectedIndex].bump(direction)
                    }
                }
            }
            return
        }
        let previousIndex = selectedIndex
        selectedIndex = next
        if direction == .left {
            heroStage.lastNavDirection = -1
        } else if direction == .right {
            heroStage.lastNavDirection = 1
        } else {
            heroStage.lastNavDirection = next > previousIndex ? 1 : (next < previousIndex ? -1 : 0)
        }
        SoundFX.play(.hover)
        Haptics.play(.tick)
        updateSelection(animated: true, previousIndex: previousIndex)
        refreshStatusLabel()

        homeShelf.scheduleAmbientColor(isRepeat: isRepeat) { [weak self] color, animated in
            self?.updateAmbientColor(for: color, animated: animated)
        }
        if cards.indices.contains(selectedIndex) {
            onSelectionChanged?(cards[selectedIndex].entry)
        }
    }

    private func updateSelection(animated: Bool, previousIndex: Int? = nil) {
        homeShelf.updateSelectionVisuals(allGamesTile: allGamesTile, animated: animated, previousIndex: previousIndex)
        refreshHeroStage(animated: animated)
        if !isAllGamesTileSelected {
            heroStage.detailsView.setIsActiveGame(isActiveGameSelected)
        }
        rebuildFooter()
    }

    // MARK: - Chrome, Overlays & Status

    func setQuitPromptVisible(_ visible: Bool, title: String = "Quit nxLaunch?", confirmTitle: String = "Quit") {
        overlays.setQuitPromptVisible(
            visible, title: title, confirmTitle: confirmTitle,
            glyphs: currentGlyphs, isControllerConnected: isControllerConnected
        )
    }

    func setSwitchPromptVisible(runningGame: GameEntry?, nextGame: GameEntry?) {
        guard let runningGame, let nextGame else {
            overlays.setQuitPromptVisible(false)
            return
        }
        overlays.setQuitPromptVisible(
            true, title: "Quit \(runningGame.title) and launch \(nextGame.title)?",
            confirmTitle: "Switch Game", cancelTitle: "Cancel",
            glyphs: currentGlyphs, isControllerConnected: isControllerConnected
        )
    }

    func setActiveGameBar(_ game: GameEntry?, isPaused: Bool = false) {
        activeRunningGame = game
        isActiveGamePaused = isPaused
        activeGameBar.setActiveGame(game, icon: game.flatMap { homeShelf.icon(for: $0) }, isPaused: isPaused)
        updateCardActiveBadges()
        heroStage.detailsView.setIsActiveGame(isActiveGameSelected)
        if !isActiveGameSelected, case .actions(2) = heroStage.focusZone {
            heroStage.collapseDeepDive(cards: cards, selectedIndex: selectedIndex, animated: true)
        }
        rebuildFooter()
    }

    private func updateCardActiveBadges() {
        let activeKey = activeRunningGame.map { LauncherState.key(for: $0) }
        homeShelf.updateActiveBadges(activeKey: activeKey, isPaused: isActiveGamePaused)
        allGamesStage.updateActiveBadge(activeKey: activeKey, isPaused: isActiveGamePaused)
    }

    private var isActiveGameSelected: Bool {
        guard let activeRunningGame, let selectedGame else { return false }
        return LauncherState.key(for: activeRunningGame) == LauncherState.key(for: selectedGame)
    }

    func pulseStatusBadge() {
        footerView.pulseStatusBadge()
    }

    func updateControllerStatus(_ status: ControllerStatus, sortMode: SortMode, gridLayout: GridLayout) {
        self.sortMode = sortMode
        self.gridLayout = gridLayout.normalized()
        lastControllerStatus = status
        currentGlyphs = status.glyphs
        rebuildFooter()
        if !emptyStateView.isHidden {
            emptyStateView.updateHints(glyphs: currentGlyphs, isControllerConnected: isControllerConnected)
        }
        overlays.updateHints(glyphs: currentGlyphs, isControllerConnected: isControllerConnected)
        refreshStatusLabel()
    }

    func setBatteryDisplayMode(_ mode: BatteryDisplayMode) {
        statusBar.setBatteryDisplayMode(mode)
        footerView.setBatteryDisplayMode(mode, status: lastControllerStatus)
    }

    private func refreshStatusLabel() {
        if isAllGamesOpen {
            allGamesTransition.refreshStatusLabel(
                footerView: footerView,
                lastControllerStatus: lastControllerStatus
            )
            return
        }
        homeShelf.refreshStatusLabel(
            footerView: footerView,
            pageIndicator: pageIndicator,
            lastControllerStatus: lastControllerStatus,
            isAllGamesOpen: isAllGamesOpen,
            allGamesTile: allGamesTile
        )
    }

    func setLaunchingGame(_ game: GameEntry?) {
        let selectedCard: GameCardView? = game.flatMap { target in
            if isAllGamesOpen {
                return allGamesStage.selectedCard
            }
            return cards.first { LauncherState.key(for: $0.entry) == LauncherState.key(for: target) }
                ?? (cards.indices.contains(selectedIndex) ? cards[selectedIndex] : nil)
        }
        let stageView: NSView = isAllGamesOpen ? allGamesStage : scrollController.scrollView
        let chromeViews: [NSView] = [
            stageView, heroStage.detailsView, statusBar, activeGameBar, footerView, pageIndicator,
        ]
        overlays.setLaunchingGame(
            game,
            context: LauncherOverlayCoordinator.LaunchContext(
                selectedCard: selectedCard, backgroundStyle: backgroundStyle,
                glyphs: currentGlyphs, isControllerConnected: isControllerConnected, chromeViews: chromeViews
            ) { [weak self] in
                guard let self else { return }
                let activeCard = isAllGamesOpen
                    ? allGamesStage.selectedCard
                    : (cards.indices.contains(selectedIndex) ? cards[selectedIndex] : nil)
                activeCard?.restoreSelectionTransform(animated: true)
            }
        )
    }

    func fadeLaunchContentToBlack() {
        overlays.fadeLaunchContentToBlack()
    }

    func setScanning(_ scanning: Bool) {
        overlays.setScanning(scanning)
    }

    func showToast(_ message: String, symbol: String? = nil, style: ToastStyle = .info, duration: TimeInterval = 2.6) {
        overlays.showToast(message, symbol: symbol, style: style, duration: duration)
    }

    func setStatusMessage(_ msg: String?) {
        overlays.setStatusMessage(msg)
    }

    func setBackgroundStyle(_ style: LauncherBackgroundStyle, animated: Bool) {
        backgroundStyle = style
        homeShelf.setUseNeutralBorder(style.usesNeutralBorder, allGamesTile: allGamesTile, animated: animated)
        allGamesStage.setUseNeutralBorder(style.usesNeutralBorder, animated: animated)
        let avgColor: NSColor? = if isAllGamesOpen {
            allGamesStage.selectedCard?.currentAverageColor
        } else if cards.indices.contains(selectedIndex) {
            cards[selectedIndex].currentAverageColor
        } else {
            nil
        }
        updateAmbientColor(for: avgColor, animated: animated)
    }

    private func updateAmbientColor(for avgColor: NSColor?, animated: Bool) {
        let suppressed = heroStage.awaitingInitialBackdrop && !isAllGamesOpen && !isAllGamesTileSelected
            && heroStage.backdropEnabled
        ambientBackground.updateColor(
            style: backgroundStyle, averageColor: avgColor, suppressed: suppressed, animated: animated
        )
    }

    func releaseIconCaches() {
        homeShelf.releaseIconCaches()
        allGamesTile?.setCollageCyclingPaused(true)
        heroStage.releaseCaches(cards: cards)
        Task { await MetadataService.shared.releaseImageCaches() }
    }

    func reloadIconCaches() {
        homeShelf.reloadIconCaches()
        allGamesTile?.setCollageCyclingPaused(false)
        if cards.indices.contains(selectedIndex) {
            updateSelection(animated: false)
        } else {
            refreshHeroStage(animated: false)
        }
        layoutSubtreeIfNeeded()
    }

    func screensaverItems(state: LauncherState) -> [ScreensaverGameItem] {
        homeShelf.screensaverItems(state: state)
    }

    func pauseClock() {
        statusBar.pauseClock()
    }

    func resumeClock() {
        statusBar.resumeClock()
    }

    func clearSettingsFocus() {
        setSettingsFocused(false)
    }

    private func setSettingsFocused(_ focused: Bool) {
        guard isSettingsFocused != focused else { return }
        isSettingsFocused = focused
        statusBar.setSettingsFocused(focused)
        if isAllGamesOpen {
            allGamesStage.selectedCard?.setSelected(
                !focused, shelfLift: false, heroZoom: false, animated: true
            )
        } else if cards.indices.contains(selectedIndex) {
            cards[selectedIndex].setSelected(
                !focused, shelfLift: true, heroZoom: true, animated: true
            )
        } else if isAllGamesTileSelected {
            allGamesTile?.setSelected(!focused, animated: true)
        }
        rebuildFooter()
    }

    private func rebuildFooter() {
        footerView.rebuildHints(
            LauncherFooterView.HintContext(
                sortMode: sortMode,
                gridLayout: gridLayout,
                isHeroExpanded: heroStage.isExpanded,
                focusZone: heroStage.focusZone,
                isPaginated: isPaginated,
                hasGames: homeItemCount > 0,
                isSettingsFocused: isSettingsFocused,
                isActiveGameSelected: isActiveGameSelected,
                isAllGamesOpen: isAllGamesOpen,
                canOpenAllGames: canOpenAllGames,
                isAllGamesTileSelected: isAllGamesTileSelected,
                glyphs: currentGlyphs,
                isControllerConnected: isControllerConnected
            )
        )
        overlays.updateHints(glyphs: currentGlyphs, isControllerConnected: isControllerConnected)
    }
}
