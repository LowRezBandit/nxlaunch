import AppKit
import QuartzCore

/// Directional intent for in-place modal content transitions.
enum ModalTransitionDirection {
    case forward
    case back
    case crossfade
}

extension CALayer {
    /// Applies a flicker-free in-place transition before or immediately after swapping modal content.
    /// Uses `CATransition` so outgoing pixels crossfade out instead of disappearing instantaneously.
    func animateContentTransition(
        direction: ModalTransitionDirection,
        duration: CFTimeInterval = 0.16
    ) {
        let key = "nxModalContentTransition"
        removeAnimation(forKey: key)

        let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
        let transition = CATransition()
        transition.type = .fade
        transition.duration = duration
        transition.timingFunction = timing
        add(transition, forKey: key)

        guard direction != .crossfade else { return }
        let offsetX: CGFloat = direction == .forward ? 10 : -10
        let currentTransform = presentation()?.transform ?? transform
        let start = CATransform3DTranslate(currentTransform, offsetX, 0, 0)
        animateKeyPath(
            "transform",
            from: NSValue(caTransform3D: start),
            to: NSValue(caTransform3D: transform),
            duration: duration,
            timing: timing
        )
    }

    /// Explicitly animates layer chrome properties on view-backed AppKit layers (where implicit
    /// `CATransaction` animations are suppressed). Reads `presentation()` for mid-flight retargeting.
    func transitionAppearance(
        backgroundColor: CGColor? = nil,
        borderColor: CGColor? = nil,
        borderWidth: CGFloat? = nil,
        shadowColor: CGColor? = nil,
        shadowOpacity: Float? = nil,
        shadowRadius: CGFloat? = nil,
        transform targetTransform: CATransform3D? = nil,
        duration: CFTimeInterval = 0.12,
        animated: Bool = true
    ) {
        let pres = presentation()
        let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)

        func apply<T>(_ keyPath: String, from: T?, to: T, write: () -> Void) {
            write()
            guard animated, let from else { return }
            animateKeyPath(keyPath, from: from, to: to, duration: duration, timing: timing)
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        if let backgroundColor {
            apply("backgroundColor", from: pres?.backgroundColor ?? self.backgroundColor, to: backgroundColor) {
                self.backgroundColor = backgroundColor
            }
        }
        if let borderColor {
            apply("borderColor", from: pres?.borderColor ?? self.borderColor, to: borderColor) {
                self.borderColor = borderColor
            }
        }
        if let borderWidth {
            apply("borderWidth", from: pres?.borderWidth ?? self.borderWidth, to: borderWidth) {
                self.borderWidth = borderWidth
            }
        }
        if let shadowColor {
            apply("shadowColor", from: pres?.shadowColor ?? self.shadowColor, to: shadowColor) {
                self.shadowColor = shadowColor
            }
        }
        if let shadowOpacity {
            apply("shadowOpacity", from: pres?.shadowOpacity ?? self.shadowOpacity, to: shadowOpacity) {
                self.shadowOpacity = shadowOpacity
            }
        }
        if let shadowRadius {
            apply("shadowRadius", from: pres?.shadowRadius ?? self.shadowRadius, to: shadowRadius) {
                self.shadowRadius = shadowRadius
            }
        }
        if let targetTransform {
            let fromTransform = pres?.transform ?? transform
            apply(
                "transform",
                from: NSValue(caTransform3D: fromTransform),
                to: NSValue(caTransform3D: targetTransform)
            ) {
                self.transform = targetTransform
            }
        }

        CATransaction.commit()
    }
}
