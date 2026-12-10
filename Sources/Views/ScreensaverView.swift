import AppKit
import QuartzCore

/// Lightweight snapshot of a game entry and its cached icon/accent for the screensaver.
struct ScreensaverGameItem {
    let entry: GameEntry
    let icon: NSImage?
    let accentColor: NSColor?
    let playTimeSeconds: Double?
}

/// Pure CoreAnimation "Squircle Constellation" screensaver with parallax game icons,
/// a spotlighted game aura, OLED-safe clock HUD, and direct-launch support.
final class ScreensaverView: NSView {
    private struct FloatingNode {
        let layer: CALayer
        let fadeLayer: CALayer
        let itemIndex: Int
        var x: CGFloat
        var y: CGFloat
        let size: CGFloat
        let speedX: CGFloat
        let baseY: CGFloat
        let bobAmplitude: CGFloat
        let bobFrequency: CGFloat
        let phase: CGFloat
        let baseDepthFade: CGFloat
    }

    private struct StarfieldNode {
        let layer: CALayer
        let fadeLayer: CALayer
        var itemIndex: Int
        var x: CGFloat
        var y: CGFloat
        var z: CGFloat
        let speed: CGFloat
    }

    private struct PixelDustNode {
        let layer: CALayer
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
        var age: CFTimeInterval
        let lifetime: CFTimeInterval
        let peakOpacity: Float
        let isAccent: Bool
    }

    private struct MosaicTileNode {
        let container: CALayer
        let iconLayer: CALayer
        let tintLayer: CALayer
        var itemIndex: Int
        var pulseProgress: CGFloat
    }

    private struct WaveNode {
        let fillLayer: CAShapeLayer
        let crestLayer: CAShapeLayer
        let baseYRatio: CGFloat
        let amplitude: CGFloat
        let frequency: CGFloat
        let speed: CGFloat
        let phase: CGFloat
    }

    private enum KaleidoscopeMotif: CaseIterable {
        case lotus
        case crystal
        case crescent
        case chevron
        case spiroLoop
    }

    private enum KaleidoscopeArcStyle: CaseIterable {
        case arc
        case chord
        case dashedOrbit
    }

    private struct SeededGenerator: RandomNumberGenerator {
        private var state: UInt64

        init(seed: UInt64) {
            state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
        }

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    private struct KaleidoscopeRing {
        let replicator: CAReplicatorLayer
        let shardLayer: CAShapeLayer
        let accentShardLayer: CAShapeLayer
        let arcLayer: CAShapeLayer
        let motif: KaleidoscopeMotif
        let accentMotif: KaleidoscopeMotif
        let arcStyle: KaleidoscopeArcStyle
        let baseRadiusRatio: CGFloat
        let rotationSpeed: CGFloat
        let baseScale: CGFloat
        let phase: CGFloat
    }

    var onDismiss: (() -> Void)?
    var onLaunchGame: ((GameEntry) -> Void)?

    private let attractBackdropContainer = CALayer()
    private let attractLayerA = CALayer()
    private let attractLayerB = CALayer()
    private let attractScrimLayer = CAGradientLayer()
    private let auraLayer = CAGradientLayer()
    private let constellationLayer = CALayer()
    private let starfieldLayer = CALayer()
    private let pixelDustLayer = CALayer()
    private let mosaicPerspectiveLayer = CALayer()
    private let mosaicWallLayer = CALayer()
    private let mosaicScrimLayer = CAGradientLayer()
    private let colorAuraLayer = CALayer()
    private var colorAuraBlobs: [CAGradientLayer] = []
    private let wavesLayer = CALayer()
    private var waveNodes: [WaveNode] = []
    private let kaleidoscopeLayer = CALayer()
    private let kaleidoscopeMandalaContainer = CALayer()
    private var kaleidoscopeRings: [KaleidoscopeRing] = []
    private var kaleidoscopeCoreLayer: CAShapeLayer?
    private var kaleidoscopeFoldCount = 8
    private var kaleidoscopeCorePoints = 8
    private let spotlightContainer = CALayer()
    private let spotlightGlowLayer = CALayer()
    private let spotlightIconLayer = CALayer()

    private let hudContainer = NSStackView()
    private let clockLabel = NSTextField(labelWithString: "")
    private let attractInfoStack = NSStackView()
    private let gameTitleLabel = NSTextField(labelWithString: "")
    private let publisherYearLabel = NSTextField(labelWithString: "")
    private let playHintRow = NSStackView()
    private let playGlyphView = NSImageView()
    private let playHintLabel = NSTextField(labelWithString: "Play")

    private var currentStyle: ScreensaverStyle = .constellation
    private var allowNetwork = true
    private var bounceVelocity = CGPoint(x: 210, y: 155)
    private var bounceCount = 0
    private var starfieldNodes: [StarfieldNode] = []
    private var pixelDustNodes: [PixelDustNode] = []
    private var mosaicTiles: [MosaicTileNode] = []
    private var mosaicPulseElapsed: CFTimeInterval = 0
    private var mosaicPanTime: CFTimeInterval = 0
    private var currentAccentColor: NSColor = Theme.nxCyan
    private var isFadingOut = false
    private var attractScreenshots: [NSImage] = []
    private var attractSlideIndex = 0
    private var attractSlideElapsed: CFTimeInterval = 0
    private var attractUsingLayerA = true
    private var attractLoadTask: Task<Void, Never>?

    private var items: [ScreensaverGameItem] = []
    private var resolvedIcons: [Int: NSImage] = [:]
    private var resolvedAccents: [Int: NSColor] = [:]
    private var nodes: [FloatingNode] = []
    private var constellationMistBlobs: [CAGradientLayer] = []
    private var spotlightOrder: [Int] = []
    private var spotlightCursor = 0
    private var currentSpotlightIndex: Int?

    private enum SpotlightTransition: CaseIterable {
        case fade
        case fallingPainting
        case coinSpin
        case irisSquircleWipe
        case cubeRoll
        case cartridgePopUp
    }

    private var lastSpotlightTransition: SpotlightTransition?
    private var spotlightOutgoingLayer: CALayer?
    private var spotlightTransitionToken = UUID()
    private var displayLink: CADisplayLink?
    private var lastFrameTimestamp: CFTimeInterval = 0
    private var spotlightElapsed: CFTimeInterval = 0
    private var iconLoadTask: Task<Void, Never>?
    private var clockTimer: DispatchSourceTimer?
    private var activatedAt: Date = .distantPast
    private var initialMouseLocation: NSPoint?
    private var hudOffsetXConstraint: NSLayoutConstraint?
    private var hudOffsetYConstraint: NSLayoutConstraint?
    private var trackingArea: NSTrackingArea?

    private let spotlightDuration: CFTimeInterval = 20.0
    private let attractSlideDuration: CFTimeInterval = 5.0
    private let activationGracePeriod: TimeInterval = 0.45

    private lazy var clockFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    var isActive: Bool {
        !isHidden && !isFadingOut
    }

    var currentSpotlightGame: GameEntry? {
        guard let idx = currentSpotlightIndex, items.indices.contains(idx) else { return nil }
        return items[idx].entry
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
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

        attractBackdropContainer.masksToBounds = true
        attractBackdropContainer.isHidden = true
        for imgLayer in [attractLayerA, attractLayerB] {
            imgLayer.contentsGravity = .resizeAspectFill
            imgLayer.opacity = 0
            attractBackdropContainer.addSublayer(imgLayer)
        }
        attractScrimLayer.colors = [
            Theme.background.withAlphaComponent(0.92).cgColor,
            Theme.background.withAlphaComponent(0.55).cgColor,
            Theme.background.withAlphaComponent(0.28).cgColor,
        ]
        attractScrimLayer.locations = [0.0, 0.42, 1.0]
        attractScrimLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        attractScrimLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        attractBackdropContainer.addSublayer(attractScrimLayer)
        layer?.addSublayer(attractBackdropContainer)

        auraLayer.type = .radial
        auraLayer.startPoint = CGPoint(x: 0.62, y: 0.48)
        auraLayer.endPoint = CGPoint(x: 1.15, y: 1.05)
        auraLayer.colors = [
            Theme.nxCyan.withAlphaComponent(0.22).cgColor,
            Theme.background.withAlphaComponent(0.0).cgColor,
        ]
        pixelDustLayer.isHidden = true
        mosaicPerspectiveLayer.isHidden = true
        mosaicScrimLayer.isHidden = true
        mosaicPerspectiveLayer.addSublayer(mosaicWallLayer)
        mosaicScrimLayer.colors = [
            Theme.background.withAlphaComponent(0.88).cgColor,
            Theme.background.withAlphaComponent(0.38).cgColor,
            Theme.background.withAlphaComponent(0.18).cgColor,
        ]
        mosaicScrimLayer.locations = [0.0, 0.36, 1.0]
        mosaicScrimLayer.startPoint = CGPoint(x: 0.2, y: 0.0)
        mosaicScrimLayer.endPoint = CGPoint(x: 0.75, y: 0.85)
        mosaicScrimLayer.isHidden = true
        colorAuraLayer.isHidden = true
        wavesLayer.isHidden = true
        kaleidoscopeLayer.isHidden = true
        kaleidoscopeLayer.addSublayer(kaleidoscopeMandalaContainer)

        layer?.addSublayer(auraLayer)
        layer?.addSublayer(constellationLayer)
        layer?.addSublayer(starfieldLayer)
        layer?.addSublayer(pixelDustLayer)
        layer?.addSublayer(mosaicPerspectiveLayer)
        layer?.addSublayer(mosaicScrimLayer)
        layer?.addSublayer(colorAuraLayer)
        layer?.addSublayer(wavesLayer)
        layer?.addSublayer(kaleidoscopeLayer)

        spotlightContainer.opacity = 0
        spotlightGlowLayer.cornerCurve = .continuous
        spotlightGlowLayer.shadowOpacity = 0.42
        spotlightGlowLayer.shadowRadius = 24
        spotlightGlowLayer.shadowOffset = .zero
        spotlightContainer.addSublayer(spotlightGlowLayer)

        spotlightIconLayer.cornerCurve = .continuous
        spotlightIconLayer.masksToBounds = true
        spotlightIconLayer.contentsGravity = .resizeAspectFill
        spotlightIconLayer.borderWidth = 2.5
        spotlightContainer.addSublayer(spotlightIconLayer)
        layer?.addSublayer(spotlightContainer)

        setupHUD()
    }

    private func setupHUD() {
        hudContainer.orientation = .vertical
        hudContainer.alignment = .leading
        hudContainer.spacing = 4
        hudContainer.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hudContainer)

        clockLabel.font = .monospacedDigitSystemFont(ofSize: 68, weight: .bold)
        clockLabel.textColor = Theme.nxWhite

        attractInfoStack.orientation = .vertical
        attractInfoStack.alignment = .leading
        attractInfoStack.spacing = 6
        attractInfoStack.wantsLayer = true
        attractInfoStack.translatesAutoresizingMaskIntoConstraints = false

        gameTitleLabel.font = .systemFont(ofSize: 32, weight: .semibold)
        gameTitleLabel.textColor = Theme.nxWhite
        gameTitleLabel.lineBreakMode = .byTruncatingTail
        gameTitleLabel.maximumNumberOfLines = 1

        publisherYearLabel.font = .systemFont(ofSize: 20, weight: .medium)
        publisherYearLabel.textColor = Theme.nxWhite.withAlphaComponent(0.75)
        publisherYearLabel.alphaValue = 0

        attractInfoStack.addArrangedSubview(gameTitleLabel)
        attractInfoStack.addArrangedSubview(publisherYearLabel)

        playGlyphView.symbolConfiguration = .init(pointSize: 20, weight: .semibold)
        playGlyphView.contentTintColor = Theme.nxWhite

        playHintLabel.font = .systemFont(ofSize: 20, weight: .medium)
        playHintLabel.textColor = Theme.nxWhite

        playHintRow.orientation = .horizontal
        playHintRow.alignment = .centerY
        playHintRow.spacing = 8
        playHintRow.addArrangedSubview(playHintLabel)
        playHintRow.addArrangedSubview(playGlyphView)

        hudContainer.addArrangedSubview(clockLabel)
        hudContainer.addArrangedSubview(attractInfoStack)
        hudContainer.addArrangedSubview(playHintRow)
        hudContainer.setCustomSpacing(10, after: clockLabel)
        hudContainer.setCustomSpacing(14, after: attractInfoStack)

