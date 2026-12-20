import AppKit
import QuartzCore

/// 3D Z-depth starfield warp of game icons.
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

    let rootLayer = CALayer()
    var showsSpotlightStage: Bool {
        false
    }

    private var nodes: [Node] = []

    func build(in context: ScreensaverRenderContext) {
        build(bounds: context.bounds, items: context.items, resolvedIcons: context.resolvedIcons)
    }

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
