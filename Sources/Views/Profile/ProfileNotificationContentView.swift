import AppKit
import QuartzCore

/// Visual styling returned by `ProfileNotificationContentView.apply(_:)` for the enclosing pill chrome.
struct ProfileNotificationStyle {
    let borderColor: CGColor
    let shadowColor: CGColor
    let shadowOpacity: Float
}

/// Inner notification layout shown inside `ProfileAvatarBadgeView` when morphed into a notification.
final class ProfileNotificationContentView: NSView {
    private let stack = NSStackView()
    private let scanSpinner = NSProgressIndicator()
    private let avatarContainer = NSView()
    private let avatarImageView = NSImageView()
    private let iconView = NSImageView()
    private let label = NSTextField(labelWithString: "")

    private var currentScale: CGFloat = 1.0
    private var lastToastStyle: ToastStyle?
    private var avatarWidthConstraint: NSLayoutConstraint?
    private var avatarHeightConstraint: NSLayoutConstraint?
    private var avatarInsets: [NSLayoutConstraint] = []

    private static let baseFontSize: CGFloat = 17
    private static let baseIconSize: CGFloat = 19
    private static let baseAvatarSize: CGFloat = 34
    private static let baseAvatarInset: CGFloat = 3
    private static let baseSpacing: CGFloat = 10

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
        alphaValue = 0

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

        iconView.wantsLayer = true
        iconView.symbolConfiguration = .init(pointSize: Self.baseIconSize, weight: .semibold)
        iconView.contentTintColor = Theme.nxWhite
        iconView.translatesAutoresizingMaskIntoConstraints = false

        label.font = .systemFont(ofSize: Self.baseFontSize, weight: .semibold)
        label.textColor = Theme.nxWhite
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 1
        label.setContentCompressionResistancePriority(NSLayoutConstraint.Priority(749), for: .horizontal)
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.translatesAutoresizingMaskIntoConstraints = false

        stack.orientation = .horizontal
        stack.distribution = .fill
        stack.spacing = Self.baseSpacing
        stack.alignment = .centerY
        stack.setHuggingPriority(.required, for: .horizontal)
        stack.translatesAutoresizingMaskIntoConstraints = false
        for glyph in [scanSpinner, avatarContainer, iconView] as [NSView] {
            glyph.setContentCompressionResistancePriority(.required, for: .horizontal)
            glyph.setContentHuggingPriority(.required, for: .horizontal)
        }
        stack.addArrangedSubview(scanSpinner)
        stack.addArrangedSubview(avatarContainer)
        stack.addArrangedSubview(iconView)
        stack.addArrangedSubview(label)
        addSubview(stack)

