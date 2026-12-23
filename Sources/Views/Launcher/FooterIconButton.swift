import AppKit

/// Compact icon-only footer button with hover highlight and pointing-hand cursor.
final class FooterIconButton: NSView, HoverResettable {
    var onActivate: (() -> Void)?

    private let iconView = NSImageView()
    private var trackingAreaRef: NSTrackingArea?
    private var widthConstraint: NSLayoutConstraint?
    private var heightConstraint: NSLayoutConstraint?
    private var currentScale: CGFloat = 1.0

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous
        translatesAutoresizingMaskIntoConstraints = false

        iconView.contentTintColor = Theme.nxWhite.withAlphaComponent(0.90)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconView)

        let widthC = widthAnchor.constraint(equalToConstant: 38)
        let heightC = heightAnchor.constraint(equalToConstant: 34)
        widthConstraint = widthC
        heightConstraint = heightC
        NSLayoutConstraint.activate([
            widthC,
            heightC,
            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    func updateScale(_ scale: CGFloat) {
        currentScale = scale
        layer?.cornerRadius = round(8 * scale)
        widthConstraint?.constant = round(38 * scale)
        heightConstraint?.constant = round(34 * scale)
        if let image = iconView.image,
           let configured = image.withSymbolConfiguration(
               .init(pointSize: round(19 * scale), weight: .medium)
           )
        {
            iconView.image = configured
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setImage(_ image: NSImage?, tooltip: String) {
        iconView.image = image
        iconView.contentTintColor = Theme.nxWhite.withAlphaComponent(0.90)
        toolTip = tooltip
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
        layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.12).cgColor
        iconView.contentTintColor = .white
    }

    override func mouseExited(with event: NSEvent) {
        clearHoverState()
    }

    func clearHoverState() {
        layer?.backgroundColor = nil
        iconView.contentTintColor = Theme.nxWhite.withAlphaComponent(0.90)
    }

    override func cursorUpdate(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        NSCursor.pointingHand.set()
    }

    override func mouseDown(with event: NSEvent) {
        onActivate?()
    }
}
