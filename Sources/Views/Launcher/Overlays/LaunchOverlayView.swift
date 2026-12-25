import AppKit
import QuartzCore

final class LaunchOverlayView: NSView {
    private let tintLayer = CAGradientLayer()
    private let vignetteLayer = CAGradientLayer()
    private let glowLayer = CAGradientLayer()
    private let blackoutLayer = CALayer()
    private let contentContainer = CALayer()
    private let iconView = NSImageView()
    private let titleLabel = NSTextField(wrappingLabelWithString: "")
    private let statusStack = NSStackView()
    private let launchStatusRow = NSStackView()
    private let sweepBar = LaunchSweepBarView()
    private let statusLabel = NSTextField(labelWithString: "Launching")
    private let profileAvatarView = NSImageView()
    private let profileNameLabel = NSTextField(labelWithString: "")
    private let cancelHintStack = NSStackView()
    private var isReturningFromLaunch = false
    private var currentScale: CGFloat = 1.0
    private var lastGlyphs = ControllerGlyphs()
    private var lastControllerConnected = false
    private var iconCenterYConstraint: NSLayoutConstraint?
    private var iconWidthConstraint: NSLayoutConstraint?
    private var iconHeightConstraint: NSLayoutConstraint?
    private var titleTopConstraint: NSLayoutConstraint?
    private var titleMaxWidthConstraint: NSLayoutConstraint?
    private var sweepWidthConstraint: NSLayoutConstraint?
    private var sweepHeightConstraint: NSLayoutConstraint?
    private var statusTopConstraint: NSLayoutConstraint?
    private var avatarWidthConstraint: NSLayoutConstraint?
    private var avatarHeightConstraint: NSLayoutConstraint?
    private var cancelBottomConstraint: NSLayoutConstraint?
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

        statusLabel.font = .systemFont(ofSize: 19, weight: .medium)
        statusLabel.textColor = Theme.nxWhite.withAlphaComponent(0.75)
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        sweepBar.translatesAutoresizingMaskIntoConstraints = false

        profileAvatarView.imageScaling = .scaleProportionallyUpOrDown
        profileAvatarView.isHidden = true
        profileAvatarView.translatesAutoresizingMaskIntoConstraints = false

        profileNameLabel.font = .systemFont(ofSize: 19, weight: .medium)
        profileNameLabel.textColor = Theme.nxWhite.withAlphaComponent(0.75)
        profileNameLabel.isHidden = true
        profileNameLabel.alignment = .center
        profileNameLabel.translatesAutoresizingMaskIntoConstraints = false

        launchStatusRow.orientation = .horizontal
        launchStatusRow.alignment = .centerY
        launchStatusRow.spacing = 6
        launchStatusRow.detachesHiddenViews = true // <-- Collapses hidden avatar/name + spacing
        launchStatusRow.setHuggingPriority(.required, for: .horizontal) // <-- Shrinks row to fit content
        launchStatusRow.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.setContentHuggingPriority(.required, for: .horizontal)
        profileNameLabel.setContentHuggingPriority(.required, for: .horizontal)

        launchStatusRow.addArrangedSubview(statusLabel)
        launchStatusRow.addArrangedSubview(profileAvatarView)
        launchStatusRow.addArrangedSubview(profileNameLabel)
        launchStatusRow.setCustomSpacing(8, after: statusLabel)

        cancelHintStack.orientation = .horizontal
        cancelHintStack.alignment = .centerY
        cancelHintStack.setHuggingPriority(.required, for: .horizontal)
        cancelHintStack.translatesAutoresizingMaskIntoConstraints = false

        statusStack.orientation = .vertical
        statusStack.spacing = 14
        statusStack.alignment = .centerX
        statusStack.translatesAutoresizingMaskIntoConstraints = false
        statusStack.addArrangedSubview(launchStatusRow)
        statusStack.addArrangedSubview(sweepBar)

        addSubview(iconView)
        addSubview(titleLabel)
        addSubview(statusStack)
        addSubview(cancelHintStack)

