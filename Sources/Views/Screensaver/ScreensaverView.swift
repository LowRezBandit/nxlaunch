import AppKit
import QuartzCore

/// Pure CoreAnimation screensaver coordinator with pluggable visual renderers,
/// a spotlighted game aura, OLED-safe clock HUD, and direct-launch support.
final class ScreensaverView: NSView {
    var onDismiss: (() -> Void)?
    var onLaunchGame: ((GameEntry) -> Void)?

    private let auraLayer = CAGradientLayer()
    private let spotlightStage = SpotlightStageLayer()
    private let metadataLoader = SpotlightMetadataLoader()
    private let hudView = ScreensaverHUDView()
    private var activeRenderer: (any ScreensaverRenderer)?

    private var currentStyle: ScreensaverStyle = .constellation
    private var allowNetwork = true
    private var currentPaletteState = ScreensaverPalette(primary: Theme.nxWhite, secondary: nil, tertiary: nil)
    private var isFadingOut = false

    private var items: [ScreensaverGameItem] = []
    private var resolvedIcons: [Int: NSImage] = [:]
    private var resolvedPrimaries: [Int: NSColor] = [:]
    private var resolvedSecondary: [Int: NSColor] = [:]
    private var resolvedTertiary: [Int: NSColor] = [:]
    private var spotlightOrder: [Int] = []
    private var spotlightCursor = 0
    private var currentSpotlightIndex: Int?

    private var displayLink: CADisplayLink?
    private var lastFrameTimestamp: CFTimeInterval = 0
    private var spotlightElapsed: CFTimeInterval = 0
    private var iconLoadTask: Task<Void, Never>?
    private var activatedAt: Date = .distantPast
    private var initialMouseLocation: NSPoint?
    private var trackingArea: NSTrackingArea?

    private let spotlightDuration: CFTimeInterval = 20.0
    private let activationGracePeriod: TimeInterval = 0.45

    var isActive: Bool {
        !isHidden && !isFadingOut
    }

    var currentSpotlightGame: GameEntry? {
        guard let idx = currentSpotlightIndex, items.indices.contains(idx) else { return nil }
        return items[idx].entry
    }

    private var currentSpotlightItem: ScreensaverGameItem? {
        guard let idx = currentSpotlightIndex, items.indices.contains(idx) else { return nil }
        return items[idx]
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        stop()
        isFadingOut = false
    }

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = Theme.background.cgColor
        isHidden = true
        alphaValue = 0

        auraLayer.type = .radial
        auraLayer.startPoint = CGPoint(x: 0.62, y: 0.48)
        auraLayer.endPoint = CGPoint(x: 1.15, y: 1.05)
        auraLayer.colors = [
            Theme.nxWhite.withAlphaComponent(0.22).cgColor,
            Theme.background.withAlphaComponent(0.0).cgColor,
        ]

        layer?.addSublayer(auraLayer)
        layer?.addSublayer(spotlightStage.container)

        metadataLoader.onSubtitleChanged = { [weak self] subtitle, animated in
            self?.hudView.setSubtitle(subtitle, animated: animated)
        }
        metadataLoader.onClearSubtitle = { [weak self] in
            self?.hudView.clearSubtitle()
        }

