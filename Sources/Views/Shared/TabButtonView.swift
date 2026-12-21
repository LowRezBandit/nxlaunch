import AppKit

/// Shared capsule tab button used across Settings and Profile picker modals.
final class TabButtonView: NSView, HoverResettable {
    var onHover: (() -> Void)?
    var onClick: (() -> Void)?

    private let label = NSTextField(labelWithString: "")
    private var isSelected = false
    private var isHovered = false
    private var accentColor: NSColor
    private var trackingAreaRef: NSTrackingArea?

    init(title: String, minWidth: CGFloat? = nil, accentColor: NSColor = Theme.nxWhite) {
        self.accentColor = accentColor
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 18
        layer?.cornerCurve = .circular
        layer?.borderWidth = 2
        translatesAutoresizingMaskIntoConstraints = false
        setAccessibilityElement(true)
        setAccessibilityRole(.radioButton)
        setAccessibilityLabel(title)

        label.stringValue = title
        label.font = .systemFont(ofSize: 17, weight: .semibold)
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        var constraints = [
            heightAnchor.constraint(equalToConstant: 36),
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 20),
            label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -20),
        ]
        if let minWidth {
            constraints.append(widthAnchor.constraint(greaterThanOrEqualToConstant: minWidth))
        }
        NSLayoutConstraint.activate(constraints)
        applyVisualState()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setSelected(_ selected: Bool, accent: NSColor? = nil) {
        isSelected = selected
        if let accent {
            accentColor = accent
        }
        setAccessibilityValue(selected ? 1 : 0)
        applyVisualState()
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
        onHover?()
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

    private func applyVisualState() {
        if isSelected {
            layer?.backgroundColor = accentColor.withAlphaComponent(0.18).cgColor
            layer?.borderColor = accentColor.withAlphaComponent(0.80).cgColor
            label.textColor = .white
        } else if isHovered {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.10).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.24).cgColor
            label.textColor = .white
        } else {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.04).cgColor
            layer?.borderColor = NSColor.clear.cgColor
            label.textColor = Theme.mutedText
        }
    }
}
