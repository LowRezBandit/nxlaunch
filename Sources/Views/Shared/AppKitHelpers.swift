import AppKit
import QuartzCore

extension CATransaction {
    /// Executes `body` with implicit CoreAnimation actions disabled.
    static func withoutActions(_ body: () -> Void) {
        begin()
        setDisableActions(true)
        body()
        commit()
    }
}

extension CABasicAnimation {
    /// Creates a configured `CABasicAnimation` with common properties in one call.
    static func make(
        keyPath: String,
        from: Any? = nil,
        to: Any? = nil,
        duration: CFTimeInterval,
        timing: CAMediaTimingFunctionName? = nil,
        beginTime: CFTimeInterval? = nil,
        fillMode: CAMediaTimingFillMode? = nil,
        isRemovedOnCompletion: Bool? = nil
    ) -> CABasicAnimation {
        let anim = CABasicAnimation(keyPath: keyPath)
        if let from {
            anim.fromValue = from
        }
        if let to {
            anim.toValue = to
        }
        anim.duration = duration
        if let timing {
            anim.timingFunction = CAMediaTimingFunction(name: timing)
        }
        if let beginTime {
            anim.beginTime = beginTime
        }
        if let fillMode {
            anim.fillMode = fillMode
        }
        if let isRemovedOnCompletion {
            anim.isRemovedOnCompletion = isRemovedOnCompletion
        }
        return anim
    }
}

extension NSScrollView {
    /// Configures this scroll view for TV-style borderless overlay scrolling with a transparent background.
    func configureTVStyle(documentView: NSView) {
        wantsLayer = true
        drawsBackground = false
        borderType = .noBorder
        hasVerticalScroller = false
        hasHorizontalScroller = false
        autohidesScrollers = true
        scrollerStyle = .overlay
        translatesAutoresizingMaskIntoConstraints = false
        documentView.translatesAutoresizingMaskIntoConstraints = false
        self.documentView = documentView
    }
}

extension NSView {
    /// Replaces an existing tracking area with a new bounds-matching hover tracking area.
    @discardableResult
    func replaceHoverTrackingArea(
        _ existing: NSTrackingArea?,
        options: NSTrackingArea.Options = [.mouseEnteredAndExited, .mouseMoved, .activeInKeyWindow]
    ) -> NSTrackingArea {
        if let existing {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(rect: bounds, options: options, owner: self, userInfo: nil)
        addTrackingArea(area)
        return area
    }
}

extension NSStackView {
    /// Removes all arranged subviews and detaches them from the view hierarchy.
    func removeAllArrangedSubviews() {
        for view in arrangedSubviews {
            removeArrangedSubview(view)
            view.removeFromSuperview()
        }
    }
}
