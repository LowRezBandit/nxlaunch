import AppKit

final class ToggleSwitchView: NSView, HoverResettable {
    private let thumb = NSView()
    private var isOn = false
    private var isHovered = false
    private var trackingAreaRef: NSTrackingArea?
    private var widthConstraint: NSLayoutConstraint?
    private var heightConstraint: NSLayoutConstraint?
    private var currentScale: CGFloat = 1.0
    var onToggle: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 13
        layer?.cornerCurve = .continuous
        translatesAutoresizingMaskIntoConstraints = false

        thumb.wantsLayer = true
        thumb.layer?.cornerRadius = 10
        thumb.layer?.backgroundColor = NSColor.white.cgColor
        thumb.layer?.shadowColor = NSColor.black.cgColor
        thumb.layer?.shadowOpacity = 0.25
        thumb.layer?.shadowRadius = 2
        thumb.layer?.shadowOffset = CGSize(width: 0, height: -1)
        thumb.layer?.shadowPath = CGPath(ellipseIn: CGRect(x: 0, y: 0, width: 20, height: 20), transform: nil)
        addSubview(thumb)

        let wC = widthAnchor.constraint(equalToConstant: 46)
        let hC = heightAnchor.constraint(equalToConstant: 26)
        widthConstraint = wC
        heightConstraint = hC
        NSLayoutConstraint.activate([wC, hC])
        applyState(animated: false)
    }

    func updateScale(_ scale: CGFloat) {
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale
        let h = round(26 * scale)
        let thumbSize = round(20 * scale)
        widthConstraint?.constant = round(46 * scale)
        heightConstraint?.constant = h
        layer?.cornerRadius = h / 2
        thumb.layer?.cornerRadius = thumbSize / 2
        thumb.layer?.shadowPath = CGPath(
            ellipseIn: CGRect(x: 0, y: 0, width: thumbSize, height: thumbSize), transform: nil
        )
        applyState(animated: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setOn(_ on: Bool, animated: Bool) {
        isOn = on
        applyState(animated: animated)
    }

    private func applyState(animated: Bool) {
        let trackColor =
            isOn
                ? NSColor(white: 1.0, alpha: isHovered ? 0.52 : 0.42).cgColor
                : NSColor(white: 1.0, alpha: isHovered ? 0.26 : 0.16).cgColor
        let inset = round(3 * currentScale)
        let thumbSize = round(20 * currentScale)
        let thumbFrame = NSRect(x: isOn ? round(23 * currentScale) : inset, y: inset, width: thumbSize, height: thumbSize)

        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.16
                ctx.allowsImplicitAnimation = true
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                layer?.backgroundColor = trackColor
                thumb.animator().frame = thumbFrame
            }
        } else {
            layer?.backgroundColor = trackColor
            thumb.frame = thumbFrame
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
        applyState(animated: true)
    }

    override func mouseExited(with event: NSEvent) {
        clearHoverState()
    }

    func clearHoverState() {
        guard isHovered else { return }
        isHovered = false
        applyState(animated: true)
    }

    override func mouseDown(with event: NSEvent) {
        onToggle?()
    }
}
