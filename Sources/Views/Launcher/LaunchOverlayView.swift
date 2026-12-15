import AppKit
import QuartzCore

private final class LaunchSweepBarView: NSView {
    private let trackLayer = CALayer()
    private let sweepLayer = CAGradientLayer()
    private var accentColor: NSColor = Theme.nxWhite
    private var isAnimating = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true

        trackLayer.cornerRadius = 2
        trackLayer.cornerCurve = .continuous
        trackLayer.backgroundColor = NSColor(white: 1.0, alpha: 0.14).cgColor
        layer?.addSublayer(trackLayer)

        sweepLayer.startPoint = CGPoint(x: 0, y: 0.5)
        sweepLayer.endPoint = CGPoint(x: 1, y: 0.5)
        sweepLayer.locations = [0.0, 0.28, 0.72, 1.0]
        sweepLayer.cornerRadius = 2
        sweepLayer.cornerCurve = .continuous
        trackLayer.addSublayer(sweepLayer)
        trackLayer.masksToBounds = true
        applyAccentColor()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        sweepLayer.removeAllAnimations()
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: 220, height: 4)
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trackLayer.frame = bounds
        let sweepWidth = max(48, bounds.width * 0.42)
        sweepLayer.bounds = CGRect(x: 0, y: 0, width: sweepWidth, height: bounds.height)
        sweepLayer.position = CGPoint(x: -sweepWidth * 0.5, y: bounds.midY)
        CATransaction.commit()
        if isAnimating {
            restartSweepAnimation()
        }
    }

    func configure(accentColor: NSColor) {
        self.accentColor = accentColor
        applyAccentColor()
    }

    func startAnimation() {
        isAnimating = true
        layoutSubtreeIfNeeded()
        restartSweepAnimation()
    }

    func stopAnimation() {
        isAnimating = false
        sweepLayer.removeAllAnimations()
    }

    private func applyAccentColor() {
        let srgb = accentColor.usingColorSpace(.sRGB) ?? Theme.nxWhite
        let edge = srgb.withAlphaComponent(0.0).cgColor
        let core = srgb.withAlphaComponent(0.95).cgColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sweepLayer.colors = [edge, core, core, edge]
        CATransaction.commit()
    }

    private func restartSweepAnimation() {
        sweepLayer.removeAllAnimations()
        let width = bounds.width
        let sweepWidth = sweepLayer.bounds.width
        guard width > 0, sweepWidth > 0 else { return }

        let anim = CABasicAnimation(keyPath: "position.x")
        anim.fromValue = -sweepWidth * 0.5
        anim.toValue = width + sweepWidth * 0.5
        anim.duration = 1.15
        anim.repeatCount = .infinity
        anim.timingFunction = CAMediaTimingFunction(controlPoints: 0.45, 0.05, 0.55, 0.95)
        anim.isRemovedOnCompletion = false
        sweepLayer.add(anim, forKey: "sweep")
    }
}

final class LaunchOverlayView: NSView {
    private let tintLayer = CAGradientLayer()
    private let vignetteLayer = CAGradientLayer()
    private let glowLayer = CAGradientLayer()
    private let blackoutLayer = CALayer()
    private let contentContainer = CALayer()
    private let iconView = NSImageView()
    private let titleLabel = NSTextField(wrappingLabelWithString: "")
    private let statusStack = NSStackView()
    private let sweepBar = LaunchSweepBarView()
    private let statusLabel = NSTextField(labelWithString: "Launching")
    private let cancelHintStack = NSStackView()
    private var isReturningFromLaunch = false
    var onCancelLaunch: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false
        isHidden = true

        contentContainer.opacity = 1
        layer?.addSublayer(contentContainer)

        tintLayer.startPoint = CGPoint(x: 0.5, y: 1.0)
        tintLayer.endPoint = CGPoint(x: 0.5, y: 0.0)
        contentContainer.addSublayer(tintLayer)

        vignetteLayer.type = .radial
        vignetteLayer.locations = [0.0, 0.55, 1.0]
        contentContainer.addSublayer(vignetteLayer)

        glowLayer.type = .radial
        glowLayer.locations = [0.0, 0.45, 1.0]
        contentContainer.addSublayer(glowLayer)

