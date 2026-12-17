import AppKit
import QuartzCore

/// Pure CoreAnimation screensaver coordinator with multiple visual styles,
/// a spotlighted game aura, OLED-safe clock HUD, and direct-launch support.
final class ScreensaverView: NSView {
    var onDismiss: (() -> Void)?
    var onLaunchGame: ((GameEntry) -> Void)?

    private let auraLayer = CAGradientLayer()
    private let constellation = ConstellationRenderer()
    private let starfield = StarfieldRenderer()
    private let pixelDust = PixelDustRenderer()
    private let mosaicWall = MosaicWallRenderer()
    private let colorAura = ColorAuraRenderer()
    private let waves = WavesRenderer()
    private let kaleidoscope = KaleidoscopeRenderer()
    private let spotlightStage = SpotlightStageView()
    private let attractShowcase = AttractShowcaseController()
    private let hudView = ScreensaverHUDView()

    private var currentStyle: ScreensaverStyle = .constellation
    private var allowNetwork = true
    private var bounceVelocity = CGPoint(x: 210, y: 155)
    private var bounceCount = 0
    private var currentAccentColor: NSColor = Theme.nxWhite
    private var isFadingOut = false

    private var items: [ScreensaverGameItem] = []
    private var resolvedIcons: [Int: NSImage] = [:]
    private var resolvedAccents: [Int: NSColor] = [:]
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
    private let attractSlideDuration: CFTimeInterval = 5.0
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

        attractShowcase.backdropContainer.isHidden = true
        layer?.addSublayer(attractShowcase.backdropContainer)

        auraLayer.type = .radial
        auraLayer.startPoint = CGPoint(x: 0.62, y: 0.48)
        auraLayer.endPoint = CGPoint(x: 1.15, y: 1.05)
        auraLayer.colors = [
            Theme.nxWhite.withAlphaComponent(0.22).cgColor,
            Theme.background.withAlphaComponent(0.0).cgColor,
        ]

        pixelDust.layer.isHidden = true
        mosaicWall.perspectiveLayer.isHidden = true
        mosaicWall.scrimLayer.isHidden = true
        colorAura.layer.isHidden = true
        waves.layer.isHidden = true
        kaleidoscope.layer.isHidden = true

        layer?.addSublayer(auraLayer)
        layer?.addSublayer(constellation.layer)
        layer?.addSublayer(starfield.layer)
        layer?.addSublayer(pixelDust.layer)
        layer?.addSublayer(mosaicWall.perspectiveLayer)
        layer?.addSublayer(mosaicWall.scrimLayer)
        layer?.addSublayer(colorAura.layer)
        layer?.addSublayer(waves.layer)
        layer?.addSublayer(kaleidoscope.layer)
        layer?.addSublayer(spotlightStage.container)

