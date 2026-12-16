import AppKit
import QuartzCore

final class LauncherView: NSView {
    private let ambientBackground = LauncherAmbientBackground()
    private let heroStage = HeroStageCoordinator()
    private let statusBar = LauncherStatusBarView()
    private let activeGameBar = ActiveGameBarView()
    private let scrollController = LauncherScrollController()
    private let overlays = LauncherOverlayCoordinator()
    private let emptyStateView = LauncherEmptyStateView()
    private let footerView = LauncherFooterView()
    private let pageIndicator = PageIndicatorView()
    private var pageIndicatorVerticalConstraints: [NSLayoutConstraint] = []

    private var scrollLeadingConstraint: NSLayoutConstraint?
    private var scrollTrailingConstraint: NSLayoutConstraint?
    private var backgroundStyle: LauncherBackgroundStyle = .dynamic
    private var activeRunningGame: GameEntry?
    private var isActiveGamePaused = false
    private var cards: [GameCardView] = []
    private(set) var selectedIndex: Int = 0
    private var currentGlyphs = ControllerGlyphs()
    private var lastControllerStatus: ControllerStatus?
    private var sortMode: SortMode = .recent
    private var gridLayout: GridLayout = .compact

    private var lastGridSize: CGSize = .zero
    private var lastGridCardCount: Int = -1
    private var lastGridLayout: GridLayout?
    private var heroSidePad: CGFloat = LauncherGridLayout.heroPadX
    private var heroItemGap: CGFloat = 76
    private var ambientDebounceTask: Task<Void, Never>?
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

    private var columns: Int {
        gridLayout.columns
    }

    private var visibleRows: Int {
        gridLayout.visibleRows
    }

    private var isPaginated: Bool {
        cards.count > columns * visibleRows
    }

    private var isControllerConnected: Bool {
        lastControllerStatus?.connected ?? false
    }

    var isModalOpen: Bool {
        heroStage.isModalOpen
    }

    var selectedGame: GameEntry? {
        cards.indices.contains(selectedIndex) ? cards[selectedIndex].entry : nil
    }

    var selectedGameIcon: NSImage? {
        cards.indices.contains(selectedIndex) ? cards[selectedIndex].currentImage : nil
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
    }

