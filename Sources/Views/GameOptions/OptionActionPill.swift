import AppKit

final class OptionActionPill: NSView, HoverResettable {
    private let iconView = NSImageView()
    private let label = NSTextField(labelWithString: "")
    private var isHovered = false
    private var trackingAreaRef: NSTrackingArea?

    var onHover: (() -> Bool)?
    var onActivate: (() -> Void)?

    init(title: String, symbolName: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1.5
        translatesAutoresizingMaskIntoConstraints = false

        iconView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: title)
        iconView.symbolConfiguration = .init(pointSize: 14, weight: .bold)
        iconView.translatesAutoresizingMaskIntoConstraints = false

        label.stringValue = title
        label.font = .systemFont(ofSize: 16, weight: .semibold)
        label.translatesAutoresizingMaskIntoConstraints = false

        addSubview(iconView)
        addSubview(label)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 40),
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        setSelected(false)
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
        setSelected(true)
    }

    override func mouseExited(with event: NSEvent) {
        clearHoverState()
    }

    func clearHoverState() {
        guard isHovered else { return }
        isHovered = false
        setSelected(false)
    }

    override func mouseDown(with event: NSEvent) {
        onActivate?()
    }

    func setSelected(_ selected: Bool) {
        if selected {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.22).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.65).cgColor
            iconView.contentTintColor = Theme.nxWhite
            label.textColor = Theme.nxWhite
        } else {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: isHovered ? 0.16 : 0.10).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: isHovered ? 0.35 : 0.18).cgColor
            iconView.contentTintColor = Theme.nxWhite
            label.textColor = Theme.nxWhite
        }
    }
}
