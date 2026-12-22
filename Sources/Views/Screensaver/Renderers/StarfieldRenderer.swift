import AppKit
import QuartzCore

/// 3D Z-depth starfield warp of game icons with subtle drifting star dust,
/// a gently wandering vanishing point, soft near-camera fade-out, and even deck rotation.
final class StarfieldRenderer: ScreensaverRenderer {
    private struct Node {
        let layer: CALayer
        let fadeLayer: CALayer
        var itemIndex: Int
        var remaining: CFTimeInterval
    }

    let rootLayer = CALayer()

    private var nodes: [Node] = []
    private var dustStarLayers: [CALayer] = []
    private var deck: [Int] = []

    private static let spawnZ: CGFloat = 2.4

    func build(in context: ScreensaverRenderContext) {
        build(bounds: context.bounds, items: context.items, resolvedIcons: context.resolvedIcons)
    }

    func build(bounds: CGRect, items: [ScreensaverGameItem], resolvedIcons: [Int: NSImage]) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clear()

        let w = max(bounds.width, 1280)
        let h = max(bounds.height, 800)
        buildDustStars(width: w, height: h)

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
            fadeLayer.backgroundColor = Theme.background.cgColor
            starLayer.addSublayer(fadeLayer)

            let itemIndex = nextDeckIndex(itemCount: items.count)
            if itemIndex >= 0, let icon = resolvedIcons[itemIndex] {
                starLayer.contents = icon
            } else if items.isEmpty {
                starLayer.contents = NSApplication.shared.applicationIconImage
            }

