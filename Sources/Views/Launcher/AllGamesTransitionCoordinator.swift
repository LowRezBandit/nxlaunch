import AppKit
import QuartzCore

/// Coordinates the All Games stage, 13th-slot tile, and horizontal push/fade transition.
@MainActor
final class AllGamesTransitionCoordinator {
    let stage = AllGamesStageView()
    let sideLabelView = AllGamesSideLabelView()
    private var sideLeadingConstraint: NSLayoutConstraint?
    private var sideCenterYConstraint: NSLayoutConstraint?
    private(set) var tile: AllGamesCardView?
    private(set) var allGames: [GameEntry] = []
    private(set) var isOpen = false
    private(set) var isTransitioning = false
    private(set) var enteredFromTile = true

    func install(
        in host: NSView,
        scrollView: NSView,
        belowView: NSView,
        onStageSelectionChanged: @escaping (GameEntry) -> Void,
        onCardActivated: @escaping () -> Void,
        onActivateAllGames: @escaping () -> Void,
        onGameOptions: @escaping () -> Void
    ) {
        sideLabelView.onActivate = onActivateAllGames
        host.addSubview(sideLabelView, positioned: .below, relativeTo: belowView)

        let leading = sideLabelView.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: 420)
        let centerY = sideLabelView.centerYAnchor.constraint(equalTo: scrollView.topAnchor, constant: 120)
        sideLeadingConstraint = leading
        sideCenterYConstraint = centerY
        NSLayoutConstraint.activate([
            leading,
            centerY,
            sideLabelView.trailingAnchor.constraint(lessThanOrEqualTo: host.trailingAnchor, constant: -48),
        ])

