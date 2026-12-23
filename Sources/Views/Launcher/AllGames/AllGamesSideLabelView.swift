import AppKit

final class AllGamesSideLabelView: NSView, HoverResettable {
    private let titleLabel = NSTextField(labelWithString: "All Games")
    private let countLabel = NSTextField(labelWithString: "")
    private let stack = NSStackView()
    private var isHovered = false
    private var trackingAreaRef: NSTrackingArea?
    private var currentScale: CGFloat = 1.0
    var onActivate: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false
        isHidden = true
        alphaValue = 0

        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.75)
        shadow.shadowOffset = NSSize(width: 0, height: -1.5)
        shadow.shadowBlurRadius = 6

        titleLabel.font = .systemFont(ofSize: 32, weight: .bold)
        titleLabel.textColor = Theme.nxWhite
        titleLabel.shadow = shadow

        countLabel.font = .systemFont(ofSize: 15, weight: .medium)
        countLabel.textColor = Theme.nxWhite.withAlphaComponent(0.72)
        countLabel.shadow = shadow

        stack.addArrangedSubview(titleLabel)
        stack.addArrangedSubview(countLabel)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    func updateLayout(for viewportSize: CGSize) {
        let scale = UIScale.factor(for: viewportSize)
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale
        titleLabel.font = .systemFont(ofSize: round(32 * scale), weight: .bold)
        countLabel.font = .systemFont(ofSize: round(15 * scale), weight: .medium)
        stack.spacing = round(6 * scale)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setCount(_ count: Int) {
        countLabel.stringValue = "\(count) Games"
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

    override func cursorUpdate(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        NSCursor.pointingHand.set()
    }

    override func mouseEntered(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        isHovered = true
        titleLabel.textColor = Theme.cream
    }

    override func mouseExited(with event: NSEvent) {
        clearHoverState()
    }

    func clearHoverState() {
        guard isHovered else { return }
        isHovered = false
        titleLabel.textColor = Theme.nxWhite
    }

    override func mouseDown(with event: NSEvent) {
        onActivate?()
    }
}
