import AppKit

final class OnboardingRowView: NSView, HoverResettable {
    private let titleLabel = NSTextField(labelWithString: "")
    private let badgeLabel = NSTextField(labelWithString: "")
    private let checkIcon = NSImageView()
    private let toggleSwitch = ToggleSwitchView()
    private let isPrimary: Bool
    private let badgeHighlighted: Bool
    private var isHovered = false
    private var isRowSelected = false
    private var trackingAreaRef: NSTrackingArea?

    var onSelect: (() -> Void)?
    var onActivate: (() -> Void)?

    init(
        title: String,
        badge: String?,
        badgeHighlighted: Bool,
        checkmark: Bool,
        toggleState: Bool? = nil,
        isPrimary: Bool
    ) {
        self.isPrimary = isPrimary
        self.badgeHighlighted = badgeHighlighted
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1.5
        translatesAutoresizingMaskIntoConstraints = false

        titleLabel.stringValue = title
        titleLabel.font = .systemFont(
            ofSize: isPrimary ? 19 : 18, weight: isPrimary ? .semibold : .medium
        )
        titleLabel.alignment = isPrimary ? .center : .left
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)

        checkIcon.image = NSImage(
            systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil
        )
        checkIcon.symbolConfiguration = .init(pointSize: 16, weight: .semibold)
        checkIcon.contentTintColor = NSColor.systemGreen
        checkIcon.isHidden = !checkmark
        checkIcon.translatesAutoresizingMaskIntoConstraints = false
        addSubview(checkIcon)

        badgeLabel.stringValue = badge ?? ""
        badgeLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        badgeLabel.alignment = .right
        badgeLabel.isHidden = (badge == nil || toggleState != nil)
        badgeLabel.setContentHuggingPriority(.required, for: .horizontal)
        badgeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        badgeLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(badgeLabel)

        toggleSwitch.isHidden = (toggleState == nil)
        if let toggleState {
            toggleSwitch.setOn(toggleState, animated: false)
            toggleSwitch.onToggle = { [weak self] in
                self?.onActivate?()
            }
        }
        addSubview(toggleSwitch)

        var constraints: [NSLayoutConstraint] = [
            heightAnchor.constraint(equalToConstant: 48),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
        ]

        if isPrimary {
            constraints.append(titleLabel.centerXAnchor.constraint(equalTo: centerXAnchor))
        } else if toggleState != nil {
            constraints.append(contentsOf: [
                titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
                toggleSwitch.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
                toggleSwitch.centerYAnchor.constraint(equalTo: centerYAnchor),
                titleLabel.trailingAnchor.constraint(
                    lessThanOrEqualTo: toggleSwitch.leadingAnchor, constant: -12
                ),
            ])
        } else {
            constraints.append(contentsOf: [
                titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
                badgeLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
                badgeLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
                badgeLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 108),
                checkIcon.trailingAnchor.constraint(equalTo: badgeLabel.leadingAnchor, constant: -8),
                checkIcon.centerYAnchor.constraint(equalTo: centerYAnchor),
                titleLabel.trailingAnchor.constraint(
                    lessThanOrEqualTo: checkIcon.leadingAnchor, constant: -10
                ),
            ])
        }

        NSLayoutConstraint.activate(constraints)
        applyStyle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        isHovered = true
        applyStyle()
        onSelect?()
    }

    override func mouseExited(with event: NSEvent) {
        clearHoverState()
    }

    func clearHoverState() {
        guard isHovered else { return }
        isHovered = false
        applyStyle()
    }

    override func mouseDown(with event: NSEvent) {
        onActivate?()
    }

    func setSelected(_ selected: Bool) {
        isRowSelected = selected
        applyStyle()
    }

    private func applyStyle() {
        if isPrimary {
            layer?.backgroundColor =
                NSColor(white: 1.0, alpha: isRowSelected ? 0.22 : (isHovered ? 0.14 : 0.10)).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: isRowSelected ? 0.85 : 0.25).cgColor
            titleLabel.textColor = .white
            return
        }
        if isRowSelected {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.11).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.65).cgColor
            titleLabel.textColor = .white
            badgeLabel.textColor =
                badgeHighlighted
                    ? Theme.nxWhite
                    : NSColor(white: 1.0, alpha: 0.75)
        } else {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: isHovered ? 0.06 : 0.03).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.07).cgColor
            titleLabel.textColor = NSColor(white: 1.0, alpha: 0.80)
            badgeLabel.textColor =
                badgeHighlighted
                    ? NSColor(white: 1.0, alpha: 0.75)
                    : NSColor(white: 1.0, alpha: 0.45)
        }
    }
}