        stage.onSelectionChanged = onStageSelectionChanged
        stage.onCardActivated = onCardActivated
        stage.onGameOptionsAction = onGameOptions
        stage.frame = host.bounds
        stage.autoresizingMask = [.width, .height]
        host.addSubview(stage, positioned: .below, relativeTo: belowView)
    }

    func updateSideLabelAnchor(leadingX: CGFloat, centerY: CGFloat) {
        sideLeadingConstraint?.constant = leadingX
        sideCenterYConstraint?.constant = centerY
    }

    func setSideLabelVisible(_ visible: Bool, animated: Bool) {
        let wasHidden = sideLabelView.isHidden || sideLabelView.alphaValue < 0.01
        if visible {
            sideLabelView.isHidden = false
            if animated, wasHidden, let layer = sideLabelView.layer {
                let slide = CABasicAnimation(keyPath: "transform.translation.x")
                slide.fromValue = 12.0
                slide.toValue = 0.0
                slide.duration = 0.22
                slide.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                layer.add(slide, forKey: "sideLabelSlide")
            }
        }
        let targetAlpha: CGFloat = visible ? 1.0 : 0.0
        guard animated else {
            sideLabelView.alphaValue = targetAlpha
            sideLabelView.isHidden = !visible
            return
        }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            ctx.allowsImplicitAnimation = true
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            sideLabelView.animator().alphaValue = targetAlpha
        } completionHandler: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, sideLabelView.alphaValue < 0.01 else { return }
                sideLabelView.isHidden = true
            }
        }
    }

    func refreshStatusLabel(
        footerView: LauncherFooterView,
        lastControllerStatus: ControllerStatus?
    ) {
        footerView.refreshInputStatus(status: lastControllerStatus)
        footerView.setPageStatus(currentPage: 0, totalPages: nil)
    }

    func updateGames(
        _ games: [GameEntry],
        lastPlayed: [String: Double],
        selectedKey: String?,
        sortMode: SortMode,
        gridLayout: GridLayout,
        useNeutralBorder: Bool,
        activeKey: String?,
        isActivePaused: Bool,
        shelfContainer: NSView,
        onSelectTile: @escaping () -> Void,
        onActivateTile: @escaping () -> Void
    ) -> Bool {
        allGames = games
        sideLabelView.setCount(games.count)
        let shouldShowTile = games.count > LauncherState.homeShelfLimit
        let changed = (tile != nil) != shouldShowTile

        if shouldShowTile {
            if let existing = tile {
                shelfContainer.addSubview(existing, positioned: .above, relativeTo: nil)
                existing.setUseNeutralBorder(useNeutralBorder, animated: false)
            } else {
                let newTile = AllGamesCardView()
                newTile.setUseNeutralBorder(useNeutralBorder, animated: false)
                newTile.onSelect = onSelectTile
                newTile.onActivate = onActivateTile
                shelfContainer.addSubview(newTile)
                tile = newTile
            }
        } else if let existing = tile {
            existing.removeFromSuperview()
            tile = nil
        }

        stage.setGames(
            games,
            selectedKey: selectedKey,
            sortMode: sortMode,
            gridLayout: gridLayout,
            useNeutralBorder: useNeutralBorder,
            activeKey: activeKey,
            isActivePaused: isActivePaused
        )
        let recent = LauncherState.recentHomeGames(from: games, lastPlayed: lastPlayed, activeKey: activeKey)
        let homeKeys = Set(recent.map { LauncherState.key(for: $0) })
        let overflow = games.filter { !homeKeys.contains(LauncherState.key(for: $0)) }
        tile?.configureIcons(overflowGames: overflow)
        return changed
    }

    struct EnterContext {
        let fromTile: Bool
        let homeViews: [NSView]
        let allGamesStage: AllGamesStageView
        let onPrepare: () -> Void
        let onComplete: () -> Void
    }

    struct ExitContext {
        let homeViews: [NSView]
        let allGamesStage: AllGamesStageView
        let onPrepare: () -> Void
        let onComplete: () -> Void
    }

    private static func stageEntryTransform(for bounds: CGRect, fromTile: Bool) -> CATransform3D {
        guard fromTile else {
            return CATransform3DMakeTranslation(72, 0, 0)
        }
        let cx = bounds.midX
        let cy = bounds.midY
        var t = CATransform3DMakeTranslation(cx + 36, cy, 0)
        t = CATransform3DScale(t, 0.93, 0.93, 1)
        t = CATransform3DTranslate(t, -cx, -cy, 0)
        return t
    }

    func enter(animated: Bool, context: EnterContext) {
        guard !isOpen, !isTransitioning else { return }
        isOpen = true
        isTransitioning = true
        enteredFromTile = context.fromTile
        tile?.setCollageCyclingPaused(true)
        CursorActivity.clearAllHoverStates()
        SoundFX.play(.expand)
        Haptics.play(.tick)

        context.allGamesStage.isHidden = false
        context.allGamesStage.layoutSubtreeIfNeeded()
        context.allGamesStage.selectFirst()
        context.onPrepare()

        guard animated else {
            context.homeViews.forEach { $0.isHidden = true }
            context.allGamesStage.layer?.opacity = 1
            context.allGamesStage.layer?.transform = CATransform3DIdentity
            isTransitioning = false
            context.onComplete()
            return
        }

        let timing = CAMediaTimingFunction(controlPoints: 0.16, 1.0, 0.30, 1.0)
        let duration: CFTimeInterval = 0.25
        let startTransform = Self.stageEntryTransform(for: context.allGamesStage.bounds, fromTile: context.fromTile)
        Self.animateLayer(
            context.allGamesStage.layer,
            fromTransform: startTransform,
            toTransform: CATransform3DIdentity,
            fromOpacity: 0,
            toOpacity: 1,
            duration: duration,
            timing: timing
        )

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = duration
            ctx.allowsImplicitAnimation = true
            ctx.timingFunction = timing

            for view in context.homeViews {
                view.layer?.opacity = 0
            }
        } completionHandler: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                for view in context.homeViews {
                    view.isHidden = true
                    view.layer?.opacity = 1
                }
                isTransitioning = false
                context.onComplete()
            }
        }
    }

    private static func animateLayer(
        _ layer: CALayer?,
        fromTransform: CATransform3D,
        toTransform: CATransform3D,
        fromOpacity: Float,
        toOpacity: Float,
        duration: CFTimeInterval,
        timing: CAMediaTimingFunction
    ) {
        guard let layer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.opacity = toOpacity
        layer.transform = toTransform
        CATransaction.commit()

        let transformAnim = CABasicAnimation(keyPath: "transform")
        transformAnim.fromValue = NSValue(caTransform3D: fromTransform)
        transformAnim.toValue = NSValue(caTransform3D: toTransform)
        transformAnim.duration = duration
        transformAnim.timingFunction = timing
        layer.add(transformAnim, forKey: "stageTransitionTransform")

        let opacityAnim = CABasicAnimation(keyPath: "opacity")
        opacityAnim.fromValue = fromOpacity
        opacityAnim.toValue = toOpacity
        opacityAnim.duration = duration
        opacityAnim.timingFunction = timing
        layer.add(opacityAnim, forKey: "stageTransitionOpacity")
    }

    func exit(animated: Bool, context: ExitContext) {
        guard isOpen, !isTransitioning else { return }
        isOpen = false
        isTransitioning = true
        tile?.setCollageCyclingPaused(false)
        CursorActivity.clearAllHoverStates()
        SoundFX.play(.back)
        Haptics.play(.tick)

        context.onPrepare()

        guard animated else {
            context.allGamesStage.isHidden = true
            context.allGamesStage.layer?.opacity = 1
            context.allGamesStage.layer?.transform = CATransform3DIdentity
            for view in context.homeViews {
                view.layer?.opacity = 1
                view.layer?.transform = CATransform3DIdentity
            }
            isTransitioning = false
            context.onComplete()
            return
        }

        let timing = CAMediaTimingFunction(controlPoints: 0.16, 1.0, 0.30, 1.0)
        let duration: CFTimeInterval = 0.25

        for view in context.homeViews {
            view.layer?.opacity = 0
            view.layer?.transform = CATransform3DIdentity
        }

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = duration
            ctx.allowsImplicitAnimation = true
            ctx.timingFunction = timing

            context.allGamesStage.layer?.opacity = 0
            context.allGamesStage.layer?.transform = Self.stageEntryTransform(
                for: context.allGamesStage.bounds,
                fromTile: enteredFromTile
            )
            for view in context.homeViews {
                view.layer?.opacity = 1
            }
        } completionHandler: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                context.allGamesStage.isHidden = true
                context.allGamesStage.layer?.opacity = 1
                context.allGamesStage.layer?.transform = CATransform3DIdentity
                isTransitioning = false
                context.onComplete()
            }
        }
    }
}