        let offsetX = hudContainer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 56)
        let offsetY = hudContainer.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -48)
        hudOffsetXConstraint = offsetX
        hudOffsetYConstraint = offsetY

        NSLayoutConstraint.activate([
            offsetX,
            offsetY,
            hudContainer.widthAnchor.constraint(lessThanOrEqualToConstant: 760),
            gameTitleLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 760),
            publisherYearLabel.heightAnchor.constraint(equalToConstant: 26),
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
        attractBackdropContainer.frame = bounds
        attractLayerA.frame = bounds
        attractLayerB.frame = bounds
        attractScrimLayer.frame = bounds
        auraLayer.frame = bounds
        constellationLayer.frame = bounds
        starfieldLayer.frame = bounds
        pixelDustLayer.frame = bounds
        mosaicPerspectiveLayer.frame = bounds
        mosaicScrimLayer.frame = bounds
        colorAuraLayer.frame = bounds
        wavesLayer.frame = bounds
        kaleidoscopeLayer.frame = bounds
        layoutColorAuraBlobs()
        layoutWaves()
        layoutKaleidoscope()
        layoutSpotlightFrames()
        CATransaction.commit()
    }

    private func layoutSpotlightFrames() {
        let side: CGFloat =
            switch currentStyle {
            case .constellation, .iconBounce, .starfield, .mosaicWall, .random:
                min(max(bounds.width * 0.22, 180), 280)
            case .attractMode, .pixelDust, .colorAura, .waves, .kaleidoscope:
                min(max(bounds.width * 0.125, 148), 184)
            }
        spotlightContainer.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        switch currentStyle {
        case .constellation, .random:
            let centerX = bounds.width * 0.64
            let centerY = bounds.height * 0.52
            spotlightContainer.position = CGPoint(x: centerX, y: centerY)
            auraLayer.startPoint = CGPoint(x: 0.62, y: 0.48)
        case .starfield, .mosaicWall:
            auraLayer.startPoint = CGPoint(x: 0.55, y: 0.35)
        case .attractMode, .pixelDust, .colorAura, .waves, .kaleidoscope:
            spotlightContainer.position = CGPoint(
                x: max(bounds.width - 56 - side * 0.5, side),
                y: 48 + side * 0.5
            )
            auraLayer.startPoint = CGPoint(x: 0.5, y: 0.5)
        case .iconBounce:
            let half = side * 0.5
            let minX = min(half, bounds.width * 0.5)
            let maxX = max(minX, bounds.width - half)
            let minY = min(half, bounds.height * 0.5)
            let maxY = max(minY, bounds.height - half)
            spotlightContainer.position = CGPoint(
                x: min(max(spotlightContainer.position.x, minX), maxX),
                y: min(max(spotlightContainer.position.y, minY), maxY)
            )
        }
        spotlightGlowLayer.frame = spotlightContainer.bounds
        spotlightGlowLayer.cornerRadius = side * 0.225
        spotlightIconLayer.frame = spotlightContainer.bounds
        spotlightIconLayer.cornerRadius = side * 0.225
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
        for (idx, item) in items.enumerated() {
            if let icon = item.icon {
                resolvedIcons[idx] = icon
            }
            if let accent = item.accentColor {
                resolvedAccents[idx] = accent
            }
        }

        activatedAt = Date()
        initialMouseLocation = NSEvent.mouseLocation
        spotlightElapsed = 0
        attractSlideElapsed = 0
        mosaicPulseElapsed = 0
        mosaicPanTime = 0
        lastFrameTimestamp = 0

        updateControllerHint(status: controllerStatus)
        attractBackdropContainer.isHidden = activeStyle != .attractMode
        pixelDustLayer.isHidden = activeStyle != .pixelDust
        mosaicPerspectiveLayer.isHidden = activeStyle != .mosaicWall
        mosaicScrimLayer.isHidden = activeStyle != .mosaicWall
        colorAuraLayer.isHidden = activeStyle != .colorAura
        wavesLayer.isHidden = activeStyle != .waves
        kaleidoscopeLayer.isHidden = activeStyle != .kaleidoscope
        attractInfoStack.alphaValue = 1
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        switch activeStyle {
        case .constellation, .random:
            buildConstellation()
        case .iconBounce:
            let speedX: CGFloat = Bool.random() ? 210 : -210
            let speedY: CGFloat = Bool.random() ? 155 : -155
            bounceVelocity = CGPoint(x: speedX, y: speedY)
            let w = max(bounds.width, 640)
            let h = max(bounds.height, 480)
            spotlightContainer.position = CGPoint(x: w * 0.5, y: h * 0.5)
        case .attractMode:
            break
        case .pixelDust:
            buildPixelDust()
        case .starfield:
            buildStarfield()
        case .mosaicWall:
            buildMosaicWall()
        case .colorAura:
            buildColorAura()
        case .waves:
            buildWaves()
        case .kaleidoscope:
            buildKaleidoscope()
        }
        layoutSpotlightFrames()
        spotlightContainer.setAffineTransform(.identity)
        CATransaction.commit()
        setupSpotlightOrder()
        advanceSpotlight(animated: false)
        startClock()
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
        attractLoadTask?.cancel()
        attractLoadTask = nil
        clockTimer?.cancel()
        clockTimer = nil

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
        for node in nodes {
            node.layer.removeFromSuperlayer()
        }
        nodes.removeAll()
        for mist in constellationMistBlobs {
            mist.removeFromSuperlayer()
        }
        constellationMistBlobs.removeAll()
        for star in starfieldNodes {
            star.layer.removeFromSuperlayer()
        }
        starfieldNodes.removeAll()
        for mote in pixelDustNodes {
            mote.layer.removeFromSuperlayer()
        }
        pixelDustNodes.removeAll()
        for tile in mosaicTiles {
            tile.container.removeFromSuperlayer()
        }
        mosaicTiles.removeAll()
        for blob in colorAuraBlobs {
            blob.removeFromSuperlayer()
        }
        colorAuraBlobs.removeAll()
        for wave in waveNodes {
            wave.fillLayer.removeFromSuperlayer()
            wave.crestLayer.removeFromSuperlayer()
        }
        waveNodes.removeAll()
        for ring in kaleidoscopeRings {
            ring.replicator.removeFromSuperlayer()
        }
        kaleidoscopeRings.removeAll()
        kaleidoscopeCoreLayer?.removeFromSuperlayer()
        kaleidoscopeCoreLayer = nil
        pixelDustLayer.isHidden = true
        mosaicPerspectiveLayer.isHidden = true
        mosaicScrimLayer.isHidden = true
        colorAuraLayer.isHidden = true
        wavesLayer.isHidden = true
        kaleidoscopeLayer.isHidden = true
        cleanupSpotlightTransition()
        spotlightContainer.opacity = 0
        attractBackdropContainer.isHidden = true
        for imgLayer in [attractLayerA, attractLayerB] {
            imgLayer.removeAllAnimations()
            imgLayer.contents = nil
            imgLayer.opacity = 0
        }
        CATransaction.commit()

        isHidden = true
        alphaValue = 0
        items.removeAll()
        resolvedIcons.removeAll()
        resolvedAccents.removeAll()
        attractScreenshots.removeAll()
        clearAttractMetadata()
    }

    func updateControllerHint(status: ControllerStatus?) {
        let glyphs = status?.glyphs ?? ControllerGlyphs()
        let connected = status?.connected ?? false
        playGlyphView.image = NSImage(
            systemSymbolName: connected ? glyphs.a : "return",
            accessibilityDescription: "Play"
        )
        playHintLabel.stringValue = "Play"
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
        if currentSpotlightGame != nil, spotlightContainer.frame.contains(point) {
            handleConfirm()
        } else {
            onDismiss?()
        }
    }

    override func mouseMoved(with event: NSEvent) {
        guard isActive, Date().timeIntervalSince(activatedAt) >= activationGracePeriod else { return }
        let current = NSEvent.mouseLocation
        if let initial = initialMouseLocation {
            let distance = hypot(current.x - initial.x, current.y - initial.y)
            if distance > 12 {
                onDismiss?()
            }
        } else {
            initialMouseLocation = current
        }
    }

    // MARK: - Constellation & Spotlight

    private func buildConstellation() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for node in nodes {
            node.layer.removeFromSuperlayer()
        }
        nodes.removeAll()
        for mist in constellationMistBlobs {
            mist.removeFromSuperlayer()
        }
        constellationMistBlobs.removeAll()

        let w = max(bounds.width, 1280)
        let h = max(bounds.height, 800)

        let mistSide = max(w, h) * 0.72
        for idx in 0 ..< 4 {
            let mist = CAGradientLayer()
            mist.type = .radial
            mist.startPoint = CGPoint(x: 0.5, y: 0.5)
            mist.endPoint = CGPoint(x: 1.0, y: 1.0)
            mist.bounds = CGRect(x: 0, y: 0, width: mistSide, height: mistSide)
            mist.locations = [0.0, 0.48, 1.0]
            mist.zPosition = idx.isMultiple(of: 2) ? 0.5 : 1.5
            let mistColor = idx.isMultiple(of: 2) ? Theme.nxWhite : currentAccentColor
            let peakAlpha: CGFloat = idx.isMultiple(of: 2) ? 0.065 : 0.105
            mist.colors = [
                mistColor.withAlphaComponent(peakAlpha).cgColor,
                mistColor.withAlphaComponent(peakAlpha * 0.42).cgColor,
                Theme.background.withAlphaComponent(0.0).cgColor,
            ]
            constellationLayer.addSublayer(mist)
            constellationMistBlobs.append(mist)
        }

        let totalNodes = items.isEmpty ? 6 : min(max(items.count, 10), 22)
        for i in 0 ..< totalNodes {
            let depthRoll = i % 3
            let size: CGFloat
            let speed: CGFloat
            let depthFade: CGFloat
            let amplitude: CGFloat

            switch depthRoll {
            case 0: // Far plane
                size = CGFloat.random(in: 54 ... 72)
                speed = CGFloat.random(in: 10 ... 16)
                depthFade = 0.86
                amplitude = CGFloat.random(in: 6 ... 12)
            case 1: // Mid plane
                size = CGFloat.random(in: 82 ... 108)
                speed = CGFloat.random(in: 18 ... 26)
                depthFade = 0.66
                amplitude = CGFloat.random(in: 10 ... 18)
            default: // Near plane
                size = CGFloat.random(in: 118 ... 146)
                speed = CGFloat.random(in: 28 ... 38)
                depthFade = 0.42
                amplitude = CGFloat.random(in: 14 ... 24)
            }

            let nodeLayer = CALayer()
            nodeLayer.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            nodeLayer.cornerRadius = size * 0.225
            nodeLayer.cornerCurve = .continuous
            nodeLayer.masksToBounds = true
            nodeLayer.contentsGravity = .resizeAspectFill
            nodeLayer.opacity = 1.0
            nodeLayer.zPosition = CGFloat(depthRoll)
            nodeLayer.backgroundColor = Theme.surface.cgColor

            let itemIndex = items.isEmpty ? -1 : (i % items.count)
            if itemIndex >= 0, let icon = resolvedIcons[itemIndex] {
                nodeLayer.contents = icon
            } else if items.isEmpty {
                nodeLayer.contents = NSApp.applicationIconImage
            }

            let fadeLayer = CALayer()
            fadeLayer.frame = nodeLayer.bounds
            fadeLayer.backgroundColor = Theme.background.withAlphaComponent(depthFade).cgColor
            nodeLayer.addSublayer(fadeLayer)

            let startX = CGFloat.random(in: -size ... (w + size))
            let baseY = CGFloat.random(in: (size * 0.7) ... (h - size * 0.7))
            nodeLayer.position = CGPoint(x: startX, y: baseY)
            constellationLayer.addSublayer(nodeLayer)

            nodes.append(
                FloatingNode(
                    layer: nodeLayer,
                    fadeLayer: fadeLayer,
                    itemIndex: itemIndex,
                    x: startX,
                    y: baseY,
                    size: size,
                    speedX: speed,
                    baseY: baseY,
                    bobAmplitude: amplitude,
                    bobFrequency: CGFloat.random(in: 0.25 ... 0.55),
                    phase: CGFloat.random(in: 0 ... (2 * .pi)),
                    baseDepthFade: depthFade
                )
            )
        }
        stepConstellationMist(now: CACurrentMediaTime(), width: w, height: h)
        CATransaction.commit()
    }

    private func setupSpotlightOrder() {
        spotlightOrder = Array(items.indices).shuffled()
        spotlightCursor = 0
        currentSpotlightIndex = nil
    }

    private func advanceSpotlight(animated: Bool) {
        guard !spotlightOrder.isEmpty else {
            currentSpotlightIndex = nil
            gameTitleLabel.stringValue = "nxLaunch"
            playHintRow.isHidden = true
            if currentStyle == .iconBounce {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                setSpotlightContents(icon: NSApp.applicationIconImage, accent: Theme.nxCyan)
                spotlightContainer.opacity = 1.0
                CATransaction.commit()
            } else {
                spotlightContainer.opacity = 0
            }
            updateAura(color: Theme.nxCyan, animated: animated)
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
        let accent = resolvedAccents[nextIndex] ?? Theme.nxCyan
        let icon = resolvedIcons[nextIndex]

        playHintRow.isHidden = false
        applySpotlightVisuals(icon: icon, accent: accent, animated: animated)
        if currentStyle == .kaleidoscope {
            if animated {
                transitionKaleidoscope(seedTitle: item.entry.title, accent: accent)
            } else {
                buildKaleidoscope(seedTitle: item.entry.title)
            }
        }

        let updateInfo = { [weak self] in
            guard let self else { return }
            gameTitleLabel.stringValue = item.entry.title
            loadShowcaseMetadata(for: item)
        }

        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.28
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                self.attractInfoStack.animator().alphaValue = 0
            } completionHandler: { [weak self] in
                guard let self, isActive else { return }
                updateInfo()
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.42
                    ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
                    self.attractInfoStack.animator().alphaValue = 1
                }
            }
        } else {
            attractInfoStack.alphaValue = 1
            updateInfo()
        }
    }

    private func applySpotlightVisuals(icon: NSImage?, accent: NSColor, animated: Bool) {
        currentAccentColor = accent
        updateAura(color: accent, animated: animated)

        if currentStyle == .colorAura {
            updateColorAuraPalette(accent: accent, animated: animated)
        } else if currentStyle == .waves {
            updateWavesPalette(accent: accent, animated: animated)
        } else if currentStyle == .kaleidoscope {
            updateKaleidoscopePalette(accent: accent, animated: animated)
        }

        guard currentStyle != .starfield, currentStyle != .mosaicWall else {
            spotlightContainer.opacity = 0
            return
        }

        if animated {
            let transition = nextSpotlightTransition()
            runSpotlightTransition(transition, icon: icon, accent: accent)
        } else {
            cleanupSpotlightTransition()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            setSpotlightContents(icon: icon, accent: accent)
            spotlightContainer.opacity = 1.0
            CATransaction.commit()
        }
    }

    private func nextSpotlightTransition() -> SpotlightTransition {
        let usesBottomRightIcon =
            switch currentStyle {
            case .attractMode, .pixelDust, .colorAura, .waves, .kaleidoscope:
                true
            case .constellation, .iconBounce, .starfield, .mosaicWall, .random:
                false
            }
        guard usesBottomRightIcon else { return .fade }

        let candidates = SpotlightTransition.allCases.filter { $0 != lastSpotlightTransition }
        let chosen = candidates.randomElement() ?? .fade
        lastSpotlightTransition = chosen
        return chosen
    }

    private func cleanupSpotlightTransition() {
        spotlightTransitionToken = UUID()
        spotlightOutgoingLayer?.removeAllAnimations()
        spotlightOutgoingLayer?.removeFromSuperlayer()
        spotlightOutgoingLayer = nil
        spotlightContainer.removeAllAnimations()
        spotlightContainer.masksToBounds = false
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        spotlightContainer.sublayerTransform = CATransform3DIdentity
        spotlightIconLayer.removeAllAnimations()
        spotlightIconLayer.transform = CATransform3DIdentity
        spotlightIconLayer.mask = nil
        spotlightIconLayer.opacity = 1.0
        spotlightIconLayer.position = CGPoint(
            x: spotlightContainer.bounds.midX,
            y: spotlightContainer.bounds.midY
        )
        spotlightGlowLayer.removeAllAnimations()
        spotlightGlowLayer.transform = CATransform3DIdentity
        CATransaction.commit()
    }

    private func makeOutgoingSpotlightLayer() -> CALayer {
        let clone = CALayer()
        clone.frame = spotlightIconLayer.frame
        clone.contents = spotlightIconLayer.contents
        clone.contentsGravity = spotlightIconLayer.contentsGravity
        clone.backgroundColor = spotlightIconLayer.backgroundColor
        clone.borderColor = spotlightIconLayer.borderColor
        clone.borderWidth = spotlightIconLayer.borderWidth
        clone.cornerRadius = spotlightIconLayer.cornerRadius
        clone.cornerCurve = spotlightIconLayer.cornerCurve
        clone.masksToBounds = spotlightIconLayer.masksToBounds
        return clone
    }

    private func runSpotlightTransition(
        _ transition: SpotlightTransition, icon: NSImage?, accent: NSColor
    ) {
        cleanupSpotlightTransition()
        let token = UUID()
        spotlightTransitionToken = token

        switch transition {
        case .fade:
            runSpotlightFadeTransition(icon: icon, accent: accent, token: token)
        case .fallingPainting:
            runSpotlightFallingPaintingTransition(icon: icon, accent: accent, token: token)
        case .coinSpin:
            runSpotlightCoinSpinTransition(icon: icon, accent: accent, token: token)
        case .irisSquircleWipe:
            runSpotlightIrisWipeTransition(icon: icon, accent: accent, token: token)
        case .cubeRoll:
            runSpotlightCubeRollTransition(icon: icon, accent: accent, token: token)
        case .cartridgePopUp:
            runSpotlightCartridgePopUpTransition(icon: icon, accent: accent, token: token)
        }
    }

    private func runSpotlightFadeTransition(icon: NSImage?, accent: NSColor, token: UUID) {
        let fadeOut = CABasicAnimation(keyPath: "opacity")
        fadeOut.fromValue = spotlightContainer.opacity
        fadeOut.toValue = 0.0
        fadeOut.duration = 0.35

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, isActive, spotlightTransitionToken == token else { return }
            setSpotlightContents(icon: icon, accent: accent)
            let fadeIn = CABasicAnimation(keyPath: "opacity")
            fadeIn.fromValue = 0.0
            fadeIn.toValue = 1.0
            fadeIn.duration = 0.55
            spotlightContainer.opacity = 1.0
            spotlightContainer.add(fadeIn, forKey: "spotlightFade")
        }
        spotlightContainer.opacity = 0.0
        spotlightContainer.add(fadeOut, forKey: "spotlightFade")
        CATransaction.commit()
    }

    private func runSpotlightFallingPaintingTransition(icon: NSImage?, accent: NSColor, token: UUID) {
        let outgoing = makeOutgoingSpotlightLayer()
        spotlightOutgoingLayer = outgoing

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        setSpotlightContents(icon: icon, accent: accent)
        spotlightContainer.opacity = 1.0
        spotlightContainer.addSublayer(outgoing)
        CATransaction.commit()

        let side = spotlightContainer.bounds.height
        let startY = outgoing.position.y

        let drop = CAKeyframeAnimation(keyPath: "position.y")
        drop.values = [startY, startY - 6, startY - side - 140]
        drop.keyTimes = [0.0, 0.22, 1.0]
        drop.timingFunctions = [
            CAMediaTimingFunction(name: .easeOut),
            CAMediaTimingFunction(controlPoints: 0.55, 0.0, 1.0, 0.45),
        ]

        let tilt = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        tilt.values = [0.0, -0.18, -0.45]
        tilt.keyTimes = [0.0, 0.24, 1.0]

        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [1.0, 1.0, 0.0]
        fade.keyTimes = [0.0, 0.55, 1.0]

        let group = CAAnimationGroup()
        group.animations = [drop, tilt, fade]
        group.duration = 0.78
        group.fillMode = .forwards
        group.isRemovedOnCompletion = false

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, spotlightTransitionToken == token else { return }
            cleanupSpotlightTransition()
        }
        outgoing.add(group, forKey: "fallingPainting")
        CATransaction.commit()
    }

    private func runSpotlightCoinSpinTransition(icon: NSImage?, accent: NSColor, token: UUID) {
        var perspective = CATransform3DIdentity
        perspective.m34 = -1.0 / 700.0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        spotlightContainer.opacity = 1.0
        spotlightContainer.sublayerTransform = perspective
        CATransaction.commit()

        let spinOut = CABasicAnimation(keyPath: "transform.rotation.y")
        spinOut.fromValue = 0.0
        spinOut.toValue = CGFloat.pi * 0.5
        spinOut.duration = 0.30
        spinOut.timingFunction = CAMediaTimingFunction(name: .easeIn)
        spinOut.fillMode = .forwards
        spinOut.isRemovedOnCompletion = false

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, isActive, spotlightTransitionToken == token else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            setSpotlightContents(icon: icon, accent: accent)
            CATransaction.commit()

            let spinIn = CABasicAnimation(keyPath: "transform.rotation.y")
            spinIn.fromValue = -CGFloat.pi * 0.5
            spinIn.toValue = 0.0
            spinIn.duration = 0.42
            spinIn.timingFunction = CAMediaTimingFunction(name: .easeOut)

            CATransaction.begin()
            CATransaction.setCompletionBlock { [weak self] in
                guard let self, spotlightTransitionToken == token else { return }
                cleanupSpotlightTransition()
            }
            spotlightIconLayer.add(spinIn, forKey: "coinSpinIn")
            spotlightGlowLayer.add(spinIn, forKey: "coinSpinIn")
            CATransaction.commit()
        }
        spotlightIconLayer.add(spinOut, forKey: "coinSpinOut")
        spotlightGlowLayer.add(spinOut, forKey: "coinSpinOut")
        CATransaction.commit()
    }

    private func runSpotlightIrisWipeTransition(icon: NSImage?, accent: NSColor, token: UUID) {
        let outgoing = makeOutgoingSpotlightLayer()
        spotlightOutgoingLayer = outgoing

        let bounds = spotlightIconLayer.bounds
        let startRect = CGRect(x: bounds.midX - 2, y: bounds.midY - 2, width: 4, height: 4)
        let startPath = CGPath(roundedRect: startRect, cornerWidth: 1, cornerHeight: 1, transform: nil)
        let endPath = CGPath(
            roundedRect: bounds,
            cornerWidth: spotlightIconLayer.cornerRadius,
            cornerHeight: spotlightIconLayer.cornerRadius,
            transform: nil
        )

        let maskLayer = CAShapeLayer()
        maskLayer.frame = bounds
        maskLayer.path = endPath

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        spotlightContainer.opacity = 1.0
        spotlightContainer.insertSublayer(outgoing, below: spotlightIconLayer)
        setSpotlightContents(icon: icon, accent: accent)
        spotlightIconLayer.mask = maskLayer
        CATransaction.commit()

        let wipe = CABasicAnimation(keyPath: "path")
        wipe.fromValue = startPath
        wipe.toValue = endPath
        wipe.duration = 0.62
        wipe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, spotlightTransitionToken == token else { return }
            cleanupSpotlightTransition()
        }
        maskLayer.add(wipe, forKey: "irisWipe")
        CATransaction.commit()
    }

    private func runSpotlightCubeRollTransition(icon: NSImage?, accent: NSColor, token: UUID) {
        let outgoing = makeOutgoingSpotlightLayer()
        spotlightOutgoingLayer = outgoing

        var perspective = CATransform3DIdentity
        perspective.m34 = -1.0 / 700.0
        let halfSide = spotlightContainer.bounds.height * 0.5

        var outEnd = CATransform3DIdentity
        outEnd = CATransform3DTranslate(outEnd, 0, halfSide, -halfSide)
        outEnd = CATransform3DRotate(outEnd, -.pi * 0.5, 1, 0, 0)

        var inStart = CATransform3DIdentity
        inStart = CATransform3DTranslate(inStart, 0, -halfSide, -halfSide)
        inStart = CATransform3DRotate(inStart, .pi * 0.5, 1, 0, 0)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        spotlightContainer.opacity = 1.0
        spotlightContainer.sublayerTransform = perspective
        spotlightContainer.addSublayer(outgoing)
        setSpotlightContents(icon: icon, accent: accent)
        CATransaction.commit()

        let outRot = CABasicAnimation(keyPath: "transform")
        outRot.fromValue = CATransform3DIdentity
        outRot.toValue = outEnd

        let outFade = CABasicAnimation(keyPath: "opacity")
        outFade.fromValue = 1.0
        outFade.toValue = 0.0

        let outGroup = CAAnimationGroup()
        outGroup.animations = [outRot, outFade]
        outGroup.duration = 0.64
        outGroup.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        outGroup.fillMode = .forwards
        outGroup.isRemovedOnCompletion = false

        let inRot = CABasicAnimation(keyPath: "transform")
        inRot.fromValue = inStart
        inRot.toValue = CATransform3DIdentity
        inRot.duration = 0.64
        inRot.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, spotlightTransitionToken == token else { return }
            cleanupSpotlightTransition()
        }
        outgoing.add(outGroup, forKey: "cubeRollOut")
        spotlightIconLayer.add(inRot, forKey: "cubeRollIn")
        CATransaction.commit()
    }

    private func runSpotlightCartridgePopUpTransition(icon: NSImage?, accent: NSColor, token: UUID) {
        let outgoing = makeOutgoingSpotlightLayer()
        spotlightOutgoingLayer = outgoing

        let midY = spotlightContainer.bounds.midY
        let travel = spotlightContainer.bounds.height + 18

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        spotlightContainer.opacity = 1.0
        spotlightContainer.masksToBounds = true
        spotlightContainer.addSublayer(outgoing)
        setSpotlightContents(icon: icon, accent: accent)
        CATransaction.commit()

        let slideOut = CABasicAnimation(keyPath: "position.y")
        slideOut.fromValue = midY
        slideOut.toValue = midY - travel
        slideOut.duration = 0.34
        slideOut.timingFunction = CAMediaTimingFunction(name: .easeIn)
        slideOut.fillMode = .forwards
        slideOut.isRemovedOnCompletion = false

        let popIn = CASpringAnimation(keyPath: "position.y")
        popIn.fromValue = midY - travel
        popIn.toValue = midY
        popIn.damping = 14
        popIn.stiffness = 185
        popIn.mass = 0.9
        popIn.duration = popIn.settlingDuration

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, spotlightTransitionToken == token else { return }
            cleanupSpotlightTransition()
        }
        outgoing.add(slideOut, forKey: "cartSlideOut")
        spotlightIconLayer.add(popIn, forKey: "cartPopIn")
        CATransaction.commit()
    }

    private func setSpotlightContents(icon: NSImage?, accent: NSColor) {
        spotlightIconLayer.contents = icon
        spotlightIconLayer.backgroundColor = icon == nil ? Theme.surface.cgColor : NSColor.clear.cgColor
        spotlightIconLayer.borderColor = accent.withAlphaComponent(0.9).cgColor
        spotlightGlowLayer.backgroundColor = accent.withAlphaComponent(0.25).cgColor
        spotlightGlowLayer.shadowColor = accent.cgColor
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

    // MARK: - DisplayLink & Async Icon Loading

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
            let t = CGFloat(now)
            for idx in nodes.indices {
                nodes[idx].x += nodes[idx].speedX * dt
                if nodes[idx].x > w + nodes[idx].size {
                    nodes[idx].x = -nodes[idx].size
                }
                let bob = sin(t * nodes[idx].bobFrequency + nodes[idx].phase) * nodes[idx].bobAmplitude
                nodes[idx].y = nodes[idx].baseY + bob
                nodes[idx].layer.position = CGPoint(x: nodes[idx].x, y: nodes[idx].y)

                let cloudWave =
                    0.5 + 0.5 * sin(nodes[idx].x * 0.0028 + t * 0.22 + nodes[idx].phase * 0.4)
                        * cos(nodes[idx].y * 0.0034 - t * 0.16)
                let mistFade = min(nodes[idx].baseDepthFade + cloudWave * 0.32, 0.94)
                nodes[idx].fadeLayer.backgroundColor = Theme.background.withAlphaComponent(mistFade).cgColor
            }
            stepConstellationMist(now: now, width: w, height: h)
            let breathe = 1.0 + 0.018 * sin(t * 0.9)
            spotlightContainer.setAffineTransform(CGAffineTransform(scaleX: breathe, y: breathe))
            CATransaction.commit()

            spotlightElapsed += dt
            if spotlightElapsed >= spotlightDuration {
                spotlightElapsed = 0
                advanceSpotlight(animated: true)
            }
        case .iconBounce:
            let half = spotlightContainer.bounds.width * 0.5
            var pos = spotlightContainer.position
            pos.x += bounceVelocity.x * dt
            pos.y += bounceVelocity.y * dt

            var bounced = false
            if pos.x <= half {
                pos.x = half
                bounceVelocity.x = abs(bounceVelocity.x)
                bounced = true
            } else if pos.x >= w - half {
                pos.x = w - half
                bounceVelocity.x = -abs(bounceVelocity.x)
                bounced = true
            }

            if pos.y <= half {
                pos.y = half
                bounceVelocity.y = abs(bounceVelocity.y)
                bounced = true
            } else if pos.y >= h - half {
                pos.y = h - half
                bounceVelocity.y = -abs(bounceVelocity.y)
                bounced = true
            }

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            spotlightContainer.position = pos
            auraLayer.startPoint = CGPoint(x: pos.x / w, y: 1.0 - (pos.y / h))
            CATransaction.commit()

            if bounced, !items.isEmpty {
                bounceCount += 1
                if bounceCount.isMultiple(of: 3) {
                    advanceSpotlight(animated: false)
                }
            }
        case .attractMode:
            spotlightElapsed += dt
            if spotlightElapsed >= spotlightDuration {
                spotlightElapsed = 0
                attractSlideElapsed = 0
                advanceSpotlight(animated: true)
            } else if attractScreenshots.count > 1 {
                attractSlideElapsed += dt
                if attractSlideElapsed >= attractSlideDuration {
                    attractSlideElapsed = 0
                    attractSlideIndex = (attractSlideIndex + 1) % attractScreenshots.count
                    showAttractSlide(attractScreenshots[attractSlideIndex], animated: true)
                }
            }
        case .pixelDust:
            stepPixelDust(dt: dt, width: w, height: h)
            spotlightElapsed += dt
            if spotlightElapsed >= spotlightDuration {
                spotlightElapsed = 0
                advanceSpotlight(animated: true)
            }
        case .starfield:
            stepStarfield(dt: dt, width: w, height: h)
            spotlightElapsed += dt
            if spotlightElapsed >= spotlightDuration {
                spotlightElapsed = 0
                advanceSpotlight(animated: true)
            }
        case .mosaicWall:
            stepMosaicWall(dt: dt, width: w, height: h)
            spotlightElapsed += dt
            if spotlightElapsed >= spotlightDuration {
                spotlightElapsed = 0
                advanceSpotlight(animated: true)
            }
        case .colorAura:
            stepColorAura(now: now, width: w, height: h)
            spotlightElapsed += dt
            if spotlightElapsed >= spotlightDuration {
                spotlightElapsed = 0
                advanceSpotlight(animated: true)
            }
        case .waves:
            stepWaves(now: now, width: w, height: h)
            spotlightElapsed += dt
            if spotlightElapsed >= spotlightDuration {
                spotlightElapsed = 0
                advanceSpotlight(animated: true)
            }
        case .kaleidoscope:
            stepKaleidoscope(now: now, width: w, height: h)
            spotlightElapsed += dt
            if spotlightElapsed >= spotlightDuration {
                spotlightElapsed = 0
                advanceSpotlight(animated: true)
            }
        }
    }

    // MARK: - PS3-Style Waves

    private func buildWaves() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for wave in waveNodes {
            wave.fillLayer.removeFromSuperlayer()
            wave.crestLayer.removeFromSuperlayer()
        }
        waveNodes.removeAll()

        let specs: [(yRatio: CGFloat, amp: CGFloat, freq: CGFloat, speed: CGFloat, phase: CGFloat)] = [
            (0.62, 42, 0.0022, 0.28, 0.0),
            (0.54, 52, 0.0027, -0.34, 1.3),
            (0.46, 48, 0.0031, 0.40, 2.7),
            (0.38, 56, 0.0024, -0.25, 4.1),
            (0.30, 44, 0.0034, 0.45, 5.4),
        ]

        for spec in specs {
            let fillLayer = CAShapeLayer()
            fillLayer.strokeColor = nil
            wavesLayer.addSublayer(fillLayer)

            let crestLayer = CAShapeLayer()
            crestLayer.fillColor = nil
            crestLayer.lineWidth = 2.0
            crestLayer.shadowRadius = 10
            crestLayer.shadowOpacity = 0.65
            crestLayer.shadowOffset = .zero
            wavesLayer.addSublayer(crestLayer)

            waveNodes.append(
                WaveNode(
                    fillLayer: fillLayer,
                    crestLayer: crestLayer,
                    baseYRatio: spec.yRatio,
                    amplitude: spec.amp,
                    frequency: spec.freq,
                    speed: spec.speed,
                    phase: spec.phase
                )
            )
        }
        layoutWaves()
        updateWavesPalette(accent: currentAccentColor, animated: false)
        stepWaves(
            now: CACurrentMediaTime(), width: max(bounds.width, 1280), height: max(bounds.height, 800)
        )
        CATransaction.commit()
    }

    private func layoutWaves() {
        guard currentStyle == .waves else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for wave in waveNodes {
            wave.fillLayer.frame = bounds
            wave.crestLayer.frame = bounds
        }
        CATransaction.commit()
    }

    private func stepWaves(now: CFTimeInterval, width: CGFloat, height: CGFloat) {
        let t = CGFloat(now)
        let stepX: CGFloat = max(width / 48, 16)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for wave in waveNodes {
            let baseY = height * wave.baseYRatio
            let crestPath = CGMutablePath()
            let fillPath = CGMutablePath()

            var x: CGFloat = 0
            var first = true
            while x <= width + stepX {
                let sampleX = min(x, width)
                let primary = sin(sampleX * wave.frequency + t * wave.speed + wave.phase)
                let harmonic =
                    0.45 * sin(sampleX * wave.frequency * 1.9 - t * wave.speed * 0.7 + wave.phase * 1.6)
                let y = baseY + (primary + harmonic) * wave.amplitude

                if first {
                    crestPath.move(to: CGPoint(x: sampleX, y: y))
                    fillPath.move(to: CGPoint(x: sampleX, y: 0))
                    fillPath.addLine(to: CGPoint(x: sampleX, y: y))
                    first = false
                } else {
                    crestPath.addLine(to: CGPoint(x: sampleX, y: y))
                    fillPath.addLine(to: CGPoint(x: sampleX, y: y))
                }
                x += stepX
            }
            fillPath.addLine(to: CGPoint(x: width, y: 0))
            fillPath.closeSubpath()

            wave.crestLayer.path = crestPath
            wave.fillLayer.path = fillPath
        }
        CATransaction.commit()
    }

    private func updateWavesPalette(accent: NSColor, animated: Bool) {
        let srgb = accent.usingColorSpace(.sRGB) ?? accent
        let h = srgb.hueComponent
        let s = max(srgb.saturationComponent, 0.65)
        let b = max(srgb.brightnessComponent, 0.60)

        let palette: [NSColor] = [
            NSColor(
                hue: (h + 0.92).truncatingRemainder(dividingBy: 1.0), saturation: min(s * 1.05, 1),
                brightness: b * 0.72, alpha: 1
            ),
            NSColor(
                hue: (h + 0.96).truncatingRemainder(dividingBy: 1.0), saturation: s, brightness: b * 0.88,
                alpha: 1
            ),
            NSColor(hue: h, saturation: s, brightness: b, alpha: 1),
            NSColor(
                hue: (h + 0.05).truncatingRemainder(dividingBy: 1.0), saturation: s * 0.92,
                brightness: min(b * 1.08, 1), alpha: 1
            ),
            NSColor(
                hue: (h + 0.09).truncatingRemainder(dividingBy: 1.0), saturation: s * 0.68,
                brightness: min(b * 1.18, 1), alpha: 1
            ),
        ]

        for (idx, wave) in waveNodes.enumerated() {
            let color = palette[idx % palette.count]
            let fillCG = color.withAlphaComponent(0.18 + CGFloat(idx) * 0.04).cgColor
            let crestCG = color.withAlphaComponent(0.50 + CGFloat(idx) * 0.09).cgColor

            if animated {
                let fillAnim = CABasicAnimation(keyPath: "fillColor")
                fillAnim.fromValue = wave.fillLayer.fillColor
                fillAnim.toValue = fillCG
                fillAnim.duration = 2.0
                fillAnim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                wave.fillLayer.add(fillAnim, forKey: "waveFill")

                let strokeAnim = CABasicAnimation(keyPath: "strokeColor")
                strokeAnim.fromValue = wave.crestLayer.strokeColor
                strokeAnim.toValue = crestCG
                strokeAnim.duration = 2.0
                strokeAnim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                wave.crestLayer.add(strokeAnim, forKey: "waveStroke")
            }

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            wave.fillLayer.fillColor = fillCG
            wave.crestLayer.strokeColor = crestCG
            wave.crestLayer.shadowColor = color.cgColor
            CATransaction.commit()
        }
    }

    // MARK: - Kaleidoscope / Mandala

    private func kaleidoscopeSeed(title: String, date: Date = Date()) -> UInt64 {
        let timeBucket = Int(date.timeIntervalSince1970)
        let input = "\(timeBucket):\(title)"
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in input.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return hash
    }

    private func buildKaleidoscope(seedTitle: String? = nil) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for ring in kaleidoscopeRings {
            ring.replicator.removeFromSuperlayer()
        }
        kaleidoscopeRings.removeAll()
        kaleidoscopeCoreLayer?.removeFromSuperlayer()
        kaleidoscopeCoreLayer = nil

        let title =
            seedTitle ?? currentSpotlightIndex.flatMap {
                items.indices.contains($0) ? items[$0].entry.title : nil
            } ?? "nxLaunch"
        var rng = SeededGenerator(seed: kaleidoscopeSeed(title: title))

        let foldOptions = [6, 8, 10, 12]
        kaleidoscopeFoldCount = foldOptions.randomElement(using: &rng) ?? 8
        kaleidoscopeCorePoints = [6, 8, 10, 12].randomElement(using: &rng) ?? kaleidoscopeFoldCount
        let foldAngle = (CGFloat.pi * 2.0) / CGFloat(kaleidoscopeFoldCount)

        let ringCount = Int.random(in: 3 ... 4, using: &rng)
        let radiusSpan: [CGFloat] = ringCount == 4 ? [0.14, 0.24, 0.35, 0.45] : [0.16, 0.30, 0.44]
        let motifs = KaleidoscopeMotif.allCases
        let arcStyles = KaleidoscopeArcStyle.allCases

        let core = CAShapeLayer()
        core.lineWidth = 1.8
        core.shadowRadius = 18
        core.shadowOpacity = 0.75
        core.shadowOffset = .zero
        kaleidoscopeMandalaContainer.addSublayer(core)
        kaleidoscopeCoreLayer = core

        for idx in 0 ..< ringCount {
            let replicator = CAReplicatorLayer()
            replicator.instanceCount = kaleidoscopeFoldCount
            replicator.instanceTransform = CATransform3DMakeRotation(foldAngle, 0, 0, 1)
            kaleidoscopeMandalaContainer.addSublayer(replicator)

            let shardLayer = CAShapeLayer()
            shardLayer.lineWidth = 1.4
            shardLayer.shadowRadius = 14
            shardLayer.shadowOpacity = 0.55
            shardLayer.shadowOffset = .zero
            replicator.addSublayer(shardLayer)

            let accentShardLayer = CAShapeLayer()
            accentShardLayer.lineWidth = 1.1
            replicator.addSublayer(accentShardLayer)

            let arcStyle = arcStyles.randomElement(using: &rng) ?? .arc
            let arcLayer = CAShapeLayer()
            arcLayer.fillColor = nil
            arcLayer.lineWidth = 1.25
            arcLayer.lineCap = .round
            if arcStyle == .dashedOrbit {
                arcLayer.lineDashPattern = [4, 7]
            }
            replicator.addSublayer(arcLayer)

            let direction: CGFloat = idx.isMultiple(of: 2) ? 1.0 : -1.0
            let speed = direction * CGFloat.random(in: 0.04 ... 0.13, using: &rng)
            let radiusJitter = CGFloat.random(in: -0.015 ... 0.015, using: &rng)
            let phase = CGFloat.random(in: 0 ... (CGFloat.pi * 2.0), using: &rng)
            let motif = motifs.randomElement(using: &rng) ?? .lotus
            let accentMotif = motifs.randomElement(using: &rng) ?? .crystal

            kaleidoscopeRings.append(
                KaleidoscopeRing(
                    replicator: replicator,
                    shardLayer: shardLayer,
                    accentShardLayer: accentShardLayer,
                    arcLayer: arcLayer,
                    motif: motif,
                    accentMotif: accentMotif,
                    arcStyle: arcStyle,
                    baseRadiusRatio: radiusSpan[idx] + radiusJitter,
                    rotationSpeed: speed,
                    baseScale: 1.0,
                    phase: phase
                )
            )
        }

        layoutKaleidoscope()
        updateKaleidoscopePalette(accent: currentAccentColor, animated: false)
        stepKaleidoscope(
            now: CACurrentMediaTime(), width: max(bounds.width, 1280), height: max(bounds.height, 800)
        )
        CATransaction.commit()
    }

    private func transitionKaleidoscope(seedTitle: String, accent: NSColor) {
        let fadeOut = CABasicAnimation(keyPath: "opacity")
        fadeOut.fromValue = kaleidoscopeMandalaContainer.opacity
        fadeOut.toValue = 0.0
        fadeOut.duration = 0.45
        fadeOut.timingFunction = CAMediaTimingFunction(name: .easeOut)

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, isActive, currentStyle == .kaleidoscope else { return }
            currentAccentColor = accent
            buildKaleidoscope(seedTitle: seedTitle)
            let fadeIn = CABasicAnimation(keyPath: "opacity")
            fadeIn.fromValue = 0.0
            fadeIn.toValue = 1.0
            fadeIn.duration = 0.65
            fadeIn.timingFunction = CAMediaTimingFunction(name: .easeIn)
            kaleidoscopeMandalaContainer.opacity = 1.0
            kaleidoscopeMandalaContainer.add(fadeIn, forKey: "kaleidoscopeMorphFade")
        }
        kaleidoscopeMandalaContainer.opacity = 0.0
        kaleidoscopeMandalaContainer.add(fadeOut, forKey: "kaleidoscopeMorphFade")
        CATransaction.commit()
    }

    private func layoutKaleidoscope() {
        guard currentStyle == .kaleidoscope else { return }
        let w = max(bounds.width, 1280)
        let h = max(bounds.height, 800)
        let minDim = min(w, h)
        let center = CGPoint(x: minDim * 0.5, y: minDim * 0.5)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        kaleidoscopeMandalaContainer.bounds = CGRect(x: 0, y: 0, width: minDim, height: minDim)
        // Slightly offset right so the left-side clock and HUD remain unobstructed
        kaleidoscopeMandalaContainer.position = CGPoint(x: w * 0.60, y: h * 0.50)

        if let core = kaleidoscopeCoreLayer {
            let coreRadius = minDim * 0.065
            core.bounds = CGRect(
                x: -coreRadius, y: -coreRadius, width: coreRadius * 2, height: coreRadius * 2
            )
            core.position = center
        }

        for ring in kaleidoscopeRings {
            ring.replicator.bounds = kaleidoscopeMandalaContainer.bounds
            ring.replicator.position = center
            ring.shardLayer.frame = kaleidoscopeMandalaContainer.bounds
            ring.accentShardLayer.frame = kaleidoscopeMandalaContainer.bounds
            ring.arcLayer.frame = kaleidoscopeMandalaContainer.bounds
        }
        CATransaction.commit()
    }

    private func updateKaleidoscopePalette(accent: NSColor, animated: Bool) {
        let srgb = accent.usingColorSpace(.sRGB) ?? accent
        let h = srgb.hueComponent
        let s = max(srgb.saturationComponent, 0.65)
        let b = max(srgb.brightnessComponent, 0.62)

        let palette: [NSColor] = [
            NSColor(
                hue: (h + 0.94).truncatingRemainder(dividingBy: 1.0), saturation: s,
                brightness: min(b * 1.05, 1), alpha: 1
            ),
            NSColor(hue: h, saturation: s, brightness: b, alpha: 1),
            NSColor(
                hue: (h + 0.08).truncatingRemainder(dividingBy: 1.0), saturation: s * 0.88,
                brightness: min(b * 1.12, 1), alpha: 1
            ),
        ]

        let coreFill = palette[1].withAlphaComponent(0.22).cgColor
        let coreStroke = palette[1].withAlphaComponent(0.75).cgColor
        if let core = kaleidoscopeCoreLayer {
            if animated {
                animateShapeColor(layer: core, keyPath: "fillColor", to: coreFill, duration: 2.2)
                animateShapeColor(layer: core, keyPath: "strokeColor", to: coreStroke, duration: 2.2)
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            core.fillColor = coreFill
            core.strokeColor = coreStroke
            core.shadowColor = palette[1].cgColor
            CATransaction.commit()
        }

        for (idx, ring) in kaleidoscopeRings.enumerated() {
            let color = palette[idx % palette.count]
            let secondary = palette[(idx + 1) % palette.count]
            let shardFill = color.withAlphaComponent(0.15 + CGFloat(idx) * 0.03).cgColor
            let shardStroke = color.withAlphaComponent(0.58 + CGFloat(idx) * 0.08).cgColor
            let accentFill = secondary.withAlphaComponent(0.22).cgColor
            let accentStroke = secondary.withAlphaComponent(0.50).cgColor
            let arcStroke = secondary.withAlphaComponent(0.38).cgColor

            if animated {
                animateShapeColor(
                    layer: ring.shardLayer, keyPath: "fillColor", to: shardFill, duration: 2.2
                )
                animateShapeColor(
                    layer: ring.shardLayer, keyPath: "strokeColor", to: shardStroke, duration: 2.2
                )
                animateShapeColor(
                    layer: ring.accentShardLayer, keyPath: "fillColor", to: accentFill, duration: 2.2
                )
                animateShapeColor(
                    layer: ring.accentShardLayer, keyPath: "strokeColor", to: accentStroke, duration: 2.2
                )
                animateShapeColor(
                    layer: ring.arcLayer, keyPath: "strokeColor", to: arcStroke, duration: 2.2
                )
            }

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            ring.shardLayer.fillColor = shardFill
            ring.shardLayer.strokeColor = shardStroke
            ring.shardLayer.shadowColor = color.cgColor
            ring.accentShardLayer.fillColor = accentFill
            ring.accentShardLayer.strokeColor = accentStroke
            ring.arcLayer.strokeColor = arcStroke
            CATransaction.commit()
        }
    }

    private func animateShapeColor(
        layer: CAShapeLayer, keyPath: String, to target: CGColor, duration: CFTimeInterval
    ) {
        let anim = CABasicAnimation(keyPath: keyPath)
        anim.fromValue = layer.value(forKey: keyPath)
        anim.toValue = target
        anim.duration = duration
        anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(anim, forKey: "kaleidoscope_\(keyPath)")
    }

    private func stepKaleidoscope(now: CFTimeInterval, width: CGFloat, height: CGFloat) {
        let t = CGFloat(now)
        let minDim = min(width, height)
        let center = CGPoint(x: minDim * 0.5, y: minDim * 0.5)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let core = kaleidoscopeCoreLayer {
            let coreRadius = minDim * 0.065
            let coreMorph = 0.5 + 0.5 * sin(t * 0.45)
            core.path = morphingRosettePath(
                radius: coreRadius,
                pinch: 0.34 * coreMorph,
                points: kaleidoscopeCorePoints
            )
            core.setAffineTransform(CGAffineTransform(rotationAngle: t * 0.09))
        }

        let foldAngle = (CGFloat.pi * 2.0) / CGFloat(max(kaleidoscopeFoldCount, 1))
        for ring in kaleidoscopeRings {
            let angle = t * ring.rotationSpeed + ring.phase
            let breath = ring.baseScale + 0.035 * sin(t * 0.42 + ring.phase)
            let transform = CATransform3DScale(
                CATransform3DMakeRotation(angle, 0, 0, 1),
                breath,
                breath,
                1
            )
            ring.replicator.transform = transform

            let morphA = 0.5 + 0.5 * sin(t * 0.30 + ring.phase)
            let morphB = 0.5 + 0.5 * cos(t * 0.22 + ring.phase * 1.4)
            let radius = minDim * ring.baseRadiusRatio * (0.94 + 0.12 * morphB)

            let morph = (a: morphA, b: morphB)
            ring.shardLayer.path = kaleidoscopeMotifPath(
                motif: ring.motif,
                center: center,
                radius: radius,
                scale: 1.0,
                morph: morph
            )

            ring.accentShardLayer.path = kaleidoscopeMotifPath(
                motif: ring.accentMotif,
                center: center,
                radius: radius * (0.72 + 0.08 * morphA),
                scale: 0.55,
                morph: (a: 1.0 - morphB, b: morphA)
            )

            ring.arcLayer.path = kaleidoscopeArcPath(
                style: ring.arcStyle,
                center: center,
                radius: radius * (0.88 + 0.10 * morphA),
                foldAngle: foldAngle,
                morph: morph
            )
        }
        CATransaction.commit()
    }

    private func kaleidoscopeMotifPath(
        motif: KaleidoscopeMotif,
        center: CGPoint,
        radius: CGFloat,
        scale: CGFloat,
        morph: (a: CGFloat, b: CGFloat)
    ) -> CGPath {
        let morphA = morph.a
        let morphB = morph.b
        let path = CGMutablePath()
        switch motif {
        case .lotus:
            let len = radius * (0.50 + 0.22 * morphA) * scale
            let halfW = radius * (0.14 + 0.16 * (1.0 - morphA)) * scale
            let ctrlY = radius * 0.08 * (morphB - 0.5)
            let basePt = CGPoint(x: center.x, y: center.y + radius - len * 0.52)
            let tipPt = CGPoint(x: center.x, y: center.y + radius + len * 0.48)
            path.move(to: basePt)
            path.addQuadCurve(
                to: tipPt, control: CGPoint(x: center.x + halfW, y: center.y + radius + ctrlY)
            )
            path.addQuadCurve(
                to: basePt, control: CGPoint(x: center.x - halfW, y: center.y + radius + ctrlY)
            )
            path.closeSubpath()

        case .crystal:
            let dH = radius * (0.24 + 0.12 * morphB) * scale
            let dW = radius * (0.12 + 0.08 * morphA) * scale
            let pinch = 0.45 + 0.55 * morphB
            path.move(to: CGPoint(x: center.x, y: center.y + radius - dH))
            path.addQuadCurve(
                to: CGPoint(x: center.x + dW, y: center.y + radius),
                control: CGPoint(x: center.x + dW * pinch, y: center.y + radius - dH * pinch)
            )
            path.addQuadCurve(
                to: CGPoint(x: center.x, y: center.y + radius + dH),
                control: CGPoint(x: center.x + dW * pinch, y: center.y + radius + dH * pinch)
            )
            path.addQuadCurve(
                to: CGPoint(x: center.x - dW, y: center.y + radius),
                control: CGPoint(x: center.x - dW * pinch, y: center.y + radius + dH * pinch)
            )
            path.addQuadCurve(
                to: CGPoint(x: center.x, y: center.y + radius - dH),
                control: CGPoint(x: center.x - dW * pinch, y: center.y + radius - dH * pinch)
            )
            path.closeSubpath()

        case .crescent:
            let span = radius * (0.24 + 0.10 * morphA) * scale
            let outerArch = radius * (0.18 + 0.12 * morphB) * scale
            let innerArch = outerArch * (0.35 + 0.25 * morphA)
            let left = CGPoint(x: center.x - span, y: center.y + radius)
            let right = CGPoint(x: center.x + span, y: center.y + radius)
            path.move(to: left)
            path.addQuadCurve(to: right, control: CGPoint(x: center.x, y: center.y + radius + outerArch))
            path.addQuadCurve(to: left, control: CGPoint(x: center.x, y: center.y + radius + innerArch))
            path.closeSubpath()

        case .chevron:
            let wingW = radius * (0.20 + 0.12 * morphA) * scale
            let height = radius * (0.22 + 0.10 * morphB) * scale
            let notch = height * (0.45 + 0.25 * morphA)
            path.move(to: CGPoint(x: center.x, y: center.y + radius + height))
            path.addLine(to: CGPoint(x: center.x + wingW, y: center.y + radius - height * 0.4))
            path.addLine(to: CGPoint(x: center.x, y: center.y + radius + notch * 0.2))
            path.addLine(to: CGPoint(x: center.x - wingW, y: center.y + radius - height * 0.4))
            path.closeSubpath()

        case .spiroLoop:
            let loopW = radius * (0.16 + 0.10 * morphB) * scale
            let loopH = radius * (0.24 + 0.12 * morphA) * scale
            let waist = loopW * (0.22 + 0.28 * morphA)
            let cy = center.y + radius
            path.move(to: CGPoint(x: center.x, y: cy + loopH))
            path.addCurve(
                to: CGPoint(x: center.x, y: cy - loopH),
                control1: CGPoint(x: center.x + loopW, y: cy + loopH * 0.4),
                control2: CGPoint(x: center.x - waist, y: cy - loopH * 0.4)
            )
            path.addCurve(
                to: CGPoint(x: center.x, y: cy + loopH),
                control1: CGPoint(x: center.x + waist, y: cy - loopH * 0.4),
                control2: CGPoint(x: center.x - loopW, y: cy + loopH * 0.4)
            )
            path.closeSubpath()
        }
        return path
    }

    private func kaleidoscopeArcPath(
        style: KaleidoscopeArcStyle,
        center: CGPoint,
        radius: CGFloat,
        foldAngle: CGFloat,
        morph: (a: CGFloat, b: CGFloat)
    ) -> CGPath {
        let morphA = morph.a
        let morphB = morph.b
        let path = CGMutablePath()
        let halfSweep = foldAngle * (0.32 + 0.16 * morphB)
        let startA = CGFloat.pi * 0.5 - halfSweep
        let endA = CGFloat.pi * 0.5 + halfSweep

        switch style {
        case .arc, .dashedOrbit:
            path.addArc(
                center: center, radius: radius, startAngle: startA, endAngle: endA, clockwise: false
            )
        case .chord:
            let p1 = CGPoint(x: center.x + cos(startA) * radius, y: center.y + sin(startA) * radius)
            let p2 = CGPoint(x: center.x + cos(endA) * radius, y: center.y + sin(endA) * radius)
            let midR = radius * (0.86 + 0.20 * morphA)
            let ctrl = CGPoint(x: center.x, y: center.y + midR)
            path.move(to: p1)
            path.addQuadCurve(to: p2, control: ctrl)
        }
        return path
    }

    private func morphingRosettePath(radius: CGFloat, pinch: CGFloat, points: Int) -> CGPath {
        let path = CGMutablePath()
        let steps = points * 2
        for i in 0 ..< steps {
            let angle = (CGFloat(i) / CGFloat(steps)) * CGFloat.pi * 2.0
            let r = i.isMultiple(of: 2) ? radius : radius * (1.0 - pinch)
            let pt = CGPoint(x: cos(angle) * r, y: sin(angle) * r)
            if i == 0 {
                path.move(to: pt)
            } else {
                path.addLine(to: pt)
            }
        }
        path.closeSubpath()
        return path
    }

    // MARK: - Color Aura

    private struct ColorAuraRNG {
        private var state: UInt64

        init(seed: UInt64) {
            state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
        }

        mutating func nextUInt64() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }

        mutating func nextCGFloat(in range: ClosedRange<CGFloat>) -> CGFloat {
            let unit = CGFloat(nextUInt64() >> 11) / CGFloat(1 << 53)
            return range.lowerBound + unit * (range.upperBound - range.lowerBound)
        }
    }

    private struct ColorAuraBlobSpec {
        let sizeFactor: CGFloat
        let cx: CGFloat
        let cy: CGFloat
        let fx: CGFloat
        let fy: CGFloat
        let rx: CGFloat
        let ry: CGFloat
        let phase: CGFloat
        let scaleFreq: CGFloat
        let spinSpeed: CGFloat
        let aspect: CGFloat
        let hueJitter: CGFloat
    }

    private var colorAuraSpecs: [ColorAuraBlobSpec] = []

    private static func fnv1aHash(_ text: String, initial: UInt64 = 0xCBF2_9CE4_8422_2325) -> UInt64 {
        var hash = initial
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x0100_0000_01B3
        }
        return hash
    }

    private func makeColorAuraSeed(item: ScreensaverGameItem?) -> UInt64 {
        var seed = UInt64(bitPattern: Int64(Date().timeIntervalSinceReferenceDate))
        if let item {
            seed = Self.fnv1aHash(item.entry.title, initial: seed)
            seed = Self.fnv1aHash(item.entry.titleID, initial: seed)
            if let playTime = item.playTimeSeconds {
                seed ^= UInt64(playTime.bitPattern)
            }
        }
        return seed
    }

    private func seedColorAuraSpecs(item: ScreensaverGameItem?) {
        var rng = ColorAuraRNG(seed: makeColorAuraSeed(item: item))
        let sizeTiers: [ClosedRange<CGFloat>] = [
            1.25 ... 1.45,
            0.95 ... 1.15,
            0.80 ... 0.98,
            0.65 ... 0.82,
            0.55 ... 0.70,
        ]
        colorAuraSpecs = sizeTiers.enumerated().map { idx, sizeRange in
            let spinSign: CGFloat = idx.isMultiple(of: 2) ? 1 : -1
            return ColorAuraBlobSpec(
                sizeFactor: rng.nextCGFloat(in: sizeRange),
                cx: rng.nextCGFloat(in: 0.18 ... 0.82),
                cy: rng.nextCGFloat(in: 0.18 ... 0.82),
                fx: rng.nextCGFloat(in: 0.10 ... 0.22),
                fy: rng.nextCGFloat(in: 0.11 ... 0.24),
                rx: rng.nextCGFloat(in: 0.18 ... 0.30),
                ry: rng.nextCGFloat(in: 0.16 ... 0.28),
                phase: rng.nextCGFloat(in: 0.0 ... (.pi * 2)),
                scaleFreq: rng.nextCGFloat(in: 0.14 ... 0.28),
                spinSpeed: spinSign * rng.nextCGFloat(in: 0.04 ... 0.11),
                aspect: rng.nextCGFloat(in: 1.35 ... 1.95),
                hueJitter: rng.nextCGFloat(in: -0.025 ... 0.025)
            )
        }
    }

    private func buildColorAura() {
        let spotlightItem =
            currentSpotlightIndex.flatMap { items.indices.contains($0) ? items[$0] : nil } ?? items.first
        seedColorAuraSpecs(item: spotlightItem)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for blob in colorAuraBlobs {
            blob.removeFromSuperlayer()
        }
        colorAuraBlobs.removeAll()

        for _ in colorAuraSpecs {
            let blob = CAGradientLayer()
            blob.type = .radial
            blob.startPoint = CGPoint(x: 0.5, y: 0.5)
            blob.endPoint = CGPoint(x: 1.0, y: 1.0)
            blob.locations = [0.0, 0.25, 0.62, 1.0]
            blob.compositingFilter = "screenBlendMode"
            colorAuraLayer.addSublayer(blob)
            colorAuraBlobs.append(blob)
        }
        layoutColorAuraBlobs()
        updateColorAuraPalette(accent: currentAccentColor, animated: false)
        stepColorAura(
            now: CACurrentMediaTime(), width: max(bounds.width, 1280), height: max(bounds.height, 800)
        )
        CATransaction.commit()
    }

    private func layoutColorAuraBlobs() {
        guard currentStyle == .colorAura else { return }
        let baseSide = max(bounds.width, bounds.height, 1280)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (idx, blob) in colorAuraBlobs.enumerated() where colorAuraSpecs.indices.contains(idx) {
            let side = baseSide * colorAuraSpecs[idx].sizeFactor
            blob.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        }
        CATransaction.commit()
    }

    private func stepColorAura(now: CFTimeInterval, width: CGFloat, height: CGFloat) {
        let t = CGFloat(now)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (idx, blob) in colorAuraBlobs.enumerated() where colorAuraSpecs.indices.contains(idx) {
            let spec = colorAuraSpecs[idx]
            let driftX =
                sin(t * spec.fx + spec.phase) + 0.35 * sin(t * (spec.fx * 0.57) + spec.phase * 1.7)
            let driftY =
                cos(t * spec.fy + spec.phase * 1.3) + 0.35 * cos(t * (spec.fy * 0.63) + spec.phase * 0.8)
            let x = (spec.cx + (driftX / 1.35) * spec.rx) * width
            let y = (spec.cy + (driftY / 1.35) * spec.ry) * height
            blob.position = CGPoint(x: x, y: y)

            let breath = 1.0 + 0.14 * sin(t * spec.scaleFreq + spec.phase)
            let sx = breath * spec.aspect
            let sy = breath / spec.aspect
            let angle = t * spec.spinSpeed + spec.phase
            var transform = CATransform3DMakeRotation(angle, 0, 0, 1)
            transform = CATransform3DScale(transform, sx, sy, 1)
            blob.transform = transform

            blob.opacity = Float(0.84 + 0.16 * sin(t * (spec.scaleFreq * 0.85) + spec.phase * 0.7))
        }
        CATransaction.commit()
    }

    private func updateColorAuraPalette(accent: NSColor, animated: Bool) {
        let srgb = accent.usingColorSpace(.sRGB) ?? accent
        let h = srgb.hueComponent
        let s = max(srgb.saturationComponent, 0.55)
        let b = max(srgb.brightnessComponent, 0.55)

        let baseOffsets: [(hue: CGFloat, satScale: CGFloat, briScale: CGFloat)] = [
            (0.00, 1.00, 1.00),
            (0.05, 0.88, 1.08),
            (-0.06, 1.04, 0.82),
            (0.09, 0.76, 1.12),
            (-0.03, 0.60, 1.18),
        ]

        let spotlightItem =
            currentSpotlightIndex.flatMap { items.indices.contains($0) ? items[$0] : nil } ?? items.first
        var rng = ColorAuraRNG(seed: makeColorAuraSeed(item: spotlightItem))

        for (idx, blob) in colorAuraBlobs.enumerated() {
            let offset = baseOffsets[idx % baseOffsets.count]
            let specJitter = colorAuraSpecs.indices.contains(idx) ? colorAuraSpecs[idx].hueJitter : 0
            let gameJitter = rng.nextCGFloat(in: -0.02 ... 0.02)
            let rawHue = h + offset.hue + specJitter + gameJitter
            let hue = ((rawHue.truncatingRemainder(dividingBy: 1.0)) + 1.0).truncatingRemainder(
                dividingBy: 1.0
            )
            let color = NSColor(
                hue: hue,
                saturation: min(max(s * offset.satScale, 0.35), 1.0),
                brightness: min(max(b * offset.briScale, 0.40), 1.0),
                alpha: 1
            )
            let newColors = [
                color.withAlphaComponent(0.38).cgColor,
                color.withAlphaComponent(0.22).cgColor,
                color.withAlphaComponent(0.06).cgColor,
                Theme.background.withAlphaComponent(0.0).cgColor,
            ]
            if animated {
                let anim = CABasicAnimation(keyPath: "colors")
                anim.fromValue = blob.colors
                anim.toValue = newColors
                anim.duration = 2.4
                anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                blob.add(anim, forKey: "blobColors")
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            blob.colors = newColors
            CATransaction.commit()
        }
    }

    private func buildMosaicWall() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for tile in mosaicTiles {
            tile.container.removeFromSuperlayer()
        }
        mosaicTiles.removeAll()

        let w = max(bounds.width, 1280)
        let h = max(bounds.height, 800)
        let tileSize: CGFloat = 264
        let gap: CGFloat = 28
        let step = tileSize + gap
        let cols = Int(ceil(w * 1.45 / step)) + 2
        let rows = Int(ceil(h * 1.45 / step)) + 2
        let wallW = CGFloat(cols) * step
        let wallH = CGFloat(rows) * step

        mosaicWallLayer.bounds = CGRect(x: 0, y: 0, width: wallW, height: wallH)
        mosaicWallLayer.position = CGPoint(x: w * 0.5, y: h * 0.5)

        for r in 0 ..< rows {
            for c in 0 ..< cols {
                let container = CALayer()
                container.bounds = CGRect(x: 0, y: 0, width: tileSize, height: tileSize)
                container.position = CGPoint(
                    x: CGFloat(c) * step + tileSize * 0.5,
                    y: CGFloat(r) * step + tileSize * 0.5
                )
                container.cornerRadius = tileSize * 0.225
                container.cornerCurve = .continuous
                container.shadowOffset = .zero
                container.shadowRadius = 18
                container.shadowOpacity = 0

                let iconLayer = CALayer()
                iconLayer.frame = container.bounds
                iconLayer.cornerRadius = tileSize * 0.225
                iconLayer.cornerCurve = .continuous
                iconLayer.masksToBounds = true
                iconLayer.contentsGravity = .resizeAspectFill
                iconLayer.backgroundColor = Theme.surface.cgColor
                iconLayer.borderWidth = 2
                iconLayer.borderColor = NSColor.clear.cgColor

                let itemIndex = items.isEmpty ? -1 : ((r * cols + c) % items.count)
                if itemIndex >= 0, let icon = resolvedIcons[itemIndex] {
                    iconLayer.contents = icon
                } else if items.isEmpty {
                    iconLayer.contents = NSApp.applicationIconImage
                }

                let tintLayer = CALayer()
                tintLayer.frame = iconLayer.bounds
                tintLayer.backgroundColor = Theme.background.withAlphaComponent(0.38).cgColor
                iconLayer.addSublayer(tintLayer)

                container.addSublayer(iconLayer)
                mosaicWallLayer.addSublayer(container)

                mosaicTiles.append(
                    MosaicTileNode(
                        container: container,
                        iconLayer: iconLayer,
                        tintLayer: tintLayer,
                        itemIndex: itemIndex,
                        pulseProgress: 0
                    )
                )
            }
        }
        applyMosaicWallTransform(width: w, height: h)
        CATransaction.commit()
    }

    private func applyMosaicWallTransform(width: CGFloat, height: CGFloat) {
        var transform = CATransform3DIdentity
        transform.m34 = -1.0 / 1200.0
        let panX = sin(CGFloat(mosaicPanTime) * 0.12) * width * 0.08
        let panY = cos(CGFloat(mosaicPanTime) * 0.09) * height * 0.08
        transform = CATransform3DTranslate(transform, panX, panY, -320)
        transform = CATransform3DRotate(transform, 0.26, 1, 0, 0)
        transform = CATransform3DRotate(transform, -0.18, 0, 1, 0)
        mosaicWallLayer.transform = transform
    }

    private func stepMosaicWall(dt: CFTimeInterval, width: CGFloat, height: CGFloat) {
        mosaicPanTime += dt
        mosaicPulseElapsed += dt

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        applyMosaicWallTransform(width: width, height: height)

        if mosaicPulseElapsed >= 1.15, !mosaicTiles.isEmpty {
            mosaicPulseElapsed = 0
            let pick = Int.random(in: 0 ..< mosaicTiles.count)
            mosaicTiles[pick].pulseProgress = 1.0
            if !items.isEmpty, Int.random(in: 0 ..< 3) == 0 {
                let nextItem = Int.random(in: 0 ..< items.count)
                mosaicTiles[pick].itemIndex = nextItem
                mosaicTiles[pick].iconLayer.contents = resolvedIcons[nextItem]
                let flip = CABasicAnimation(keyPath: "transform.rotation.y")
                flip.fromValue = 0.0
                flip.toValue = CGFloat.pi * 2
                flip.duration = 0.85
                flip.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                mosaicTiles[pick].container.add(flip, forKey: "tileFlip")
            }
        }

        for idx in mosaicTiles.indices where mosaicTiles[idx].pulseProgress > 0 {
            mosaicTiles[idx].pulseProgress = max(mosaicTiles[idx].pulseProgress - CGFloat(dt) * 0.35, 0)
            let p = mosaicTiles[idx].pulseProgress
            let glow = sin(p * .pi)
            let itemIdx = mosaicTiles[idx].itemIndex
            let accent = (itemIdx >= 0 ? resolvedAccents[itemIdx] : nil) ?? currentAccentColor

            let scale = 1.0 + 0.09 * glow
            mosaicTiles[idx].container.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
            mosaicTiles[idx].container.zPosition = glow * 20
            mosaicTiles[idx].container.shadowColor = accent.cgColor
            mosaicTiles[idx].container.shadowOpacity = Float(0.75 * glow)
            mosaicTiles[idx].iconLayer.borderColor = accent.withAlphaComponent(0.95 * glow).cgColor
            let tintAlpha = 0.38 * (1.0 - glow)
            mosaicTiles[idx].tintLayer.backgroundColor =
                Theme.background.withAlphaComponent(tintAlpha).cgColor
        }
        CATransaction.commit()
    }

    private func stepConstellationMist(now: CFTimeInterval, width: CGFloat, height: CGFloat) {
        let anchors: [(cx: CGFloat, cy: CGFloat, fx: CGFloat, fy: CGFloat)] = [
            (0.28, 0.65, 0.09, 0.07),
            (0.68, 0.42, 0.07, 0.10),
            (0.45, 0.30, 0.11, 0.06),
            (0.78, 0.72, 0.08, 0.09),
        ]
        let t = CGFloat(now)
        for (idx, mist) in constellationMistBlobs.enumerated() where anchors.indices.contains(idx) {
            let a = anchors[idx]
            let x = (a.cx + sin(t * a.fx + CGFloat(idx) * 1.5) * 0.16) * width
            let y = (a.cy + cos(t * a.fy + CGFloat(idx) * 2.1) * 0.14) * height
            mist.position = CGPoint(x: x, y: y)
        }
    }

    private func buildStarfield() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for star in starfieldNodes {
            star.layer.removeFromSuperlayer()
        }
        starfieldNodes.removeAll()

        let count = 26
        let baseSide: CGFloat = 88
        for i in 0 ..< count {
            let starLayer = CALayer()
            starLayer.bounds = CGRect(x: 0, y: 0, width: baseSide, height: baseSide)
            starLayer.cornerRadius = baseSide * 0.225
            starLayer.cornerCurve = .continuous
            starLayer.masksToBounds = true
            starLayer.contentsGravity = .resizeAspectFill
            starLayer.backgroundColor = Theme.surface.cgColor

            let fadeLayer = CALayer()
            fadeLayer.frame = starLayer.bounds
            starLayer.addSublayer(fadeLayer)

            let itemIndex = items.isEmpty ? -1 : Int.random(in: 0 ..< items.count)
            if itemIndex >= 0, let icon = resolvedIcons[itemIndex] {
                starLayer.contents = icon
            } else if items.isEmpty {
                starLayer.contents = NSApp.applicationIconImage
            }

            let coords = randomStarDirection()
            let initialZ = CGFloat(i + 1) / CGFloat(count) * 2.25 + 0.15
            starfieldLayer.addSublayer(starLayer)
            starfieldNodes.append(
                StarfieldNode(
                    layer: starLayer,
                    fadeLayer: fadeLayer,
                    itemIndex: itemIndex,
                    x: coords.x,
                    y: coords.y,
                    z: initialZ,
                    speed: CGFloat.random(in: 0.14 ... 0.22)
                )
            )
        }
        stepStarfield(dt: 0, width: max(bounds.width, 1280), height: max(bounds.height, 800))
        CATransaction.commit()
    }

    private func randomStarDirection() -> CGPoint {
        let angle = CGFloat.random(in: 0 ..< (2 * .pi))
        let radius = CGFloat.random(in: 0.14 ... 0.95)
        return CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
    }

    private func stepStarfield(dt: CFTimeInterval, width: CGFloat, height: CGFloat) {
        let cx = width * 0.5
        let cy = height * 0.5
        let spread = min(width, height) * 0.52
        let spawnZ: CGFloat = 2.4

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for idx in starfieldNodes.indices {
            starfieldNodes[idx].z -= starfieldNodes[idx].speed * dt
            let z = starfieldNodes[idx].z
            let px = cx + (starfieldNodes[idx].x / max(z, 0.01)) * spread
            let py = cy + (starfieldNodes[idx].y / max(z, 0.01)) * spread
            let scale = 0.62 / max(z, 0.05)
            let half = (starfieldNodes[idx].layer.bounds.width * scale) * 0.5

            if z <= 0.05 || px < -half || px > width + half || py < -half || py > height + half {
                let coords = randomStarDirection()
                starfieldNodes[idx].x = coords.x
                starfieldNodes[idx].y = coords.y
                starfieldNodes[idx].z = spawnZ
                if !items.isEmpty {
                    let nextItem = Int.random(in: 0 ..< items.count)
                    starfieldNodes[idx].itemIndex = nextItem
                    starfieldNodes[idx].layer.contents = resolvedIcons[nextItem]
                }
            }

            let curZ = starfieldNodes[idx].z
            let curPx = cx + (starfieldNodes[idx].x / curZ) * spread
            let curPy = cy + (starfieldNodes[idx].y / curZ) * spread
            let curScale = 0.62 / curZ
            let fadeInOpacity = Float(min(max((spawnZ - curZ) / 0.75, 0), 1))
            let fadeAlpha = min(max((curZ - 0.18) / 1.45, 0), 0.90)

            starfieldNodes[idx].layer.position = CGPoint(x: curPx, y: curPy)
            starfieldNodes[idx].layer.setAffineTransform(CGAffineTransform(scaleX: curScale, y: curScale))
            starfieldNodes[idx].layer.opacity = fadeInOpacity
            starfieldNodes[idx].layer.zPosition = CGFloat(spawnZ + 0.1 - curZ)
            starfieldNodes[idx].fadeLayer.backgroundColor =
                Theme.background.withAlphaComponent(fadeAlpha).cgColor
        }
        CATransaction.commit()
    }

    private func buildPixelDust() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for mote in pixelDustNodes {
            mote.layer.removeFromSuperlayer()
        }
        pixelDustNodes.removeAll()

        let w = max(bounds.width, 1280)
        let h = max(bounds.height, 800)
        let count = 128

        for i in 0 ..< count {
            let depthTier = i % 3
            let isAccent = !i.isMultiple(of: 3)
            let isSquircle = (i / 3).isMultiple(of: 2)
            let isWarmHighlight = isAccent && i.isMultiple(of: 5)

            let size: CGFloat
            let vy: CGFloat
            let peakOpacity: Float
            switch depthTier {
            case 0: // Far tiny dust
                size = CGFloat.random(in: 2.5 ... 4.5)
                vy = CGFloat.random(in: 14 ... 24)
                peakOpacity = isAccent ? 0.48 : 0.24
            case 1: // Mid-ground motes
                size = CGFloat.random(in: 5 ... 8)
                vy = CGFloat.random(in: 26 ... 38)
                peakOpacity = isAccent ? 0.72 : 0.36
            default: // Near glowing embers
                size = CGFloat.random(in: 8 ... 13)
                vy = CGFloat.random(in: 38 ... 56)
                peakOpacity = isAccent ? 0.90 : 0.45
            }

            let moteColor: NSColor =
                if isWarmHighlight {
                    Theme.cream
                } else if isAccent {
                    currentAccentColor
                } else {
                    Theme.nxWhite
                }

            let moteLayer = CALayer()
            moteLayer.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            if isSquircle {
                moteLayer.cornerRadius = size * 0.225
                moteLayer.cornerCurve = .continuous
            }
            moteLayer.backgroundColor = moteColor.cgColor
            if isAccent {
                moteLayer.shadowColor = moteColor.cgColor
                moteLayer.shadowOpacity = depthTier == 2 ? 0.85 : 0.55
                moteLayer.shadowRadius = depthTier == 2 ? 10 : 5
                moteLayer.shadowOffset = .zero
            }
            moteLayer.opacity = 0

            let lifetime = TimeInterval.random(in: 11 ... 18)
            let startX = CGFloat.random(in: 0 ... w)
            let startY = CGFloat.random(in: 0 ... (h * 0.75))
            moteLayer.position = CGPoint(x: startX, y: startY)
            pixelDustLayer.addSublayer(moteLayer)

            pixelDustNodes.append(
                PixelDustNode(
                    layer: moteLayer,
                    x: startX,
                    y: startY,
                    vx: CGFloat.random(in: -8 ... 8),
                    vy: vy,
                    age: TimeInterval(i) / TimeInterval(count) * lifetime,
                    lifetime: lifetime,
                    peakOpacity: peakOpacity,
                    isAccent: isAccent
                )
            )
        }
        stepPixelDust(dt: 0, width: w, height: h)
        CATransaction.commit()
    }

    private func stepPixelDust(dt: CFTimeInterval, width: CGFloat, height: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for idx in pixelDustNodes.indices {
            pixelDustNodes[idx].age += dt
            if pixelDustNodes[idx].age >= pixelDustNodes[idx].lifetime {
                pixelDustNodes[idx].age = 0
                pixelDustNodes[idx].x = CGFloat.random(in: 0 ... width)
                pixelDustNodes[idx].y = CGFloat.random(in: 0 ... (height * 0.75))
                if pixelDustNodes[idx].isAccent {
                    let color = idx.isMultiple(of: 5) ? Theme.cream : currentAccentColor
                    pixelDustNodes[idx].layer.backgroundColor = color.cgColor
                    pixelDustNodes[idx].layer.shadowColor = color.cgColor
                }
            }

            pixelDustNodes[idx].x += pixelDustNodes[idx].vx * dt
            pixelDustNodes[idx].y += pixelDustNodes[idx].vy * dt

            let t = pixelDustNodes[idx].age / pixelDustNodes[idx].lifetime
            let fadeIn = min(t / 0.14, 1.0)
            let fadeOut = max(min((1.0 - t) / 0.22, 1.0), 0.0)
            let opacity = pixelDustNodes[idx].peakOpacity * Float(fadeIn * fadeOut)

            pixelDustNodes[idx].layer.position = CGPoint(
                x: pixelDustNodes[idx].x, y: pixelDustNodes[idx].y
            )
            pixelDustNodes[idx].layer.opacity = opacity
        }
        CATransaction.commit()
    }

    // MARK: - Attract Mode Showcase

    private func clearAttractMetadata() {
        publisherYearLabel.stringValue = ""
        publisherYearLabel.alphaValue = 0
    }

    private func applyAttractMetadata(_ metadata: GameMetadata?) {
        clearAttractMetadata()
        guard let metadata else { return }

        var subParts: [String] = []
        if let publisher = metadata.publisher, !publisher.isEmpty {
            subParts.append(publisher)
        }
        if let year = metadata.releaseYear {
            subParts.append(year)
        }
        if !subParts.isEmpty {
            publisherYearLabel.stringValue = subParts.joined(separator: " · ")
        }

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.25
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            self.publisherYearLabel.animator().alphaValue = subParts.isEmpty ? 0 : 1
        }
    }

    private func loadShowcaseMetadata(for item: ScreensaverGameItem) {
        attractLoadTask?.cancel()
        attractScreenshots.removeAll()
        attractSlideIndex = 0
        attractSlideElapsed = 0
        clearAttractMetadata()

        if currentStyle == .attractMode {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for imgLayer in [attractLayerA, attractLayerB] {
                imgLayer.removeAllAnimations()
                imgLayer.contents = nil
                imgLayer.opacity = 0
            }
            CATransaction.commit()
        }

        let titleID = item.entry.titleID
        guard !titleID.isEmpty else { return }
        let networkAllowed = allowNetwork
        let needsScreenshots = currentStyle == .attractMode

        attractLoadTask = Task { [weak self] in
            let meta = await MetadataService.shared.cachedMetadata(for: titleID)
            if Task.isCancelled {
                return
            }

            await MainActor.run { [weak self] in
                guard let self, isActive, currentSpotlightGame?.titleID == titleID else { return }
                applyAttractMetadata(meta)
            }

            guard needsScreenshots else { return }

            var slides: [NSImage] = []
            if let meta, !meta.screenshotURLs.isEmpty {
                let maxSlides = min(meta.screenshotURLs.count, 4)
                for idx in 0 ..< maxSlides {
                    if Task.isCancelled {
                        return
                    }
                    if let img = await MetadataService.shared.loadFullResolutionScreenshot(
                        for: titleID,
                        index: idx,
                        allowNetwork: networkAllowed
                    ) {
                        slides.append(img)
                        if idx == 0 {
                            await MainActor.run { [weak self] in
                                guard let self, isActive, currentSpotlightGame?.titleID == titleID else { return }
                                attractScreenshots = slides
                                showAttractSlide(img, animated: true)
                            }
                        }
                    }
                }
            }

            if slides.isEmpty,
               let artwork = await MetadataService.shared.loadArtwork(
                   for: titleID,
                   allowNetwork: networkAllowed
               ).banner
            {
                slides.append(artwork)
            }

            if Task.isCancelled {
                return
            }
            await MainActor.run { [weak self] in
                guard let self, isActive, currentSpotlightGame?.titleID == titleID else { return }
                if attractScreenshots.isEmpty, let first = slides.first {
                    attractScreenshots = slides
                    showAttractSlide(first, animated: true)
                } else if !slides.isEmpty {
                    attractScreenshots = slides
                }
            }
        }
    }

    private func showAttractSlide(_ image: NSImage, animated: Bool) {
        let incoming = attractUsingLayerA ? attractLayerA : attractLayerB
        let outgoing = attractUsingLayerA ? attractLayerB : attractLayerA
        attractUsingLayerA.toggle()

        incoming.removeAllAnimations()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        incoming.contents = image
        incoming.frame = attractBackdropContainer.bounds
        incoming.opacity = animated ? 0 : 1
        CATransaction.commit()

        let startScale: CGFloat = 1.04
        let endScale: CGFloat = 1.14
        let panX: CGFloat = Bool.random() ? 18 : -18
        let panY: CGFloat = Bool.random() ? 10 : -10

        let kenBurns = CABasicAnimation(keyPath: "transform")
        kenBurns.fromValue = CATransform3DMakeScale(startScale, startScale, 1)
        kenBurns.toValue = CATransform3DTranslate(
            CATransform3DMakeScale(endScale, endScale, 1),
            panX,
            panY,
            0
        )
        kenBurns.duration = attractSlideDuration + 1.0
        kenBurns.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        kenBurns.fillMode = .forwards
        kenBurns.isRemovedOnCompletion = false
        incoming.add(kenBurns, forKey: "kenBurns")

        if animated {
            let fadeIn = CABasicAnimation(keyPath: "opacity")
            fadeIn.fromValue = 0
            fadeIn.toValue = 1
            fadeIn.duration = 0.9
            incoming.opacity = 1
            incoming.add(fadeIn, forKey: "slideFade")

            let fadeOut = CABasicAnimation(keyPath: "opacity")
            fadeOut.fromValue = outgoing.opacity
            fadeOut.toValue = 0
            fadeOut.duration = 0.9
            outgoing.opacity = 0
            outgoing.add(fadeOut, forKey: "slideFade")
        } else {
            outgoing.opacity = 0
        }
    }

    private func loadMissingIconsAsync() {
        let missing = items.enumerated().compactMap { idx, item -> (Int, URL?, URL)? in
            guard resolvedIcons[idx] == nil else { return nil }
            return (idx, item.entry.iconURL, item.entry.appURL)
        }
        guard !missing.isEmpty else { return }

        iconLoadTask = Task.detached(priority: .utility) { [weak self] in
            for (idx, iconURL, appURL) in missing {
                if Task.isCancelled {
                    return
                }
                let raw: NSImage =
                    if let iconURL, let img = NSImage(contentsOf: iconURL) {
                        img
                    } else {
                        NSWorkspace.shared.icon(forFile: appURL.path)
                    }
                let normalized = raw.trimmedToOpaqueBounds().aspectFilledSquareIfNearSquare()
                let accent = normalized.image.vibrantAccentColor()
                if Task.isCancelled {
                    return
                }

                await MainActor.run { [weak self] in
                    guard let self, isActive, !Task.isCancelled else { return }
                    resolvedIcons[idx] = normalized.image
                    if let accent {
                        resolvedAccents[idx] = accent
                    }

                    CATransaction.begin()
                    CATransaction.setDisableActions(true)
                    for node in nodes where node.itemIndex == idx {
                        node.layer.contents = normalized.image
                    }
                    for star in starfieldNodes where star.itemIndex == idx {
                        star.layer.contents = normalized.image
                    }
                    for tile in mosaicTiles where tile.itemIndex == idx {
                        tile.iconLayer.contents = normalized.image
                    }
                    if currentSpotlightIndex == idx {
                        setSpotlightContents(
                            icon: normalized.image,
                            accent: accent ?? Theme.nxCyan
                        )
                    }
                    CATransaction.commit()
                }
            }
        }
    }

    // MARK: - Clock

    private func startClock() {
        updateClock()
        let seconds = Calendar.current.component(.second, from: Date())
        let delay = TimeInterval(max(1, 60 - seconds))
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(wallDeadline: .now() + delay, repeating: 60.0, leeway: .seconds(1))
        timer.setEventHandler { [weak self] in
            self?.updateClock()
        }
        clockTimer = timer
        timer.resume()
    }

    private func updateClock() {
        clockLabel.stringValue = clockFormatter.string(from: Date())
    }
}
