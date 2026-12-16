import AppKit
import QuartzCore

enum HeroFocusZone {
    case actions(Int)
    case readMore
    case screenshots(Int)
}

@MainActor
final class HeroStageCoordinator {
    let backdropView = HeroBackdropView()
    let detailsView = HeroDetailsView()
    let screenshotLightbox = ScreenshotLightboxView()
    let descriptionModal = DescriptionModalView()

    var detailsLeadingConstraint: NSLayoutConstraint?
    var detailsTopConstraint: NSLayoutConstraint?
    var detailsConstraints: [NSLayoutConstraint] = []
    var detailsRestingTop: CGFloat = 260

    private(set) var isExpanded = false
    private(set) var focusZone: HeroFocusZone?
    private(set) var activeScreenshots: [NSImage] = []
    private var activeTotalScreenshotCount = 0
    private var activeTitleID: String?
    private var artworkTask: Task<Void, Never>?
    private var allGamesPool: [GameEntry] = []
    private var allGamesKeysSignature: [String] = []
    private var cachedAllGamesMosaic: NSImage?
    private var mosaicTask: Task<Void, Never>?
    private var cachedSquircleMosaic: NSImage?
    private var squircleTask: Task<Void, Never>?

    var metadataByTitleID: [String: GameMetadata] = [:]
    var lastPlayedByKey: [String: Double] = [:]
    var playTimeByKey: [String: Double] = [:]
    var onlineMetadataEnabled = true
    var backdropEnabled = true
    var awaitingInitialBackdrop = true
    var lastNavDirection: CGFloat = 0

    var isModalOpen: Bool {
        !screenshotLightbox.isHidden || !descriptionModal.isHidden
    }

    var hasActiveArtworkTask: Bool {
        artworkTask != nil
    }

    var onNeedsAmbientFallback: ((_ animated: Bool) -> Void)?
    var onFooterNeedsRebuild: (() -> Void)?

