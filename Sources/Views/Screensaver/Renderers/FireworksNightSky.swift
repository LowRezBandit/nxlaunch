import AppKit
import QuartzCore

/// Subtle twinkling starfield positioned in the upper dark sky above the sunset glow.
@MainActor
final class FireworksNightSky {
    private struct Star {
        let layer: CALayer
        var x: CGFloat
        let y: CGFloat
        let driftSpeed: CGFloat
    }

    let container = CALayer()
    private var stars: [Star] = []
    private var lastBounds: CGRect = .zero
    private var lastMinYFraction: CGFloat = 0.35

    func build(in bounds: CGRect, count: Int = 46, minYFraction: CGFloat = 0.35) {
        clear()
        lastBounds = bounds
        lastMinYFraction = minYFraction
        container.frame = bounds
        let width = max(bounds.width, 1280)
        let height = max(bounds.height, 800)

        for _ in 0 ..< count {
            let size = CGFloat.random(in: 1.2 ... 2.3)
            let baseOpacity = Float.random(in: 0.14 ... 0.42)
            let layer = CALayer()
            layer.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            layer.cornerRadius = size * 0.5
            layer.backgroundColor = NSColor(white: 0.96, alpha: 1.0).cgColor
            // Keep stars in the upper 65% so they sit cleanly above the horizon glow.
            let posX = CGFloat.random(in: 0 ... width)
            let posY = CGFloat.random(in: height * minYFraction ... height * 0.98)
            layer.position = CGPoint(x: posX, y: posY)
            layer.opacity = baseOpacity

            // GPU-driven repeating twinkle eliminates per-frame CPU sin() updates across all sky styles.
            let twinkle = CABasicAnimation(keyPath: "opacity")
            twinkle.fromValue = baseOpacity * 0.16
            twinkle.toValue = baseOpacity
            twinkle.duration = Double.random(in: 1.4 ... 3.8)
            twinkle.autoreverses = true
            twinkle.repeatCount = .infinity
            twinkle.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            twinkle.beginTime = CACurrentMediaTime() - Double.random(in: 0 ... 4.0)
            layer.add(twinkle, forKey: "starTwinkle")

            container.addSublayer(layer)
            stars.append(
                Star(
                    layer: layer,
                    x: posX,
                    y: posY,
                    driftSpeed: CGFloat.random(in: 1.2 ... 2.4)
                )
            )
        }
    }

    func layout(in bounds: CGRect) {
        guard bounds != lastBounds, bounds.width > 0, bounds.height > 0 else { return }
        build(in: bounds, count: stars.isEmpty ? 46 : stars.count, minYFraction: lastMinYFraction)
    }

    func step(now: CFTimeInterval, dt: CGFloat) {
        let width = max(lastBounds.width, 1280)
        for idx in stars.indices {
            var star = stars[idx]
            star.x += star.driftSpeed * dt
            if star.x > width + 4 {
                star.x = -4
            }
            star.layer.position = CGPoint(x: star.x, y: star.y)
            stars[idx] = star
        }
    }

    func clear() {
        for star in stars {
            star.layer.removeFromSuperlayer()
        }
        stars.removeAll()
        container.sublayers?.forEach { $0.removeFromSuperlayer() }
    }
}
