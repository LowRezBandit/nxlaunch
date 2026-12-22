import AppKit
import QuartzCore

/// Floating game icons drifting through ambient 3-color mist with twinkling stars and gentle tilt.
final class ConstellationRenderer: ScreensaverRenderer {
    private struct FloatingNode {
        let layer: CALayer
        let itemIndex: Int
    }

    let rootLayer = CALayer()
    private let nightSky = FireworksNightSky()
    private var nodes: [FloatingNode] = []
    private var mistBlobs: [CAGradientLayer] = []
    private var activeColors: (primary: NSColor, secondary: NSColor, tertiary: NSColor) = (
        Theme.nxWhite,
        Theme.nxWhite,
        Theme.nxWhite
    )

    func build(in context: ScreensaverRenderContext) {
        build(
            bounds: context.bounds,
            items: context.items,
            resolvedIcons: context.resolvedIcons,
            palette: context.palette
        )
    }

    func build(
        bounds: CGRect,
        items: [ScreensaverGameItem],
        resolvedIcons: [Int: NSImage],
        accentColor: NSColor
    ) {
        build(
            bounds: bounds,
            items: items,
            resolvedIcons: resolvedIcons,
            palette: ScreensaverPalette(primary: accentColor, secondary: nil, tertiary: nil)
        )
    }

    func build(
        bounds: CGRect,
        items: [ScreensaverGameItem],
        resolvedIcons: [Int: NSImage],
        palette: ScreensaverPalette
    ) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clear()

        let w = max(bounds.width, 1280)
        let h = max(bounds.height, 800)
        activeColors = palette.resolvedColors()

        nightSky.build(in: bounds, count: 38, minYFraction: 0.02)
        nightSky.container.zPosition = -1
        nightSky.container.opacity = 0.65
        rootLayer.addSublayer(nightSky.container)