    func install(in host: NSView, scrollView: NSView, footerView: NSView) {
        backdropView.frame = host.bounds
        host.addSubview(backdropView)

        detailsView.isHidden = true
        detailsView.setContentHuggingPriority(.required, for: .vertical)
        host.addSubview(detailsView)

        let heroLeading = detailsView.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: 56)
        let heroTop = detailsView.topAnchor.constraint(equalTo: scrollView.topAnchor, constant: 260)
        let heroTrailing = detailsView.trailingAnchor.constraint(equalTo: host.trailingAnchor, constant: -48)
        let heroBottom = detailsView.bottomAnchor.constraint(lessThanOrEqualTo: footerView.topAnchor, constant: -20)
        heroBottom.priority = .defaultHigh
        detailsLeadingConstraint = heroLeading
        detailsTopConstraint = heroTop
        detailsConstraints = [heroLeading, heroTop, heroTrailing, heroBottom]
    }

    func installModals(in host: NSView) {
        for overlay in [descriptionModal, screenshotLightbox] {
            host.addSubview(overlay)
            NSLayoutConstraint.activate([
                overlay.leadingAnchor.constraint(equalTo: host.leadingAnchor),
                overlay.trailingAnchor.constraint(equalTo: host.trailingAnchor),
                overlay.topAnchor.constraint(equalTo: host.topAnchor),
                overlay.bottomAnchor.constraint(equalTo: host.bottomAnchor),
            ])
        }
    }

    func bindCallbacks(
        onPlay: @escaping () -> Void,
        onOptions: @escaping () -> Void,
        onQuit: @escaping () -> Void,
        onOpenDescription: @escaping () -> Void,
        onOpenScreenshot: @escaping (Int) -> Void,
        onNeedsAmbientFallback: @escaping (Bool) -> Void,
        onFooterNeedsRebuild: @escaping () -> Void,
        selectedTitleID: @escaping () -> String?,
        isHeroLayout: @escaping () -> Bool
    ) {
        detailsView.onPlay = onPlay
        detailsView.onOptions = onOptions
        detailsView.onQuit = onQuit
        detailsView.onOpenDescription = onOpenDescription
        detailsView.onOpenScreenshot = onOpenScreenshot
        self.onNeedsAmbientFallback = onNeedsAmbientFallback
        self.onFooterNeedsRebuild = onFooterNeedsRebuild
        currentSelectedTitleIDProvider = selectedTitleID
        isHeroLayoutProvider = isHeroLayout
        screenshotLightbox.onClose = { [weak self] in self?.closeScreenshotLightbox() }
        descriptionModal.onClose = { [weak self] in self?.closeDescriptionModal() }
    }

    deinit {
        artworkTask?.cancel()
        mosaicTask?.cancel()
        squircleTask?.cancel()
    }

    func cancelTasks() {
        artworkTask?.cancel()
        artworkTask = nil
        mosaicTask?.cancel()
        mosaicTask = nil
        squircleTask?.cancel()
        squircleTask = nil
    }

    func setAllGamesPool(_ games: [GameEntry]) {
        let nextSignature = games.map { LauncherState.key(for: $0) }
        allGamesPool = games
        if nextSignature != allGamesKeysSignature {
            allGamesKeysSignature = nextSignature
            cachedAllGamesMosaic = nil
            mosaicTask?.cancel()
            mosaicTask = nil
        }
        if games.count > LauncherState.homeShelfLimit {
            prewarmAllGamesMosaicIfNeeded()
        }
    }

    private func prewarmAllGamesMosaicIfNeeded(direction: CGFloat = 0) {
        if backdropEnabled {
            guard cachedAllGamesMosaic == nil, mosaicTask == nil, !allGamesPool.isEmpty else { return }
            let pool = allGamesPool
            mosaicTask = Task { @MainActor [weak self] in
                let mosaic = await AllGamesMosaicBuilder.build(from: pool)
                guard let self, !Task.isCancelled else { return }
                mosaicTask = nil
                cachedAllGamesMosaic = mosaic
                if let mosaic, backdropEnabled, isHeroLayoutProvider?() == true,
                   currentSelectedTitleIDProvider?() == nil
                {
                    backdropView.setVisible(true, image: mosaic, animated: true, direction: direction, useScrim: true)
                }
            }
        } else {
            guard cachedSquircleMosaic == nil, squircleTask == nil else { return }
            squircleTask = Task { @MainActor [weak self] in
                let pattern = await AllGamesMosaicBuilder.buildSquirclePattern()
                guard let self, !Task.isCancelled else { return }
                squircleTask = nil
                cachedSquircleMosaic = pattern
                if let pattern, !backdropEnabled, isHeroLayoutProvider?() == true,
                   currentSelectedTitleIDProvider?() == nil
                {
                    backdropView.setVisible(
                        true, image: pattern, animated: true, direction: direction, useScrim: false
                    )
                }
            }
        }
    }

    func resetActiveTitle() {
        activeTitleID = nil
    }

    func mergeMetadata(_ metadata: [String: GameMetadata], resetActive: Bool) {
        for (key, value) in metadata {
            metadataByTitleID[key.uppercased()] = value
        }
        if resetActive {
            activeTitleID = nil
        }
    }

    func clearAll(cards: [GameCardView]) {
        metadataByTitleID.removeAll()
        activeTitleID = nil
        detailsView.clearImages()
        backdropView.setVisible(false, image: nil, animated: false)
        collapseDeepDive(cards: cards, selectedIndex: 0, animated: false)
    }

    func releaseCaches(cards: [GameCardView]) {
        cancelTasks()
        activeTitleID = nil
        activeScreenshots = []
        activeTotalScreenshotCount = 0
        collapseDeepDive(cards: cards, selectedIndex: 0, animated: false)
        if !screenshotLightbox.isHidden {
            screenshotLightbox.dismiss()
        }
        if !descriptionModal.isHidden {
            descriptionModal.dismiss()
        }
        detailsView.clearImages()
        backdropView.setVisible(false, image: nil, animated: false)
    }

    func refresh(
        isHero: Bool,
        isAllGamesTileSelected: Bool = false,
        selectedGame: GameEntry?,
        cards: [GameCardView],
        selectedIndex: Int,
        animated: Bool
    ) {
        if isHero, isAllGamesTileSelected {
            if awaitingInitialBackdrop {
                awaitingInitialBackdrop = false
                onNeedsAmbientFallback?(animated)
            }
            artworkTask?.cancel()
            artworkTask = nil
            activeTitleID = nil
            activeScreenshots = []
            activeTotalScreenshotCount = 0
            collapseDeepDive(cards: cards, selectedIndex: selectedIndex, animated: false)
            NSLayoutConstraint.deactivate(detailsConstraints)
            detailsView.isHidden = true
            detailsView.clearImages()
            let navDir = lastNavDirection
            lastNavDirection = 0
            let targetImage = backdropEnabled ? cachedAllGamesMosaic : cachedSquircleMosaic
            if let image = targetImage {
                backdropView.setVisible(
                    true, image: image, animated: animated, direction: navDir, useScrim: backdropEnabled
                )
            } else {
                backdropView.setVisible(false, image: nil, animated: animated)
                prewarmAllGamesMosaicIfNeeded(direction: navDir)
            }
            return
        }
        guard isHero, let entry = selectedGame else {
            if !cards.isEmpty, !isHero, awaitingInitialBackdrop {
                awaitingInitialBackdrop = false
                onNeedsAmbientFallback?(animated)
            }
            cancelTasks()
            activeTitleID = nil
            activeScreenshots = []
            activeTotalScreenshotCount = 0
            collapseDeepDive(cards: cards, selectedIndex: selectedIndex, animated: false)
            NSLayoutConstraint.deactivate(detailsConstraints)
            detailsView.isHidden = true
            detailsView.clearImages()
            backdropView.setVisible(false, image: nil, animated: animated)
            return
        }
        detailsTopConstraint?.constant = detailsRestingTop
        NSLayoutConstraint.activate(detailsConstraints)

        let titleID = entry.titleID.uppercased()
        let meta = (onlineMetadataEnabled && !titleID.isEmpty) ? metadataByTitleID[titleID] : nil
        let fallbackSub: String? = onlineMetadataEnabled ? (titleID.isEmpty ? entry.bundleID : "Title ID \(titleID)") : nil
        let key = LauncherState.key(for: entry)
        let lastPlayedText = onlineMetadataEnabled ? LauncherState.formattedLastPlayed(timestamp: lastPlayedByKey[key]) : nil
        let playTimeText = onlineMetadataEnabled ? LauncherState.formattedPlayTime(seconds: playTimeByKey[key]) : nil
        let navDir = lastNavDirection
        lastNavDirection = 0
        detailsView.configure(
            title: entry.title,
            metadata: meta,
            fallbackSubtitle: fallbackSub,
            lastPlayedText: lastPlayedText,
            playTimeText: playTimeText,
            showActions: onlineMetadataEnabled,
            transitionDirection: animated ? navDir : 0
        )
        detailsView.isHidden = false

        guard !titleID.isEmpty else {
            if awaitingInitialBackdrop {
                awaitingInitialBackdrop = false
                onNeedsAmbientFallback?(animated)
            }
            cancelTasks()
            activeTitleID = nil
            activeScreenshots = []
            activeTotalScreenshotCount = 0
            collapseDeepDive(cards: cards, selectedIndex: selectedIndex, animated: false)
            detailsView.clearImages()
            backdropView.setVisible(false, image: nil, animated: animated)
            return
        }

        if awaitingInitialBackdrop, meta == nil {
            return
        }

        if activeTitleID == titleID, !backdropEnabled || backdropView.isBackdropVisibleAndLoaded {
            return
        }

        collapseDeepDive(cards: cards, selectedIndex: selectedIndex, animated: false)
        activeScreenshots = []
        activeTotalScreenshotCount = 0
        artworkTask?.cancel()
        let allowNet = onlineMetadataEnabled
        artworkTask = Task { [weak self] in
            let artwork: (banner: NSImage?, screenshots: [NSImage])
            if let cached = await MetadataService.shared.cachedArtwork(for: titleID) {
                artwork = cached
            } else {
                if animated {
                    try? await Task.sleep(nanoseconds: 35_000_000)
                }
                guard !Task.isCancelled else { return }
                artwork = await MetadataService.shared.loadArtwork(for: titleID, allowNetwork: allowNet)
            }
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self else { return }
                self.finishArtworkLoad(
                    artwork: artwork,
                    titleID: titleID,
                    meta: meta,
                    navDir: navDir
                )
            }
        }
    }

    var currentSelectedTitleIDProvider: (() -> String?)?
    var isHeroLayoutProvider: (() -> Bool)?

    private func finishArtworkLoad(
        artwork: (banner: NSImage?, screenshots: [NSImage]),
        titleID: String,
        meta: GameMetadata?,
        navDir: CGFloat
    ) {
        guard isHeroLayoutProvider?() == true,
              currentSelectedTitleIDProvider?() == titleID
        else { return }
        activeTitleID = titleID
        let visibleScreenshots = onlineMetadataEnabled ? artwork.screenshots : []
        activeScreenshots = visibleScreenshots
        let totalCount = onlineMetadataEnabled ? max(artwork.screenshots.count, meta?.screenshotURLs.count ?? 0) : 0
        activeTotalScreenshotCount = totalCount
        detailsView.setScreenshots(visibleScreenshots, totalCount: totalCount)
        detailsView.needsLayout = true
        detailsView.superview?.needsLayout = true
        let wasAwaitingInitial = awaitingInitialBackdrop
        awaitingInitialBackdrop = false
        let showBackdrop = backdropEnabled && artwork.banner != nil
        backdropView.setVisible(
            showBackdrop,
            image: showBackdrop ? artwork.banner : nil,
            animated: true,
            direction: navDir
        )
        if wasAwaitingInitial, !showBackdrop {
            onNeedsAmbientFallback?(true)
        }
    }

    func setFocusZone(_ zone: HeroFocusZone?) {
        focusZone = zone
        switch zone {
        case let .actions(idx):
            detailsView.setFocusedAction(idx)
            detailsView.setFocusedReadMore(false)
            detailsView.setFocusedScreenshot(nil)
        case .readMore:
            detailsView.setFocusedAction(nil)
            detailsView.setFocusedReadMore(true)
            detailsView.setFocusedScreenshot(nil)
        case let .screenshots(idx):
            detailsView.setFocusedAction(nil)
            detailsView.setFocusedReadMore(false)
            detailsView.setFocusedScreenshot(idx)
        case nil:
            detailsView.setFocusedAction(nil)
            detailsView.setFocusedReadMore(false)
            detailsView.setFocusedScreenshot(nil)
        }
        if isExpanded {
            onFooterNeedsRebuild?()
        }
    }

    func expandDeepDive(cards: [GameCardView], selectedIndex: Int, animated: Bool) {
        guard onlineMetadataEnabled, !isExpanded else { return }
        isExpanded = true
        setFocusZone(.actions(0))
        detailsTopConstraint?.constant = detailsRestingTop

        let apply = {
            for (i, card) in cards.enumerated() {
                card.alphaValue = (i == selectedIndex) ? 1.0 : 0.22
            }
        }
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.22
                ctx.allowsImplicitAnimation = true
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                apply()
            }
        } else {
            apply()
        }
        onFooterNeedsRebuild?()
    }

    func collapseDeepDive(cards: [GameCardView], selectedIndex _: Int, animated: Bool) {
        let hasDimmedCards = cards.contains { $0.alphaValue < 0.99 }
        guard isExpanded || focusZone != nil || hasDimmedCards else { return }
        isExpanded = false
        setFocusZone(nil)
        detailsTopConstraint?.constant = detailsRestingTop

        let apply = {
            for card in cards {
                card.alphaValue = 1.0
            }
        }
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.20
                ctx.allowsImplicitAnimation = true
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                apply()
            }
        } else {
            apply()
        }
        onFooterNeedsRebuild?()
    }

    func handleExpandedNavigation(_ dir: NavDirection, cards: [GameCardView], selectedIndex: Int) {
        switch (focusZone, dir) {
        case (.actions, .up), (nil, .up):
            collapseDeepDive(cards: cards, selectedIndex: selectedIndex, animated: true)
            SoundFX.play(.hover)
            Haptics.play(.tick)
        case let (.actions(idx), .left):
            if idx > 0 {
                setFocusZone(.actions(idx - 1))
                SoundFX.play(.hover)
                Haptics.play(.tick)
            } else {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
            }
        case let (.actions(idx), .right):
            let maxIdx = detailsView.isQuitButtonVisible ? 2 : 1
            if idx < maxIdx {
                setFocusZone(.actions(idx + 1))
                SoundFX.play(.hover)
                Haptics.play(.tick)
            } else {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
            }
        case (.actions, .down):
            if detailsView.hasReadMore {
                setFocusZone(.readMore)
                SoundFX.play(.hover)
                Haptics.play(.tick)
            } else if !activeScreenshots.isEmpty {
                setFocusZone(.screenshots(0))
                SoundFX.play(.hover)
                Haptics.play(.tick)
            } else {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
            }
        case (.readMore, .up):
            setFocusZone(.actions(0))
            SoundFX.play(.hover)
            Haptics.play(.tick)
        case (.readMore, .down):
            if !activeScreenshots.isEmpty {
                setFocusZone(.screenshots(0))
                SoundFX.play(.hover)
                Haptics.play(.tick)
            } else {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
            }
        case (.readMore, .left), (.readMore, .right):
            break
        case (.screenshots, .up):
            setFocusZone(detailsView.hasReadMore ? .readMore : .actions(0))
            SoundFX.play(.hover)
            Haptics.play(.tick)
        case (.screenshots, .left):
            stepFocusedScreenshot(-1)
        case (.screenshots, .right):
            stepFocusedScreenshot(1)
        case (.screenshots, .down), (nil, .left), (nil, .right), (nil, .down):
            break
        }
    }

    private func stepFocusedScreenshot(_ delta: Int) {
        guard !activeScreenshots.isEmpty else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        let current: Int = if case let .screenshots(idx) = focusZone {
            idx
        } else {
            0
        }
        let next = current + delta
        guard next >= 0, next < activeScreenshots.count else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        setFocusZone(.screenshots(next))
        SoundFX.play(.hover)
        Haptics.play(.tick)
    }

    func openDescriptionModal(entry: GameEntry?, isHero: Bool, status: ControllerStatus?) {
        guard let entry else { return }
        let titleID = entry.titleID.uppercased()
        guard let desc = metadataByTitleID[titleID]?.cleanDescription, !desc.isEmpty else { return }
        if isHero, isExpanded {
            setFocusZone(.readMore)
        }
        SoundFX.play(.expand)
        Haptics.play(.tick)
        descriptionModal.present(title: entry.title, description: desc, status: status)
    }

    func closeDescriptionModal() {
        SoundFX.play(.collapse)
        Haptics.play(.tick)
        descriptionModal.dismiss()
    }

    func openScreenshotLightbox(at index: Int, isHero: Bool, status: ControllerStatus?) {
        guard activeScreenshots.indices.contains(index) else { return }
        if isHero, isExpanded {
            setFocusZone(.screenshots(index))
        }
        SoundFX.play(.expand)
        Haptics.play(.tick)
        screenshotLightbox.present(
            ScreenshotLightboxView.PresentationRequest(
                images: activeScreenshots,
                totalCount: activeTotalScreenshotCount,
                index: index,
                titleID: activeTitleID ?? "",
                allowNetwork: onlineMetadataEnabled,
                status: status
            )
        )
    }

    func closeScreenshotLightbox() {
        SoundFX.play(.collapse)
        Haptics.play(.tick)
        screenshotLightbox.dismiss()
    }

    func handleExpandedConfirm(
        entry: GameEntry?,
        isHero: Bool,
        status: ControllerStatus?,
        onPlay: (() -> Void)?,
        onOptions: (() -> Void)?,
        onQuit: (() -> Void)? = nil
    ) -> Bool {
        guard isHero, isExpanded, let zone = focusZone else { return false }
        switch zone {
        case .actions(0): onPlay?()
        case .actions(1): onOptions?()
        case .actions(2): onQuit?()
        case .actions: break
        case .readMore: openDescriptionModal(entry: entry, isHero: isHero, status: status)
        case let .screenshots(idx):
            if activeScreenshots.indices.contains(idx) {
                openScreenshotLightbox(at: idx, isHero: isHero, status: status)
            }
        }
        return true
    }

    func handleSecondaryBack(cards: [GameCardView], selectedIndex: Int, isHero: Bool) -> Bool {
        if !screenshotLightbox.isHidden {
            closeScreenshotLightbox()
            return true
        }
        if !descriptionModal.isHidden {
            closeDescriptionModal()
            return true
        }
        if isHero, isExpanded {
            collapseDeepDive(cards: cards, selectedIndex: selectedIndex, animated: true)
            SoundFX.play(.collapse)
            Haptics.play(.tick)
            return true
        }
        return false
    }

    func handleModalNavigation(_ dir: NavDirection) -> Bool {
        if !screenshotLightbox.isHidden {
            if dir == .left {
                screenshotLightbox.step(-1)
            } else if dir == .right {
                screenshotLightbox.step(1)
            }
            return true
        }
        if !descriptionModal.isHidden {
            if dir == .up {
                descriptionModal.scrollBy(-64)
            } else if dir == .down {
                descriptionModal.scrollBy(64)
            }
            return true
        }
        return false
    }
}
