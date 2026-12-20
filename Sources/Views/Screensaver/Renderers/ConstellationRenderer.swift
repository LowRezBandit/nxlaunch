import AppKit
import QuartzCore

/// Floating game icons drifting through ambient mist.
final class ConstellationRenderer: ScreensaverRenderer {
    private struct FloatingNode {
        let layer: CALayer
        let fadeLayer: CALayer
        let itemIndex: Int
        var x: CGFloat
        var y: CGFloat
        let size: CGFloat
        let speedX: CGFloat
        let baseY: CGFloat
        let bobAmplitude: CGFloat
        let bobFrequency: CGFloat
        let phase: CGFloat
        let baseDepthFade: CGFloat
    }

    let rootLayer = CALayer()
    private var nodes: [FloatingNode] = []
    private var mistBlobs: [CAGradientLayer] = []

    func build(in context: ScreensaverRenderContext) {
        build(
            bounds: context.bounds,
            items: context.items,
            resolvedIcons: context.resolvedIcons,
            accentColor: context.palette.primary
        )
    }

    func build(
        bounds: CGRect,
        items: [ScreensaverGameItem],
        resolvedIcons: [Int: NSImage],
        accentColor: NSColor
    ) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clear()

        let w = max(bounds.width, 1280)
        let h = max(bounds.height, 800)

        let mistSide = max(w, h) * 0.72
        for idx in 0 ..< 4 {
            let mist = CAGradientLayer()
            mist.type = .radial
            mist.startPoint = CGPoint(x: 0.5, y: 0.5)
            mist.endPoint = CGPoint(x: 1.0, y: 1.0)
            mist.bounds = CGRect(x: 0, y: 0, width: mistSide, height: mistSide)
            mist.locations = [0.0, 0.48, 1.0]
            mist.zPosition = idx.isMultiple(of: 2) ? 0.5 : 1.5
            let mistColor = idx.isMultiple(of: 2) ? Theme.nxWhite : accentColor
            let peakAlpha: CGFloat = idx.isMultiple(of: 2) ? 0.065 : 0.105
            mist.colors = [
                mistColor.withAlphaComponent(peakAlpha).cgColor,
                mistColor.withAlphaComponent(peakAlpha * 0.42).cgColor,
                Theme.background.withAlphaComponent(0.0).cgColor,
            ]
            rootLayer.addSublayer(mist)
            mistBlobs.append(mist)
        }

