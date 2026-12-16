import AppKit

final class LauncherWindow: NSWindow {
    var onKeyAction: ((UInt16, String?, Bool) -> Void)?
    private var minWidthConstraint: NSLayoutConstraint?
    private var minHeightConstraint: NSLayoutConstraint?

    override var canBecomeKey: Bool {
        true
    }

    override var canBecomeMain: Bool {
        true
    }

    override func setFrame(_ frameRect: NSRect, display flag: Bool) {
        updateContentSizeFloor(for: frameRect.size)
        super.setFrame(frameRect, display: flag)
    }

    override func keyDown(with event: NSEvent) {
        onKeyAction?(event.keyCode, event.charactersIgnoringModifiers?.lowercased(), event.isARepeat)
    }

    private func updateContentSizeFloor(for windowSize: NSSize) {
        guard let contentView else { return }
        let target = styleMask.contains(.resizable) ? minSize : contentRect(forFrameRect: NSRect(origin: .zero, size: windowSize)).size
        if minWidthConstraint == nil {
            let w = contentView.widthAnchor.constraint(greaterThanOrEqualToConstant: target.width)
            w.priority = .required
            w.isActive = true
            minWidthConstraint = w
        } else {
            minWidthConstraint?.constant = target.width
        }
        if minHeightConstraint == nil {
            let h = contentView.heightAnchor.constraint(greaterThanOrEqualToConstant: target.height)
            h.priority = .required
            h.isActive = true
            minHeightConstraint = h
        } else {
            minHeightConstraint?.constant = target.height
        }
    }
}
