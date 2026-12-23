import AppKit
import QuartzCore

/// CoreAnimation helpers for `GameCardView` selection glow, press-in feedback, and boundary bump.
enum GameCardAnimator {
    struct SelectionTargets {
        let cardLayer: CALayer?
        let cardBoxLayer: CALayer?
        let cardBoxFrame: CGRect
        let cornerRadius: CGFloat
        let borderContainerLayer: CALayer
        let borderGradientLayer: CAGradientLayer
        let titleLayer: CALayer?
        let titleLabel: NSTextField
    }

    struct SelectionState {
        let isSelected: Bool
        let isHovered: Bool
        let selectedScale: CGFloat
        let shelfLift: Bool
        let useNeutralBorder: Bool
        let cachedBorderColor: NSColor?
        let animated: Bool
        var uiScale: CGFloat = 1.0
    }

    @MainActor
    static func pressIn(cardBox: NSView, isSelected: Bool, shelfLift: Bool) {
        let size = cardBox.bounds.size
        let scale: CGFloat = 0.97
        let liftY: CGFloat = (isSelected && shelfLift) ? 4 : 0
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.06
            ctx.allowsImplicitAnimation = true
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            cardBox.layer?.setAffineTransform(
                CGAffineTransform(
                    translationX: size.width * (1 - scale) / 2,
                    y: size.height * (1 - scale) / 2 + liftY
                )
                .scaledBy(x: scale, y: scale)
            )
        }
    }

    @MainActor
    static func applySelectionTransform(targets: SelectionTargets, state: SelectionState) {
        let scale: CGFloat = state.isSelected ? state.selectedScale : (state.isHovered ? 1.02 : 1.0)
        let uiScale = state.uiScale
        let liftY: CGFloat = (state.isSelected && state.shelfLift) ? round(4 * uiScale) : 0
        let highlight = state.useNeutralBorder ? Theme.nxWhite : (state.cachedBorderColor ?? Theme.cream)
        let midStep = highlight.withBrightnessFactor(0.74)
        let deepStep = highlight.withBrightnessFactor(0.48)
        let selectedBorder = highlight.cgColor
        targets.titleLabel.textColor = Theme.nxWhite
        let size = targets.cardBoxFrame.size
        let origin = targets.cardBoxFrame.origin
        let scaledW = size.width * scale
        let scaledH = size.height * scale
        let shadowRect = CGRect(
            x: origin.x + (size.width - scaledW) / 2,
            y: origin.y + (size.height - scaledH) / 2 + liftY,
            width: scaledW,
            height: scaledH
        )
        let scaledRadius = min(targets.cornerRadius * scale, min(scaledW, scaledH) / 2)
        let shadowPath = CGPath(
            roundedRect: shadowRect,
            cornerWidth: scaledRadius,
            cornerHeight: scaledRadius,
            transform: nil
        )

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        targets.borderGradientLayer.colors = [
            highlight.cgColor,
            midStep.cgColor,
            deepStep.cgColor,
            midStep.cgColor,
            highlight.cgColor,
            midStep.cgColor,
            deepStep.cgColor,
            midStep.cgColor,
            highlight.cgColor,
        ]
        CATransaction.commit()

        let targetTransform = CGAffineTransform(
            translationX: size.width * (1 - scale) / 2,
            y: size.height * (1 - scale) / 2 + liftY
        ).scaledBy(x: scale, y: scale)
        let targetShadowColor = state.isSelected ? selectedBorder : NSColor.black.cgColor
        let targetShadowRadius: CGFloat = (state.isSelected ? 22 : (state.isHovered ? 13 : 10)) * uiScale
        let targetShadowOpacity: Float = state.isSelected ? 0.55 : (state.isHovered ? 0.55 : 0.45)

        let apply = {
            targets.borderContainerLayer.opacity = state.isSelected ? 1.0 : 0.0
            targets.titleLayer?.opacity = state.isSelected ? 1.0 : 0.0
            targets.cardBoxLayer?.setAffineTransform(targetTransform)
            targets.cardLayer?.shadowPath = shadowPath
            targets.cardLayer?.shadowColor = targetShadowColor
            targets.cardLayer?.shadowRadius = targetShadowRadius
            targets.cardLayer?.shadowOffset = CGSize(width: 0, height: -round(4 * uiScale))
            targets.cardLayer?.shadowOpacity = targetShadowOpacity
        }

        if state.animated {
            let duration: CFTimeInterval = 0.24
            let timing = CAMediaTimingFunction(controlPoints: 0.25, 0.90, 0.35, 1.0)
            let fromShadowPath = targets.cardLayer?.presentation()?.shadowPath ?? targets.cardLayer?.shadowPath
            let fromShadowRadius = targets.cardLayer?.presentation()?.shadowRadius ?? targets.cardLayer?.shadowRadius
            let fromShadowColor = targets.cardLayer?.presentation()?.shadowColor ?? targets.cardLayer?.shadowColor
            let fromShadowOpacity = targets.cardLayer?.presentation()?.shadowOpacity ?? targets.cardLayer?.shadowOpacity

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            apply()
            CATransaction.commit()

            if let cardBoxLayer = targets.cardBoxLayer {
                let fromTransform = cardBoxLayer.presentation()?.transform ?? cardBoxLayer.transform
                cardBoxLayer.animateKeyPath(
                    "transform",
                    from: NSValue(caTransform3D: fromTransform),
                    to: NSValue(caTransform3D: CATransform3DMakeAffineTransform(targetTransform)),
                    duration: duration,
                    timing: timing
                )
            }
            let fromBorderOpacity = targets.borderContainerLayer.presentation()?.opacity
                ?? targets.borderContainerLayer.opacity
            targets.borderContainerLayer.animateKeyPath(
                "opacity",
                from: fromBorderOpacity,
                to: state.isSelected ? Float(1.0) : Float(0.0),
                duration: state.isSelected ? duration : 0.10,
                timing: timing
            )
            if let titleLayer = targets.titleLayer {
                let fromTitleOpacity = titleLayer.presentation()?.opacity ?? titleLayer.opacity
                titleLayer.animateKeyPath(
                    "opacity",
                    from: fromTitleOpacity,
                    to: state.isSelected ? Float(1.0) : Float(0.0),
                    duration: state.isSelected ? 0.14 : 0.06,
                    timing: timing
                )
            }
            if let cardLayer = targets.cardLayer {
                if let fromShadowPath {
                    cardLayer.animateKeyPath("shadowPath", from: fromShadowPath, to: shadowPath, duration: duration, timing: timing)
                }
                if let fromShadowColor {
                    cardLayer.animateKeyPath("shadowColor", from: fromShadowColor, to: targetShadowColor, duration: duration, timing: timing)
                }
                if let fromShadowRadius {
                    cardLayer.animateKeyPath("shadowRadius", from: fromShadowRadius, to: targetShadowRadius, duration: duration, timing: timing)
                }
                if let fromShadowOpacity {
                    cardLayer.animateKeyPath("shadowOpacity", from: fromShadowOpacity, to: targetShadowOpacity, duration: duration, timing: timing)
                }
            }
        } else {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            apply()
            CATransaction.commit()
        }

        targets.cardLayer?.removeAnimation(forKey: "glowPulse")
        targets.borderGradientLayer.removeAnimation(forKey: "borderSpin")
        if state.isSelected {
            let pulse = CABasicAnimation(keyPath: "shadowOpacity")
            pulse.fromValue = Float(0.38)
            pulse.toValue = Float(0.70)
            pulse.duration = 1.6
            pulse.autoreverses = true
            pulse.repeatCount = .infinity
            pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            targets.cardLayer?.add(pulse, forKey: "glowPulse")

            // Negative Z rotation flows clockwise in AppKit's non-flipped coordinate system
            let spin = CABasicAnimation(keyPath: "transform.rotation.z")
            spin.fromValue = 0.0
            spin.toValue = -Double.pi * 2.0
            spin.duration = 3.5
            spin.repeatCount = .infinity
            spin.timingFunction = CAMediaTimingFunction(name: .linear)
            targets.borderGradientLayer.add(spin, forKey: "borderSpin")
        }
    }

    static func bump(layer: CALayer?, direction: NavDirection) {
        guard let layer else { return }
        let offset: CGFloat = 10
        let dx: CGFloat
        let dy: CGFloat
        switch direction {
        case .left: dx = -offset; dy = 0
        case .right: dx = offset; dy = 0
        case .up: dx = 0; dy = offset
        case .down: dx = 0; dy = -offset
        }
        let anim = CAKeyframeAnimation(keyPath: "transform")
        let rest = CATransform3DIdentity
        let nudged = CATransform3DMakeTranslation(dx, dy, 0)
        anim.values = [
            NSValue(caTransform3D: rest),
            NSValue(caTransform3D: nudged),
            NSValue(caTransform3D: rest),
        ]
        anim.keyTimes = [0, 0.35, 1]
        anim.duration = 0.20
        anim.timingFunctions = [
            CAMediaTimingFunction(name: .easeOut),
            CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0),
        ]
        layer.add(anim, forKey: "boundaryBump")
    }
}
