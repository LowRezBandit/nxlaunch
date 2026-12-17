import AppKit
import QuartzCore

enum TitleMarqueeAnimator {
    @MainActor
    static func update(
        label: NSTextField,
        clipView: NSView,
        isSelected: Bool
    ) {
        label.layer?.removeAnimation(forKey: "marquee")
        let clipBounds = clipView.bounds
        guard clipBounds.width > 0 else { return }

        label.alignment = .left
        label.lineBreakMode = .byClipping
        let textWidth = ceil(label.fittingSize.width)
        let overflow = textWidth - clipBounds.width

        guard isSelected, overflow > 0 else {
            label.alignment = .center
            label.lineBreakMode = .byTruncatingTail
            label.frame = clipBounds
            clipView.layer?.mask = nil
            return
        }

        let edgePad = min(14, floor(clipBounds.width * 0.10))
        let scrollDistance = overflow + edgePad * 2
        label.alignment = .left
        label.lineBreakMode = .byClipping
        label.frame = NSRect(x: edgePad, y: 0, width: textWidth, height: clipBounds.height)

        // Soft horizontal edge fade so clipped characters don't hard-chop while scrolling
        let fadeMask = CAGradientLayer()
        fadeMask.frame = clipBounds
        fadeMask.startPoint = CGPoint(x: 0, y: 0.5)
        fadeMask.endPoint = CGPoint(x: 1, y: 0.5)
        let edge = edgePad / clipBounds.width
        fadeMask.colors = [
            NSColor.clear.cgColor,
            NSColor.white.cgColor,
            NSColor.white.cgColor,
            NSColor.clear.cgColor,
        ]
        fadeMask.locations = [0, NSNumber(value: edge), NSNumber(value: 1 - edge), 1]
        clipView.layer?.mask = fadeMask

        let pauseStart = 0.7
        let scrollOut = max(1.0, Double(scrollDistance) / 48.0)
        let pauseEnd = 1.0
        let scrollBack = max(0.7, scrollOut * 0.65)
        let total = pauseStart + scrollOut + pauseEnd + scrollBack

        let anim = CAKeyframeAnimation(keyPath: "transform.translation.x")
        anim.values = [0, 0, -scrollDistance, -scrollDistance, 0]
        anim.keyTimes = [
            0,
            NSNumber(value: pauseStart / total),
            NSNumber(value: (pauseStart + scrollOut) / total),
            NSNumber(value: (pauseStart + scrollOut + pauseEnd) / total),
            1,
        ]
        let ease = CAMediaTimingFunction(name: .easeInEaseOut)
        let linear = CAMediaTimingFunction(name: .linear)
        anim.timingFunctions = [linear, ease, linear, ease]
        anim.duration = total
        anim.repeatCount = .infinity
        label.layer?.add(anim, forKey: "marquee")
    }
}
