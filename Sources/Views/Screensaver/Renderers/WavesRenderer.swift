import AppKit
import QuartzCore

/// Layered parallax sine-wave ribbons with smooth Bézier crests, zero-blur soft halos,
/// and 3-color spotlight palette harmony.
final class WavesRenderer: ScreensaverRenderer {
    private struct WaveNode {
        let fillLayer: CAShapeLayer
        let haloLayer: CAShapeLayer
        let crestLayer: CAShapeLayer
        let baseYRatio: CGFloat
        let amplitude: CGFloat
        let frequency: CGFloat
        let speed: CGFloat
        let phase: CGFloat
        let depthNorm: CGFloat
    }

    let rootLayer = CALayer()
    private var waveNodes: [WaveNode] = []
    private var pointBuffer: [CGPoint] = []

    func build(in context: ScreensaverRenderContext) {
        build(bounds: context.bounds, palette: context.palette)
    }

    func build(bounds: CGRect, accent: NSColor) {
        build(bounds: bounds, palette: ScreensaverPalette(primary: accent, secondary: nil, tertiary: nil))
    }

    func build(bounds: CGRect, palette: ScreensaverPalette) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clear()

        // 5 parallax depth layers lifted above the bottom HUD (clock, title, icon).
        let specs: [(yRatio: CGFloat, amp: CGFloat, freq: CGFloat, speed: CGFloat, phase: CGFloat)] = [
            (0.62, 22, 0.0040, 0.14, 0.4),
            (0.535, 32, 0.0034, -0.21, 1.8),
            (0.45, 40, 0.0029, 0.28, 3.1),
            (0.365, 48, 0.0024, -0.37, 4.3),
            (0.28, 56, 0.0019, 0.48, 5.5),
        ]