        addSubview(hudView)
        NSLayoutConstraint.activate([
            hudView.leadingAnchor.constraint(equalTo: leadingAnchor),
            hudView.trailingAnchor.constraint(equalTo: trailingAnchor),
            hudView.topAnchor.constraint(equalTo: topAnchor),
            hudView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        auraLayer.frame = bounds
        activeRenderer?.layout(in: bounds)
        spotlightStage.layout(in: bounds, style: currentStyle, auraLayer: auraLayer)
        CATransaction.commit()
        hudView.updateLayout(for: bounds.size)
    }

    func start(
        games: [ScreensaverGameItem],
        style: ScreensaverStyle,
        allowNetwork: Bool,
        controllerStatus: ControllerStatus?
    ) {
        stop()
        isFadingOut = false

        let activeStyle = style.resolved()
        currentStyle = activeStyle
        self.allowNetwork = allowNetwork
        items = games
        resolvedIcons.removeAll()
        resolvedPrimaries.removeAll()
        resolvedSecondary.removeAll()
        resolvedTertiary.removeAll()
        for (idx, item) in items.enumerated() {
            if let icon = item.icon {
                resolvedIcons[idx] = icon
            }
            if let primary = item.primaryColor {
                resolvedPrimaries[idx] = primary
            }
            if let secondary = item.secondaryColor {
                resolvedSecondary[idx] = secondary
            }
            if let tertiary = item.tertiaryColor {
                resolvedTertiary[idx] = tertiary
            }
        }

        activatedAt = Date()
        initialMouseLocation = NSEvent.mouseLocation
        spotlightElapsed = 0
        lastFrameTimestamp = 0

        updateControllerHint(status: controllerStatus)
        hudView.resetForStart()

        let renderer = activeStyle.makeRenderer { [weak self] in
            self?.advanceSpotlight(animated: true)
        }
        activeRenderer = renderer

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.insertSublayer(renderer.rootLayer, below: spotlightStage.container)
        renderer.layout(in: bounds)
        spotlightStage.layout(in: bounds, style: activeStyle, auraLayer: auraLayer)
        spotlightStage.container.setAffineTransform(.identity)
        renderer.build(
            in: ScreensaverRenderContext(
                bounds: bounds,
                items: items,
                resolvedIcons: resolvedIcons,
                spotlightItem: currentSpotlightItem ?? items.first,
                palette: currentPalette(for: currentSpotlightIndex),
                allowNetwork: allowNetwork,
                spotlightStage: spotlightStage
            )
        )
        CATransaction.commit()

        spotlightOrder = Array(items.indices).shuffled()
        spotlightCursor = 0
        currentSpotlightIndex = nil
        advanceSpotlight(animated: false)
        hudView.startClock()
        loadMissingIconsAsync()

        isHidden = false
        alphaValue = 0
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.45
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            self.animator().alphaValue = 1
        }

        let link = displayLink(target: self, selector: #selector(stepAnimation(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    func stop(animated: Bool = false) {
        displayLink?.invalidate()
        displayLink = nil
        iconLoadTask?.cancel()
        iconLoadTask = nil
        hudView.stopClock()

        if animated, !isHidden, !isFadingOut {
            isFadingOut = true
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.30
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                self.animator().alphaValue = 0
            } completionHandler: { [weak self] in
                guard let self, isFadingOut else { return }
                isFadingOut = false
                cleanupAfterStop()
            }
            return
        }

        isFadingOut = false
        cleanupAfterStop()
    }

    private func cleanupAfterStop() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        activeRenderer?.clear()
        activeRenderer?.rootLayer.removeFromSuperlayer()
        activeRenderer = nil
        spotlightStage.cleanupTransition()
        spotlightStage.container.opacity = 0
        metadataLoader.reset()
        CATransaction.commit()

