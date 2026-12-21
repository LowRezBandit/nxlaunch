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
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
        var age: CFTimeInterval
        let lifetime: CFTimeInterval
        let peakOpacity: Float
        let colorRole: ColorRole
        let rotationSpeed: CGFloat
        let rotationPhase: CGFloat
        let shimmers: Bool
        let shimmerPhase: Double
    }

    let rootLayer = CALayer()
    private var nodes: [MoteNode] = []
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
                if isColored {
                    moteLayer.shadowPath = CGPath(
                        roundedRect: boundsRect,
                        cornerWidth: cornerRadius,
                        cornerHeight: cornerRadius,
                        transform: nil
                    )
                }
            } else if isColored {
                moteLayer.shadowPath = CGPath(rect: boundsRect, transform: nil)
            }
            moteLayer.backgroundColor = moteColor.cgColor
            if isColored {
                moteLayer.shadowColor = moteColor.cgColor
                moteLayer.shadowOpacity = depthTier == 2 ? 0.85 : 0.55
                moteLayer.shadowRadius = depthTier == 2 ? 10 : 5
                moteLayer.shadowOffset = .zero
            }
            moteLayer.opacity = 0

            let lifetime = TimeInterval.random(in: 11 ... 18)
            let startX = CGFloat.random(in: 0 ... w)
            let startY = CGFloat.random(in: 0 ... (h * 0.75))
            moteLayer.position = CGPoint(x: startX, y: startY)
            rootLayer.addSublayer(moteLayer)

            let rotSign: CGFloat = i.isMultiple(of: 2) ? 1.0 : -1.0
            nodes.append(
                MoteNode(
                    layer: moteLayer,
                    x: startX,
                    y: startY,
                    vx: CGFloat.random(in: -8 ... 8),
                    vy: vy,
                    age: TimeInterval(i) / TimeInterval(count) * lifetime,
                    lifetime: lifetime,
                    peakOpacity: peakOpacity,
                    colorRole: role,
                    rotationSpeed: rotSign * CGFloat.random(in: 0.12 ... 0.32),
                    rotationPhase: CGFloat.random(in: 0 ... (.pi * 2)),
                    shimmers: Int.random(in: 0 ..< 10) < 3,
                    shimmerPhase: Double.random(in: 0 ... (.pi * 2))
                )
            )
        }
        step(dt: 0, width: w, height: h)
        CATransaction.commit()
    }

    func updatePalette(_ palette: ScreensaverPalette, item: ScreensaverGameItem?, animated: Bool) {
        activeColors = palette.resolvedColors()

        for node in nodes where node.colorRole != .neutral {
            let targetCG = resolvedColor(for: node.colorRole).cgColor
            if animated {
                let bgAnim = CABasicAnimation(keyPath: "backgroundColor")
                bgAnim.fromValue = node.layer.backgroundColor
                bgAnim.toValue = targetCG
                bgAnim.duration = 1.6
                bgAnim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                node.layer.add(bgAnim, forKey: "moteBgColor")

                let shadowAnim = CABasicAnimation(keyPath: "shadowColor")
                shadowAnim.fromValue = node.layer.shadowColor
                shadowAnim.toValue = targetCG
                shadowAnim.duration = 1.6
                shadowAnim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                node.layer.add(shadowAnim, forKey: "moteShadowColor")
            }

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            node.layer.backgroundColor = targetCG
            node.layer.shadowColor = targetCG
            CATransaction.commit()
        }
    }

    func step(frame: ScreensaverFrameContext) {
        step(dt: frame.dt, width: frame.width, height: frame.height)
    }

    func step(dt: CFTimeInterval, width: CGFloat, height: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for idx in nodes.indices {
            nodes[idx].age += dt
            if nodes[idx].age >= nodes[idx].lifetime {
                nodes[idx].age = 0
                nodes[idx].x = CGFloat.random(in: 0 ... width)
                nodes[idx].y = CGFloat.random(in: 0 ... (height * 0.75))
                let role = nodes[idx].colorRole
                if role != .neutral {
                    let color = resolvedColor(for: role).cgColor
                    nodes[idx].layer.backgroundColor = color
                    nodes[idx].layer.shadowColor = color
                }
            }

            nodes[idx].x += nodes[idx].vx * dt
            nodes[idx].y += nodes[idx].vy * dt

            let t = nodes[idx].age / nodes[idx].lifetime
            let fadeIn = min(t / 0.14, 1.0)
            let fadeOut = max(min((1.0 - t) / 0.22, 1.0), 0.0)
            let shimmer: Float = if nodes[idx].shimmers {
                Float(0.68 + 0.32 * (0.5 + 0.5 * sin(nodes[idx].age * 2.8 + nodes[idx].shimmerPhase)))
            } else {
                1.0
            }
            let opacity = nodes[idx].peakOpacity * Float(fadeIn * fadeOut) * shimmer
            let angle = CGFloat(nodes[idx].age) * nodes[idx].rotationSpeed + nodes[idx].rotationPhase

            nodes[idx].layer.position = CGPoint(x: nodes[idx].x, y: nodes[idx].y)
            nodes[idx].layer.transform = CATransform3DMakeRotation(angle, 0, 0, 1)
            nodes[idx].layer.opacity = opacity
        }
        CATransaction.commit()
    }

    func clear() {
        for mote in nodes {
            mote.layer.removeFromSuperlayer()
        }
        nodes.removeAll()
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
