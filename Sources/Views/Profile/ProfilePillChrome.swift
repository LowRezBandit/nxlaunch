import AppKit
import QuartzCore

/// Owns the profile pill's rounded chrome (background, border, shadow) and the content clip mask.
///
/// The hosting view's frame always holds the final model width; this helper animates only the
/// render-server copies of the chrome and mask widths, so Auto Layout passes mid-animation can
/// never leave the pill stuck at an intermediate size.
@MainActor
final class ProfilePillChrome {
    let chromeLayer = CALayer()
    let clipMask = CALayer()

    private static let widthKey = "pillWidth"
    private static let shadowPathKey = "pillShadowPath"

    init() {
        for target in [chromeLayer, clipMask] {
            target.anchorPoint = .zero
            target.position = .zero
            target.cornerCurve = .circular
        }
        clipMask.backgroundColor = NSColor.black.cgColor
        chromeLayer.shadowColor = NSColor.black.cgColor
        chromeLayer.shadowOffset = CGSize(width: 0, height: -2)
    }

    /// Installs the chrome beneath `host`'s subviews and masks `clipView` to the animated pill shape.
    func install(host: NSView, clipView: NSView) {
        host.wantsLayer = true
        clipView.wantsLayer = true
        host.layer?.insertSublayer(chromeLayer, at: 0)
        clipView.layer?.mask = clipMask
    }

    /// Width currently on screen (mid-flight aware), used as the start point for retargeted animations.
    var presentedWidth: CGFloat {
        chromeLayer.presentation()?.bounds.width ?? chromeLayer.bounds.width
    }

    /// Syncs model geometry with the host bounds without implicit animations.
    func layout(bounds: CGRect) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let radius = bounds.height / 2
        for target in [chromeLayer, clipMask] {
            target.bounds = CGRect(origin: .zero, size: bounds.size)
            target.position = .zero
            target.cornerRadius = radius
        }
        chromeLayer.shadowPath = Self.pillPath(width: bounds.width, height: bounds.height)
        CATransaction.commit()
    }

    /// Animates the visible chrome and mask from `fromWidth` to the current model width.
    func animateWidth(from fromWidth: CGFloat, duration: CFTimeInterval, timing: CAMediaTimingFunction) {
        let toWidth = chromeLayer.bounds.width
        let height = chromeLayer.bounds.height
        guard fromWidth > 0, abs(fromWidth - toWidth) > 0.5 else { return }
        for target in [chromeLayer, clipMask] {
            let anim = CABasicAnimation(keyPath: "bounds.size.width")
            anim.fromValue = fromWidth
            anim.toValue = toWidth
            anim.duration = duration
            anim.timingFunction = timing
            target.add(anim, forKey: Self.widthKey)
        }
        let shadowAnim = CABasicAnimation(keyPath: "shadowPath")
        shadowAnim.fromValue = Self.pillPath(width: fromWidth, height: height)
        shadowAnim.toValue = Self.pillPath(width: toWidth, height: height)
        shadowAnim.duration = duration
        shadowAnim.timingFunction = timing
        chromeLayer.add(shadowAnim, forKey: Self.shadowPathKey)
    }

    private static func pillPath(width: CGFloat, height: CGFloat) -> CGPath {
        let rect = CGRect(x: 0, y: 0, width: max(width, height), height: height)
        let radius = height / 2
        return CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }
}

extension CALayer {
    /// Sets final opacity/transform on the model and animates from the on-screen values (or explicit starts).
    func morph(
        opacity targetOpacity: Float,
        transform targetTransform: CATransform3D = CATransform3DIdentity,
        fromOpacity: Float? = nil,
        fromTransform: CATransform3D? = nil,
        duration: CFTimeInterval,
        delay: CFTimeInterval = 0,
        timing: CAMediaTimingFunction
    ) {
        let startOpacity = fromOpacity ?? presentation()?.opacity ?? opacity
        let startTransform = fromTransform ?? presentation()?.transform ?? transform
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        removeAnimation(forKey: "morphOpacity")
        removeAnimation(forKey: "morphTransform")
        opacity = targetOpacity
        transform = targetTransform
        CATransaction.commit()

        let beginTime = delay > 0 ? convertTime(CACurrentMediaTime(), from: nil) + delay : 0

        let opacityAnim = CABasicAnimation(keyPath: "opacity")
        opacityAnim.fromValue = startOpacity
        opacityAnim.toValue = targetOpacity
        opacityAnim.duration = duration
        opacityAnim.timingFunction = timing
        if beginTime > 0 {
            opacityAnim.beginTime = beginTime
            opacityAnim.fillMode = .backwards
        }
        add(opacityAnim, forKey: "morphOpacity")

        let transformAnim = CABasicAnimation(keyPath: "transform")
        transformAnim.fromValue = NSValue(caTransform3D: startTransform)
        transformAnim.toValue = NSValue(caTransform3D: targetTransform)
        transformAnim.duration = duration
        transformAnim.timingFunction = timing
        if beginTime > 0 {
            transformAnim.beginTime = beginTime
            transformAnim.fillMode = .backwards
        }
        add(transformAnim, forKey: "morphTransform")
    }

    /// Snaps opacity/transform to final values and clears in-flight morphs.
    func resetMorph(opacity targetOpacity: Float) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        removeAnimation(forKey: "morphOpacity")
        removeAnimation(forKey: "morphTransform")
        opacity = targetOpacity
        transform = CATransform3DIdentity
        CATransaction.commit()
    }
}