        isHidden = true
        alphaValue = 0
        items.removeAll()
        resolvedIcons.removeAll()
        resolvedPrimaries.removeAll()
        resolvedSecondary.removeAll()
        resolvedTertiary.removeAll()
    }

    func updateControllerHint(status: ControllerStatus?) {
        hudView.updateControllerHint(status: status)
    }

    func handleConfirm() {
        guard isActive else { return }
        if let game = currentSpotlightGame {
            onLaunchGame?(game)
        } else {
            onDismiss?()
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard isActive, Date().timeIntervalSince(activatedAt) >= activationGracePeriod else { return }
        let point = convert(event.locationInWindow, from: nil)
        if currentSpotlightGame != nil, spotlightStage.container.frame.contains(point) {
            handleConfirm()
        } else {
            onDismiss?()
        }
    }

    override func mouseMoved(with event: NSEvent) {
        guard isActive, Date().timeIntervalSince(activatedAt) >= activationGracePeriod else { return }
        let current = NSEvent.mouseLocation
        if let initial = initialMouseLocation {
            if hypot(current.x - initial.x, current.y - initial.y) > 12 {
                onDismiss?()
            }
        } else {
            initialMouseLocation = current
        }
    }

    // MARK: - Spotlight & Frame Loop

    private func currentPalette(for index: Int?) -> ScreensaverPalette {
        guard let index else {
            return currentPaletteState
        }
        return ScreensaverPalette(
            primary: resolvedPrimaries[index] ?? Theme.nxWhite,
            secondary: resolvedSecondary[index],
            tertiary: resolvedTertiary[index]
        )
    }

    private func advanceSpotlight(animated: Bool) {
        guard !spotlightOrder.isEmpty else {
            currentSpotlightIndex = nil
            hudView.setEmptyTitle()
            if currentStyle == .iconBounce {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                spotlightStage.setContents(icon: NSApplication.shared.applicationIconImage, accent: Theme.nxWhite)
                spotlightStage.container.opacity = 1.0
                CATransaction.commit()
            } else {
                spotlightStage.container.opacity = 0
            }
            updateAura(color: Theme.nxWhite, animated: animated)
            return
        }

        if spotlightCursor >= spotlightOrder.count {
            spotlightOrder.shuffle()
            spotlightCursor = 0
        }

        let nextIndex = spotlightOrder[spotlightCursor]
        spotlightCursor += 1
        currentSpotlightIndex = nextIndex

        let item = items[nextIndex]
        let palette = currentPalette(for: nextIndex)
        let icon = resolvedIcons[nextIndex]

        applySpotlightVisuals(icon: icon, palette: palette, item: item, animated: animated)
        activeRenderer?.transitionSpotlight(
            to: item,
            palette: palette,
            bounds: bounds,
            animated: animated,
            isCurrentGame: { [weak self] titleID in
                guard let self else { return false }
                return isActive && currentSpotlightGame?.titleID == titleID
            }
        )

        hudView.setGameTitle(item.entry.title, animated: animated)
        metadataLoader.load(
            for: item,
            isCurrentGame: { [weak self] titleID in
                guard let self else { return false }
                return isActive && currentSpotlightGame?.titleID == titleID
            }
        )
    }

    private func applySpotlightVisuals(
        icon: NSImage?,
        palette: ScreensaverPalette,
        item: ScreensaverGameItem,
        animated: Bool
    ) {
        currentPaletteState = palette
        updateAura(color: palette.primary, animated: animated)
        activeRenderer?.updatePalette(palette, item: item, animated: animated)

        guard activeRenderer?.showsSpotlightStage ?? true else {
            spotlightStage.container.opacity = 0
            return
        }
        spotlightStage.present(
            icon: icon,
            accent: palette.primary,
            style: currentStyle,
            animated: animated,
            isActive: { [weak self] in self?.isActive ?? false }
        )
    }

    private func updateAura(color: NSColor, animated: Bool) {
        let newColors = [
            color.withAlphaComponent(0.26).cgColor,
            Theme.background.withAlphaComponent(0.0).cgColor,
        ]
        if animated {
            let anim = CABasicAnimation(keyPath: "colors")
            anim.fromValue = auraLayer.presentation()?.colors ?? auraLayer.colors
            anim.toValue = newColors
            anim.duration = 1.4
            anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            auraLayer.add(anim, forKey: "auraColors")
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        auraLayer.colors = newColors
        CATransaction.commit()
    }

    @objc private func stepAnimation(_ link: CADisplayLink) {
        guard isActive else { return }
        let now = link.timestamp
        if lastFrameTimestamp == 0 {
            lastFrameTimestamp = now
            return
        }
        let dt = min(max(now - lastFrameTimestamp, 0), 0.1)
        lastFrameTimestamp = now

        let frame = ScreensaverFrameContext(
            now: now,
            dt: dt,
            width: max(bounds.width, 1),
            height: max(bounds.height, 1),
            items: items,
            resolvedIcons: resolvedIcons,
            resolvedPrimaries: resolvedPrimaries,
            currentPalette: currentPaletteState,
            spotlightStage: spotlightStage,
            auraLayer: auraLayer
        )
        activeRenderer?.step(frame: frame)

        if activeRenderer?.usesElapsedSpotlightTimer ?? true {
            advanceSpotlightIfElapsed(dt: dt)
        }
    }

    private func advanceSpotlightIfElapsed(dt: CFTimeInterval) {
        spotlightElapsed += dt
        if spotlightElapsed >= spotlightDuration {
            spotlightElapsed = 0
            advanceSpotlight(animated: true)
        }
    }

    private func loadMissingIconsAsync() {
        iconLoadTask = ScreensaverIconLoader.loadMissingIcons(
            items: items,
            existingIcons: resolvedIcons,
            onResolved: { [weak self] idx, image, primary, secondary, tertiary in
                guard let self, isActive else { return }
                resolvedIcons[idx] = image
                if let primary {
                    resolvedPrimaries[idx] = primary
                }
                if let secondary {
                    resolvedSecondary[idx] = secondary
                }
                if let tertiary {
                    resolvedTertiary[idx] = tertiary
                }
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                activeRenderer?.updateIcon(index: idx, image: image)
                if currentSpotlightIndex == idx {
                    let palette = ScreensaverPalette(
                        primary: primary ?? Theme.nxWhite,
                        secondary: secondary,
                        tertiary: tertiary
                    )
                    spotlightStage.setContents(icon: image, accent: palette.primary)
                    currentPaletteState = palette
                    updateAura(color: palette.primary, animated: true)
                    activeRenderer?.updatePalette(palette, item: items[idx], animated: true)
                }
                CATransaction.commit()
            }
        )
    }
}
