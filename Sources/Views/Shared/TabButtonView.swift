import AppKit

/// Shared capsule button used for tabs (Settings, Profile picker) and modal actions (Display confirmation).
final class TabButtonView: NSView, HoverResettable {
    enum Style {
        case tab
        case action
    }

    var onHover: (() -> Void)?
    var onClick: (() -> Void)?

    private let label = NSTextField(labelWithString: "")
    private let style: Style
    private var isSelected = false
    private var isHovered = false
    private var accentColor: NSColor
    private var trackingAreaRef: NSTrackingArea?

    init(
        title: String,
        minWidth: CGFloat? = nil,
        accentColor: NSColor = Theme.nxWhite,
        style: Style = .tab
    ) {
        self.accentColor = accentColor
        self.style = style
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 18
        layer?.cornerCurve = .circular
        layer?.borderWidth = 2
        translatesAutoresizingMaskIntoConstraints = false
        setAccessibilityElement(true)
        setAccessibilityRole(style == .tab ? .radioButton : .button)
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
        let bgColor: CGColor
        let borderColor: CGColor
        switch (style, isSelected) {
        case (.tab, true):
            bgColor = accentColor.withAlphaComponent(0.18).cgColor
            borderColor = accentColor.withAlphaComponent(0.80).cgColor
            label.textColor = .white
        case (.tab, false):
            if isHovered {
                bgColor = NSColor(white: 1.0, alpha: 0.10).cgColor
                borderColor = NSColor(white: 1.0, alpha: 0.24).cgColor
                label.textColor = .white
            } else {
                bgColor = NSColor(white: 1.0, alpha: 0.04).cgColor
                borderColor = NSColor.clear.cgColor
                label.textColor = Theme.mutedText
            }
        case (.action, true):
            bgColor = Theme.nxWhite.cgColor
            borderColor = Theme.nxWhite.cgColor
            label.textColor = Theme.background
        case (.action, false):
            bgColor = NSColor(white: 1.0, alpha: isHovered ? 0.12 : 0.06).cgColor
            borderColor = NSColor(white: 1.0, alpha: 0.18).cgColor
            label.textColor = NSColor(white: 1.0, alpha: 0.85)
        }
        layer?.transitionAppearance(
            backgroundColor: bgColor,
            borderColor: borderColor,
            duration: 0.12,
            animated: window != nil
        )
    }
}
