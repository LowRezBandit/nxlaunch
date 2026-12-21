import AppKit
import QuartzCore

/// 3D Z-depth starfield warp of game icons with subtle drifting star dust,
/// a gently wandering vanishing point, soft near-camera fade-out, and even deck rotation.
final class StarfieldRenderer: ScreensaverRenderer {
    private struct Node {
        let layer: CALayer
        let fadeLayer: CALayer
        var itemIndex: Int
        var x: CGFloat
        var y: CGFloat
        var z: CGFloat
        let speed: CGFloat
    }

    private struct DustStar {
        let layer: CALayer
        var x: CGFloat
        var y: CGFloat
        var z: CGFloat
        let speed: CGFloat
        let peakOpacity: Float
    }

    let rootLayer = CALayer()
    var showsSpotlightStage: Bool {
        false
    }

    private var nodes: [Node] = []
    private var dustStars: [DustStar] = []
    private var deck: [Int] = []

    private static let spawnZ: CGFloat = 2.4

    func build(in context: ScreensaverRenderContext) {
        build(bounds: context.bounds, items: context.items, resolvedIcons: context.resolvedIcons)
    }

    func build(bounds: CGRect, items: [ScreensaverGameItem], resolvedIcons: [Int: NSImage]) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clear()

        buildDustStars()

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

            let itemIndex = nextDeckIndex(itemCount: items.count)
            if itemIndex >= 0, let icon = resolvedIcons[itemIndex] {
                starLayer.contents = icon
            } else if items.isEmpty {
                starLayer.contents = NSApplication.shared.applicationIconImage
            }

            let coords = randomDirection()
            let initialZ = CGFloat(i + 1) / CGFloat(count) * 2.25 + 0.15
            rootLayer.addSublayer(starLayer)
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

    func step(frame: ScreensaverFrameContext) {
        step(
            dt: frame.dt,
            width: frame.width,
            height: frame.height,
            items: frame.items,
            resolvedIcons: frame.resolvedIcons
        )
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

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        stepDustStars(dt: dt, cx: cx, cy: cy, width: width, height: height, spread: spread)
        stepIconNodes(
            dt: dt,
            cx: cx,
            cy: cy,
            width: width,
            height: height,
            spread: spread,
            items: items,
            resolvedIcons: resolvedIcons
        )

        CATransaction.commit()
    }

    func clear() {
        for dust in dustStars {
            dust.layer.removeFromSuperlayer()
        }
        for star in nodes {
            star.layer.removeFromSuperlayer()
        }
        dustStars.removeAll()
        nodes.removeAll()
        deck.removeAll()
    }

    private func buildDustStars() {
        let dustCount = 42
        for i in 0 ..< dustCount {
            let size = CGFloat.random(in: 1.0 ... 1.9)
            let layer = CALayer()
            layer.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            layer.cornerRadius = size * 0.5
            layer.backgroundColor = NSColor(white: 0.96, alpha: 1.0).cgColor
            layer.zPosition = -1
            let coords = randomDirection(minRadius: 0.08, maxRadius: 1.15)
            let initialZ = CGFloat(i + 1) / CGFloat(dustCount) * 2.25 + 0.12
            rootLayer.addSublayer(layer)
            dustStars.append(
                DustStar(
                    layer: layer,
                    x: coords.x,
                    y: coords.y,
                    z: initialZ,
                    speed: CGFloat.random(in: 0.20 ... 0.38),
                    peakOpacity: Float.random(in: 0.08 ... 0.22)
                )
            )
        }
    }

    private func stepDustStars(
        dt: CFTimeInterval,
        cx: CGFloat,
        cy: CGFloat,
        width: CGFloat,
        height: CGFloat,
        spread: CGFloat
    ) {
        let spawnZ = Self.spawnZ
        for idx in dustStars.indices {
            dustStars[idx].z -= dustStars[idx].speed * dt
            let z = dustStars[idx].z
            let px = cx + (dustStars[idx].x / max(z, 0.01)) * spread
            let py = cy + (dustStars[idx].y / max(z, 0.01)) * spread

            if z <= 0.06 || px < -16 || px > width + 16 || py < -16 || py > height + 16 {
                let coords = randomDirection(minRadius: 0.08, maxRadius: 1.15)
                dustStars[idx].x = coords.x
                dustStars[idx].y = coords.y
                dustStars[idx].z = spawnZ
            }

            let curZ = dustStars[idx].z
            let curPx = cx + (dustStars[idx].x / curZ) * spread
            let curPy = cy + (dustStars[idx].y / curZ) * spread
            let fadeIn = Float(min(max((spawnZ - curZ) / 0.65, 0), 1))
            let fadeOut = Float(min(max((curZ - 0.06) / 0.24, 0), 1))
            let stretch = 1.0 + max(0, (1.0 - curZ) * 1.4)
            let angle = atan2(dustStars[idx].y, dustStars[idx].x)

            var transform = CATransform3DMakeRotation(angle, 0, 0, 1)
            transform = CATransform3DScale(transform, stretch, 1.0, 1.0)

            dustStars[idx].layer.position = CGPoint(x: curPx, y: curPy)
            dustStars[idx].layer.opacity = dustStars[idx].peakOpacity * fadeIn * fadeOut
            dustStars[idx].layer.transform = transform
        }
    }

    private func stepIconNodes(
        dt: CFTimeInterval,
        cx: CGFloat,
        cy: CGFloat,
        width: CGFloat,
        height: CGFloat,
        spread: CGFloat,
        items: [ScreensaverGameItem],
        resolvedIcons: [Int: NSImage]
    ) {
        let spawnZ = Self.spawnZ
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
                    let nextItem = nextDeckIndex(itemCount: items.count)
                    nodes[idx].itemIndex = nextItem
                    nodes[idx].layer.contents = resolvedIcons[nextItem]
                }
            }

            let curZ = nodes[idx].z
            let curPx = cx + (nodes[idx].x / curZ) * spread
            let curPy = cy + (nodes[idx].y / curZ) * spread
            let curScale = 0.62 / curZ
            let fadeInOpacity = Float(min(max((spawnZ - curZ) / 0.75, 0), 1))
            let nearFadeOpacity = Float(min(max((curZ - 0.08) / 0.22, 0), 1))
            let fadeAlpha = min(max((curZ - 0.18) / 1.45, 0), 0.90)

            nodes[idx].layer.position = CGPoint(x: curPx, y: curPy)
            nodes[idx].layer.setAffineTransform(CGAffineTransform(scaleX: curScale, y: curScale))
            nodes[idx].layer.opacity = fadeInOpacity * nearFadeOpacity
            nodes[idx].layer.zPosition = CGFloat(spawnZ + 0.1 - curZ)
            nodes[idx].fadeLayer.backgroundColor = Theme.background.withAlphaComponent(fadeAlpha).cgColor
        }
    }

    private func nextDeckIndex(itemCount: Int) -> Int {
        guard itemCount > 0 else { return -1 }
        if deck.isEmpty {
            deck = Array(0 ..< itemCount).shuffled()
        }
        let next = deck.removeLast()
        return next < itemCount ? next : 0
    }

    private func randomDirection(minRadius: CGFloat = 0.14, maxRadius: CGFloat = 0.95) -> CGPoint {
        let angle = CGFloat.random(in: 0 ..< (2 * .pi))
        let radius = CGFloat.random(in: minRadius ... maxRadius)
        return CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
    }
}