        let mistSide = max(w, h) * 0.72
        for idx in 0 ..< 4 {
            let mist = CAGradientLayer()
            mist.type = .radial
            mist.startPoint = CGPoint(x: 0.5, y: 0.5)
            mist.endPoint = CGPoint(x: 1.0, y: 1.0)
            mist.bounds = CGRect(x: 0, y: 0, width: mistSide, height: mistSide)
            mist.locations = [0.0, 0.48, 1.0]
            mist.zPosition = idx.isMultiple(of: 2) ? 0.5 : 1.5
            mist.colors = mistColors(for: idx)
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
            fadeLayer.backgroundColor = Theme.background.cgColor
            fadeLayer.opacity = Float(depthFade)
            nodeLayer.addSublayer(fadeLayer)

            let startX = CGFloat.random(in: -size ... (w + size))
            let baseY = CGFloat.random(in: (size * 0.7) ... (h - size * 0.7))
            let bobFrequency = CGFloat.random(in: 0.25 ... 0.55)
            let tiltAmplitude = CGFloat.random(in: 0.02 ... 0.052)
            let tiltFrequency = CGFloat.random(in: 0.18 ... 0.42)
            let phase = Double.random(in: 0 ... (2 * .pi))

            nodeLayer.position = CGPoint(x: startX, y: baseY)
            Self.attachNodeAnimations(
                nodeLayer: nodeLayer,
                fadeLayer: fadeLayer,
                size: size,
                width: w,
                startX: startX,
                speed: speed,
                baseY: baseY,
                bobAmplitude: amplitude,
                bobFrequency: bobFrequency,
                tiltAmplitude: tiltAmplitude,
                tiltFrequency: tiltFrequency,
                baseDepthFade: depthFade,
                phase: phase
            )
            rootLayer.addSublayer(nodeLayer)

            nodes.append(FloatingNode(layer: nodeLayer, itemIndex: itemIndex))
        }
        attachMistAnimations(width: w, height: h)
        CATransaction.commit()
    }

    func layout(in bounds: CGRect) {
        rootLayer.frame = bounds
        nightSky.layout(in: bounds)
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

    func updatePalette(_ palette: ScreensaverPalette, item: ScreensaverGameItem?, animated: Bool) {
        activeColors = palette.resolvedColors()
        for (idx, mist) in mistBlobs.enumerated() {
            let nextColors = mistColors(for: idx)
            if animated {
                let anim = CABasicAnimation(keyPath: "colors")
                anim.fromValue = mist.colors
                anim.toValue = nextColors
                anim.duration = 1.4
                anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                mist.add(anim, forKey: "mistColors")
            }
            mist.colors = nextColors
        }
    }

    func step(frame: ScreensaverFrameContext) {
        // Night sky, floating nodes, and mist blobs are driven entirely by GPU CoreAnimation animations.
    }

    func step(now: CFTimeInterval, dt: CFTimeInterval, width: CGFloat, height: CGFloat) {
        // Floating nodes and mist blobs are driven entirely by repeating GPU CoreAnimation animations.
    }

    func clear() {
        nightSky.clear()
        for node in nodes {
            node.layer.removeFromSuperlayer()
        }
        nodes.removeAll()
        for mist in mistBlobs {
            mist.removeFromSuperlayer()
        }
        mistBlobs.removeAll()
    }

    private func mistColors(for index: Int) -> [CGColor] {
        let mistColor: NSColor
        let peakAlpha: CGFloat
        switch index {
        case 0:
            mistColor = activeColors.primary
            peakAlpha = 0.105
        case 1:
            mistColor = activeColors.secondary
            peakAlpha = 0.095
        case 2:
            mistColor = activeColors.tertiary
            peakAlpha = 0.085
        default:
            mistColor = Theme.nxWhite
            peakAlpha = 0.060
        }
        return [
            mistColor.withAlphaComponent(peakAlpha).cgColor,
            mistColor.withAlphaComponent(peakAlpha * 0.42).cgColor,
            Theme.background.withAlphaComponent(0.0).cgColor,
        ]
    }

    private static func attachNodeAnimations(
        nodeLayer: CALayer,
        fadeLayer: CALayer,
        size: CGFloat,
        width: CGFloat,
        startX: CGFloat,
        speed: CGFloat,
        baseY: CGFloat,
        bobAmplitude: CGFloat,
        bobFrequency: CGFloat,
        tiltAmplitude: CGFloat,
        tiltFrequency: CGFloat,
        baseDepthFade: CGFloat,
        phase: Double
    ) {
        let driftDistance = width + size * 2
        let drift = CABasicAnimation(keyPath: "position.x")
        drift.fromValue = -size
        drift.toValue = width + size
        drift.duration = Double(driftDistance / speed)
        drift.repeatCount = .infinity
        drift.timeOffset = Double((startX + size) / speed)
        drift.isRemovedOnCompletion = false
        nodeLayer.add(drift, forKey: "nodeDriftX")

        let ease = CAMediaTimingFunction(name: .easeInEaseOut)

        let bob = CABasicAnimation(keyPath: "position.y")
        bob.fromValue = baseY - bobAmplitude
        bob.toValue = baseY + bobAmplitude
        bob.duration = Double(.pi / bobFrequency)
        bob.autoreverses = true
        bob.repeatCount = .infinity
        bob.timingFunction = ease
        bob.timeOffset = phase
        bob.isRemovedOnCompletion = false
        nodeLayer.add(bob, forKey: "nodeBobY")

        let tilt = CABasicAnimation(keyPath: "transform.rotation.z")
        tilt.fromValue = -tiltAmplitude
        tilt.toValue = tiltAmplitude
        tilt.duration = Double(.pi / tiltFrequency)
        tilt.autoreverses = true
        tilt.repeatCount = .infinity
        tilt.timingFunction = ease
        tilt.timeOffset = phase * 0.8
        tilt.isRemovedOnCompletion = false
        nodeLayer.add(tilt, forKey: "nodeTilt")

        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = Float(baseDepthFade)
        fade.toValue = Float(min(baseDepthFade + 0.30, 0.94))
        fade.duration = Double.random(in: 4.5 ... 8.5)
        fade.autoreverses = true
        fade.repeatCount = .infinity
        fade.timingFunction = ease
        fade.timeOffset = phase
        fade.isRemovedOnCompletion = false
        fadeLayer.add(fade, forKey: "nodeMistFade")
    }

    private func attachMistAnimations(width: CGFloat, height: CGFloat) {
        let anchors: [(cx: CGFloat, cy: CGFloat, fx: CGFloat, fy: CGFloat)] = [
            (0.28, 0.65, 0.09, 0.07),
            (0.68, 0.42, 0.07, 0.10),
            (0.45, 0.30, 0.11, 0.06),
            (0.78, 0.72, 0.08, 0.09),
        ]
        let ease = CAMediaTimingFunction(name: .easeInEaseOut)
        for (idx, mist) in mistBlobs.enumerated() where anchors.indices.contains(idx) {
            let anchor = anchors[idx]
            let centerX = anchor.cx * width
            let centerY = anchor.cy * height
            let ampX = 0.16 * width
            let ampY = 0.14 * height
            mist.position = CGPoint(x: centerX, y: centerY)

            let driftX = CABasicAnimation(keyPath: "position.x")
            driftX.fromValue = centerX - ampX
            driftX.toValue = centerX + ampX
            driftX.duration = Double(.pi / anchor.fx)
            driftX.autoreverses = true
            driftX.repeatCount = .infinity
            driftX.timingFunction = ease
            driftX.timeOffset = Double(idx) * 2.5
            driftX.isRemovedOnCompletion = false
            mist.add(driftX, forKey: "mistDriftX")

            let driftY = CABasicAnimation(keyPath: "position.y")
            driftY.fromValue = centerY - ampY
            driftY.toValue = centerY + ampY
            driftY.duration = Double(.pi / anchor.fy)
            driftY.autoreverses = true
            driftY.repeatCount = .infinity
            driftY.timingFunction = ease
            driftY.timeOffset = Double(idx) * 3.1
            driftY.isRemovedOnCompletion = false
            mist.add(driftY, forKey: "mistDriftY")
        }
    }
}