        let totalNodes = items.isEmpty ? 6 : min(max(items.count, 10), 22)
        for i in 0 ..< totalNodes {
            let depthRoll = i % 3
            let size: CGFloat
            let speed: CGFloat
            let depthFade: CGFloat
            let amplitude: CGFloat

            switch depthRoll {
            case 0:
                size = CGFloat.random(in: 54 ... 72)
                speed = CGFloat.random(in: 10 ... 16)
                depthFade = 0.86
                amplitude = CGFloat.random(in: 6 ... 12)
            case 1:
                size = CGFloat.random(in: 82 ... 108)
                speed = CGFloat.random(in: 18 ... 26)
                depthFade = 0.66
                amplitude = CGFloat.random(in: 10 ... 18)
            default:
                size = CGFloat.random(in: 118 ... 146)
                speed = CGFloat.random(in: 28 ... 38)
                depthFade = 0.42
                amplitude = CGFloat.random(in: 14 ... 24)
            }

            let nodeLayer = CALayer()
            nodeLayer.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            nodeLayer.cornerRadius = size * 0.225
            nodeLayer.cornerCurve = .continuous
            nodeLayer.masksToBounds = true
            nodeLayer.contentsGravity = .resizeAspectFill
            nodeLayer.opacity = 1.0
            nodeLayer.zPosition = CGFloat(depthRoll)
            nodeLayer.backgroundColor = Theme.surface.cgColor

            let itemIndex = items.isEmpty ? -1 : (i % items.count)
            if itemIndex >= 0, let icon = resolvedIcons[itemIndex] {
                nodeLayer.contents = icon
            } else if items.isEmpty {
                nodeLayer.contents = NSApplication.shared.applicationIconImage
            }

            let fadeLayer = CALayer()
            fadeLayer.frame = nodeLayer.bounds
            fadeLayer.backgroundColor = Theme.background.withAlphaComponent(depthFade).cgColor
            nodeLayer.addSublayer(fadeLayer)

            let startX = CGFloat.random(in: -size ... (w + size))
            let baseY = CGFloat.random(in: (size * 0.7) ... (h - size * 0.7))
            nodeLayer.position = CGPoint(x: startX, y: baseY)
            rootLayer.addSublayer(nodeLayer)

            nodes.append(
                FloatingNode(
                    layer: nodeLayer,
                    fadeLayer: fadeLayer,
                    itemIndex: itemIndex,
                    x: startX,
                    y: baseY,
                    size: size,
                    speedX: speed,
                    baseY: baseY,
                    bobAmplitude: amplitude,
                    bobFrequency: CGFloat.random(in: 0.25 ... 0.55),
                    phase: CGFloat.random(in: 0 ... (2 * .pi)),
                    baseDepthFade: depthFade
                )
            )
        }
        stepMist(now: CACurrentMediaTime(), width: w, height: h)
        CATransaction.commit()
    }

    func updateIcon(index: Int, image: NSImage) {
        let fade = CATransition()
        fade.type = .fade
        fade.duration = 0.25
        for node in nodes where node.itemIndex == index {
            node.layer.add(fade, forKey: "iconFade")
            node.layer.contents = image
        }
    }

    func step(frame: ScreensaverFrameContext) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        step(now: frame.now, dt: frame.dt, width: frame.width, height: frame.height)
        let breathe = 1.0 + 0.018 * sin(CGFloat(frame.now) * 0.9)
        frame.spotlightStage.container.setAffineTransform(CGAffineTransform(scaleX: breathe, y: breathe))
        CATransaction.commit()
    }

    func step(now: CFTimeInterval, dt: CFTimeInterval, width: CGFloat, height: CGFloat) {
        let t = CGFloat(now)
        for idx in nodes.indices {
            nodes[idx].x += nodes[idx].speedX * dt
            if nodes[idx].x > width + nodes[idx].size {
                nodes[idx].x = -nodes[idx].size
            }
            let bob = sin(t * nodes[idx].bobFrequency + nodes[idx].phase) * nodes[idx].bobAmplitude
            nodes[idx].y = nodes[idx].baseY + bob
            nodes[idx].layer.position = CGPoint(x: nodes[idx].x, y: nodes[idx].y)

            let cloudWave =
                0.5 + 0.5 * sin(nodes[idx].x * 0.0028 + t * 0.22 + nodes[idx].phase * 0.4)
                    * cos(nodes[idx].y * 0.0034 - t * 0.16)
            let mistFade = min(nodes[idx].baseDepthFade + cloudWave * 0.32, 0.94)
            nodes[idx].fadeLayer.backgroundColor = Theme.background.withAlphaComponent(mistFade).cgColor
        }
        stepMist(now: now, width: width, height: height)
    }

    func clear() {
        for node in nodes {
            node.layer.removeFromSuperlayer()
        }
        nodes.removeAll()
        for mist in mistBlobs {
            mist.removeFromSuperlayer()
        }
        mistBlobs.removeAll()
    }

    private func stepMist(now: CFTimeInterval, width: CGFloat, height: CGFloat) {
        let anchors: [(cx: CGFloat, cy: CGFloat, fx: CGFloat, fy: CGFloat)] = [
            (0.28, 0.65, 0.09, 0.07),
            (0.68, 0.42, 0.07, 0.10),
            (0.45, 0.30, 0.11, 0.06),
            (0.78, 0.72, 0.08, 0.09),
        ]
        let t = CGFloat(now)
        for (idx, mist) in mistBlobs.enumerated() where anchors.indices.contains(idx) {
            let a = anchors[idx]
            let x = (a.cx + sin(t * a.fx + CGFloat(idx) * 1.5) * 0.16) * width
            let y = (a.cy + cos(t * a.fy + CGFloat(idx) * 2.1) * 0.14) * height
            mist.position = CGPoint(x: x, y: y)
        }
    }
}