        blackoutLayer.backgroundColor = NSColor.black.cgColor
        blackoutLayer.opacity = 0
        layer?.addSublayer(blackoutLayer)

        iconView.wantsLayer = true
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.layer?.cornerRadius = 36
        iconView.layer?.cornerCurve = .continuous
        iconView.layer?.masksToBounds = true
        iconView.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = .systemFont(ofSize: 34, weight: .bold)
        titleLabel.textColor = Theme.nxWhite
        titleLabel.isSelectable = false
        titleLabel.alignment = .center
        titleLabel.maximumNumberOfLines = 2
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.font = .systemFont(ofSize: 22, weight: .medium)
        statusLabel.textColor = Theme.mutedText
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        sweepBar.translatesAutoresizingMaskIntoConstraints = false

        cancelHintStack.orientation = .horizontal
        cancelHintStack.alignment = .centerY
        cancelHintStack.setHuggingPriority(.required, for: .horizontal)
        cancelHintStack.translatesAutoresizingMaskIntoConstraints = false

        statusStack.orientation = .vertical
        statusStack.spacing = 12
        statusStack.alignment = .centerX
        statusStack.translatesAutoresizingMaskIntoConstraints = false
        statusStack.addArrangedSubview(statusLabel)
        statusStack.addArrangedSubview(sweepBar)
        statusStack.addArrangedSubview(cancelHintStack)

        addSubview(iconView)
        addSubview(titleLabel)
        addSubview(statusStack)

