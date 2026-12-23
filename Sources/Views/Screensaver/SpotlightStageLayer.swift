import AppKit
import QuartzCore

/// CoreAnimation layer wrapper that presents the spotlighted game's icon and ambient glow.
@MainActor
final class SpotlightStageLayer {
    let container = CALayer()
    let glowLayer = CALayer()
    let iconSlotLayer = CALayer()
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

        container.addSublayer(iconSlotLayer)

        iconLayer.cornerCurve = .continuous
        iconLayer.masksToBounds = true
        iconLayer.contentsGravity = .resizeAspectFill
        iconLayer.borderWidth = 2.5
        iconSlotLayer.addSublayer(iconLayer)
    }

    func layout(in bounds: CGRect, style: ScreensaverStyle, auraLayer: CAGradientLayer) {
        let scale = UIScale.factor(for: bounds.size)
        let edgeX = round(56 * scale)
        let edgeY = round(48 * scale)
        let side: CGFloat =
            switch style {
            case .iconBounce, .random:
                min(max(bounds.width * 0.22, 180 * scale), 280 * scale)
            case .attractMode, .constellation, .pixelDust, .colorAura, .starfield, .mosaicWall, .waves, .kaleidoscope,
                 .fireworks:
                min(max(bounds.width * 0.125, 148 * scale), 184 * scale)
            }
        container.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        switch style {
        case .random:
            container.position = CGPoint(x: bounds.width * 0.64, y: bounds.height * 0.52)
            auraLayer.type = .radial
            auraLayer.startPoint = CGPoint(x: 0.62, y: 0.48)
            auraLayer.endPoint = CGPoint(x: 1.15, y: 1.05)
        case .attractMode, .constellation, .pixelDust, .colorAura, .starfield, .mosaicWall, .waves, .kaleidoscope:
            container.position = CGPoint(
                x: max(bounds.width - edgeX - side * 0.5, side),
                y: edgeY + side * 0.5
            )
            auraLayer.type = .radial
            auraLayer.startPoint = CGPoint(x: 0.5, y: 0.5)
            auraLayer.endPoint = CGPoint(x: 1.15, y: 1.05)
        case .fireworks:
            container.position = CGPoint(
                x: max(bounds.width - edgeX - side * 0.5, side),
                y: edgeY + side * 0.5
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
        glowLayer.shadowRadius = round(48 * scale)
        glowLayer.shadowPath = CGPath(
            roundedRect: glowLayer.bounds,
            cornerWidth: glowLayer.cornerRadius,
            cornerHeight: glowLayer.cornerRadius,
            transform: nil
        )
        iconSlotLayer.frame = container.bounds
        iconLayer.frame = iconSlotLayer.bounds
        iconLayer.cornerRadius = side * 0.225
        iconLayer.borderWidth = max(2, round(2.5 * scale * 2) / 2)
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
