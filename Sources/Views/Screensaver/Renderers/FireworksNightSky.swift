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
        let baseOpacity: Float
        let phase: Double
        let speed: Double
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
            container.addSublayer(layer)
            stars.append(
                Star(
                    layer: layer,
                    x: posX,
                    y: posY,
                    driftSpeed: CGFloat.random(in: 1.2 ... 2.4),
                    baseOpacity: baseOpacity,
                    phase: Double.random(in: 0 ... (.pi * 2)),
                    speed: Double.random(in: 0.8 ... 2.2)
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
            let twinkle = 0.58 + 0.42 * sin(now * star.speed + star.phase)
            star.layer.opacity = star.baseOpacity * Float(twinkle)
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