final class AllGamesSideLabelView: NSView, HoverResettable {
    private let titleLabel = NSTextField(labelWithString: "All Games")
    private let countLabel = NSTextField(labelWithString: "")
    private var isHovered = false
    private var trackingAreaRef: NSTrackingArea?
    var onActivate: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false
        isHidden = true
        alphaValue = 0

        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.75)
        shadow.shadowOffset = NSSize(width: 0, height: -1.5)
        shadow.shadowBlurRadius = 6

        titleLabel.font = .systemFont(ofSize: 32, weight: .bold)
        titleLabel.textColor = Theme.nxWhite
        titleLabel.shadow = shadow

        countLabel.font = .systemFont(ofSize: 15, weight: .medium)
        countLabel.textColor = Theme.nxWhite.withAlphaComponent(0.72)
        countLabel.shadow = shadow

        let stack = NSStackView(views: [titleLabel, countLabel])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setCount(_ count: Int) {
        countLabel.stringValue = "\(count) Games"
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        isHovered = true
        titleLabel.textColor = Theme.cream
    }

    override func mouseExited(with event: NSEvent) {
        clearHoverState()
    }

    func clearHoverState() {
        guard isHovered else { return }
        isHovered = false
        titleLabel.textColor = Theme.nxWhite
    }

    override func mouseDown(with event: NSEvent) {
        onActivate?()
    }
}