    deinit {
        ambientDebounceTask?.cancel()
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

        heroStage.backdropView.frame = bounds
        addSubview(heroStage.backdropView)

        scrollController.scrollView.onScrollWheel = { [weak self] event in
            self?.handleScrollWheel(event)
        }
        addSubview(scrollController.scrollView)
        statusBar.onOpenSettings = { [weak self] in self?.onOpenSettingsAction?() }
        addSubview(statusBar)
        activeGameBar.onResume = { [weak self] in self?.onResumeActiveGameAction?() }
        activeGameBar.onQuit = { [weak self] in self?.onQuitActiveGameAction?() }
        addSubview(activeGameBar)
        addSubview(scrollController.scrollTrack)

        emptyStateView.onChooseFolder = { [weak self] in self?.onChooseFolderAction?() }
        emptyStateView.onOpenSettings = { [weak self] in self?.onOpenSettingsAction?() }
        emptyStateView.onRescan = { [weak self] in self?.onRescanAction?() }
        addSubview(emptyStateView)

        setupFooterAndHero()

        overlays.onCancelLaunch = { [weak self] in self?.onCancelLaunchAction?() }
        overlays.onConfirmQuit = { [weak self] in self?.onConfirmQuitAction?() }
        overlays.onCancelQuit = { [weak self] in self?.onCancelQuitAction?() }

        let scrollLeading = scrollController.scrollView.leadingAnchor.constraint(
            equalTo: leadingAnchor, constant: gridLayout.isShelf ? 0 : 20
        )
        let scrollTrailing = scrollController.scrollView.trailingAnchor.constraint(
            equalTo: trailingAnchor, constant: gridLayout.isShelf ? 0 : -20
        )
        scrollLeadingConstraint = scrollLeading
        scrollTrailingConstraint = scrollTrailing

        let heroLeading = heroStage.detailsView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 56)
        let heroTop = heroStage.detailsView.topAnchor.constraint(
            equalTo: scrollController.scrollView.topAnchor, constant: 260
        )
        let heroTrailing = heroStage.detailsView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -48)
        let heroBottom = heroStage.detailsView.bottomAnchor.constraint(
            lessThanOrEqualTo: footerView.topAnchor, constant: -20
        )
        heroBottom.priority = .defaultHigh
        heroStage.detailsLeadingConstraint = heroLeading
        heroStage.detailsTopConstraint = heroTop
        heroStage.detailsConstraints = [heroLeading, heroTop, heroTrailing, heroBottom]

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

            scrollLeading,
            scrollTrailing,
            scrollController.scrollView.topAnchor.constraint(equalTo: statusBar.bottomAnchor, constant: -28),
            scrollController.scrollView.bottomAnchor.constraint(equalTo: footerView.topAnchor, constant: -14),

            scrollController.scrollTrack.leadingAnchor.constraint(equalTo: trailingAnchor, constant: -34),
            scrollController.scrollTrack.widthAnchor.constraint(equalToConstant: 3),
            scrollController.scrollTrack.topAnchor.constraint(
                equalTo: scrollController.scrollView.topAnchor, constant: LauncherGridLayout.gridPadY
            ),
            scrollController.scrollTrack.bottomAnchor.constraint(
                equalTo: scrollController.scrollView.bottomAnchor, constant: -LauncherGridLayout.gridPadY
            ),

            emptyStateView.centerXAnchor.constraint(equalTo: centerXAnchor),
            emptyStateView.centerYAnchor.constraint(equalTo: centerYAnchor),
            emptyStateView.widthAnchor.constraint(lessThanOrEqualToConstant: 900),

            footerView.leadingAnchor.constraint(equalTo: leadingAnchor),
            footerView.trailingAnchor.constraint(equalTo: trailingAnchor),
            footerView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        for overlay in [heroStage.descriptionModal, heroStage.screenshotLightbox] {
            NSLayoutConstraint.activate([
                overlay.leadingAnchor.constraint(equalTo: leadingAnchor),
                overlay.trailingAnchor.constraint(equalTo: trailingAnchor),
                overlay.topAnchor.constraint(equalTo: topAnchor),
                overlay.bottomAnchor.constraint(equalTo: bottomAnchor),
            ])
        }

        pageIndicatorVerticalConstraints = [
            pageIndicator.centerXAnchor.constraint(equalTo: scrollController.scrollTrack.centerXAnchor),
            pageIndicator.centerYAnchor.constraint(equalTo: scrollController.scrollView.centerYAnchor),
        ]
        NSLayoutConstraint.activate(pageIndicatorVerticalConstraints)

        rebuildFooter()
        refreshStatusLabel()
    }

    private func setupFooterAndHero() {
        heroStage.detailsView.isHidden = true
        heroStage.detailsView.setContentHuggingPriority(.required, for: .vertical)
        heroStage.detailsView.onPlay = { [weak self] in self?.onCardActivated?() }
        heroStage.detailsView.onOptions = { [weak self] in self?.onGameOptionsAction?() }
        heroStage.detailsView.onQuit = { [weak self] in self?.onQuitActiveGameAction?() }
        heroStage.detailsView.onOpenDescription = { [weak self] in
            guard let self else { return }
            heroStage.openDescriptionModal(
                entry: selectedGame, isHero: gridLayout.isHero, status: lastControllerStatus
            )
        }
        heroStage.detailsView.onOpenScreenshot = { [weak self] index in
            guard let self else { return }
            heroStage.openScreenshotLightbox(
                at: index, isHero: gridLayout.isHero, status: lastControllerStatus
            )
        }
        heroStage.onNeedsAmbientFallback = { [weak self] animated in
            guard let self else { return }
            let avg = cards.indices.contains(selectedIndex) ? cards[selectedIndex].currentAverageColor : nil
            updateAmbientColor(for: avg, animated: animated)
        }
        heroStage.onFooterNeedsRebuild = { [weak self] in self?.rebuildFooter() }
        heroStage.currentSelectedTitleIDProvider = { [weak self] in self?.selectedGame?.titleID.uppercased() }
        heroStage.isHeroLayoutProvider = { [weak self] in self?.gridLayout.isHero ?? false }
        addSubview(heroStage.detailsView)

        heroStage.screenshotLightbox.onClose = { [weak self] in self?.heroStage.closeScreenshotLightbox() }
        heroStage.descriptionModal.onClose = { [weak self] in self?.heroStage.closeDescriptionModal() }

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
        addSubview(heroStage.descriptionModal)
        addSubview(heroStage.screenshotLightbox)
    }

    private func updateScrollViewInsets() {
        let inset: CGFloat = gridLayout.isShelf ? 0 : 20
        var changed = false
        if scrollLeadingConstraint?.constant != inset {
            scrollLeadingConstraint?.constant = inset
            changed = true
        }
        if scrollTrailingConstraint?.constant != -inset {
            scrollTrailingConstraint?.constant = -inset
            changed = true
        }
        if changed {
            layoutSubtreeIfNeeded()
        }
    }

    override func layout() {
        updateScrollViewInsets()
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
        guard !cards.isEmpty else { return false }
        updateScrollViewInsets()
        let area = scrollController.scrollView.bounds.size
        guard area.width > 100, area.height > 100,
              area != lastGridSize || cards.count != lastGridCardCount || gridLayout != lastGridLayout
        else { return false }

        lastGridSize = area
        lastGridCardCount = cards.count
        lastGridLayout = gridLayout

        let metrics = LauncherGridLayout.computeMetrics(
            area: area, cardCount: cards.count, gridLayout: gridLayout, isPaginated: isPaginated
        )
        heroSidePad = metrics.heroSidePad
        heroItemGap = metrics.heroItemGap
        if let leadingX = metrics.heroDetailsLeadingX, let restingTop = metrics.heroDetailsRestingTop {
            heroStage.detailsRestingTop = restingTop
            heroStage.detailsLeadingConstraint?.constant = leadingX
            heroStage.detailsTopConstraint?.constant = restingTop
            NSLayoutConstraint.activate(heroStage.detailsConstraints)
        }

        scrollController.gridContainer.frame = NSRect(origin: .zero, size: metrics.containerSize)
        for (i, card) in cards.enumerated() where metrics.cardFrames.indices.contains(i) {
            card.frame = metrics.cardFrames[i]
        }
        updateSelection(animated: false)
        return true
    }

    // MARK: - Library & Metadata

    func setGames(
        _ games: [GameEntry], config: LauncherConfig, selectedKey: String?, sortMode: SortMode,
        gridLayout: GridLayout
    ) {
        if isSettingsFocused {
            setSettingsFocused(false)
        }
        let layoutChanged = self.gridLayout != gridLayout
        let outcome = LauncherCardSync.sync(
            LauncherCardSync.Request(
                games: games,
                existingCards: cards,
                currentSelectedIndex: selectedIndex,
                selectedKey: selectedKey,
                layoutChanged: layoutChanged,
                useNeutralBorder: backgroundStyle.usesNeutralBorder,
                container: scrollController.gridContainer,
                callbacks: LauncherCardSync.Callbacks(
                    onSelect: { [weak self] card in
                        guard let self, let idx = cards.firstIndex(where: { $0 === card }) else { return }
                        if idx != selectedIndex {
                            applyNewSelection(idx)
                        }
                    },
                    onActivate: { [weak self] in self?.onCardActivated?() },
                    onOptions: { [weak self] in self?.onGameOptionsAction?() },
                    onIconLoaded: { [weak self] card in
                        guard let self, cards.indices.contains(selectedIndex), cards[selectedIndex] === card
                        else { return }
                        updateAmbientColor(for: card.currentAverageColor, animated: true)
                    }
                )
            )
        )
        self.sortMode = sortMode
        self.gridLayout = gridLayout

        switch outcome {
        case let .unchanged(changed):
            if changed {
                layoutGrid()
            }
            rebuildFooter()
            refreshStatusLabel()
        case let .reordered(reorderedCards, nextIndex):
            cards = reorderedCards
            selectedIndex = nextIndex
            lastGridCardCount = -1
            layoutGrid()
            rebuildFooter()
            refreshStatusLabel()
            updateAmbientColor(for: cards[selectedIndex].currentAverageColor, animated: true)
            onSelectionChanged?(cards[selectedIndex].entry)
            LauncherGridLayout.animateSortTransition(container: scrollController.gridContainer)
        case let .rebuilt(nextCards, nextIndex, wasEmpty):
            cards = nextCards
            selectedIndex = nextIndex
            lastGridSize = .zero
            if nextCards.isEmpty {
                emptyStateView.configure(
                    config: config, glyphs: currentGlyphs, isControllerConnected: isControllerConnected
                )
                emptyStateView.isHidden = false
                scrollController.scrollView.isHidden = true
                scrollController.hideTrack()
                updateAmbientColor(for: nil, animated: false)
                rebuildFooter()
                refreshStatusLabel()
                return
            }
            if wasEmpty, !gridLayout.isHero {
                heroStage.awaitingInitialBackdrop = false
            }
            emptyStateView.isHidden = true
            scrollController.scrollView.isHidden = false
            layoutGrid()
            rebuildFooter()
            refreshStatusLabel()
            updateCardActiveBadges()
            updateAmbientColor(for: cards[selectedIndex].currentAverageColor, animated: false)
            if wasEmpty {
                LauncherGridLayout.animateGridEntrance(cards: cards)
            }
        }
    }

    func setGridLayout(_ layout: GridLayout) {
        guard layout != gridLayout else { return }
        if isSettingsFocused {
            setSettingsFocused(false)
        }
        gridLayout = layout
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.22
            ctx.allowsImplicitAnimation = true
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            layoutGrid()
        }
        rebuildFooter()
        refreshStatusLabel()
        pulseStatusBadge()
        refreshHeroStage(animated: true)
    }

    func setOnlineMetadataEnabled(_ enabled: Bool) {
        heroStage.onlineMetadataEnabled = enabled
        refreshHeroStage(animated: true)
    }

    func setHeroBackdropEnabled(_ enabled: Bool) {
        guard heroStage.backdropEnabled != enabled else { return }
        heroStage.backdropEnabled = enabled
        if !enabled {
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
        for (key, value) in metadata {
            heroStage.metadataByTitleID[key.uppercased()] = value
        }
        refreshHeroStage(animated: true)
    }

    func applyRefreshedMetadata(_ metadata: [String: GameMetadata]) {
        for (key, value) in metadata {
            heroStage.metadataByTitleID[key.uppercased()] = value
        }
        heroStage.resetActiveTitle()
        refreshHeroStage(animated: true)
    }

    func updateLastPlayed(_ lastPlayed: [String: Double], playTime: [String: Double]? = nil) {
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
        heroStage.refresh(
            isHero: gridLayout.isHero,
            selectedGame: selectedGame,
            cards: cards,
            selectedIndex: selectedIndex,
            animated: animated
        )
    }

    // MARK: - Navigation & Scrolling

    func handlePrimaryConfirm() {
        guard !isModalOpen else { return }
        if heroStage.handleExpandedConfirm(
            entry: selectedGame,
            isHero: gridLayout.isHero,
            status: lastControllerStatus,
            onPlay: onCardActivated,
            onOptions: onGameOptionsAction,
            onQuit: onQuitActiveGameAction
        ) {
            return
        }
        if topBarNavigator.handleConfirm() {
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
        return heroStage.handleSecondaryBack(cards: cards, selectedIndex: selectedIndex, isHero: gridLayout.isHero)
    }

    func moveSelection(_ dir: NavDirection, isRepeat: Bool = false) {
        if heroStage.handleModalNavigation(dir) {
            return
        }
        guard !cards.isEmpty else { return }
        if topBarNavigator.handleNavigation(dir, isRepeat: isRepeat) {
            return
        }
        if gridLayout.isHero, heroStage.isExpanded {
            heroStage.handleExpandedNavigation(dir, cards: cards, selectedIndex: selectedIndex)
            return
        }
        if gridLayout.isShelf, dir == .down, gridLayout.isHero {
            heroStage.expandDeepDive(cards: cards, selectedIndex: selectedIndex, animated: true)
            SoundFX.play(.hover)
            Haptics.play(.tick)
            return
        }
        let next = LauncherGridLayout.nextIndex(
            for: dir, selectedIndex: selectedIndex, count: cards.count, gridLayout: gridLayout
        )
        if dir == .up, next == selectedIndex, !isRepeat {
            topBarNavigator.focusFromGridUp()
            return
        }
        applyNewSelection(next, direction: dir, isRepeat: isRepeat)
    }

    func pageSelection(_ deltaPages: Int) {
        guard !isModalOpen, deltaPages != 0 else { return }
        guard !cards.isEmpty else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        let pageSize = columns * visibleRows
        let next = max(0, min(cards.count - 1, selectedIndex + deltaPages * pageSize))
        if next != selectedIndex {
            Haptics.play(.tick)
        }
        applyNewSelection(next, direction: deltaPages < 0 ? .up : .down)
    }

    private func jumpToPage(_ page: Int) {
        guard !cards.isEmpty else { return }
        let pageSize = max(1, columns * visibleRows)
        let next = max(0, min(cards.count - 1, page * pageSize))
        if next != selectedIndex {
            SoundFX.play(.hover)
            Haptics.play(.tick)
            applyNewSelection(next)
        }
    }

    private func handleScrollWheel(_ event: NSEvent) {
        guard !isModalOpen, !cards.isEmpty else { return }
        if gridLayout.isShelf {
            let step = scrollController.shelfScrollStep(for: event)
            guard step != 0 else { return }
            let next = max(0, min(cards.count - 1, selectedIndex + step))
            guard next != selectedIndex else { return }
            applyNewSelection(next, direction: step > 0 ? .right : .left, isRepeat: true)
            return
        }
        let selectedMinY = cards.indices.contains(selectedIndex) ? cards[selectedIndex].frame.minY : 0
        let totalPages = Int(ceil(Double(cards.count) / Double(max(1, columns * visibleRows))))
        scrollController.handleScrollWheel(
            event, isShelf: false, selectedMinY: selectedMinY, totalPages: totalPages
        )
    }

    func selectGame(_ game: GameEntry) {
        let key = LauncherState.key(for: game)
        guard let idx = cards.firstIndex(where: { LauncherState.key(for: $0.entry) == key }),
              idx != selectedIndex
        else { return }
        let previousIndex = selectedIndex
        selectedIndex = idx
        heroStage.lastNavDirection = idx > previousIndex ? 1 : -1
        updateSelection(animated: false, previousIndex: previousIndex)
        refreshStatusLabel()
        updateAmbientColor(for: cards[selectedIndex].currentAverageColor, animated: false)
        onSelectionChanged?(cards[selectedIndex].entry)
    }

    func playLaunchPressIn() {
        guard cards.indices.contains(selectedIndex) else { return }
        cards[selectedIndex].pressIn()
    }

    func jumpToEdge(top: Bool) {
        guard !isModalOpen else { return }
        guard !cards.isEmpty else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        applyNewSelection(top ? 0 : cards.count - 1, direction: top ? .up : .down)
    }

    private func applyNewSelection(_ next: Int, direction: NavDirection? = nil, isRepeat: Bool = false) {
        guard next != selectedIndex else {
            if !isRepeat {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
                if let direction, cards.indices.contains(selectedIndex) {
                    cards[selectedIndex].bump(direction)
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

        ambientDebounceTask?.cancel()
        if isRepeat {
            ambientDebounceTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 95_000_000)
                guard let self, !Task.isCancelled, cards.indices.contains(selectedIndex) else { return }
                updateAmbientColor(for: cards[selectedIndex].currentAverageColor, animated: true)
            }
        } else {
            updateAmbientColor(for: cards[selectedIndex].currentAverageColor, animated: true)
        }
        onSelectionChanged?(cards[selectedIndex].entry)
    }

    private func updateSelection(animated: Bool, previousIndex: Int? = nil) {
        if let prev = previousIndex {
            if cards.indices.contains(prev), prev != selectedIndex {
                cards[prev].setSelected(false, shelfLift: gridLayout.isShelf, heroZoom: gridLayout.isHero, animated: animated)
            }
            if cards.indices.contains(selectedIndex) {
                cards[selectedIndex].setSelected(true, shelfLift: gridLayout.isShelf, heroZoom: gridLayout.isHero, animated: animated)
            }
        } else {
            for (i, card) in cards.enumerated() {
                card.setSelected(i == selectedIndex, shelfLift: gridLayout.isShelf, heroZoom: gridLayout.isHero, animated: animated)
            }
        }
        scrollController.scrollToSelection(
            LauncherScrollController.SelectionScrollContext(
                selectedIndex: selectedIndex,
                cardFrames: cards.map(\.frame),
                gridLayout: gridLayout,
                heroSidePad: heroSidePad,
                heroItemGap: heroItemGap,
                isPaginated: isPaginated,
                animated: animated
            )
        )
        refreshHeroStage(animated: animated)
        heroStage.detailsView.setIsActiveGame(isActiveGameSelected)
        rebuildFooter()
    }

    // MARK: - Chrome, Overlays & Status

    func setQuitPromptVisible(_ visible: Bool, title: String = "Quit nxLaunch?", confirmTitle: String = "Quit") {
        overlays.setQuitPromptVisible(
            visible,
            title: title,
            confirmTitle: confirmTitle,
            glyphs: currentGlyphs,
            isControllerConnected: isControllerConnected
        )
    }

    func setSwitchPromptVisible(runningGame: GameEntry?, nextGame: GameEntry?) {
        if let runningGame, let nextGame {
            overlays.setQuitPromptVisible(
                true,
                title: "Quit \(runningGame.title) and launch \(nextGame.title)?",
                confirmTitle: "Switch Game",
                cancelTitle: "Cancel",
                glyphs: currentGlyphs,
                isControllerConnected: isControllerConnected
            )
        } else {
            overlays.setQuitPromptVisible(false)
        }
    }

    func setActiveGameBar(_ game: GameEntry?, isPaused: Bool = false) {
        activeRunningGame = game
        isActiveGamePaused = isPaused
        let icon: NSImage? = game.flatMap { target in
            let key = LauncherState.key(for: target)
            return cards.first { LauncherState.key(for: $0.entry) == key }?.currentImage
        }
        activeGameBar.setActiveGame(game, icon: icon, isPaused: isPaused)
        updateCardActiveBadges()
        heroStage.detailsView.setIsActiveGame(isActiveGameSelected)
        if !isActiveGameSelected, case .actions(2) = heroStage.focusZone {
            heroStage.collapseDeepDive(cards: cards, selectedIndex: selectedIndex, animated: true)
        }
        rebuildFooter()
    }

    private func updateCardActiveBadges() {
        let activeKey = activeRunningGame.map { LauncherState.key(for: $0) }
        for card in cards {
            let isRunning = activeKey != nil && LauncherState.key(for: card.entry) == activeKey
            card.setActiveBadge(running: isRunning, paused: isActiveGamePaused)
        }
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
        self.gridLayout = gridLayout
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
        footerView.refreshInputStatus(status: lastControllerStatus)

        guard isPaginated else {
            pageIndicator.isHidden = true
            footerView.setPageStatus(currentPage: 0, totalPages: nil)
            return
        }
        let pageSize = columns * visibleRows
        let zeroBasedPage = selectedIndex / pageSize
        let currentPage = zeroBasedPage + 1
        let totalPages = Int(ceil(Double(cards.count) / Double(pageSize)))
        if gridLayout.isShelf {
            pageIndicator.isHidden = true
            footerView.setPageStatus(currentPage: currentPage, totalPages: totalPages, showDots: true)
        } else if totalPages <= 8 {
            NSLayoutConstraint.activate(pageIndicatorVerticalConstraints)
            pageIndicator.update(currentPage: zeroBasedPage, totalPages: totalPages, axis: .vertical)
            footerView.setPageStatus(currentPage: 0, totalPages: nil)
        } else {
            pageIndicator.isHidden = true
            footerView.setPageStatus(currentPage: currentPage, totalPages: totalPages)
        }
    }

    func setLaunchingGame(_ game: GameEntry?) {
        let selectedCard = game.flatMap { target in
            cards.first { LauncherState.key(for: $0.entry) == LauncherState.key(for: target) }
                ?? (cards.indices.contains(selectedIndex) ? cards[selectedIndex] : nil)
        }
        let chromeViews: [NSView] = [
            scrollController.scrollView, heroStage.detailsView, statusBar, activeGameBar, footerView, pageIndicator,
        ]
        overlays.setLaunchingGame(
            game,
            context: LauncherOverlayCoordinator.LaunchContext(
                selectedCard: selectedCard,
                backgroundStyle: backgroundStyle,
                glyphs: currentGlyphs,
                isControllerConnected: isControllerConnected,
                chromeViews: chromeViews
            ) { [weak self] in
                guard let self else { return }
                if cards.indices.contains(selectedIndex) {
                    cards[selectedIndex].restoreSelectionTransform(animated: true)
                }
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
        cards.forEach { $0.setUseNeutralBorder(style.usesNeutralBorder, animated: animated) }
        let avgColor = cards.indices.contains(selectedIndex) ? cards[selectedIndex].currentAverageColor : nil
        updateAmbientColor(for: avgColor, animated: animated)
    }

    private func updateAmbientColor(for avgColor: NSColor?, animated: Bool) {
        let suppressed = heroStage.awaitingInitialBackdrop && gridLayout.isHero && heroStage.backdropEnabled
        ambientBackground.updateColor(
            style: backgroundStyle, averageColor: avgColor, suppressed: suppressed, animated: animated
        )
    }

    func releaseIconCaches() {
        cards.forEach { $0.releaseIcon() }
        heroStage.releaseCaches(cards: cards)
        Task { await MetadataService.shared.releaseImageCaches() }
    }

    func reloadIconCaches() {
        cards.forEach { $0.loadIcon() }
        if cards.indices.contains(selectedIndex) {
            updateSelection(animated: false)
        } else {
            refreshHeroStage(animated: false)
        }
        layoutSubtreeIfNeeded()
    }

    func screensaverItems(state: LauncherState) -> [ScreensaverGameItem] {
        cards.map {
            ScreensaverGameItem(
                entry: $0.entry, icon: $0.currentImage, accentColor: $0.currentAccentColorIfLoaded,
                playTimeSeconds: state.playTimeSeconds[LauncherState.key(for: $0.entry)]
            )
        }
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
        if cards.indices.contains(selectedIndex) {
            cards[selectedIndex].setSelected(
                !focused, shelfLift: gridLayout.isShelf, heroZoom: gridLayout.isHero, animated: true
            )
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
                hasGames: !cards.isEmpty,
                isSettingsFocused: isSettingsFocused,
                isActiveGameSelected: isActiveGameSelected,
                glyphs: currentGlyphs,
                isControllerConnected: isControllerConnected
            )
        )
        overlays.updateHints(glyphs: currentGlyphs, isControllerConnected: isControllerConnected)
    }
}