            let coords = randomDirection()
            let speed = CGFloat.random(in: 0.14 ... 0.22)
            let initialZ = CGFloat(i + 1) / CGFloat(count) * 2.25 + 0.15
            let duration = Double((Self.spawnZ - 0.08) / speed)
            let timeOffset = Double((Self.spawnZ - min(max(initialZ, 0.08), Self.spawnZ)) / speed)
            rootLayer.addSublayer(starLayer)
            attachIconAnimation(
                to: starLayer,
                fadeLayer: fadeLayer,
                coords: coords,
                duration: duration,
                timeOffset: timeOffset,
                width: w,
                height: h
            )
            nodes.append(
                Node(
                    layer: starLayer,
                    fadeLayer: fadeLayer,
                    itemIndex: itemIndex,
                    remaining: max(0.05, duration - timeOffset)
                )
            )
        }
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
        let spawnZ = Self.spawnZ
        let endZ: CGFloat = 0.08
        var needsCommit = false

        for idx in nodes.indices {
            nodes[idx].remaining -= dt
            guard nodes[idx].remaining <= 0 else { continue }
            if !needsCommit {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                needsCommit = true
            }
            if !items.isEmpty {
                let nextItem = nextDeckIndex(itemCount: items.count)
                nodes[idx].itemIndex = nextItem
                nodes[idx].layer.contents = resolvedIcons[nextItem]
            }
            let coords = randomDirection()
            let speed = CGFloat.random(in: 0.14 ... 0.22)
            let duration = Double((spawnZ - endZ) / speed)
            nodes[idx].remaining = duration
            attachIconAnimation(
                to: nodes[idx].layer,
                fadeLayer: nodes[idx].fadeLayer,
                coords: coords,
                duration: duration,
                timeOffset: 0,
                width: width,
                height: height
            )
        }

        if needsCommit {
            CATransaction.commit()
        }
    }

    func clear() {
        for layer in dustStarLayers {
            layer.removeFromSuperlayer()
        }
        for star in nodes {
            star.layer.removeFromSuperlayer()
        }
        dustStarLayers.removeAll()
        nodes.removeAll()
        deck.removeAll()
    }

    private func buildDustStars(width: CGFloat, height: CGFloat) {
        let dustCount = 42
        let spawnZ = Self.spawnZ
        let endZ: CGFloat = 0.06
        let cx = width * 0.5
        let cy = height * 0.5
        let spread = min(width, height) * 0.52

        for i in 0 ..< dustCount {
            let size = CGFloat.random(in: 1.0 ... 1.9)
            let layer = CALayer()
            layer.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            layer.cornerRadius = size * 0.5
            layer.backgroundColor = NSColor(white: 0.96, alpha: 1.0).cgColor
            layer.zPosition = -1

            let coords = randomDirection(minRadius: 0.08, maxRadius: 1.15)
            let speed = CGFloat.random(in: 0.20 ... 0.38)
            let peakOpacity = Float.random(in: 0.08 ... 0.22)
            let duration = Double((spawnZ - endZ) / speed)
            let initialZ = CGFloat(i + 1) / CGFloat(dustCount) * 2.25 + 0.12
            let timeOffset = Double((spawnZ - min(max(initialZ, endZ), spawnZ)) / speed)
            let angle = atan2(coords.y, coords.x)

            let samples = 48
            var positions: [NSValue] = []
            var opacities: [NSNumber] = []
            var transforms: [NSValue] = []
            var keyTimes: [NSNumber] = []
            positions.reserveCapacity(samples + 1)
            opacities.reserveCapacity(samples + 1)
            transforms.reserveCapacity(samples + 1)
            keyTimes.reserveCapacity(samples + 1)

            for s in 0 ... samples {
                let progress = CGFloat(s) / CGFloat(samples)
                let curZ = spawnZ + (endZ - spawnZ) * progress
                let invZ = 1.0 / curZ
                let px = cx + (coords.x * invZ) * spread
                let py = cy + (coords.y * invZ) * spread
                let fadeIn = Float(min(max((spawnZ - curZ) / 0.65, 0), 1))
                let fadeOut = Float(min(max((curZ - 0.06) / 0.24, 0), 1))
                let stretch = 1.0 + max(0, (1.0 - curZ) * 1.4)
                var transform = CATransform3DMakeRotation(angle, 0, 0, 1)
                transform = CATransform3DScale(transform, stretch, 1.0, 1.0)

                keyTimes.append(NSNumber(value: Double(progress)))
                positions.append(NSValue(point: NSPoint(x: px, y: py)))
                opacities.append(NSNumber(value: peakOpacity * fadeIn * fadeOut))
                transforms.append(NSValue(caTransform3D: transform))
            }

            let posAnim = CAKeyframeAnimation(keyPath: "position")
            posAnim.calculationMode = .linear
            posAnim.values = positions
            posAnim.keyTimes = keyTimes

            let opAnim = CAKeyframeAnimation(keyPath: "opacity")
            opAnim.calculationMode = .linear
            opAnim.values = opacities
            opAnim.keyTimes = keyTimes

            let tfAnim = CAKeyframeAnimation(keyPath: "transform")
            tfAnim.calculationMode = .linear
            tfAnim.values = transforms
            tfAnim.keyTimes = keyTimes

            let group = CAAnimationGroup()
            group.timingFunction = CAMediaTimingFunction(name: .linear)
            group.animations = [posAnim, opAnim, tfAnim]
            group.duration = duration
            group.repeatCount = .infinity
            group.timeOffset = timeOffset
            group.isRemovedOnCompletion = false
            layer.add(group, forKey: "dustWarp")

            rootLayer.addSublayer(layer)
            dustStarLayers.append(layer)
        }
    }

    private func attachIconAnimation(
        to layer: CALayer,
        fadeLayer: CALayer,
        coords: CGPoint,
        duration: CFTimeInterval,
        timeOffset: CFTimeInterval,
        width: CGFloat,
        height: CGFloat
    ) {
        let spawnZ = Self.spawnZ
        let endZ: CGFloat = 0.08
        let cx = width * 0.5
        let cy = height * 0.5
        let spread = min(width, height) * 0.52
        let samples = 120

        var positions: [NSValue] = []
        var transforms: [NSValue] = []
        var opacities: [NSNumber] = []
        var zPositions: [NSNumber] = []
        var fadeOpacities: [NSNumber] = []
        var keyTimes: [NSNumber] = []
        positions.reserveCapacity(samples + 1)
        transforms.reserveCapacity(samples + 1)
        opacities.reserveCapacity(samples + 1)
        zPositions.reserveCapacity(samples + 1)
        fadeOpacities.reserveCapacity(samples + 1)
        keyTimes.reserveCapacity(samples + 1)

        for s in 0 ... samples {
            let progress = CGFloat(s) / CGFloat(samples)
            let curZ = spawnZ + (endZ - spawnZ) * progress
            let invZ = 1.0 / curZ
            let px = cx + (coords.x * invZ) * spread
            let py = cy + (coords.y * invZ) * spread
            let scale = 0.62 * invZ
            let fadeIn = Float(min(max((spawnZ - curZ) / 0.75, 0), 1))
            let nearFade = Float(min(max((curZ - 0.08) / 0.22, 0), 1))
            let fadeAlpha = Float(min(max((curZ - 0.18) / 1.45, 0), 0.90))

            keyTimes.append(NSNumber(value: Double(progress)))
            positions.append(NSValue(point: NSPoint(x: px, y: py)))
            transforms.append(NSValue(caTransform3D: CATransform3DMakeScale(scale, scale, 1)))
            opacities.append(NSNumber(value: fadeIn * nearFade))
            zPositions.append(NSNumber(value: Double(spawnZ + 0.1 - curZ)))
            fadeOpacities.append(NSNumber(value: fadeAlpha))
        }

        let posAnim = CAKeyframeAnimation(keyPath: "position")
        posAnim.calculationMode = .linear
        posAnim.values = positions
        posAnim.keyTimes = keyTimes

        let tfAnim = CAKeyframeAnimation(keyPath: "transform")
        tfAnim.calculationMode = .linear
        tfAnim.values = transforms
        tfAnim.keyTimes = keyTimes

        let opAnim = CAKeyframeAnimation(keyPath: "opacity")
        opAnim.calculationMode = .linear
        opAnim.values = opacities
        opAnim.keyTimes = keyTimes

        let zAnim = CAKeyframeAnimation(keyPath: "zPosition")
        zAnim.calculationMode = .linear
        zAnim.values = zPositions
        zAnim.keyTimes = keyTimes

        let group = CAAnimationGroup()
        group.timingFunction = CAMediaTimingFunction(name: .linear)
        group.animations = [posAnim, tfAnim, opAnim, zAnim]
        group.duration = duration
        group.timeOffset = timeOffset
        group.fillMode = .forwards
        group.isRemovedOnCompletion = false
        layer.add(group, forKey: "iconWarp")

        let fadeAnim = CAKeyframeAnimation(keyPath: "opacity")
        fadeAnim.calculationMode = .linear
        fadeAnim.timingFunction = CAMediaTimingFunction(name: .linear)
        fadeAnim.values = fadeOpacities
        fadeAnim.keyTimes = keyTimes
        fadeAnim.duration = duration
        fadeAnim.timeOffset = timeOffset
        fadeAnim.fillMode = .forwards
        fadeAnim.isRemovedOnCompletion = false
        fadeLayer.add(fadeAnim, forKey: "iconDepthFade")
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
