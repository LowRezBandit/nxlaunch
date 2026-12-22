import AppKit
import QuartzCore

/// Ambient top-to-bottom gradient layer and chrome recession animator for `LauncherView`.
final class LauncherAmbientBackground: CAGradientLayer {
    override init() {
        super.init()
        colors = [Theme.background.cgColor, Theme.background.cgColor]
        startPoint = CGPoint(x: 0.5, y: 1.0)
        endPoint = CGPoint(x: 0.5, y: 0.15)
    }

    override init(layer: Any) {
        super.init(layer: layer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateColor(
        style: LauncherBackgroundStyle,
        averageColor: NSColor?,
        suppressed: Bool,
        animated: Bool
    ) {
        let topColor: CGColor
        let bottomColor: CGColor
        switch style {
        case .dynamic:
            topColor = (!suppressed ? averageColor?.blended(withFraction: 0.5, of: Theme.background)?.cgColor : nil)
                ?? Theme.background.cgColor
            bottomColor = Theme.background.cgColor
        case .black:
            topColor = NSColor.black.cgColor
            bottomColor = NSColor.black.cgColor
        case .slate, .red, .blue, .green, .orange, .yellow, .purple, .pink:
            topColor = (!suppressed ? style.swatchColor?.blended(withFraction: 0.5, of: Theme.background)?.cgColor : nil)
                ?? Theme.background.cgColor
            bottomColor = Theme.background.cgColor
        }
        let apply = { self.colors = [topColor, bottomColor] }
        if animated {
            let fromColors = presentation()?.colors ?? colors
            let anim = CABasicAnimation(keyPath: "colors")
            anim.fromValue = fromColors
            anim.toValue = [topColor, bottomColor]
            anim.duration = 0.32
            anim.timingFunction = CAMediaTimingFunction(controlPoints: 0.25, 0.90, 0.35, 1.0)
            anim.fillMode = .backwards
            add(anim, forKey: "colors")
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            apply()
            CATransaction.commit()
        } else {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            apply()
            CATransaction.commit()
        }
    }

    static func setChromeReceded(
        _ chromeViews: [NSView],
        receded: Bool,
        duration: CFTimeInterval,
        timing: CAMediaTimingFunction
    ) {
        let targetAlpha: CGFloat = receded ? 0.0 : 1.0
        let scale: CGFloat = receded ? 1.04 : 1.0
        let applyTransforms = {
            for view in chromeViews {
                view.wantsLayer = true
                if receded {
                    let size = view.bounds.size
                    view.layer?.setAffineTransform(
                        CGAffineTransform(translationX: size.width * (1 - scale) / 2, y: size.height * (1 - scale) / 2)
                            .scaledBy(x: scale, y: scale)
                    )
                } else {
                    view.layer?.setAffineTransform(.identity)
                }
            }
        }
        if duration <= 0 {
            for view in chromeViews {
                view.alphaValue = targetAlpha
            }
            applyTransforms()
            return
        }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = duration
            ctx.allowsImplicitAnimation = true
            ctx.timingFunction = timing
            for view in chromeViews {
                view.animator().alphaValue = targetAlpha
            }
            applyTransforms()
        }
    }
}
