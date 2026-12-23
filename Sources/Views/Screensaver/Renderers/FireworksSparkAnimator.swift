import AppKit
import QuartzCore

enum FireworksShellSize: CaseIterable {
    case small
    case medium
    case grand

    var speedScale: CGFloat {
        switch self {
        case .small: 0.58
        case .medium: 1.08
        case .grand: 1.72
        }
    }

    var sparkRange: ClosedRange<Int> {
        switch self {
        case .small: 34 ... 46
        case .medium: 58 ... 76
        case .grand: 88 ... 116
        }
    }

    var sparkSizeRange: ClosedRange<CGFloat> {
        switch self {
        case .small: 2.6 ... 4.2
        case .medium: 3.4 ... 5.6
        case .grand: 4.2 ... 7.0
        }
    }

    var flashSize: CGFloat? {
        switch self {
        case .small: nil
        case .medium: 28
        case .grand: 46
        }
    }
}

/// Builds pre-sampled GPU `CAAnimationGroup` arcs for firework sparks and burst flashes
/// so `FireworksRenderer` avoids mutating `position`, `opacity`, and `transform` every frame.
enum FireworksSparkAnimator {
    struct SparkParameters {
        let origin: CGPoint
        let vx: CGFloat
        let vy: CGFloat
        let duration: CFTimeInterval
        let lifetime: CFTimeInterval
        let drag: CGFloat
        let gravity: CGFloat
        let sparkDrag: CGFloat
        let worldGravity: CGFloat
        let peakOpacity: Float
        let flickersAtEnd: Bool
        let flickerPhase: Double
        var shiftFromColor: CGColor?
        var shiftToColor: CGColor?
    }

    @MainActor
    static func makeSmokeLayers(
        at origin: CGPoint,
        color: NSColor,
        whiteColor: NSColor,
        isGrand: Bool,
        uiScale: CGFloat,
        smokeGlowCache: FireworksGlowCache
    ) -> [(layer: CALayer, lifetime: CFTimeInterval)] {
        let count = isGrand ? 3 : 2
        let baseDiameter: CGFloat = (isGrand ? 140 : 96) * uiScale
        return (0 ..< count).map { i in
            let diameter = baseDiameter * CGFloat.random(in: 0.85 ... 1.25)
            let offset = CGPoint(x: CGFloat.random(in: -22 ... 22) * uiScale, y: CGFloat.random(in: -14 ... 18) * uiScale)
            let cloudOrigin = CGPoint(x: origin.x + offset.x, y: origin.y + offset.y)
            let drift = CGPoint(x: CGFloat.random(in: -24 ... 24) * uiScale, y: CGFloat.random(in: 18 ... 48) * uiScale)
            let lifetime = Double.random(in: 3.0 ... 4.6)
            let layer = CALayer()
            layer.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
            layer.contents = smokeGlowCache.sprite(for: i == 0 ? color : whiteColor)
            layer.opacity = 0.0
            layer.position = cloudOrigin
            attachSmokeAnimation(to: layer, origin: cloudOrigin, drift: drift, duration: lifetime, peakOpacity: i == 0 ? 0.22 : 0.12)
            return (layer, lifetime)
        }
    }

    static func attachSmokeAnimation(
        to layer: CALayer,
        origin: CGPoint,
        drift: CGPoint,
        duration: CFTimeInterval,
        peakOpacity: Float
    ) {
        let pos = CABasicAnimation(keyPath: "position")
        pos.fromValue = NSValue(point: NSPoint(x: origin.x, y: origin.y))
        pos.toValue = NSValue(point: NSPoint(x: origin.x + drift.x, y: origin.y + drift.y))

        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = CGFloat(0.55)
        scale.toValue = CGFloat(2.35)

        let opacity = CAKeyframeAnimation(keyPath: "opacity")
        opacity.values = [0.0, peakOpacity, peakOpacity * 0.52, 0.0]
        opacity.keyTimes = [0.0, 0.14, 0.55, 1.0]

        let group = CAAnimationGroup()
        group.animations = [pos, scale, opacity]
        group.duration = duration
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        group.fillMode = .forwards
        group.isRemovedOnCompletion = false
        layer.add(group, forKey: "smokeCloud")
    }

    static func attachFlashAnimation(to layer: CALayer, duration: CFTimeInterval) {
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = Float(0.78)
        fade.toValue = Float(0.0)

        let expand = CABasicAnimation(keyPath: "transform.scale")
        expand.fromValue = CGFloat(1.0)
        expand.toValue = CGFloat(2.4)

        let group = CAAnimationGroup()
        group.animations = [fade, expand]
        group.duration = duration
        group.fillMode = .forwards
        group.isRemovedOnCompletion = false
        layer.add(group, forKey: "flashBurst")
    }

