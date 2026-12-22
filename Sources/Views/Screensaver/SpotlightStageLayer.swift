import AppKit
import QuartzCore

/// CoreAnimation layer wrapper that presents the spotlighted game's icon and ambient glow.
@MainActor
final class SpotlightStageLayer {
    let container = CALayer()
    let glowLayer = CALayer()
    let iconLayer = CALayer()
    private let transitionAnimator = SpotlightTransitionAnimator()

    init() {
        container.opacity = 0

        glowLayer.cornerCurve = .continuous
        glowLayer.shadowOffset = .zero
        glowLayer.shadowRadius = 48
        glowLayer.shadowOpacity = 0.65
        glowLayer.zPosition = -200
        container.addSublayer(glowLayer)

        iconLayer.cornerCurve = .continuous
        iconLayer.masksToBounds = true
        iconLayer.contentsGravity = .resizeAspectFill
        iconLayer.borderWidth = 2.5
        container.addSublayer(iconLayer)
    }

    func layout(in bounds: CGRect, style: ScreensaverStyle, auraLayer: CAGradientLayer) {
        let side: CGFloat =
            switch style {
            case .constellation, .iconBounce, .starfield, .mosaicWall, .random:
                min(max(bounds.width * 0.22, 180), 280)
            case .attractMode, .pixelDust, .colorAura, .waves, .kaleidoscope, .fireworks:
                min(max(bounds.width * 0.125, 148), 184)
            }
        container.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        switch style {
        case .constellation, .random:
            container.position = CGPoint(x: bounds.width * 0.64, y: bounds.height * 0.52)
            auraLayer.type = .radial
            auraLayer.startPoint = CGPoint(x: 0.62, y: 0.48)
            auraLayer.endPoint = CGPoint(x: 1.15, y: 1.05)
        case .starfield, .mosaicWall:
            auraLayer.type = .radial
            auraLayer.startPoint = CGPoint(x: 0.55, y: 0.35)
            auraLayer.endPoint = CGPoint(x: 1.15, y: 1.05)
        case .attractMode, .pixelDust, .colorAura, .waves, .kaleidoscope:
            container.position = CGPoint(
                x: max(bounds.width - 56 - side * 0.5, side),
                y: 48 + side * 0.5
            )
            auraLayer.type = .radial
            auraLayer.startPoint = CGPoint(x: 0.5, y: 0.5)
            auraLayer.endPoint = CGPoint(x: 1.15, y: 1.05)
        case .fireworks:
            container.position = CGPoint(
                x: max(bounds.width - 56 - side * 0.5, side),
                y: 48 + side * 0.5
            )
            auraLayer.type = .axial
            auraLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
            auraLayer.endPoint = CGPoint(x: 0.5, y: 0.36)
        case .iconBounce:
            auraLayer.type = .radial
            auraLayer.endPoint = CGPoint(x: 1.15, y: 1.05)
            let half = side * 0.5
            let minX = min(half, bounds.width * 0.5)
            let maxX = max(minX, bounds.width - half)
            let minY = min(half, bounds.height * 0.5)
            let maxY = max(minY, bounds.height - half)
            container.position = CGPoint(
                x: min(max(container.position.x, minX), maxX),
                y: min(max(container.position.y, minY), maxY)
            )
        }
        glowLayer.frame = container.bounds
        glowLayer.cornerRadius = side * 0.225
        glowLayer.shadowPath = CGPath(
            roundedRect: glowLayer.bounds,
            cornerWidth: glowLayer.cornerRadius,
            cornerHeight: glowLayer.cornerRadius,
            transform: nil
        )
        iconLayer.frame = container.bounds
        iconLayer.cornerRadius = side * 0.225
    }

    func setContents(icon: NSImage?, accent: NSColor) {
        iconLayer.contents = icon
        iconLayer.backgroundColor = icon == nil ? Theme.surface.cgColor : NSColor.clear.cgColor
        iconLayer.borderColor = accent.withAlphaComponent(0.9).cgColor
        glowLayer.backgroundColor = accent.withAlphaComponent(0.25).cgColor
        glowLayer.shadowColor = accent.cgColor
    }

    func present(
        icon: NSImage?,
        accent: NSColor,
        style: ScreensaverStyle,
        animated: Bool,
        isActive: @escaping () -> Bool
    ) {
        if animated {
            let transition = transitionAnimator.nextTransition(for: style)
            transitionAnimator.run(transition, on: self, icon: icon, accent: accent, isActive: isActive)
        } else {
            cleanupTransition()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            setContents(icon: icon, accent: accent)
            container.opacity = 1.0
            CATransaction.commit()
        }
    }

    func cleanupTransition() {
        transitionAnimator.cleanup(stage: self)
    }
}
