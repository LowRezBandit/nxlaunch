import AppKit
import QuartzCore

/// Full-width horizontal viewport that keeps its left/right fade mask synced to its own `bounds`.
final class EdgeFadedViewportView: NSView {
    private let edgeMask = CAGradientLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = false
        edgeMask.startPoint = CGPoint(x: 0.0, y: 0.5)
        edgeMask.endPoint = CGPoint(x: 1.0, y: 0.5)
        edgeMask.colors = [
            NSColor.clear.cgColor,
            NSColor.black.cgColor,
            NSColor.black.cgColor,
            NSColor.clear.cgColor,
        ]
        edgeMask.locations = [0.0, 0.06, 0.94, 1.0]
        layer?.mask = edgeMask
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let pad = max(60, bounds.height * 0.5)
        edgeMask.frame = bounds.insetBy(dx: 0, dy: -pad)
        CATransaction.commit()
    }
}
