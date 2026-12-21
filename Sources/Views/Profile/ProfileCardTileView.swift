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
    private var trackingAreaRef: NSTrackingArea?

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
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 2
        translatesAutoresizingMaskIntoConstraints = false

        circleView.wantsLayer = true
        circleView.layer?.cornerRadius = 42
        circleView.layer?.cornerCurve = .continuous
        circleView.layer?.borderWidth = 3
        circleView.layer?.backgroundColor = Theme.background.cgColor
        circleView.translatesAutoresizingMaskIntoConstraints = false

        avatarView.imageAlignment = .alignCenter
        avatarView.imageScaling = .scaleProportionallyUpOrDown
        avatarView.translatesAutoresizingMaskIntoConstraints = false
        circleView.addSubview(avatarView)

        activeDot.wantsLayer = true
        activeDot.layer?.cornerRadius = 5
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

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 152),
            heightAnchor.constraint(equalToConstant: 186),
            circleView.widthAnchor.constraint(equalToConstant: 84),
            circleView.heightAnchor.constraint(equalToConstant: 84),
            avatarView.leadingAnchor.constraint(equalTo: circleView.leadingAnchor, constant: 10),
            avatarView.trailingAnchor.constraint(equalTo: circleView.trailingAnchor, constant: -10),
            avatarView.topAnchor.constraint(equalTo: circleView.topAnchor, constant: 10),
            avatarView.bottomAnchor.constraint(equalTo: circleView.bottomAnchor, constant: -10),
            activeDot.widthAnchor.constraint(equalToConstant: 10),
            activeDot.heightAnchor.constraint(equalToConstant: 10),
            activeDot.trailingAnchor.constraint(equalTo: circleView.trailingAnchor, constant: -2),
            activeDot.bottomAnchor.constraint(equalTo: circleView.bottomAnchor, constant: -2),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 132),
        ])
    }

    func configure(profile: PlayerProfile, isActive: Bool) {
        isAddCard = false
        accentColor = profile.accentColor.nsColor
        avatarView.contentTintColor = nil
        avatarView.image = NSImage(named: profile.avatar.assetName)
        titleLabel.stringValue = profile.name
        subtitleLabel.stringValue = isActive ? "PLAYING" : "SLOT \(profile.slot)"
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
        subtitleLabel.stringValue = "NEW SLOT"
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

    private func applyVisualState() {
        let highlighted = isFocused || isHovered
        layer?.backgroundColor = NSColor(white: 1.0, alpha: isFocused ? 0.12 : (isHovered ? 0.08 : 0.04)).cgColor
        layer?.borderColor = if isFocused {
            accentColor.withAlphaComponent(0.95).cgColor
        } else if isHovered {
            Theme.nxWhite.withAlphaComponent(0.30).cgColor
        } else {
            Theme.subtleBorder.cgColor
        }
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
