import AppKit
import QuartzCore

final class StarfieldRenderer {
    private struct Node {
        let layer: CALayer
        let fadeLayer: CALayer
        var itemIndex: Int
        var x: CGFloat
        var y: CGFloat
        var z: CGFloat
        let speed: CGFloat
    }

    let layer = CALayer()
    private var nodes: [Node] = []

    func build(bounds: CGRect, items: [ScreensaverGameItem], resolvedIcons: [Int: NSImage]) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clear()

        let count = 26
        let baseSide: CGFloat = 88
        for i in 0 ..< count {
            let starLayer = CALayer()
            starLayer.bounds = CGRect(x: 0, y: 0, width: baseSide, height: baseSide)
            starLayer.cornerRadius = baseSide * 0.225
            starLayer.cornerCurve = .continuous
            starLayer.masksToBounds = true
            starLayer.contentsGravity = .resizeAspectFill
            starLayer.backgroundColor = Theme.surface.cgColor

            let fadeLayer = CALayer()
            fadeLayer.frame = starLayer.bounds
            starLayer.addSublayer(fadeLayer)

            let itemIndex = items.isEmpty ? -1 : Int.random(in: 0 ..< items.count)
            if itemIndex >= 0, let icon = resolvedIcons[itemIndex] {
                starLayer.contents = icon
            } else if items.isEmpty {
                starLayer.contents = NSApp.applicationIconImage
            }

            let coords = randomDirection()
            let initialZ = CGFloat(i + 1) / CGFloat(count) * 2.25 + 0.15
            layer.addSublayer(starLayer)
            nodes.append(
                Node(
                    layer: starLayer,
                    fadeLayer: fadeLayer,
                    itemIndex: itemIndex,
                    x: coords.x,
                    y: coords.y,
                    z: initialZ,
                    speed: CGFloat.random(in: 0.14 ... 0.22)
                )
            )
        }
        step(
            dt: 0,
            width: max(bounds.width, 1280),
            height: max(bounds.height, 800),
            items: items,
            resolvedIcons: resolvedIcons
        )
        CATransaction.commit()
    }

    func updateIcon(index: Int, image: NSImage) {
        let fade = CATransition()
        fade.type = .fade
        fade.duration = 0.25
        for star in nodes where star.itemIndex == index {
            star.layer.add(fade, forKey: "iconFade")
            star.layer.contents = image
        }
    }

    func step(
        dt: CFTimeInterval,
        width: CGFloat,
        height: CGFloat,
        items: [ScreensaverGameItem],
        resolvedIcons: [Int: NSImage]
    ) {
        let cx = width * 0.5
        let cy = height * 0.5
        let spread = min(width, height) * 0.52
        let spawnZ: CGFloat = 2.4

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for idx in nodes.indices {
            nodes[idx].z -= nodes[idx].speed * dt
            let z = nodes[idx].z
            let px = cx + (nodes[idx].x / max(z, 0.01)) * spread
            let py = cy + (nodes[idx].y / max(z, 0.01)) * spread
            let scale = 0.62 / max(z, 0.05)
            let half = (nodes[idx].layer.bounds.width * scale) * 0.5

            if z <= 0.05 || px < -half || px > width + half || py < -half || py > height + half {
                let coords = randomDirection()
                nodes[idx].x = coords.x
                nodes[idx].y = coords.y
                nodes[idx].z = spawnZ
                if !items.isEmpty {
                    let nextItem = Int.random(in: 0 ..< items.count)
                    nodes[idx].itemIndex = nextItem
                    nodes[idx].layer.contents = resolvedIcons[nextItem]
                }
            }

            let curZ = nodes[idx].z
            let curPx = cx + (nodes[idx].x / curZ) * spread
            let curPy = cy + (nodes[idx].y / curZ) * spread
            let curScale = 0.62 / curZ
            let fadeInOpacity = Float(min(max((spawnZ - curZ) / 0.75, 0), 1))
            let fadeAlpha = min(max((curZ - 0.18) / 1.45, 0), 0.90)

            nodes[idx].layer.position = CGPoint(x: curPx, y: curPy)
            nodes[idx].layer.setAffineTransform(CGAffineTransform(scaleX: curScale, y: curScale))
            nodes[idx].layer.opacity = fadeInOpacity
            nodes[idx].layer.zPosition = CGFloat(spawnZ + 0.1 - curZ)
            nodes[idx].fadeLayer.backgroundColor = Theme.background.withAlphaComponent(fadeAlpha).cgColor
        }
        CATransaction.commit()
    }

    func clear() {
        for star in nodes {
            star.layer.removeFromSuperlayer()
        }
        nodes.removeAll()
    }

    private func randomDirection() -> CGPoint {
        let angle = CGFloat.random(in: 0 ..< (2 * .pi))
        let radius = CGFloat.random(in: 0.14 ... 0.95)
        return CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
    }
}

