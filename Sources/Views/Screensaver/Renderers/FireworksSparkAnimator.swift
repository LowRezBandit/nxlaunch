import AppKit
import QuartzCore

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
            if params.flickersAtEnd, progress >= 0.58 {
                let wave = sin(age * 34.0 + params.flickerPhase)
                flicker = wave > 0.05 ? 1.0 : 0.22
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

        let group = CAAnimationGroup()
        group.animations = [posAnim, opAnim, tfAnim]
        group.duration = params.duration
        group.fillMode = .forwards
        group.isRemovedOnCompletion = false
        layer.add(group, forKey: "sparkArc")
    }
}