    static func attachSparkAnimation(to layer: CALayer, params: SparkParameters) {
        let samples = 10
        let sampleDt = params.duration / Double(samples)
        let subSteps = 2
        let stepDt = CGFloat(sampleDt / Double(subSteps))

        var positions: [NSValue] = []
        var opacities: [NSNumber] = []
        var transforms: [NSValue] = []
        var keyTimes: [NSNumber] = []
        positions.reserveCapacity(samples + 1)
        opacities.reserveCapacity(samples + 1)
        transforms.reserveCapacity(samples + 1)
        keyTimes.reserveCapacity(samples + 1)

        var x = params.origin.x
        var y = params.origin.y
        var cvx = params.vx
        var cvy = params.vy
        var age: CFTimeInterval = 0

        for i in 0 ... samples {
            if i > 0 {
                for _ in 0 ..< subSteps {
                    let dragFactor = max(0, 1 - params.sparkDrag * params.drag * stepDt)
                    cvx *= dragFactor
                    cvy = cvy * dragFactor - params.worldGravity * params.gravity * stepDt
                    x += cvx * stepDt
                    y += cvy * stepDt
                }
                age += sampleDt
            }
            let progress = age / params.lifetime
            let baseFade = Float(max(0, 1 - progress * progress))
            let flicker: Float
            if params.flickersAtEnd, progress >= 0.54 {
                let wave = sin(age * 42.0 + params.flickerPhase)
                flicker = wave > 0.25 ? 1.35 : (wave > -0.15 ? 0.65 : 0.14)
            } else {
                flicker = 1.0
            }
            let scale = CGFloat(max(0.32, 1 - progress * 0.58))
            let speed = hypot(cvx, cvy)
            let stretchX = scale * (1.0 + min(2.4, speed / 140.0))
            let angle = atan2(cvy, cvx)
            var transform = CATransform3DMakeRotation(angle, 0, 0, 1)
            transform = CATransform3DScale(transform, stretchX, scale, 1)

            keyTimes.append(NSNumber(value: Double(i) / Double(samples)))
            positions.append(NSValue(point: NSPoint(x: x, y: y)))
            opacities.append(NSNumber(value: params.peakOpacity * baseFade * flicker))
            transforms.append(NSValue(caTransform3D: transform))
        }

        let posAnim = CAKeyframeAnimation(keyPath: "position")
        posAnim.values = positions
        posAnim.keyTimes = keyTimes

        let opAnim = CAKeyframeAnimation(keyPath: "opacity")
        opAnim.values = opacities
        opAnim.keyTimes = keyTimes

        let tfAnim = CAKeyframeAnimation(keyPath: "transform")
        tfAnim.values = transforms
        tfAnim.keyTimes = keyTimes

        var animations: [CAAnimation] = [posAnim, opAnim, tfAnim]
        if let fromColor = params.shiftFromColor, let toColor = params.shiftToColor {
            let colorAnim = CAKeyframeAnimation(keyPath: "backgroundColor")
            colorAnim.values = [fromColor, fromColor, toColor, toColor]
            colorAnim.keyTimes = [0.0, 0.34, 0.68, 1.0]
            animations.append(colorAnim)
        }

        let group = CAAnimationGroup()
        group.animations = animations
        group.duration = params.duration
        group.fillMode = .forwards
        group.isRemovedOnCompletion = false
        layer.add(group, forKey: "sparkArc")
    }

    /// Solves for the initial upward speed needed so a rocket subject to `rocketDrag` and
    /// `rocketGravity` reaches `rise` points right as `vy` decelerates to `rocketBurstVy`.
    static func launchVelocity(
        forRise rise: CGFloat,
        rocketDrag: CGFloat,
        rocketGravity: CGFloat,
        rocketBurstVy: CGFloat
    ) -> CGFloat {
        guard rise > 0 else { return 260 }
        let dt: CGFloat = 1.0 / 60.0
        let dragFactor = max(0, 1 - rocketDrag * dt)
        var lo: CGFloat = 200
        var hi: CGFloat = 2200
        for _ in 0 ..< 14 {
            let mid = (lo + hi) * 0.5
            var vy = mid
            var y: CGFloat = 0
            var steps = 0
            while vy > rocketBurstVy, steps < 360 {
                vy = vy * dragFactor - rocketGravity * dt
                y += vy * dt
                steps += 1
            }
            if y < rise {
                lo = mid
            } else {
                hi = mid
            }
        }
        return (lo + hi) * 0.5
    }

    static func buildTaperedTailPath(points: [CGPoint], baseWidth: CGFloat) -> CGPath? {
        guard points.count >= 2 else { return nil }
        let lastIndex = points.count - 1
        var leftSide: [CGPoint] = []
        var rightSide: [CGPoint] = []
        leftSide.reserveCapacity(points.count)
        rightSide.reserveCapacity(points.count)

        for i in 0 ..< points.count {
            let pPrev = points[max(0, i - 1)]
            let pNext = points[min(lastIndex, i + 1)]
            let dx = pNext.x - pPrev.x
            let dy = pNext.y - pPrev.y
            let len = max(0.001, hypot(dx, dy))
            let nx = -dy / len
            let ny = dx / len
            let tNorm = CGFloat(i) / CGFloat(lastIndex)
            let halfWidth = baseWidth * 0.5 * (tNorm * tNorm)
            leftSide.append(CGPoint(x: points[i].x + nx * halfWidth, y: points[i].y + ny * halfWidth))
            rightSide.append(CGPoint(x: points[i].x - nx * halfWidth, y: points[i].y - ny * halfWidth))
        }

        let path = CGMutablePath()
        path.move(to: leftSide[0])
        for pt in leftSide.dropFirst() {
            path.addLine(to: pt)
        }
        for pt in rightSide.reversed() {
            path.addLine(to: pt)
        }
        path.closeSubpath()
        return path
    }
}