        NSLayoutConstraint.activate([
            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -48),
            iconView.widthAnchor.constraint(equalToConstant: 440),
            iconView.heightAnchor.constraint(equalToConstant: 440),

            titleLabel.topAnchor.constraint(equalTo: iconView.bottomAnchor, constant: 24),
            titleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            titleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 80),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -80),
            titleLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 960),

            sweepBar.widthAnchor.constraint(equalToConstant: 220),
            sweepBar.heightAnchor.constraint(equalToConstant: 4),

            statusStack.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 14),
            statusStack.centerXAnchor.constraint(equalTo: centerXAnchor),
        ])
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        contentContainer.frame = bounds
        tintLayer.frame = bounds
        vignetteLayer.frame = bounds
        glowLayer.frame = bounds
        blackoutLayer.frame = bounds

        let w = max(1, bounds.width)
        let h = max(1, bounds.height)
        // Center radial effects behind iconView (offset +48pt in AppKit coords).
        let centerY = 0.5 + (48.0 / h)
        vignetteLayer.startPoint = CGPoint(x: 0.5, y: centerY)
        vignetteLayer.endPoint = CGPoint(x: 1.08, y: centerY + 0.58)

        let glowRadiusX = 340.0 / w
        let glowRadiusY = 340.0 / h
        glowLayer.startPoint = CGPoint(x: 0.5, y: centerY)
        glowLayer.endPoint = CGPoint(x: 0.5 + glowRadiusX, y: centerY + glowRadiusY)
        CATransaction.commit()
    }

    func updateCancelHint(glyphs: ControllerGlyphs, isControllerConnected: Bool) {
        HintStackBuilder.populateHintStack(
            cancelHintStack,
            hints: [(glyphs.b, "Cancel", "Cancel (Esc)", { [weak self] in self?.onCancelLaunch?() })],
            isControllerConnected: isControllerConnected,
            fontSize: 16,
            glyphSize: 19
        )
    }

    struct PresentationRequest {
        let game: GameEntry
        let icon: NSImage?
        let backgroundStyle: LauncherBackgroundStyle
        let averageColor: NSColor?
        let accentColor: NSColor
        let glyphs: ControllerGlyphs
        let isControllerConnected: Bool
    }

    func present(_ request: PresentationRequest) {
        updateCancelHint(glyphs: request.glyphs, isControllerConnected: request.isControllerConnected)
        isReturningFromLaunch = false

        titleLabel.stringValue = request.game.title
        iconView.image = request.icon
        configureBackdrop(
            style: request.backgroundStyle,
            averageColor: request.averageColor,
            accentColor: request.accentColor
        )
        sweepBar.configure(accentColor: request.accentColor)

        alphaValue = 1
        isHidden = false
        layoutSubtreeIfNeeded()
        sweepBar.startAnimation()

        let timing = CAMediaTimingFunction(controlPoints: 0.16, 1.0, 0.30, 1.0)
        let duration: CFTimeInterval = 0.28
        let startScale: CGFloat = 0.92
        let iconSize = iconView.bounds.size
        let startTransform = CGAffineTransform(
            translationX: iconSize.width * (1 - startScale) / 2,
            y: iconSize.height * (1 - startScale) / 2
        ).scaledBy(x: startScale, y: startScale)

        iconView.alphaValue = 1
        iconView.layer?.removeAllAnimations()
        iconView.layer?.setAffineTransform(.identity)
        iconView.layer?.cornerRadius = iconSize.width * 0.225
        iconView.layer?.shadowColor = request.accentColor.cgColor
        iconView.layer?.shadowRadius = 26
        iconView.layer?.shadowOffset = CGSize(width: 0, height: -4)
        iconView.layer?.shadowOpacity = 0.55

        animateScrimIn(duration: duration, timing: timing)
        iconView.layer?.animateKeyPath(
            "transform",
            from: NSValue(caTransform3D: CATransform3DMakeAffineTransform(startTransform)),
            to: NSValue(caTransform3D: CATransform3DIdentity),
            duration: duration,
            timing: timing
        )
        iconView.layer?.animateKeyPath(
            "opacity",
            from: Float(0),
            to: Float(1),
            duration: duration,
            timing: timing
        )

        titleLabel.alphaValue = 0
        statusStack.alphaValue = 0
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = duration
            ctx.timingFunction = timing
            titleLabel.animator().alphaValue = 1
            statusStack.animator().alphaValue = 1
        }
    }

    func dismiss(onComplete: @escaping @MainActor () -> Void) {
        guard !isHidden, !isReturningFromLaunch else { return }
        isReturningFromLaunch = true

        if iconView.image != nil {
            let timing = CAMediaTimingFunction(controlPoints: 0.16, 1.0, 0.30, 1.0)
            let duration: CFTimeInterval = 0.26
            let currentIconAlpha = Float(iconView.alphaValue)
            let endScale: CGFloat = 0.94
            let iconSize = iconView.bounds.size
            let endTransform = CGAffineTransform(
                translationX: iconSize.width * (1 - endScale) / 2,
                y: iconSize.height * (1 - endScale) / 2
            ).scaledBy(x: endScale, y: endScale)

            CATransaction.begin()
            CATransaction.setCompletionBlock { [weak self] in
                guard let self, isReturningFromLaunch else { return }
                resetState()
                onComplete()
            }

            iconView.alphaValue = 0
            iconView.layer?.setAffineTransform(endTransform)
            iconView.layer?.shadowOpacity = 0

            animateScrimOut(duration: duration, timing: timing)
            iconView.layer?.animateKeyPath(
                "transform",
                from: NSValue(caTransform3D: CATransform3DIdentity),
                to: NSValue(caTransform3D: CATransform3DMakeAffineTransform(endTransform)),
                duration: duration,
                timing: timing
            )
            iconView.layer?.animateKeyPath(
                "opacity",
                from: currentIconAlpha,
                to: Float(0),
                duration: duration,
                timing: timing
            )
            CATransaction.commit()

            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.16
                ctx.timingFunction = timing
                titleLabel.animator().alphaValue = 0
                statusStack.animator().alphaValue = 0
            }
        } else {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.28
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                animator().alphaValue = 0
            } completionHandler: { [weak self] in
                Task { @MainActor in
                    self?.resetState()
                    onComplete()
                }
            }
        }
    }

    func fadeContentToBlack() {
        guard !isHidden else { return }
        let endScale: CGFloat = 1.06
        let size = iconView.bounds.size
        let endTransform = CGAffineTransform(
            translationX: size.width * (1 - endScale) / 2,
            y: size.height * (1 - endScale) / 2
        ).scaledBy(x: endScale, y: endScale)
        let timing = CAMediaTimingFunction(name: .easeInEaseOut)

        let currentOpacity = blackoutLayer.presentation()?.opacity ?? blackoutLayer.opacity
        blackoutLayer.removeAllAnimations()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        blackoutLayer.opacity = 1
        CATransaction.commit()
        blackoutLayer.animateKeyPath("opacity", from: currentOpacity, to: Float(1), duration: 0.25, timing: timing)

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.25
            ctx.timingFunction = timing
            ctx.allowsImplicitAnimation = true
            iconView.animator().alphaValue = 0
            titleLabel.animator().alphaValue = 0
            statusStack.animator().alphaValue = 0
            iconView.layer?.setAffineTransform(endTransform)
        } completionHandler: { [weak self] in
            Task { @MainActor in
                self?.sweepBar.stopAnimation()
            }
        }
    }

    func resetState() {
        isReturningFromLaunch = false
        sweepBar.stopAnimation()
        isHidden = true
        alphaValue = 1
        layer?.removeAllAnimations()
        contentContainer.removeAllAnimations()
        blackoutLayer.removeAllAnimations()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        contentContainer.opacity = 1
        blackoutLayer.opacity = 0
        CATransaction.commit()
        iconView.alphaValue = 1
        titleLabel.alphaValue = 1
        statusStack.alphaValue = 1
        iconView.layer?.removeAllAnimations()
        iconView.layer?.setAffineTransform(.identity)
        iconView.layer?.cornerRadius = 36
        iconView.layer?.shadowOpacity = 0
        iconView.image = nil
    }

    private func configureBackdrop(
        style: LauncherBackgroundStyle,
        averageColor: NSColor?,
        accentColor: NSColor?
    ) {
        let tintColors: [CGColor]
        let vignetteColors: [CGColor]
        let glowAlpha: CGFloat

        switch style {
        case .black:
            tintColors = [NSColor.black.cgColor, NSColor.black.cgColor]
            vignetteColors = [NSColor.black.cgColor, NSColor.black.cgColor, NSColor.black.cgColor]
            glowAlpha = 0.18
        case .dynamic:
            let base = averageColor?.blended(withFraction: 0.55, of: Theme.background) ?? Theme.background
            tintColors = [
                base.withAlphaComponent(0.62).cgColor,
                Theme.background.withAlphaComponent(0.78).cgColor,
            ]
            vignetteColors = [
                NSColor(white: 0.02, alpha: 0.18).cgColor,
                NSColor(white: 0.02, alpha: 0.68).cgColor,
                NSColor(white: 0.02, alpha: 0.90).cgColor,
            ]
            glowAlpha = 0.30
        case .slate, .red, .blue, .green, .orange, .yellow, .purple, .pink:
            let swatch = style.swatchColor ?? Theme.background
            let top = swatch.blended(withFraction: 0.52, of: Theme.background) ?? Theme.background
            tintColors = [
                top.withAlphaComponent(0.68).cgColor,
                Theme.background.withAlphaComponent(0.82).cgColor,
            ]
            vignetteColors = [
                NSColor(white: 0.02, alpha: 0.22).cgColor,
                NSColor(white: 0.02, alpha: 0.70).cgColor,
                NSColor(white: 0.02, alpha: 0.92).cgColor,
            ]
            glowAlpha = 0.26
        }

        let glowBase = (accentColor ?? Theme.nxWhite).usingColorSpace(.sRGB) ?? Theme.nxWhite
        let glowColors = [
            glowBase.withAlphaComponent(glowAlpha).cgColor,
            glowBase.withAlphaComponent(glowAlpha * 0.30).cgColor,
            NSColor.clear.cgColor,
        ]

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        tintLayer.colors = tintColors
        vignetteLayer.colors = vignetteColors
        glowLayer.colors = glowColors
        blackoutLayer.opacity = 0
        CATransaction.commit()
    }

    private func animateScrimIn(duration: CFTimeInterval, timing: CAMediaTimingFunction) {
        contentContainer.removeAllAnimations()
        blackoutLayer.removeAllAnimations()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        contentContainer.opacity = 1
        blackoutLayer.opacity = 0
        CATransaction.commit()
        contentContainer.animateKeyPath("opacity", from: Float(0), to: Float(1), duration: duration, timing: timing)
    }

    private func animateScrimOut(duration: CFTimeInterval, timing: CAMediaTimingFunction) {
        let currentOpacity = contentContainer.presentation()?.opacity ?? contentContainer.opacity
        contentContainer.removeAllAnimations()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        contentContainer.opacity = 0
        CATransaction.commit()
        contentContainer.animateKeyPath(
            "opacity",
            from: currentOpacity,
            to: Float(0),
            duration: duration,
            timing: timing
        )
    }
}
