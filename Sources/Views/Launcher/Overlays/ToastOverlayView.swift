import AppKit
import QuartzCore

final class ToastOverlayView: NSView {
    private let stack = NSStackView()
    private let scanSpinner = NSProgressIndicator()
    private let avatarContainer = NSView()
    private let avatarImageView = NSImageView()
    private let iconView = NSImageView()
    private let label = NSTextField(labelWithString: "")
    private var dismissTask: Task<Void, Never>?
    private var isShowingScanToast = false
    private var isDismissing = false
    private var animationGeneration = 0
    private var currentScale: CGFloat = 1.0
    private var leadingConstraint: NSLayoutConstraint?
    private var trailingConstraint: NSLayoutConstraint?
    private var topConstraint: NSLayoutConstraint?
    private var bottomConstraint: NSLayoutConstraint?
    private var maxWidthConstraint: NSLayoutConstraint?
    private var avatarWidthConstraint: NSLayoutConstraint?
    private var avatarHeightConstraint: NSLayoutConstraint?
    private var avatarImageInsets: [NSLayoutConstraint] = []

    private static let baseFontSize: CGFloat = 24
    private static let baseIconSize: CGFloat = 24
    private static let baseAvatarSize: CGFloat = 36
    private static let baseAvatarInset: CGFloat = 3
    private static let baseSpacing: CGFloat = 12
    private static let baseHPad: CGFloat = 26
    private static let baseVPad: CGFloat = 14
    private static let baseCornerRadius: CGFloat = 26
    private static let baseMaxWidth: CGFloat = 780

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        dismissTask?.cancel()
    }

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = NSColor(white: 0.08, alpha: 0.94).cgColor
        layer?.cornerRadius = Self.baseCornerRadius
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1.25
        layer?.borderColor = NSColor(white: 1.0, alpha: 0.16).cgColor
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.55
        layer?.shadowRadius = 14
        layer?.shadowOffset = CGSize(width: 0, height: -3)
        isHidden = true
        alphaValue = 0
        translatesAutoresizingMaskIntoConstraints = false

        scanSpinner.style = .spinning
        scanSpinner.controlSize = .small
        scanSpinner.isIndeterminate = true
        scanSpinner.appearance = NSAppearance(named: .darkAqua)
        scanSpinner.translatesAutoresizingMaskIntoConstraints = false
        scanSpinner.isHidden = true

        avatarContainer.wantsLayer = true
        avatarContainer.layer?.cornerRadius = Self.baseAvatarSize / 2
        avatarContainer.layer?.cornerCurve = .continuous
        avatarContainer.layer?.borderWidth = 2
        avatarContainer.layer?.backgroundColor = Theme.background.cgColor
        avatarContainer.translatesAutoresizingMaskIntoConstraints = false
        avatarContainer.isHidden = true

        avatarImageView.imageAlignment = .alignCenter
        avatarImageView.imageScaling = .scaleProportionallyUpOrDown
        avatarImageView.translatesAutoresizingMaskIntoConstraints = false
        avatarContainer.addSubview(avatarImageView)

        iconView.symbolConfiguration = .init(pointSize: Self.baseIconSize, weight: .semibold)
        iconView.contentTintColor = Theme.nxWhite
        iconView.translatesAutoresizingMaskIntoConstraints = false

        label.font = .systemFont(ofSize: Self.baseFontSize, weight: .semibold)
        label.textColor = Theme.nxWhite
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false

        stack.orientation = .horizontal
        stack.spacing = Self.baseSpacing
        stack.alignment = .centerY
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(scanSpinner)
        stack.addArrangedSubview(avatarContainer)
        stack.addArrangedSubview(iconView)
        stack.addArrangedSubview(label)
        addSubview(stack)

        let leading = stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.baseHPad)
        let trailing = stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.baseHPad)
        let top = stack.topAnchor.constraint(equalTo: topAnchor, constant: Self.baseVPad)
        let bottom = stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Self.baseVPad)
        let maxWidth = widthAnchor.constraint(lessThanOrEqualToConstant: Self.baseMaxWidth)
        let avatarW = avatarContainer.widthAnchor.constraint(equalToConstant: Self.baseAvatarSize)
        let avatarH = avatarContainer.heightAnchor.constraint(equalToConstant: Self.baseAvatarSize)
        let imgLead = avatarImageView.leadingAnchor.constraint(equalTo: avatarContainer.leadingAnchor, constant: Self.baseAvatarInset)
        let imgTrail = avatarImageView.trailingAnchor.constraint(equalTo: avatarContainer.trailingAnchor, constant: -Self.baseAvatarInset)
        let imgTop = avatarImageView.topAnchor.constraint(equalTo: avatarContainer.topAnchor, constant: Self.baseAvatarInset)
        let imgBot = avatarImageView.bottomAnchor.constraint(equalTo: avatarContainer.bottomAnchor, constant: -Self.baseAvatarInset)
        leadingConstraint = leading
        trailingConstraint = trailing
        topConstraint = top
        bottomConstraint = bottom
        maxWidthConstraint = maxWidth
        avatarWidthConstraint = avatarW
        avatarHeightConstraint = avatarH
        avatarImageInsets = [imgLead, imgTrail, imgTop, imgBot]

        NSLayoutConstraint.activate([
            leading, trailing, top, bottom, maxWidth,
            avatarW, avatarH,
            imgLead, imgTrail, imgTop, imgBot,
        ])
    }

    override func layout() {
        super.layout()
        layer?.updateRoundedShadowPath()
    }

    func updateLayout(for viewportSize: CGSize) {
        guard viewportSize.width > 0, viewportSize.height > 0 else { return }
        let scale = min(max(viewportSize.height / 1080.0, 0.88), 1.5)
        maxWidthConstraint?.constant = floor(min(viewportSize.width * 0.62, Self.baseMaxWidth * scale))
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale

        layer?.cornerRadius = Self.baseCornerRadius * scale
        iconView.symbolConfiguration = .init(pointSize: round(Self.baseIconSize * scale), weight: .semibold)
        label.font = .systemFont(ofSize: round(Self.baseFontSize * scale), weight: .semibold)
        stack.spacing = round(Self.baseSpacing * scale)

        let avatarSize = round(Self.baseAvatarSize * scale)
        avatarWidthConstraint?.constant = avatarSize
        avatarHeightConstraint?.constant = avatarSize
        avatarContainer.layer?.cornerRadius = avatarSize / 2
        avatarContainer.layer?.borderWidth = max(1.5, round(2 * scale * 2) / 2)
        let inset = round(Self.baseAvatarInset * scale)
        if avatarImageInsets.count == 4 {
            avatarImageInsets[0].constant = inset
            avatarImageInsets[1].constant = -inset
            avatarImageInsets[2].constant = inset
            avatarImageInsets[3].constant = -inset
        }

        let hPad = round(Self.baseHPad * scale)
        let vPad = round(Self.baseVPad * scale)
        leadingConstraint?.constant = hPad
        trailingConstraint?.constant = -hPad
        topConstraint?.constant = vPad
        bottomConstraint?.constant = -vPad
    }

    func setScanning(_ scanning: Bool) {
        if scanning {
            dismissTask?.cancel()
            dismissTask = nil
            isShowingScanToast = true
            label.stringValue = "Scanning…"
            avatarImageView.image = nil
            avatarContainer.isHidden = true
            iconView.image = nil
            iconView.isHidden = true
            scanSpinner.isHidden = false
            scanSpinner.startAnimation(nil)
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.16).cgColor
            present()
        } else {
            scanSpinner.stopAnimation(nil)
            scanSpinner.isHidden = true
            if isShowingScanToast {
                isShowingScanToast = false
                hide()
            }
        }
    }

    func show(
        _ message: String,
        symbol: String? = nil,
        style: ToastStyle = .info,
        duration: TimeInterval = 2.6
    ) {
        dismissTask?.cancel()
        isShowingScanToast = false
        scanSpinner.stopAnimation(nil)
        scanSpinner.isHidden = true

        label.stringValue = message
        avatarImageView.image = nil
        avatarContainer.isHidden = true
        if let symbol, let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) {
            iconView.image = image
            iconView.isHidden = false
        } else {
            iconView.image = nil
            iconView.isHidden = true
        }

        switch style {
        case .info:
            iconView.contentTintColor = Theme.nxWhite
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.16).cgColor
        case .success:
            iconView.contentTintColor = NSColor(srgbRed: 0.44, green: 0.88, blue: 0.60, alpha: 1.0)
            layer?.borderColor = NSColor(srgbRed: 0.44, green: 0.88, blue: 0.60, alpha: 0.35).cgColor
        case .error:
            iconView.contentTintColor = NSColor(srgbRed: 1.0, green: 0.44, blue: 0.44, alpha: 1.0)
            layer?.borderColor = NSColor(srgbRed: 1.0, green: 0.44, blue: 0.44, alpha: 0.45).cgColor
        }

        present()

        dismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
            guard let self, !Task.isCancelled else { return }
            hide()
        }
    }

    func showProfile(_ message: String, profile: PlayerProfile, duration: TimeInterval = 2.6) {
        dismissTask?.cancel()
        isShowingScanToast = false
        scanSpinner.stopAnimation(nil)
        scanSpinner.isHidden = true
        iconView.image = nil
        iconView.isHidden = true

        label.stringValue = message
        let accent = profile.accentColor.nsColor
        avatarImageView.image = NSImage(named: profile.avatar.assetName)
        avatarContainer.layer?.borderColor = accent.withAlphaComponent(0.95).cgColor
        avatarContainer.isHidden = false
        layer?.borderColor = accent.withAlphaComponent(0.45).cgColor

        present()

        dismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
            guard let self, !Task.isCancelled else { return }
            hide()
        }
    }

    func hide() {
        dismissTask?.cancel()
        dismissTask = nil
        guard !isHidden, !isDismissing else { return }
        isDismissing = true
        animationGeneration += 1
        let token = animationGeneration
        let timing = CAMediaTimingFunction(name: .easeOut)
        let targetTransform = CATransform3DMakeTranslation(0, -6 * currentScale, 0)
        let duration: CFTimeInterval = 0.18

        let fromTransform = layer?.presentation()?.transform ?? layer?.transform ?? CATransform3DIdentity
        let fromOpacity = layer?.presentation()?.opacity ?? layer?.opacity ?? Float(alphaValue)

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, animationGeneration == token else { return }
            isDismissing = false
            isHidden = true
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer?.transform = CATransform3DIdentity
            layer?.opacity = 1
            alphaValue = 1
            CATransaction.commit()
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.removeAnimation(forKey: "transform")
        layer?.removeAnimation(forKey: "opacity")
        layer?.transform = targetTransform
        layer?.opacity = 0
        CATransaction.commit()

        layer?.animateKeyPath(
            "transform",
            from: NSValue(caTransform3D: fromTransform),
            to: NSValue(caTransform3D: targetTransform),
            duration: duration,
            timing: timing
        )
        layer?.animateKeyPath(
            "opacity",
            from: fromOpacity,
            to: Float(0),
            duration: duration,
            timing: timing
        )
        CATransaction.commit()
    }

    private func present() {
        let wasHidden = isHidden || (layer?.presentation()?.opacity ?? layer?.opacity ?? Float(alphaValue)) < 0.05
        isDismissing = false
        animationGeneration += 1
        isHidden = false
        layoutSubtreeIfNeeded()

        let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
        let duration: CFTimeInterval = 0.20
        let fromTransform = wasHidden
            ? CATransform3DMakeTranslation(0, -8 * currentScale, 0)
            : (layer?.presentation()?.transform ?? layer?.transform ?? CATransform3DIdentity)
        let fromOpacity: Float = wasHidden
            ? 0
            : (layer?.presentation()?.opacity ?? layer?.opacity ?? Float(alphaValue))

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.removeAnimation(forKey: "transform")
        layer?.removeAnimation(forKey: "opacity")
        alphaValue = 1
        layer?.transform = CATransform3DIdentity
        layer?.opacity = 1
        CATransaction.commit()

        layer?.animateKeyPath(
            "transform",
            from: NSValue(caTransform3D: fromTransform),
            to: NSValue(caTransform3D: CATransform3DIdentity),
            duration: duration,
            timing: timing
        )
        layer?.animateKeyPath(
            "opacity",
            from: fromOpacity,
            to: Float(1),
            duration: duration,
            timing: timing
        )
    }
}
