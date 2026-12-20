import AppKit
import QuartzCore

/// Layered sine-wave ribbons with glowing crests.
final class WavesRenderer: ScreensaverRenderer {
    private struct WaveNode {
        let fillLayer: CAShapeLayer
        let crestLayer: CAShapeLayer
        let baseYRatio: CGFloat
        let amplitude: CGFloat
        let frequency: CGFloat
        let speed: CGFloat
        let phase: CGFloat
    }

    let rootLayer = CALayer()
    private var waveNodes: [WaveNode] = []

    func build(in context: ScreensaverRenderContext) {
        build(bounds: context.bounds, accent: context.palette.randomColor())
    }

    func build(bounds: CGRect, accent: NSColor) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clear()

        let specs: [(yRatio: CGFloat, amp: CGFloat, freq: CGFloat, speed: CGFloat, phase: CGFloat)] = [
            (0.62, 42, 0.0022, 0.28, 0.0),
            (0.54, 52, 0.0027, -0.34, 1.3),
            (0.46, 48, 0.0031, 0.40, 2.7),
            (0.38, 56, 0.0024, -0.25, 4.1),
            (0.30, 44, 0.0034, 0.45, 5.4),
        ]

        for spec in specs {
            let fillLayer = CAShapeLayer()
            fillLayer.strokeColor = nil
            rootLayer.addSublayer(fillLayer)

            let crestLayer = CAShapeLayer()
            crestLayer.fillColor = nil
            crestLayer.lineWidth = 2.0
            crestLayer.shadowRadius = 10
            crestLayer.shadowOpacity = 0.65
            crestLayer.shadowOffset = .zero
            rootLayer.addSublayer(crestLayer)

            waveNodes.append(
                WaveNode(
                    fillLayer: fillLayer,
                    crestLayer: crestLayer,
                    baseYRatio: spec.yRatio,
                    amplitude: spec.amp,
                    frequency: spec.freq,
                    speed: spec.speed,
                    phase: spec.phase
                )
            )
        }
        layout(in: bounds)
        updatePalette(accent: accent, animated: false)
        step(now: CACurrentMediaTime(), width: max(bounds.width, 1280), height: max(bounds.height, 800))
        CATransaction.commit()
    }

    func layout(in bounds: CGRect) {
        rootLayer.frame = bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for wave in waveNodes {
            wave.fillLayer.frame = bounds
            wave.crestLayer.frame = bounds
        }
        CATransaction.commit()
    }

    func step(frame: ScreensaverFrameContext) {
        step(now: frame.now, width: frame.width, height: frame.height)
    }

    func step(now: CFTimeInterval, width: CGFloat, height: CGFloat) {
        let t = CGFloat(now)
        let stepX: CGFloat = max(width / 48, 16)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for wave in waveNodes {
            let baseY = height * wave.baseYRatio
            let crestPath = CGMutablePath()
            let fillPath = CGMutablePath()

            var x: CGFloat = 0
            var first = true
            while x <= width + stepX {
                let sampleX = min(x, width)
                let primary = sin(sampleX * wave.frequency + t * wave.speed + wave.phase)
                let harmonic =
                    0.45 * sin(sampleX * wave.frequency * 1.9 - t * wave.speed * 0.7 + wave.phase * 1.6)
                let y = baseY + (primary + harmonic) * wave.amplitude

                if first {
                    crestPath.move(to: CGPoint(x: sampleX, y: y))
                    fillPath.move(to: CGPoint(x: sampleX, y: 0))
                    fillPath.addLine(to: CGPoint(x: sampleX, y: y))
                    first = false
                } else {
                    crestPath.addLine(to: CGPoint(x: sampleX, y: y))
                    fillPath.addLine(to: CGPoint(x: sampleX, y: y))
                }
                x += stepX
            }
            fillPath.addLine(to: CGPoint(x: width, y: 0))
            fillPath.closeSubpath()

            wave.crestLayer.path = crestPath
            wave.fillLayer.path = fillPath
        }
        CATransaction.commit()
    }

    func updatePalette(_ palette: ScreensaverPalette, item: ScreensaverGameItem?, animated: Bool) {
        updatePalette(accent: palette.randomColor(), animated: animated)
    }

    func updatePalette(accent: NSColor, animated: Bool) {
        let (h, s, b) = accent.screensaverHSB(minSaturation: 0.65, minBrightness: 0.60)

        let palette: [NSColor] = [
            NSColor(
                hue: ScreensaverPalette.warmGuardedHue(base: h, offset: -0.08),
                saturation: min(s * 1.05, 1),
                brightness: b * 0.72,
                alpha: 1
            ),
            NSColor(
                hue: ScreensaverPalette.warmGuardedHue(base: h, offset: -0.04),
                saturation: s,
                brightness: b * 0.88,
                alpha: 1
            ),
            NSColor(hue: h, saturation: s, brightness: b, alpha: 1),
            NSColor(
                hue: ScreensaverPalette.warmGuardedHue(base: h, offset: 0.05),
                saturation: s * 0.92,
                brightness: min(b * 1.08, 1),
                alpha: 1
            ),
            NSColor(
                hue: ScreensaverPalette.warmGuardedHue(base: h, offset: 0.09),
                saturation: s * 0.68,
                brightness: min(b * 1.18, 1),
                alpha: 1
            ),
        ]

        for (idx, wave) in waveNodes.enumerated() {
            let color = palette[idx % palette.count]
            let fillCG = color.withAlphaComponent(0.18 + CGFloat(idx) * 0.04).cgColor
            let crestCG = color.withAlphaComponent(0.50 + CGFloat(idx) * 0.09).cgColor

            if animated {
                let fillAnim = CABasicAnimation(keyPath: "fillColor")
                fillAnim.fromValue = wave.fillLayer.fillColor
                fillAnim.toValue = fillCG
                fillAnim.duration = 2.0
                fillAnim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                wave.fillLayer.add(fillAnim, forKey: "waveFill")

                let strokeAnim = CABasicAnimation(keyPath: "strokeColor")
                strokeAnim.fromValue = wave.crestLayer.strokeColor
                strokeAnim.toValue = crestCG
                strokeAnim.duration = 2.0
                strokeAnim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                wave.crestLayer.add(strokeAnim, forKey: "waveStroke")
            }

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            wave.fillLayer.fillColor = fillCG
            wave.crestLayer.strokeColor = crestCG
            wave.crestLayer.shadowColor = color.cgColor
            CATransaction.commit()
        }
    }

    func clear() {
        for wave in waveNodes {
            wave.fillLayer.removeFromSuperlayer()
            wave.crestLayer.removeFromSuperlayer()
        }
        waveNodes.removeAll()
    }
}
