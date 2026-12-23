import AppKit

final class HeroTextLinkButton: NSView, HoverResettable {
    private let label = NSTextField(labelWithString: "Read more ›")
    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false
    private var isFocused = false
    private var leadingConstraint: NSLayoutConstraint?
    private var trailingConstraint: NSLayoutConstraint?
    private var topConstraint: NSLayoutConstraint?
    private var bottomConstraint: NSLayoutConstraint?
    var onActivate: (() -> Void)?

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
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous
        translatesAutoresizingMaskIntoConstraints = false

        label.font = .systemFont(ofSize: 16, weight: .semibold)
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        setContentHuggingPriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .vertical)

        let leadC = label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6)
        let trailC = label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8)
        let topC = label.topAnchor.constraint(equalTo: topAnchor, constant: 4)
        let botC = label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4)
        leadingConstraint = leadC
        trailingConstraint = trailC
        topConstraint = topC
        bottomConstraint = botC
        NSLayoutConstraint.activate([
            leadC,
            trailC,
            topC,
            botC,
        ])
        applyVisualState(animated: false)
    }

    func updateScale(_ scale: CGFloat) {
        layer?.cornerRadius = round(8 * scale)
        label.font = .systemFont(ofSize: round(16 * scale), weight: .semibold)
        leadingConstraint?.constant = round(6 * scale)
        trailingConstraint?.constant = -round(8 * scale)
        topConstraint?.constant = round(4 * scale)
        bottomConstraint?.constant = -round(4 * scale)
    }

    func setFocused(_ focused: Bool) {
        guard isFocused != focused else { return }
        isFocused = focused
        applyVisualState(animated: true)
    }

    func setTitle(_ title: String) {
        label.stringValue = title
    }

    private func applyVisualState(animated: Bool) {
        let bg: CGColor = isFocused ? Theme.nxWhite.cgColor : NSColor.clear.cgColor
        let color: NSColor = isFocused
            ? .black
            : (isHovered ? Theme.nxWhite : Theme.nxWhite.withAlphaComponent(0.70))
        let apply = {
            self.layer?.backgroundColor = bg
            self.label.textColor = color
        }
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.14
                ctx.allowsImplicitAnimation = true
                apply()
            }
        } else {
            apply()
        }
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
        if !isFocused {
            applyVisualState(animated: true)
        }
    }

    override func mouseExited(with event: NSEvent) {
        clearHoverState()
    }

    func clearHoverState() {
        guard isHovered else { return }
        isHovered = false
        if !isFocused {
            applyVisualState(animated: true)
        }
    }

    override func mouseDown(with event: NSEvent) {
        onActivate?()
    }
}
