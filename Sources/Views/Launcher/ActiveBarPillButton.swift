import AppKit

final class ActiveBarPillButton: NSView, HoverResettable {
    var onClick: (() -> Void)?

    private let iconView = NSImageView()
    private let label = NSTextField(labelWithString: "")
    private let stack = NSStackView()
    private var isHighlighted = false
    private var isHovered = false
    private var trackingAreaRef: NSTrackingArea?
    private var heightConstraint: NSLayoutConstraint?
    private var leadingConstraint: NSLayoutConstraint?
    private var trailingConstraint: NSLayoutConstraint?

    init(title: String, symbol: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 17
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1.5
        translatesAutoresizingMaskIntoConstraints = false

        iconView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        iconView.symbolConfiguration = .init(pointSize: 13, weight: .bold)
        iconView.translatesAutoresizingMaskIntoConstraints = false

        label.stringValue = title
        label.font = .systemFont(ofSize: 15, weight: .semibold)
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false

        stack.orientation = .horizontal
        stack.spacing = 6
        stack.alignment = .centerY
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(iconView)
        stack.addArrangedSubview(label)
        addSubview(stack)

        let hConstraint = heightAnchor.constraint(equalToConstant: 36)
        let lConstraint = stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14)
        let tConstraint = stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14)
        heightConstraint = hConstraint
        leadingConstraint = lConstraint
        trailingConstraint = tConstraint

        NSLayoutConstraint.activate([
            hConstraint,
            lConstraint,
            tConstraint,
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        applyStyle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(title: String, symbol: String) {
        iconView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        label.stringValue = title
    }

    func updateScale(_ scale: CGFloat) {
        let height = round(36 * scale)
        heightConstraint?.constant = height
        layer?.cornerRadius = height * 0.47
        iconView.symbolConfiguration = .init(pointSize: round(13 * scale), weight: .bold)
        label.font = .systemFont(ofSize: round(15 * scale), weight: .semibold)
        stack.spacing = round(6 * scale)
        let hPad = round(14 * scale)
        leadingConstraint?.constant = hPad
        trailingConstraint?.constant = -hPad
    }

    func setHighlighted(_ highlighted: Bool) {
        guard isHighlighted != highlighted else { return }
        isHighlighted = highlighted
        layer?.setCenteredScale(highlighted ? 1.04 : 1.0, in: bounds.size)
        applyStyle()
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
        applyStyle()
    }

    override func mouseExited(with event: NSEvent) {
        clearHoverState()
    }

    func clearHoverState() {
        guard isHovered else { return }
        isHovered = false
        applyStyle()
    }

    override func cursorUpdate(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        NSCursor.pointingHand.set()
    }

    override func mouseDown(with event: NSEvent) {
        onClick?()
    }

    private func applyStyle() {
        if isHighlighted {
            layer?.backgroundColor = Theme.nxWhite.cgColor
            layer?.borderColor = Theme.nxWhite.cgColor
            iconView.contentTintColor = Theme.background
            label.textColor = Theme.background
        } else {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: isHovered ? 0.14 : 0.07).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.18).cgColor
            let fg = NSColor(white: 1.0, alpha: 0.88)
            iconView.contentTintColor = fg
            label.textColor = fg
        }
    }
}
