import AppKit
import QuartzCore

/// Ambient rising pixel/squircle dust motes tinted by the spotlighted game's 3-color icon palette.
final class PixelDustRenderer: ScreensaverRenderer {
    private enum ColorRole {
        case neutral
        case primary
        case secondary
        case tertiary
    }

    private struct MoteNode {
        let layer: CALayer
        let glowLayer: CALayer?
        let colorRole: ColorRole
    }

    let rootLayer = CALayer()
    private var nodes: [MoteNode] = []
    private let glowCache = FireworksGlowCache(softHalo: true)
    private var activeColors: (primary: NSColor, secondary: NSColor, tertiary: NSColor) = (
        Theme.nxWhite,
        Theme.nxWhite,
        Theme.nxWhite
    )

    func build(in context: ScreensaverRenderContext) {
        build(bounds: context.bounds, palette: context.palette)
    }

    func build(bounds: CGRect, palette: ScreensaverPalette) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clear()

        activeColors = palette.resolvedColors()
        glowCache.rebuild(
            primary: activeColors.primary,
            secondary: activeColors.secondary,
            tertiary: activeColors.tertiary,
            white: Theme.nxWhite
        )

        let w = max(bounds.width, 1280)
        let h = max(bounds.height, 800)
        let count = 128

        for i in 0 ..< count {
            let depthTier = i % 3
            let isSquircle = (i / 3).isMultiple(of: 2)
            let role = colorRole(for: i)
            let isColored = role != .neutral

            let size: CGFloat
            let vy: CGFloat
            let peakOpacity: Float
            switch depthTier {
            case 0:
                size = CGFloat.random(in: 2.5 ... 4.5)
                vy = CGFloat.random(in: 14 ... 24)
                peakOpacity = isColored ? 0.48 : 0.24
            case 1:
                size = CGFloat.random(in: 5 ... 8)
                vy = CGFloat.random(in: 26 ... 38)
                peakOpacity = isColored ? 0.72 : 0.36
            default:
                size = CGFloat.random(in: 8 ... 13)
                vy = CGFloat.random(in: 38 ... 56)
                peakOpacity = isColored ? 0.90 : 0.45
            }

            let moteColor = resolvedColor(for: role)

            let moteLayer = CALayer()
            let boundsRect = CGRect(x: 0, y: 0, width: size, height: size)
            moteLayer.bounds = boundsRect
            if isSquircle {
                let cornerRadius = size * 0.225
                moteLayer.cornerRadius = cornerRadius
                moteLayer.cornerCurve = .continuous
            }
            moteLayer.backgroundColor = moteColor.cgColor

            let glowLayer: CALayer?
            if isColored {
                let haloPadding: CGFloat = depthTier == 2 ? 12 : 6
                let haloSize = size + haloPadding * 2
                let halo = CALayer()
                halo.frame = CGRect(x: -haloPadding, y: -haloPadding, width: haloSize, height: haloSize)
                halo.contents = glowCache.sprite(for: moteColor)
                halo.opacity = depthTier == 2 ? 0.85 : 0.55
                halo.zPosition = -1
                moteLayer.addSublayer(halo)
                glowLayer = halo
            } else {
                glowLayer = nil
            }
            moteLayer.opacity = 0

            let lifetime = TimeInterval.random(in: 11 ... 18)
            let startX = CGFloat.random(in: 0 ... w)
            let startY = CGFloat.random(in: 0 ... (h * 0.75))
            let vx = CGFloat.random(in: -8 ... 8)
            let initialAge = TimeInterval(i) / TimeInterval(count) * lifetime
            let rotSign: CGFloat = i.isMultiple(of: 2) ? 1.0 : -1.0
            let rotationSpeed = rotSign * CGFloat.random(in: 0.12 ... 0.32)
            let rotationPhase = CGFloat.random(in: 0 ... (.pi * 2))
            let shimmers = Int.random(in: 0 ..< 10) < 3
            let shimmerPhase = Double.random(in: 0 ... (.pi * 2))

            moteLayer.position = CGPoint(x: startX, y: startY)
            Self.attachMotionAnimation(
                to: moteLayer,
                start: CGPoint(x: startX, y: startY),
                velocity: CGVector(dx: vx, dy: vy),
                lifetime: lifetime,
                initialAge: initialAge,
                peakOpacity: peakOpacity,
                rotationPhase: rotationPhase,
                rotationSpeed: rotationSpeed,
                shimmers: shimmers,
                shimmerPhase: shimmerPhase
            )
            rootLayer.addSublayer(moteLayer)

            nodes.append(
                MoteNode(
                    layer: moteLayer,
                    glowLayer: glowLayer,
                    colorRole: role
                )
            )
        }
        CATransaction.commit()
    }

    func updatePalette(_ palette: ScreensaverPalette, item: ScreensaverGameItem?, animated: Bool) {
        activeColors = palette.resolvedColors()
        glowCache.rebuild(
            primary: activeColors.primary,
            secondary: activeColors.secondary,
            tertiary: activeColors.tertiary,
            white: Theme.nxWhite
        )

        for node in nodes where node.colorRole != .neutral {
            let color = resolvedColor(for: node.colorRole)
            let targetCG = color.cgColor
            let targetGlow = glowCache.sprite(for: color)
            if animated {
                let bgAnim = CABasicAnimation(keyPath: "backgroundColor")
                bgAnim.fromValue = node.layer.backgroundColor
                bgAnim.toValue = targetCG
                bgAnim.duration = 1.6
                bgAnim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                node.layer.add(bgAnim, forKey: "moteBgColor")

                if let glowLayer = node.glowLayer, let targetGlow {
                    let glowAnim = CABasicAnimation(keyPath: "contents")
                    glowAnim.fromValue = glowLayer.contents
                    glowAnim.toValue = targetGlow
                    glowAnim.duration = 1.6
                    glowAnim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                    glowLayer.add(glowAnim, forKey: "moteGlowContents")
                }
            }

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            node.layer.backgroundColor = targetCG
            node.glowLayer?.contents = targetGlow
            CATransaction.commit()
        }
    }

    func step(frame: ScreensaverFrameContext) {
        step(dt: frame.dt, width: frame.width, height: frame.height)
    }

    func step(dt: CFTimeInterval, width: CGFloat, height: CGFloat) {
        // Motion, rotation, and opacity are driven entirely by repeating GPU CAAnimationGroups.
    }

    private static func attachMotionAnimation(
        to layer: CALayer,
        start: CGPoint,
        velocity: CGVector,
        lifetime: CFTimeInterval,
        initialAge: CFTimeInterval,
        peakOpacity: Float,
        rotationPhase: CGFloat,
        rotationSpeed: CGFloat,
        shimmers: Bool,
        shimmerPhase: Double
    ) {
        let end = CGPoint(
            x: start.x + velocity.dx * CGFloat(lifetime),
            y: start.y + velocity.dy * CGFloat(lifetime)
        )
        let position = CABasicAnimation(keyPath: "position")
        position.fromValue = start
        position.toValue = end

        let rotation = CABasicAnimation(keyPath: "transform.rotation.z")
        rotation.fromValue = rotationPhase
        rotation.toValue = rotationPhase + rotationSpeed * CGFloat(lifetime)

        let opacity = CAKeyframeAnimation(keyPath: "opacity")
        if shimmers {
            let steps = 12
            var keyTimes: [NSNumber] = []
            var values: [Float] = []
            keyTimes.reserveCapacity(steps + 1)
            values.reserveCapacity(steps + 1)
            for step in 0 ... steps {
                let t = Double(step) / Double(steps)
                let fadeIn = min(t / 0.14, 1.0)
                let fadeOut = max(min((1.0 - t) / 0.22, 1.0), 0.0)
                let shimmer = Float(0.68 + 0.32 * (0.5 + 0.5 * sin(t * lifetime * 2.8 + shimmerPhase)))
                keyTimes.append(NSNumber(value: t))
                values.append(peakOpacity * Float(fadeIn * fadeOut) * shimmer)
            }
            opacity.keyTimes = keyTimes
            opacity.values = values
        } else {
            opacity.keyTimes = [0.0, 0.14, 0.78, 1.0]
            opacity.values = [0.0, peakOpacity, peakOpacity, 0.0]
        }

        let group = CAAnimationGroup()
        group.animations = [position, rotation, opacity]
        group.duration = lifetime
        group.repeatCount = .infinity
        group.timeOffset = initialAge
        group.isRemovedOnCompletion = false
        layer.add(group, forKey: "moteMotion")
    }

    func clear() {
        for mote in nodes {
            mote.layer.removeFromSuperlayer()
        }
        nodes.removeAll()
        glowCache.clear()
    }

    private func colorRole(for index: Int) -> ColorRole {
        if index.isMultiple(of: 3) {
            return .neutral
        }
        switch (index / 3) % 5 {
        case 0, 1:
            return .primary
        case 2, 3:
            return .secondary
        default:
            return .tertiary
        }
    }

    private func resolvedColor(for role: ColorRole) -> NSColor {
        switch role {
        case .neutral:
            Theme.nxWhite
        case .primary:
            activeColors.primary
        case .secondary:
            activeColors.secondary
        case .tertiary:
            activeColors.tertiary
        }
    }
}
