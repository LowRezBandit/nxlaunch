import AppKit
import QuartzCore

/// Selectable card representing a player profile (or `+ Add Profile`) in `ProfileModalView`.
final class ProfileCardTileView: NSView, HoverResettable {
    var onClick: (() -> Void)?

    private let circleView = NSView()
    private let avatarView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let activeDot = NSView()
    private let stack = NSStackView()

    private var accentColor: NSColor = ProfileAccentColor.cyan.nsColor
    private var isFocused = false
    private var isHovered = false
    private var isAddCard = false
    private var currentScale: CGFloat = 1.0
    private var trackingAreaRef: NSTrackingArea?
    private var widthConstraint: NSLayoutConstraint?
    private var heightConstraint: NSLayoutConstraint?
    private var circleWidthConstraint: NSLayoutConstraint?
    private var circleHeightConstraint: NSLayoutConstraint?
    private var avatarInsets: [NSLayoutConstraint] = []
    private var dotWidthConstraint: NSLayoutConstraint?
    private var dotHeightConstraint: NSLayoutConstraint?
    private var dotTrailingConstraint: NSLayoutConstraint?
    private var dotBottomConstraint: NSLayoutConstraint?
    private var titleMaxWidthConstraint: NSLayoutConstraint?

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
        layer?.cornerRadius = 18
        layer?.cornerCurve = .circular
        layer?.borderWidth = 2
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.0
        layer?.shadowRadius = 0
        layer?.shadowOffset = CGSize(width: 0, height: -4)
        translatesAutoresizingMaskIntoConstraints = false

        circleView.wantsLayer = true
        circleView.layer?.cornerRadius = 42
        circleView.layer?.cornerCurve = .circular
        circleView.layer?.borderWidth = 3
        circleView.layer?.backgroundColor = Theme.background.cgColor
        circleView.translatesAutoresizingMaskIntoConstraints = false

        avatarView.imageAlignment = .alignCenter
        avatarView.imageScaling = .scaleProportionallyUpOrDown
        avatarView.translatesAutoresizingMaskIntoConstraints = false
        circleView.addSubview(avatarView)

        activeDot.wantsLayer = true
        activeDot.layer?.cornerRadius = 6
        activeDot.layer?.borderWidth = 2
        activeDot.layer?.borderColor = Theme.surface.cgColor
        activeDot.layer?.backgroundColor = Theme.chargingBattery.cgColor
        activeDot.translatesAutoresizingMaskIntoConstraints = false
        activeDot.isHidden = true
        circleView.addSubview(activeDot)

        titleLabel.font = .systemFont(ofSize: 18, weight: .semibold)
        titleLabel.textColor = Theme.nxWhite
        titleLabel.alignment = .center
        titleLabel.lineBreakMode = .byTruncatingTail

        subtitleLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        subtitleLabel.textColor = Theme.mutedText
        subtitleLabel.alignment = .center

        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(circleView)
        stack.setCustomSpacing(12, after: circleView)
        stack.addArrangedSubview(titleLabel)
        stack.addArrangedSubview(subtitleLabel)
        addSubview(stack)