        attractShowcase.onSubtitleChanged = { [weak self] subtitle, animated in
            self?.hudView.setSubtitle(subtitle, animated: animated)
        }
        attractShowcase.onClearSubtitle = { [weak self] in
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
        attractShowcase.layout(in: bounds)
        auraLayer.frame = bounds
        constellation.layer.frame = bounds
        starfield.layer.frame = bounds
        pixelDust.layer.frame = bounds
        mosaicWall.perspectiveLayer.frame = bounds
        mosaicWall.layout(in: bounds)
        colorAura.layer.frame = bounds
        waves.layer.frame = bounds
        kaleidoscope.layer.frame = bounds
        if currentStyle == .colorAura {
            colorAura.layout(in: bounds)
        }
        if currentStyle == .waves {
            waves.layout(in: bounds)
        }
        if currentStyle == .kaleidoscope {
            kaleidoscope.layout(in: bounds)
        }
        spotlightStage.layout(in: bounds, style: currentStyle, auraLayer: auraLayer)
        CATransaction.commit()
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
        bounceCount = 0
        items = games
        resolvedIcons.removeAll()
        resolvedAccents.removeAll()
        resolvedSecondary.removeAll()
        resolvedTertiary.removeAll()
        for (idx, item) in items.enumerated() {
            if let icon = item.icon {
                resolvedIcons[idx] = icon
            }
            if let primary = item.primaryColor {
                resolvedAccents[idx] = primary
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
        attractShowcase.resetSlideTimer()
        lastFrameTimestamp = 0

        updateControllerHint(status: controllerStatus)
        attractShowcase.backdropContainer.isHidden = activeStyle != .attractMode
        pixelDust.layer.isHidden = activeStyle != .pixelDust
        mosaicWall.perspectiveLayer.isHidden = activeStyle != .mosaicWall
        mosaicWall.scrimLayer.isHidden = activeStyle != .mosaicWall
        colorAura.layer.isHidden = activeStyle != .colorAura
        waves.layer.isHidden = activeStyle != .waves
        kaleidoscope.layer.isHidden = activeStyle != .kaleidoscope
        hudView.resetForStart()

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        attractShowcase.layout(in: bounds)
        buildActiveRenderer(for: activeStyle)
        spotlightStage.layout(in: bounds, style: activeStyle, auraLayer: auraLayer)
        spotlightStage.container.setAffineTransform(.identity)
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

    private func buildActiveRenderer(for style: ScreensaverStyle) {
        switch style {
        case .constellation, .random:
            constellation.build(
                bounds: bounds, items: items, resolvedIcons: resolvedIcons, accentColor: currentAccentColor
            )
        case .iconBounce:
            let speedX: CGFloat = Bool.random() ? 210 : -210
            let speedY: CGFloat = Bool.random() ? 155 : -155
            bounceVelocity = CGPoint(x: speedX, y: speedY)
            let w = max(bounds.width, 640)
            let h = max(bounds.height, 480)
            spotlightStage.container.position = CGPoint(x: w * 0.5, y: h * 0.5)
        case .attractMode:
            break
        case .pixelDust:
            pixelDust.build(bounds: bounds, accentColor: currentAccentColor)
        case .starfield:
            starfield.build(bounds: bounds, items: items, resolvedIcons: resolvedIcons)
        case .mosaicWall:
            mosaicWall.build(bounds: bounds, items: items, resolvedIcons: resolvedIcons)
        case .colorAura:
            colorAura.build(bounds: bounds, item: currentSpotlightItem ?? items.first, accent: currentAccentColor)
        case .waves:
            waves.build(bounds: bounds, accent: currentAccentColor)
        case .kaleidoscope:
            let secondary = currentSpotlightIndex.flatMap { resolvedSecondary[$0] }
            let tertiary = currentSpotlightIndex.flatMap { resolvedTertiary[$0] }
            kaleidoscope.build(
                bounds: bounds,
                seedTitle: currentSpotlightItem?.entry.title ?? "nxLaunch",
                primary: currentAccentColor,
                secondary: secondary,
                tertiary: tertiary
            )
        }
    }

    private func cleanupAfterStop() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        constellation.clear()
        starfield.clear()
        pixelDust.clear()
        mosaicWall.clear()
        colorAura.clear()
        waves.clear()
        kaleidoscope.clear()
        pixelDust.layer.isHidden = true
        mosaicWall.perspectiveLayer.isHidden = true
        mosaicWall.scrimLayer.isHidden = true
        colorAura.layer.isHidden = true
        waves.layer.isHidden = true
        kaleidoscope.layer.isHidden = true
        spotlightStage.cleanupTransition()
        spotlightStage.container.opacity = 0
        attractShowcase.backdropContainer.isHidden = true
        attractShowcase.reset()
        CATransaction.commit()

        isHidden = true
        alphaValue = 0
        items.removeAll()
        resolvedIcons.removeAll()
        resolvedAccents.removeAll()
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

    private func advanceSpotlight(animated: Bool) {
        guard !spotlightOrder.isEmpty else {
            currentSpotlightIndex = nil
            hudView.setEmptyTitle()
            if currentStyle == .iconBounce {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                spotlightStage.setContents(icon: NSApp.applicationIconImage, accent: Theme.nxWhite)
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
        let primary = resolvedAccents[nextIndex] ?? Theme.nxWhite
        let secondary = resolvedSecondary[nextIndex]
        let tertiary = resolvedTertiary[nextIndex]
        let icon = resolvedIcons[nextIndex]

        applySpotlightVisuals(
            icon: icon,
            accent: primary,
            secondary: secondary,
            tertiary: tertiary,
            item: item,
            animated: animated
        )
        if currentStyle == .kaleidoscope {
            if animated {
                kaleidoscope.transition(
                    bounds: bounds,
                    seedTitle: item.entry.title,
                    primary: primary,
                    secondary: secondary,
                    tertiary: tertiary,
                    shouldContinue: { [weak self] in
                        guard let self else { return false }
                        return isActive && currentStyle == .kaleidoscope
                    }
                )
            } else {
                kaleidoscope.build(
                    bounds: bounds,
                    seedTitle: item.entry.title,
                    primary: primary,
                    secondary: secondary,
                    tertiary: tertiary
                )
            }
        }

        hudView.setGameTitle(item.entry.title, animated: animated)
        attractShowcase.loadShowcase(
            for: item,
            needsScreenshots: currentStyle == .attractMode,
            allowNetwork: allowNetwork,
            slideDuration: attractSlideDuration,
            isCurrentGame: { [weak self] titleID in
                guard let self else { return false }
                return isActive && currentSpotlightGame?.titleID == titleID
            }
        )
    }

    private func applySpotlightVisuals(
        icon: NSImage?,
        accent: NSColor,
        secondary: NSColor? = nil,
        tertiary: NSColor? = nil,
        item: ScreensaverGameItem,
        animated: Bool
    ) {
        currentAccentColor = accent
        updateAura(color: accent, animated: animated)

        if currentStyle == .colorAura {
            colorAura.updatePalette(accent: accent, item: item, animated: animated)
        } else if currentStyle == .waves {
            waves.updatePalette(accent: accent, animated: animated)
        } else if currentStyle == .kaleidoscope {
            kaleidoscope.updatePalette(primary: accent, secondary: secondary, tertiary: tertiary, animated: animated)
        }

        guard currentStyle != .starfield, currentStyle != .mosaicWall else {
            spotlightStage.container.opacity = 0
            return
        }
        spotlightStage.present(
            icon: icon,
            accent: accent,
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
            anim.fromValue = auraLayer.colors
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

        let w = max(bounds.width, 1)
        let h = max(bounds.height, 1)

        switch currentStyle {
        case .constellation, .random:
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            constellation.step(now: now, dt: dt, width: w, height: h)
            let breathe = 1.0 + 0.018 * sin(CGFloat(now) * 0.9)
            spotlightStage.container.setAffineTransform(CGAffineTransform(scaleX: breathe, y: breathe))
            CATransaction.commit()
            advanceSpotlightIfElapsed(dt: dt)
        case .iconBounce:
            stepIconBounce(dt: dt, width: w, height: h)
        case .attractMode:
            spotlightElapsed += dt
            if spotlightElapsed >= spotlightDuration {
                spotlightElapsed = 0
                attractShowcase.resetSlideTimer()
                advanceSpotlight(animated: true)
            } else {
                attractShowcase.stepSlide(dt: dt, slideDuration: attractSlideDuration)
            }
        case .pixelDust:
            pixelDust.step(dt: dt, width: w, height: h, accentColor: currentAccentColor)
            advanceSpotlightIfElapsed(dt: dt)
        case .starfield:
            starfield.step(dt: dt, width: w, height: h, items: items, resolvedIcons: resolvedIcons)
            advanceSpotlightIfElapsed(dt: dt)
        case .mosaicWall:
            mosaicWall.step(
                MosaicWallRenderer.StepContext(
                    dt: dt,
                    width: w,
                    height: h,
                    items: items,
                    resolvedIcons: resolvedIcons,
                    resolvedAccents: resolvedAccents,
                    fallbackAccent: currentAccentColor
                )
            )
            advanceSpotlightIfElapsed(dt: dt)
        case .colorAura:
            colorAura.step(now: now, width: w, height: h)
            advanceSpotlightIfElapsed(dt: dt)
        case .waves:
            waves.step(now: now, width: w, height: h)
            advanceSpotlightIfElapsed(dt: dt)
        case .kaleidoscope:
            kaleidoscope.step(now: now, width: w, height: h)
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

    private func stepIconBounce(dt: CFTimeInterval, width: CGFloat, height: CGFloat) {
        let half = spotlightStage.container.bounds.width * 0.5
        var pos = spotlightStage.container.position
        pos.x += bounceVelocity.x * dt
        pos.y += bounceVelocity.y * dt

        var bounced = false
        if pos.x <= half {
            pos.x = half; bounceVelocity.x = abs(bounceVelocity.x); bounced = true
        } else if pos.x >= width - half {
            pos.x = width - half; bounceVelocity.x = -abs(bounceVelocity.x); bounced = true
        }
        if pos.y <= half {
            pos.y = half; bounceVelocity.y = abs(bounceVelocity.y); bounced = true
        } else if pos.y >= height - half {
            pos.y = height - half; bounceVelocity.y = -abs(bounceVelocity.y); bounced = true
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        spotlightStage.container.position = pos
        auraLayer.startPoint = CGPoint(x: pos.x / width, y: 1.0 - (pos.y / height))
        CATransaction.commit()

        if bounced, !items.isEmpty {
            bounceCount += 1
            if bounceCount.isMultiple(of: 3) {
                advanceSpotlight(animated: false)
            }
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
                    resolvedAccents[idx] = primary
                }
                if let secondary {
                    resolvedSecondary[idx] = secondary
                }
                if let tertiary {
                    resolvedTertiary[idx] = tertiary
                }
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                constellation.updateIcon(index: idx, image: image)
                starfield.updateIcon(index: idx, image: image)
                mosaicWall.updateIcon(index: idx, image: image)
                if currentSpotlightIndex == idx {
                    let resolvedAccent = primary ?? Theme.nxWhite
                    spotlightStage.setContents(icon: image, accent: resolvedAccent)
                    currentAccentColor = resolvedAccent
                    updateAura(color: resolvedAccent, animated: true)
                    if currentStyle == .colorAura {
                        colorAura.updatePalette(accent: resolvedAccent, item: items[idx], animated: true)
                    } else if currentStyle == .waves {
                        waves.updatePalette(accent: resolvedAccent, animated: true)
                    } else if currentStyle == .kaleidoscope {
                        kaleidoscope.updatePalette(
                            primary: resolvedAccent,
                            secondary: secondary,
                            tertiary: tertiary,
                            animated: true
                        )
                    }
                }
                CATransaction.commit()
            }
        )
    }
}
