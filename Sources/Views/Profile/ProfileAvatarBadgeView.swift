import AppKit
import QuartzCore

/// Top-left pill displaying the active player's Fluent UI Emoji avatar and name.
final class ProfileAvatarBadgeView: NSView, HoverResettable {
    var onActivate: (() -> Void)?

    private let avatarContainer = NSView()
    private let imageView = NSImageView()
    private let nameLabel = NSTextField(labelWithString: "")
    private let contentStack = NSStackView()

    private var currentProfile: PlayerProfile
    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false
    private var isFocused = false
    private var currentScale: CGFloat = 1.0
    private var heightConstraint: NSLayoutConstraint?
    private var avatarWidthConstraint: NSLayoutConstraint?
    private var avatarHeightConstraint: NSLayoutConstraint?
    private var stackLeadingConstraint: NSLayoutConstraint?
    private var stackTrailingConstraint: NSLayoutConstraint?
    private var imageInsetConstraints: [NSLayoutConstraint] = []

    private static let pillHeight: CGFloat = 52
    private static let avatarSize: CGFloat = 38
    private static let imageInset: CGFloat = 4

    init(profile: PlayerProfile = .defaultProfile()) {
        currentProfile = profile
        super.init(frame: .zero)
        setup()
        applyProfile(profile)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        wantsLayer = true
        layer?.cornerRadius = Self.pillHeight / 2
        layer?.cornerCurve = .circular
        layer?.borderWidth = 2
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.45
        layer?.shadowRadius = 8
        layer?.shadowOffset = CGSize(width: 0, height: -2)
        translatesAutoresizingMaskIntoConstraints = false

        avatarContainer.wantsLayer = true
        avatarContainer.layer?.cornerRadius = Self.avatarSize / 2
        avatarContainer.layer?.cornerCurve = .continuous
        avatarContainer.layer?.borderWidth = 2
        avatarContainer.layer?.backgroundColor = Theme.background.cgColor
        avatarContainer.translatesAutoresizingMaskIntoConstraints = false

        imageView.imageAlignment = .alignCenter
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.translatesAutoresizingMaskIntoConstraints = false
        avatarContainer.addSubview(imageView)

        nameLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        nameLabel.textColor = Theme.nxWhite.withAlphaComponent(0.92)
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.maximumNumberOfLines = 1
        nameLabel.setContentHuggingPriority(.required, for: .horizontal)

        contentStack.orientation = .horizontal
        contentStack.spacing = 10
        contentStack.alignment = .centerY
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        contentStack.addArrangedSubview(avatarContainer)
        contentStack.addArrangedSubview(nameLabel)
        addSubview(contentStack)

        let pillHeight = heightAnchor.constraint(equalToConstant: Self.pillHeight)
        let avatarW = avatarContainer.widthAnchor.constraint(equalToConstant: Self.avatarSize)
        let avatarH = avatarContainer.heightAnchor.constraint(equalToConstant: Self.avatarSize)
        let stackLeading = contentStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 7)
        let stackTrailing = contentStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18)
        heightConstraint = pillHeight
        avatarWidthConstraint = avatarW
        avatarHeightConstraint = avatarH
        stackLeadingConstraint = stackLeading
        stackTrailingConstraint = stackTrailing

        let imgLeading = imageView.leadingAnchor.constraint(
            equalTo: avatarContainer.leadingAnchor, constant: Self.imageInset
        )
        let imgTrailing = imageView.trailingAnchor.constraint(
            equalTo: avatarContainer.trailingAnchor, constant: -Self.imageInset
        )
        let imgTop = imageView.topAnchor.constraint(
            equalTo: avatarContainer.topAnchor, constant: Self.imageInset
        )
        let imgBottom = imageView.bottomAnchor.constraint(
            equalTo: avatarContainer.bottomAnchor, constant: -Self.imageInset
        )
        imageInsetConstraints = [imgLeading, imgTrailing, imgTop, imgBottom]

        NSLayoutConstraint.activate([
            pillHeight,
            avatarW,
            avatarH,
            imgLeading,
            imgTrailing,
            imgTop,
            imgBottom,
            stackLeading,
            stackTrailing,
            contentStack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])

        applyVisualState()
    }

    func updateLayout(for viewportSize: CGSize) {
        guard viewportSize.width > 0, viewportSize.height > 0 else { return }
        let scale = UIScale.factor(for: viewportSize)
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale

        let height = round(Self.pillHeight * scale)
        let avatarSize = round(Self.avatarSize * scale)
        let borderWidth = max(1.5, round(2 * scale * 2) / 2)
        let inset = round(Self.imageInset * scale)
        heightConstraint?.constant = height
        layer?.cornerRadius = height / 2
        layer?.borderWidth = borderWidth
        layer?.shadowRadius = round(8 * scale)
        avatarWidthConstraint?.constant = avatarSize
        avatarHeightConstraint?.constant = avatarSize
        avatarContainer.layer?.cornerRadius = avatarSize / 2
        avatarContainer.layer?.borderWidth = borderWidth
        if imageInsetConstraints.count == 4 {
            imageInsetConstraints[0].constant = inset
            imageInsetConstraints[1].constant = -inset
            imageInsetConstraints[2].constant = inset
            imageInsetConstraints[3].constant = -inset
        }
        nameLabel.font = .systemFont(ofSize: round(17 * scale), weight: .semibold)
        contentStack.spacing = round(10 * scale)
        stackLeadingConstraint?.constant = round(7 * scale)
        stackTrailingConstraint?.constant = -round(18 * scale)
    }

    func setProfile(_ profile: PlayerProfile) {
        currentProfile = profile
        applyProfile(profile)
    }

    func setAvatar(_ avatar: ProfileAvatar) {
        currentProfile.avatarId = avatar.id
        applyProfile(currentProfile)
    }

    private func applyProfile(_ profile: PlayerProfile) {
        let avatar = profile.avatar
        nameLabel.stringValue = profile.name
        toolTip = "\(profile.name) (Player \(profile.slot))"
        imageView.setAccessibilityLabel("\(profile.name), \(avatar.displayName)")
        avatarContainer.layer?.borderColor = profile.accentColor.nsColor.withAlphaComponent(0.90).cgColor
        reloadImage()
        applyVisualState()
    }

    func setFocused(_ focused: Bool) {
        guard isFocused != focused else { return }
        isFocused = focused
        applyVisualState()
    }

    func pulseSelection() {
        guard let layer else { return }
        let midX = bounds.midX
        let midY = bounds.midY
        guard midX > 0, midY > 0 else { return }

        var popped = CATransform3DIdentity
        popped = CATransform3DTranslate(popped, midX, midY, 0)
        popped = CATransform3DScale(popped, 1.07, 1.07, 1)
        popped = CATransform3DTranslate(popped, -midX, -midY, 0)

        let anim = CAKeyframeAnimation(keyPath: "transform")
        anim.values = [CATransform3DIdentity, popped, CATransform3DIdentity]
        anim.keyTimes = [0, 0.35, 1.0]
        anim.duration = 0.28
        anim.timingFunctions = [
            CAMediaTimingFunction(name: .easeOut),
            CAMediaTimingFunction(name: .easeInEaseOut),
        ]
        layer.add(anim, forKey: "profilePulse")
    }

    func releaseCachedImage() {
        imageView.image = nil
    }

    func reloadImage() {
        imageView.image = NSImage(named: currentProfile.avatar.assetName)
    }

    private func applyVisualState() {
        let highlighted = isFocused || isHovered
        let accent = currentProfile.accentColor.nsColor
        layer?.backgroundColor = Theme.surface.withAlphaComponent(highlighted ? 0.98 : 0.85).cgColor
        layer?.borderColor = if isFocused {
            accent.withAlphaComponent(0.95).cgColor
        } else if isHovered {
            Theme.nxWhite.withAlphaComponent(0.35).cgColor
        } else {
            Theme.subtleBorder.cgColor
        }
        nameLabel.textColor = highlighted ? .white : Theme.nxWhite.withAlphaComponent(0.90)
        layer?.shadowOpacity = isFocused ? 0.65 : (isHovered ? 0.55 : 0.45)
        layer?.shadowRadius = isFocused ? 14 : (isHovered ? 10 : 8)
    }

    override func layout() {
        super.layout()
        layer?.updateRoundedShadowPath()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .cursorUpdate, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        isHovered = true
        applyVisualState()
    }

    override func mouseExited(with event: NSEvent) {
        clearHoverState()
    }

    func clearHoverState() {
        guard isHovered else { return }
        isHovered = false
        applyVisualState()
    }

    override func cursorUpdate(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        NSCursor.pointingHand.set()
    }

    override func mouseDown(with event: NSEvent) {
        onActivate?()
    }
}
