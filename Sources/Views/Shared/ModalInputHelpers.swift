import AppKit

/// Filters accidental hover events triggered by layout shifts or scrolling when the pointer hasn't meaningfully moved.
struct MouseJitterGuard {
    private var lastLocation: NSPoint?

    mutating func reset() {
        lastLocation = NSEvent.mouseLocation
    }

    mutating func shouldAcceptHover(threshold: CGFloat = 1.0) -> Bool {
        let current = NSEvent.mouseLocation
        if let last = lastLocation, hypot(current.x - last.x, current.y - last.y) <= threshold {
            return false
        }
        lastLocation = current
        return true
    }
}

extension NSScrollView {
    /// Scrolls `contentView` vertically just enough to bring `view` (inside `documentView`) into view.
    /// Returns `true` if the scroll offset changed.
    @discardableResult
    func scrollSubviewIntoView(
        _ view: NSView,
        in documentView: NSView,
        padding: CGFloat = 8
    ) -> Bool {
        let rowFrame = view.convert(view.bounds, to: documentView)
        let viewH = contentView.bounds.height
        let maxScrollY = max(0, documentView.frame.height - viewH)
        let curY = contentView.bounds.origin.y
        var nextY = curY
        if rowFrame.minY - padding < curY {
            nextY = max(0, rowFrame.minY - padding)
        } else if rowFrame.maxY + padding > curY + viewH {
            nextY = min(maxScrollY, rowFrame.maxY + padding - viewH)
        }
        nextY = min(maxScrollY, max(0, nextY))
        guard abs(nextY - curY) > 0.5 else { return false }
        contentView.setBoundsOrigin(NSPoint(x: 0, y: nextY))
        reflectScrolledClipView(contentView)
        return true
    }
}