        let avatarW = avatarContainer.widthAnchor.constraint(equalToConstant: Self.baseAvatarSize)
        let avatarH = avatarContainer.heightAnchor.constraint(equalToConstant: Self.baseAvatarSize)
        let imgLead = avatarImageView.leadingAnchor.constraint(
            equalTo: avatarContainer.leadingAnchor, constant: Self.baseAvatarInset
        )
        let imgTrail = avatarImageView.trailingAnchor.constraint(
            equalTo: avatarContainer.trailingAnchor, constant: -Self.baseAvatarInset
        )
        let imgTop = avatarImageView.topAnchor.constraint(
            equalTo: avatarContainer.topAnchor, constant: Self.baseAvatarInset
        )
        let imgBot = avatarImageView.bottomAnchor.constraint(
            equalTo: avatarContainer.bottomAnchor, constant: -Self.baseAvatarInset
        )
        avatarWidthConstraint = avatarW
        avatarHeightConstraint = avatarH
        avatarInsets = [imgLead, imgTrail, imgTop, imgBot]

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.topAnchor.constraint(greaterThanOrEqualTo: topAnchor),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
            avatarW,
            avatarH,
            imgLead,
            imgTrail,
            imgTop,
            imgBot,
        ])
    }

    func updateScale(_ scale: CGFloat) {
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale

        iconView.symbolConfiguration = .init(pointSize: round(Self.baseIconSize * scale), weight: .semibold)
        label.font = .systemFont(ofSize: round(Self.baseFontSize * scale), weight: .semibold)
        stack.spacing = round(Self.baseSpacing * scale)

        let avatarSize = round(Self.baseAvatarSize * scale)
        avatarWidthConstraint?.constant = avatarSize
        avatarHeightConstraint?.constant = avatarSize
        avatarContainer.layer?.cornerRadius = avatarSize / 2
        avatarContainer.layer?.borderWidth = max(1.5, round(2 * scale * 2) / 2)
        let inset = round(Self.baseAvatarInset * scale)
        if avatarInsets.count == 4 {
            avatarInsets[0].constant = inset
            avatarInsets[1].constant = -inset
            avatarInsets[2].constant = inset
            avatarInsets[3].constant = -inset
        }
    }

    /// Applies the notification content and returns matching border/glow chrome styling.
    func apply(_ content: ProfilePillNotification.Content) -> ProfileNotificationStyle {
        switch content {
        case .scanning:
            lastToastStyle = nil
            label.stringValue = "Scanning…"
            avatarImageView.image = nil
            avatarContainer.isHidden = true
            iconView.image = nil
            iconView.isHidden = true
            scanSpinner.isHidden = false
            scanSpinner.startAnimation(nil)
            return ProfileNotificationStyle(
                borderColor: NSColor(white: 1.0, alpha: 0.24).cgColor,
                shadowColor: NSColor.black.cgColor,
                shadowOpacity: 0.60
            )

        case let .message(text, symbol, style):
            lastToastStyle = style
            scanSpinner.stopAnimation(nil)
            scanSpinner.isHidden = true
            avatarImageView.image = nil
            avatarContainer.isHidden = true
            label.stringValue = text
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
                return ProfileNotificationStyle(
                    borderColor: NSColor(white: 1.0, alpha: 0.24).cgColor,
                    shadowColor: NSColor.black.cgColor,
                    shadowOpacity: 0.60
                )
            case .success:
                let green = NSColor(srgbRed: 0.44, green: 0.88, blue: 0.60, alpha: 1.0)
                iconView.contentTintColor = green
                return ProfileNotificationStyle(
                    borderColor: green.withAlphaComponent(0.48).cgColor,
                    shadowColor: green.withAlphaComponent(0.65).cgColor,
                    shadowOpacity: 0.45
                )
            case .error:
                let red = NSColor(srgbRed: 1.0, green: 0.44, blue: 0.44, alpha: 1.0)
                iconView.contentTintColor = red
                return ProfileNotificationStyle(
                    borderColor: red.withAlphaComponent(0.58).cgColor,
                    shadowColor: red.withAlphaComponent(0.75).cgColor,
                    shadowOpacity: 0.50
                )
            }

        case let .profile(text, profile):
            lastToastStyle = nil
            scanSpinner.stopAnimation(nil)
            scanSpinner.isHidden = true
            iconView.image = nil
            iconView.isHidden = true
            label.stringValue = text
            let accent = profile.accentColor.nsColor
            avatarImageView.image = NSImage(named: profile.avatar.assetName)
            avatarContainer.layer?.borderColor = accent.withAlphaComponent(0.95).cgColor
            avatarContainer.isHidden = false
            return ProfileNotificationStyle(
                borderColor: accent.withAlphaComponent(0.55).cgColor,
                shadowColor: accent.withAlphaComponent(0.70).cgColor,
                shadowOpacity: 0.45
            )
        }
    }

    /// Plays a subtle GPU micro-animation on the notification icon (bounce for success/info, shake for error).
    func animateIconArrival(delay: CFTimeInterval = 0) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              !iconView.isHidden,
              let iconLayer = iconView.layer,
              let style = lastToastStyle
        else { return }

        let beginTime = delay > 0 ? iconLayer.convertTime(CACurrentMediaTime(), from: nil) + delay : 0
        iconLayer.removeAnimation(forKey: "iconArrival")

        switch style {
        case .success, .info:
            let bounce = CAKeyframeAnimation(keyPath: "transform.scale")
            bounce.values = [0.72, 1.14, 0.98, 1.0]
            bounce.keyTimes = [0, 0.45, 0.78, 1.0]
            bounce.duration = 0.34
            bounce.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            if beginTime > 0 {
                bounce.beginTime = beginTime
                bounce.fillMode = .backwards
            }
            iconLayer.add(bounce, forKey: "iconArrival")

        case .error:
            let step = round(3.0 * currentScale)
            let shake = CAKeyframeAnimation(keyPath: "transform.translation.x")
            shake.values = [0, -step, step, -step * 0.6, step * 0.6, 0]
            shake.keyTimes = [0, 0.18, 0.38, 0.60, 0.80, 1.0]
            shake.duration = 0.36
            shake.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            if beginTime > 0 {
                shake.beginTime = beginTime
                shake.fillMode = .backwards
            }
            iconLayer.add(shake, forKey: "iconArrival")
        }
    }

    func stopSpinner() {
        scanSpinner.stopAnimation(nil)
    }

    var currentToolTip: String {
        label.stringValue
    }
}