        let avW = profileAvatarView.widthAnchor.constraint(equalToConstant: 22)
        let avH = profileAvatarView.heightAnchor.constraint(equalToConstant: 22)
        let iconCY = iconView.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -48)
        let iconW = iconView.widthAnchor.constraint(equalToConstant: 440)
        let iconH = iconView.heightAnchor.constraint(equalToConstant: 440)
        let titleTop = titleLabel.topAnchor.constraint(equalTo: iconView.bottomAnchor, constant: 24)
        let titleMaxW = titleLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 960)
        let sweepW = sweepBar.widthAnchor.constraint(equalToConstant: 220)
        let sweepH = sweepBar.heightAnchor.constraint(equalToConstant: 4)
        let statusTop = statusStack.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 14)
        let cancelBot = cancelHintStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -40)

        avatarWidthConstraint = avW
        avatarHeightConstraint = avH
        iconCenterYConstraint = iconCY
        iconWidthConstraint = iconW
        iconHeightConstraint = iconH
        titleTopConstraint = titleTop
        titleMaxWidthConstraint = titleMaxW
        sweepWidthConstraint = sweepW
        sweepHeightConstraint = sweepH
        statusTopConstraint = statusTop
        cancelBottomConstraint = cancelBot

        NSLayoutConstraint.activate([
            avW,
            avH,

            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconCY,
            iconW,
            iconH,

            titleTop,
            titleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            titleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 80),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -80),
            titleMaxW,

            sweepW,
            sweepH,

            statusTop,
            statusStack.centerXAnchor.constraint(equalTo: centerXAnchor),

            cancelBot,
            cancelHintStack.centerXAnchor.constraint(equalTo: centerXAnchor),
        ])
    }

    override func layout() {
        super.layout()
        let scale = UIScale.factor(for: bounds.size)
        if abs(scale - currentScale) > 0.01 {
            currentScale = scale
            iconView.layer?.cornerRadius = round(36 * scale)
            titleLabel.font = .systemFont(ofSize: round(34 * scale), weight: .bold)
            statusLabel.font = .systemFont(ofSize: round(19 * scale), weight: .medium)
            profileNameLabel.font = .systemFont(ofSize: round(19 * scale), weight: .medium)
            launchStatusRow.spacing = round(6 * scale)
            launchStatusRow.setCustomSpacing(round(8 * scale), after: statusLabel)
            statusStack.spacing = round(14 * scale)
            avatarWidthConstraint?.constant = round(22 * scale)
            avatarHeightConstraint?.constant = round(22 * scale)
            iconCenterYConstraint?.constant = -round(48 * scale)
            iconWidthConstraint?.constant = round(440 * scale)
            iconHeightConstraint?.constant = round(440 * scale)
            titleTopConstraint?.constant = round(24 * scale)
            titleMaxWidthConstraint?.constant = round(960 * scale)
            sweepWidthConstraint?.constant = round(220 * scale)
            sweepHeightConstraint?.constant = max(4, round(4 * scale))
            statusTopConstraint?.constant = round(14 * scale)
            cancelBottomConstraint?.constant = -round(40 * scale)
            updateCancelHint(glyphs: lastGlyphs, isControllerConnected: lastControllerConnected)
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        contentContainer.frame = bounds
        tintLayer.frame = bounds
        vignetteLayer.frame = bounds
        glowLayer.frame = bounds
        blackoutLayer.frame = bounds

        let w = max(1, bounds.width)
        let h = max(1, bounds.height)
        // Center radial effects behind iconView (offset +48pt*scale in AppKit coords).
        let centerY = 0.5 + (48.0 * scale / h)
        vignetteLayer.startPoint = CGPoint(x: 0.5, y: centerY)
        vignetteLayer.endPoint = CGPoint(x: 1.08, y: centerY + 0.58)

        let glowRadiusX = (340.0 * scale) / w
        let glowRadiusY = (340.0 * scale) / h
        glowLayer.startPoint = CGPoint(x: 0.5, y: centerY)
        glowLayer.endPoint = CGPoint(x: 0.5 + glowRadiusX, y: centerY + glowRadiusY)
        iconView.layer?.updateRoundedShadowPath()
        CATransaction.commit()
    }

    func updateCancelHint(glyphs: ControllerGlyphs, isControllerConnected: Bool) {
        lastGlyphs = glyphs
        lastControllerConnected = isControllerConnected
        HintStackBuilder.populateHintStack(
            cancelHintStack,
            hints: [(glyphs.b, "Cancel", "Cancel (Esc)", { [weak self] in self?.onCancelLaunch?() })],
            isControllerConnected: isControllerConnected,
            fontSize: round(16 * currentScale),
            glyphSize: round(19 * currentScale)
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
        var profile: PlayerProfile?
    }

    func present(_ request: PresentationRequest) {
        updateCancelHint(glyphs: request.glyphs, isControllerConnected: request.isControllerConnected)
        isReturningFromLaunch = false

        if let profile = request.profile {
            profileAvatarView.image = NSImage(named: profile.avatar.assetName)
            profileAvatarView.isHidden = false
            statusLabel.stringValue = "Launching as"
            profileNameLabel.stringValue = profile.name
            profileNameLabel.isHidden = false
        } else {
            profileAvatarView.image = nil
            profileAvatarView.isHidden = true
            statusLabel.stringValue = "Launching"
            profileNameLabel.stringValue = ""
            profileNameLabel.isHidden = true
        }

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
        cancelHintStack.alphaValue = 0
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = duration
            ctx.timingFunction = timing
            titleLabel.animator().alphaValue = 1
            statusStack.animator().alphaValue = 1
            cancelHintStack.animator().alphaValue = 1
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
                cancelHintStack.animator().alphaValue = 0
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
            cancelHintStack.animator().alphaValue = 0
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
        cancelHintStack.alphaValue = 1
        profileAvatarView.image = nil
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