final class PixelDustRenderer {
    private struct MoteNode {
        let layer: CALayer
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
        var age: CFTimeInterval
        let lifetime: CFTimeInterval
        let peakOpacity: Float
        let isAccent: Bool
    }

    let layer = CALayer()
    private var nodes: [MoteNode] = []

    func build(bounds: CGRect, accentColor: NSColor) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clear()

        let w = max(bounds.width, 1280)
        let h = max(bounds.height, 800)
        let count = 128

        for i in 0 ..< count {
            let depthTier = i % 3
            let isAccent = !i.isMultiple(of: 3)
            let isSquircle = (i / 3).isMultiple(of: 2)
            let isWarmHighlight = isAccent && i.isMultiple(of: 5)

            let size: CGFloat
            let vy: CGFloat
            let peakOpacity: Float
            switch depthTier {
            case 0:
                size = CGFloat.random(in: 2.5 ... 4.5)
                vy = CGFloat.random(in: 14 ... 24)
                peakOpacity = isAccent ? 0.48 : 0.24
            case 1:
                size = CGFloat.random(in: 5 ... 8)
                vy = CGFloat.random(in: 26 ... 38)
                peakOpacity = isAccent ? 0.72 : 0.36
            default:
                size = CGFloat.random(in: 8 ... 13)
                vy = CGFloat.random(in: 38 ... 56)
                peakOpacity = isAccent ? 0.90 : 0.45
            }

            let moteColor: NSColor =
                if isWarmHighlight {
                    Theme.cream
                } else if isAccent {
                    accentColor
                } else {
                    Theme.nxWhite
                }

            let moteLayer = CALayer()
            moteLayer.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            if isSquircle {
                moteLayer.cornerRadius = size * 0.225
                moteLayer.cornerCurve = .continuous
            }
            moteLayer.backgroundColor = moteColor.cgColor
            if isAccent {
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
            layer.addSublayer(moteLayer)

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
                    isAccent: isAccent
                )
            )
        }
        step(dt: 0, width: w, height: h, accentColor: accentColor)
        CATransaction.commit()
    }

    func step(dt: CFTimeInterval, width: CGFloat, height: CGFloat, accentColor: NSColor) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for idx in nodes.indices {
            nodes[idx].age += dt
            if nodes[idx].age >= nodes[idx].lifetime {
                nodes[idx].age = 0
                nodes[idx].x = CGFloat.random(in: 0 ... width)
                nodes[idx].y = CGFloat.random(in: 0 ... (height * 0.75))
                if nodes[idx].isAccent {
                    let color = idx.isMultiple(of: 5) ? Theme.cream : accentColor
                    nodes[idx].layer.backgroundColor = color.cgColor
                    nodes[idx].layer.shadowColor = color.cgColor
                }
            }

            nodes[idx].x += nodes[idx].vx * dt
            nodes[idx].y += nodes[idx].vy * dt

            let t = nodes[idx].age / nodes[idx].lifetime
            let fadeIn = min(t / 0.14, 1.0)
            let fadeOut = max(min((1.0 - t) / 0.22, 1.0), 0.0)
            let opacity = nodes[idx].peakOpacity * Float(fadeIn * fadeOut)

            nodes[idx].layer.position = CGPoint(x: nodes[idx].x, y: nodes[idx].y)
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
}