        let denom = CGFloat(max(1, specs.count - 1))
        for (idx, spec) in specs.enumerated() {
            let depthNorm = CGFloat(idx) / denom

            let fillLayer = CAShapeLayer()
            fillLayer.strokeColor = nil
            rootLayer.addSublayer(fillLayer)

            let haloLayer = CAShapeLayer()
            haloLayer.fillColor = nil
            haloLayer.lineCap = .round
            haloLayer.lineJoin = .round
            haloLayer.lineWidth = 3.5 + depthNorm * 3.0
            rootLayer.addSublayer(haloLayer)

            let crestLayer = CAShapeLayer()
            crestLayer.fillColor = nil
            crestLayer.lineCap = .round
            crestLayer.lineJoin = .round
            crestLayer.lineWidth = 1.2 + depthNorm * 1.1
            rootLayer.addSublayer(crestLayer)

            waveNodes.append(
                WaveNode(
                    fillLayer: fillLayer,
                    haloLayer: haloLayer,
                    crestLayer: crestLayer,
                    baseYRatio: spec.yRatio,
                    amplitude: spec.amp,
                    frequency: spec.freq,
                    speed: spec.speed,
                    phase: spec.phase,
                    depthNorm: depthNorm
                )
            )
        }
        layout(in: bounds)
        updatePalette(palette, item: nil, animated: false)
        step(now: CACurrentMediaTime(), width: max(bounds.width, 1280), height: max(bounds.height, 800))
        CATransaction.commit()
    }

    func layout(in bounds: CGRect) {
        rootLayer.frame = bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for wave in waveNodes {
            wave.fillLayer.frame = bounds
            wave.haloLayer.frame = bounds
            wave.crestLayer.frame = bounds
        }
        CATransaction.commit()
    }

    func step(frame: ScreensaverFrameContext) {
        step(now: frame.now, width: frame.width, height: frame.height)
    }

    func step(now: CFTimeInterval, width: CGFloat, height: CGFloat) {
        let t = CGFloat(now)
        let stepX: CGFloat = max(width / 64, 24)
        let capacity = Int(width / stepX) + 4
        if pointBuffer.capacity < capacity {
            pointBuffer.reserveCapacity(capacity)
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for wave in waveNodes {
            let baseY = height * wave.baseYRatio
            pointBuffer.removeAll(keepingCapacity: true)

            var x: CGFloat = 0
            while x <= width + stepX {
                let sampleX = min(x, width)
                let primary = sin(sampleX * wave.frequency + t * wave.speed + wave.phase)
                let harmonic =
                    0.42 * sin(sampleX * wave.frequency * 1.85 - t * wave.speed * 0.68 + wave.phase * 1.6)
                let y = baseY + (primary + harmonic) * wave.amplitude
                pointBuffer.append(CGPoint(x: sampleX, y: y))
                x += stepX
            }

            let crestPath = Self.smoothPath(through: pointBuffer)
            let fillPath = crestPath.mutableCopy() ?? CGMutablePath()
            fillPath.addLine(to: CGPoint(x: width, y: 0))
            fillPath.addLine(to: CGPoint(x: 0, y: 0))
            fillPath.closeSubpath()

            wave.crestLayer.path = crestPath
            wave.haloLayer.path = crestPath
            wave.fillLayer.path = fillPath
        }
        CATransaction.commit()
    }

    private static func smoothPath(through points: [CGPoint]) -> CGPath {
        let path = CGMutablePath()
        guard let first = points.first else { return path }
        path.move(to: first)
        guard points.count > 2 else {
            for pt in points.dropFirst() {
                path.addLine(to: pt)
            }
            return path
        }
        for i in 1 ..< points.count - 1 {
            let current = points[i]
            let next = points[i + 1]
            let mid = CGPoint(x: (current.x + next.x) * 0.5, y: (current.y + next.y) * 0.5)
            path.addQuadCurve(to: mid, control: current)
        }
        if let last = points.last {
            path.addLine(to: last)
        }
        return path
    }

    func updatePalette(_ palette: ScreensaverPalette, item: ScreensaverGameItem?, animated: Bool) {
        let resolved = palette.resolvedColors(minSaturation: 0.45, minBrightness: 0.50)
        let baseColors = [resolved.primary, resolved.secondary, resolved.tertiary]
        let colors = (0 ..< max(waveNodes.count, 1)).map { idx -> NSColor in
            let base = baseColors[idx % baseColors.count]
            let (h, s, b) = base.screensaverHSB(minSaturation: 0.45, minBrightness: 0.50)
            let depthNorm = CGFloat(idx) / CGFloat(max(1, waveNodes.count - 1))
            return NSColor(
                hue: h,
                saturation: min(s * (0.85 + depthNorm * 0.18), 1),
                brightness: min(b * (0.62 + depthNorm * 0.48), 1),
                alpha: 1
            )
        }
        applyColors(colors, animated: animated)
    }

    func updatePalette(accent: NSColor, animated: Bool) {
        let (h, s, b) = accent.screensaverHSB(minSaturation: 0.45, minBrightness: 0.50)
        let offsets: [CGFloat] = [-0.06, -0.03, 0.0, 0.04, 0.08]
        let colors = offsets.enumerated().map { idx, offset -> NSColor in
            let depthNorm = CGFloat(idx) / CGFloat(max(1, offsets.count - 1))
            return NSColor(
                hue: ScreensaverPalette.warmGuardedHue(base: h, offset: offset),
                saturation: min(s * (0.95 - depthNorm * 0.15), 1),
                brightness: min(b * (0.62 + depthNorm * 0.50), 1),
                alpha: 1
            )
        }
        applyColors(colors, animated: animated)
    }

    private func applyColors(_ colors: [NSColor], animated: Bool) {
        for (idx, wave) in waveNodes.enumerated() {
            let color = colors[idx % colors.count]
            let d = wave.depthNorm
            let fillCG = color.withAlphaComponent(0.05 + d * 0.09).cgColor
            let haloCG = color.withAlphaComponent(0.03 + d * 0.06).cgColor
            let crestCG = color.withAlphaComponent(0.16 + d * 0.24).cgColor

            if animated {
                animateColor(layer: wave.fillLayer, keyPath: "fillColor", to: fillCG)
                animateColor(layer: wave.haloLayer, keyPath: "strokeColor", to: haloCG)
                animateColor(layer: wave.crestLayer, keyPath: "strokeColor", to: crestCG)
            }

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            wave.fillLayer.fillColor = fillCG
            wave.haloLayer.strokeColor = haloCG
            wave.crestLayer.strokeColor = crestCG
            CATransaction.commit()
        }
    }

    private func animateColor(layer: CAShapeLayer, keyPath: String, to target: CGColor) {
        let anim = CABasicAnimation(keyPath: keyPath)
        anim.fromValue = layer.value(forKey: keyPath)
        anim.toValue = target
        anim.duration = 2.0
        anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(anim, forKey: "wave_\(keyPath)")
    }

    func clear() {
        for wave in waveNodes {
            wave.fillLayer.removeFromSuperlayer()
            wave.haloLayer.removeFromSuperlayer()
            wave.crestLayer.removeFromSuperlayer()
        }
        waveNodes.removeAll()
    }
}
