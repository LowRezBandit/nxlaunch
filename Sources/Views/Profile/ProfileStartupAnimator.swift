import AppKit
import QuartzCore

/// GPU-composited entrance, select, and push-through exit animations for `ProfileStartupView`.
@MainActor
enum ProfileStartupAnimator {
    static let pushThroughCurve = CAMediaTimingFunction(controlPoints: 0.25, 0.90, 0.35, 1.0)
    static let selectionDuration: CFTimeInterval = 0.30
    static let selectionCurve = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)

    static func animateEntrance(stack: NSView, scale: CGFloat) {
        guard let stackLayer = stack.layer else { return }
        stackLayer.removeAnimation(forKey: "startupContentRise")

        let rise = CABasicAnimation(keyPath: "transform.translation.y")
        rise.fromValue = -round(18 * scale)
        rise.toValue = CGFloat(0)
        rise.duration = 0.28
        rise.timingFunction = pushThroughCurve
        stackLayer.add(rise, forKey: "startupContentRise")

        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = Float(0.0)
        fade.toValue = Float(1.0)
        fade.duration = 0.24
        fade.timingFunction = pushThroughCurve
        stackLayer.opacity = 1.0
        stackLayer.add(fade, forKey: "startupContentFade")
    }

    static func resetTransitionState(rootLayer: CALayer?, metadataStack: NSView, hintBar: NSView) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        rootLayer?.removeAnimation(forKey: "startupPushThroughScale")
        rootLayer?.transform = CATransform3DIdentity
        metadataStack.layer?.removeAnimation(forKey: "startupChromeFadeOut")
        metadataStack.layer?.opacity = 1.0
        hintBar.layer?.removeAnimation(forKey: "startupChromeFadeOut")
        hintBar.layer?.opacity = 0.72
        CATransaction.commit()
    }

    static func beginSelectTransition(
        avatars: [ProfileStartupAvatarView],
        selectedIndex: Int,
        chromeViews: [NSView]
    ) {
        let fadeDuration: CFTimeInterval = 0.12
        let timing = CAMediaTimingFunction(name: .easeOut)
        for (idx, avatarView) in avatars.enumerated() {
            if idx == selectedIndex {
                avatarView.animateSelectPop()
            } else {
                avatarView.fadeOutAsUnselected(duration: fadeDuration)
            }
        }
        for chromeView in chromeViews {
            guard let chromeLayer = chromeView.layer else { continue }
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = chromeLayer.presentation()?.opacity ?? chromeLayer.opacity
            fade.toValue = Float(0.0)
            fade.duration = fadeDuration
            fade.timingFunction = timing
            chromeLayer.add(fade, forKey: "startupChromeFadeOut")
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            chromeLayer.opacity = 0.0
            CATransaction.commit()
        }
    }

    static func animatePushThroughDismiss(
        view: NSView,
        duration: CFTimeInterval = 0.26,
        completion: @escaping () -> Void
    ) {
        let bounds = view.bounds
        if let rootLayer = view.layer, bounds.width > 0, bounds.height > 0 {
            let cx = bounds.midX
            let cy = bounds.midY
            var push = CATransform3DMakeTranslation(cx, cy, 0)
            push = CATransform3DScale(push, 1.05, 1.05, 1.0)
            push = CATransform3DTranslate(push, -cx, -cy, 0)
            let zoom = CABasicAnimation(keyPath: "transform")
            zoom.fromValue = rootLayer.presentation()?.transform ?? rootLayer.transform
            zoom.toValue = push
            zoom.duration = duration
            zoom.timingFunction = pushThroughCurve
            rootLayer.add(zoom, forKey: "startupPushThroughScale")
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            rootLayer.transform = push
            CATransaction.commit()
        }

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = duration
            ctx.timingFunction = pushThroughCurve
            view.animator().alphaValue = 0
        } completionHandler: {
            Task { @MainActor in
                completion()
            }
        }
    }
}