        let wC = widthAnchor.constraint(equalToConstant: 152)
        let hC = heightAnchor.constraint(equalToConstant: 186)
        let cWC = circleView.widthAnchor.constraint(equalToConstant: 84)
        let cHC = circleView.heightAnchor.constraint(equalToConstant: 84)
        let avLead = avatarView.leadingAnchor.constraint(equalTo: circleView.leadingAnchor, constant: 10)
        let avTrail = avatarView.trailingAnchor.constraint(equalTo: circleView.trailingAnchor, constant: -10)
        let avTop = avatarView.topAnchor.constraint(equalTo: circleView.topAnchor, constant: 10)
        let avBot = avatarView.bottomAnchor.constraint(equalTo: circleView.bottomAnchor, constant: -10)
        let dotW = activeDot.widthAnchor.constraint(equalToConstant: 12)
        let dotH = activeDot.heightAnchor.constraint(equalToConstant: 12)
        let dotTrail = activeDot.trailingAnchor.constraint(equalTo: circleView.trailingAnchor, constant: -1)
        let dotBot = activeDot.bottomAnchor.constraint(equalTo: circleView.bottomAnchor, constant: -1)
        let titleMaxW = titleLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 132)

        widthConstraint = wC
        heightConstraint = hC
        circleWidthConstraint = cWC
        circleHeightConstraint = cHC
        avatarInsets = [avLead, avTrail, avTop, avBot]
        dotWidthConstraint = dotW
        dotHeightConstraint = dotH
        dotTrailingConstraint = dotTrail
        dotBottomConstraint = dotBot
        titleMaxWidthConstraint = titleMaxW

        NSLayoutConstraint.activate([
            wC,
            hC,
            cWC,
            cHC,
            avLead,
            avTrail,
            avTop,
            avBot,
            dotW,
            dotH,
            dotTrail,
            dotBot,
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleMaxW,
        ])
    }

    func updateScale(_ scale: CGFloat) {
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale

        layer?.cornerRadius = round(18 * scale)
        layer?.borderWidth = max(1.5, round(2 * scale))
        layer?.shadowOffset = CGSize(width: 0, height: -round(4 * scale))

        let circleSize = round(84 * scale)
        circleWidthConstraint?.constant = circleSize
        circleHeightConstraint?.constant = circleSize
        circleView.layer?.cornerRadius = circleSize / 2
        circleView.layer?.borderWidth = max(2, round(3 * scale))

        let avPad = round(10 * scale)
        if avatarInsets.count == 4 {
            avatarInsets[0].constant = avPad
            avatarInsets[1].constant = -avPad
            avatarInsets[2].constant = avPad
            avatarInsets[3].constant = -avPad
        }

        let dotSize = round(12 * scale)
        dotWidthConstraint?.constant = dotSize
        dotHeightConstraint?.constant = dotSize
        activeDot.layer?.cornerRadius = dotSize / 2
        activeDot.layer?.borderWidth = max(1.5, round(2 * scale))
        dotTrailingConstraint?.constant = -round(scale)
        dotBottomConstraint?.constant = -round(scale)

        titleLabel.font = .systemFont(ofSize: round(18 * scale), weight: .semibold)
        subtitleLabel.font = .systemFont(ofSize: round(12 * scale), weight: .semibold)
        stack.spacing = round(6 * scale)
        stack.setCustomSpacing(round(12 * scale), after: circleView)

        widthConstraint?.constant = round(152 * scale)
        heightConstraint?.constant = round(186 * scale)
        titleMaxWidthConstraint?.constant = round(132 * scale)
    }

    func configure(profile: PlayerProfile, isActive: Bool, isGameRunning: Bool = false) {
        isAddCard = false
        accentColor = profile.accentColor.nsColor
        avatarView.contentTintColor = nil
        avatarView.image = NSImage(named: profile.avatar.assetName)
        titleLabel.stringValue = profile.name
        subtitleLabel.stringValue = isActive ? (isGameRunning ? "PLAYING" : "ACTIVE") : "PLAYER \(profile.slot)"
        subtitleLabel.textColor = isActive ? accentColor : Theme.mutedText
        activeDot.isHidden = !isActive
        activeDot.layer?.backgroundColor = accentColor.cgColor
        circleView.layer?.borderColor = accentColor.withAlphaComponent(0.90).cgColor
        applyVisualState()
    }

    func configureAsAdd() {
        isAddCard = true
        accentColor = Theme.nxWhite
        avatarView.image = NSImage(systemSymbolName: "plus", accessibilityDescription: "Add Profile")
        avatarView.symbolConfiguration = .init(pointSize: 30, weight: .semibold)
        avatarView.contentTintColor = Theme.nxWhite.withAlphaComponent(0.80)
        titleLabel.stringValue = "Add Profile"
        subtitleLabel.stringValue = "NEW PLAYER"
        subtitleLabel.textColor = Theme.mutedText
        activeDot.isHidden = true
        circleView.layer?.borderColor = Theme.subtleBorder.cgColor
        applyVisualState()
    }

    func setFocused(_ focused: Bool) {
        guard isFocused != focused else { return }
        isFocused = focused
        applyVisualState()
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.transform = centeredScaleTransform(targetScale)
        layer?.updateRoundedShadowPath()
        CATransaction.commit()
    }

    private var targetScale: CGFloat {
        isFocused ? 1.06 : (isHovered ? 1.02 : 1.0)
    }

    private func centeredScaleTransform(_ scale: CGFloat) -> CATransform3D {
        guard bounds.width > 0, bounds.height > 0 else {
            return CATransform3DIdentity
        }
        var transform = CATransform3DIdentity
        transform = CATransform3DTranslate(transform, bounds.midX, bounds.midY, 0)
        transform = CATransform3DScale(transform, scale, scale, 1)
        transform = CATransform3DTranslate(transform, -bounds.midX, -bounds.midY, 0)
        return transform
    }

    private func applyVisualState() {
        let highlighted = isFocused || isHovered
        let borderColor: CGColor = if isFocused {
            accentColor.withAlphaComponent(0.98).cgColor
        } else if isHovered {
            Theme.nxWhite.withAlphaComponent(0.35).cgColor
        } else {
            NSColor(white: 1.0, alpha: 0.14).cgColor
        }
        layer?.transitionAppearance(
            backgroundColor: Theme.surface.withAlphaComponent(isFocused ? 1.0 : (isHovered ? 0.96 : 0.92)).cgColor,
            borderColor: borderColor,
            borderWidth: isFocused ? 2.5 : 1.5,
            shadowColor: isFocused ? accentColor.cgColor : NSColor.black.cgColor,
            shadowOpacity: isFocused ? 0.55 : (isHovered ? 0.50 : 0.45),
            shadowRadius: isFocused ? 24 : (isHovered ? 16 : 14),
            transform: centeredScaleTransform(targetScale),
            duration: 0.16,
            animated: bounds.width > 0
        )
        if isAddCard {
            avatarView.contentTintColor = highlighted ? .white : Theme.nxWhite.withAlphaComponent(0.75)
        }
        titleLabel.textColor = highlighted ? .white : Theme.nxWhite.withAlphaComponent(0.92)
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
        onClick?()
    }
}
