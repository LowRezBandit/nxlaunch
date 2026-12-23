import AppKit

/// Borderless `NSButton` with pointing-hand cursor and optional hover tint color.
final class PointingHandButton: NSButton, HoverResettable {
    var hoverTintColor: NSColor?
    var restTintColor: NSColor? {
        didSet {
            if !isHovered {
                contentTintColor = restTintColor
            }
        }
    }

    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false

    var wantsPointingHandCursor: Bool {
        isEnabled && !isHidden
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
        guard isEnabled, CursorActivity.canHover(self, with: event) else { return }
        isHovered = true
        if let hoverTintColor {
            contentTintColor = hoverTintColor
        }
    }

    override func mouseExited(with event: NSEvent) {
        clearHoverState()
    }

    func clearHoverState() {
        guard isHovered else { return }
        isHovered = false
        if let restTintColor {
            contentTintColor = restTintColor
        }
    }

    override func cursorUpdate(with event: NSEvent) {
        guard isEnabled, CursorActivity.canHover(self, with: event) else { return }
        NSCursor.pointingHand.set()
    }
}
