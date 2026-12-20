import AppKit
import QuartzCore

final class LaunchSweepBarView: NSView {
    private let trackLayer = CALayer()
    private let sweepLayer = CAGradientLayer()
    private var accentColor: NSColor = Theme.nxWhite
    private var isAnimating = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true

        trackLayer.cornerRadius = 2
        trackLayer.cornerCurve = .continuous
        trackLayer.backgroundColor = NSColor(white: 1.0, alpha: 0.14).cgColor
        layer?.addSublayer(trackLayer)

        sweepLayer.startPoint = CGPoint(x: 0, y: 0.5)
        sweepLayer.endPoint = CGPoint(x: 1, y: 0.5)
        sweepLayer.locations = [0.0, 0.28, 0.72, 1.0]
        sweepLayer.cornerRadius = 2
        sweepLayer.cornerCurve = .continuous
        trackLayer.addSublayer(sweepLayer)
        trackLayer.masksToBounds = true
        applyAccentColor()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        sweepLayer.removeAllAnimations()
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: 220, height: 4)
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trackLayer.frame = bounds
        let sweepWidth = max(48, bounds.width * 0.42)
        sweepLayer.bounds = CGRect(x: 0, y: 0, width: sweepWidth, height: bounds.height)
        sweepLayer.position = CGPoint(x: -sweepWidth * 0.5, y: bounds.midY)
        CATransaction.commit()
        if isAnimating {
            restartSweepAnimation()
        }
    }

    func configure(accentColor: NSColor) {
        self.accentColor = accentColor
        applyAccentColor()
    }

    func startAnimation() {
        isAnimating = true
        layoutSubtreeIfNeeded()
        restartSweepAnimation()
    }

    func stopAnimation() {
        isAnimating = false
        sweepLayer.removeAllAnimations()
    }

    private func applyAccentColor() {
        let srgb = accentColor.usingColorSpace(.sRGB) ?? Theme.nxWhite
        let edge = srgb.withAlphaComponent(0.0).cgColor
        let core = srgb.withAlphaComponent(0.95).cgColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sweepLayer.colors = [edge, core, core, edge]
        CATransaction.commit()
    }

    private func restartSweepAnimation() {
        sweepLayer.removeAllAnimations()
        let width = bounds.width
        let sweepWidth = sweepLayer.bounds.width
        guard width > 0, sweepWidth > 0 else { return }

        let anim = CABasicAnimation(keyPath: "position.x")
        anim.fromValue = -sweepWidth * 0.5
        anim.toValue = width + sweepWidth * 0.5
        anim.duration = 1.15
        anim.repeatCount = .infinity
        anim.timingFunction = CAMediaTimingFunction(controlPoints: 0.45, 0.05, 0.55, 0.95)
        anim.isRemovedOnCompletion = false
        sweepLayer.add(anim, forKey: "sweep")
    }
}
