import AppKit
import QuartzCore

/// Multi-blob ambient radial color aura tinted by the spotlighted game.
final class ColorAuraRenderer: ScreensaverRenderer {
    private struct BlobSpec {
        let sizeFactor: CGFloat
        let cx: CGFloat
        let cy: CGFloat
        let fx: CGFloat
        let fy: CGFloat
        let rx: CGFloat
        let ry: CGFloat
        let phase: CGFloat
        let scaleFreq: CGFloat
        let spinSpeed: CGFloat
        let aspect: CGFloat
        let hueJitter: CGFloat
        let coreAlpha: CGFloat
        let midAlpha: CGFloat
        let outerAlpha: CGFloat
        let baseOpacity: CGFloat
        let opacityAmp: CGFloat
    }

    let rootLayer = CALayer()
    private var blobs: [CAGradientLayer] = []
    private var specs: [BlobSpec] = []
    private let vignetteLayer = CAGradientLayer()

    func build(in context: ScreensaverRenderContext) {
        build(
            bounds: context.bounds,
            item: context.spotlightItem ?? context.items.first,
            palette: context.palette
        )
    }

    func build(bounds: CGRect, item: ScreensaverGameItem?, accent: NSColor) {
        build(
            bounds: bounds,
            item: item,
            palette: ScreensaverPalette(primary: accent, secondary: nil, tertiary: nil)
        )
    }

    func build(bounds: CGRect, item: ScreensaverGameItem?, palette: ScreensaverPalette) {
        seedSpecs(item: item)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clear()

        for _ in specs {
            let blob = CAGradientLayer()
            blob.type = .radial
            blob.startPoint = CGPoint(x: 0.5, y: 0.5)
            blob.endPoint = CGPoint(x: 1.0, y: 1.0)
            blob.locations = [0.0, 0.25, 0.62, 1.0]
            blob.compositingFilter = "screenBlendMode"
            rootLayer.addSublayer(blob)
            blobs.append(blob)
        }

        vignetteLayer.type = .radial
        vignetteLayer.startPoint = CGPoint(x: 0.5, y: 0.5)
        vignetteLayer.endPoint = CGPoint(x: 1.25, y: 1.25)
        vignetteLayer.locations = [0.0, 0.42, 0.76, 1.0]
        vignetteLayer.colors = [
            Theme.background.withAlphaComponent(0.0).cgColor,
            Theme.background.withAlphaComponent(0.0).cgColor,
            Theme.background.withAlphaComponent(0.24).cgColor,
            Theme.background.withAlphaComponent(0.56).cgColor,
        ]
        rootLayer.addSublayer(vignetteLayer)

        layout(in: bounds)
        updatePalette(palette, item: item, animated: false)
        step(now: CACurrentMediaTime(), width: max(bounds.width, 1280), height: max(bounds.height, 800))
        CATransaction.commit()
    }

    func layout(in bounds: CGRect) {
        rootLayer.frame = bounds
        let baseSide = max(bounds.width, bounds.height, 1280)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (idx, blob) in blobs.enumerated() where specs.indices.contains(idx) {
            let side = baseSide * specs[idx].sizeFactor
            blob.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        }
        let scale = NSScreen.main?.backingScaleFactor ?? 2.0
        vignetteLayer.frame = bounds
        vignetteLayer.shouldRasterize = true
        vignetteLayer.rasterizationScale = scale
        CATransaction.commit()
    }

    func step(frame: ScreensaverFrameContext) {
        step(now: frame.now, width: frame.width, height: frame.height)
    }

    func step(now: CFTimeInterval, width: CGFloat, height: CGFloat) {
        let t = CGFloat(now)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (idx, blob) in blobs.enumerated() where specs.indices.contains(idx) {
            let spec = specs[idx]
            let driftX =
                sin(t * spec.fx + spec.phase) + 0.35 * sin(t * (spec.fx * 0.57) + spec.phase * 1.7)
            let driftY =
                cos(t * spec.fy + spec.phase * 1.3) + 0.35 * cos(t * (spec.fy * 0.63) + spec.phase * 0.8)
            let x = (spec.cx + (driftX / 1.35) * spec.rx) * width
            let y = (spec.cy + (driftY / 1.35) * spec.ry) * height
            blob.position = CGPoint(x: x, y: y)

            let breath = 1.0 + 0.14 * sin(t * spec.scaleFreq + spec.phase)
            let sx = breath * spec.aspect
            let sy = breath / spec.aspect
            let angle = t * spec.spinSpeed + spec.phase
            var transform = CATransform3DMakeRotation(angle, 0, 0, 1)
            transform = CATransform3DScale(transform, sx, sy, 1)
            blob.transform = transform

            let swell =
                0.70 * sin(t * (spec.scaleFreq * 0.62) + spec.phase * 0.7)
                    + 0.30 * sin(t * (spec.scaleFreq * 0.29) + spec.phase * 1.9)
            blob.opacity = Float(min(max(spec.baseOpacity + spec.opacityAmp * swell, 0.0), 1.0))
        }
        CATransaction.commit()
    }

    func updatePalette(_ palette: ScreensaverPalette, item: ScreensaverGameItem?, animated: Bool) {
        let resolved = palette.resolvedColors(minSaturation: 0.55, minBrightness: 0.55)
        let paletteSlots = [
            resolved.primary,
            resolved.secondary,
            resolved.tertiary,
            resolved.primary,
            resolved.secondary,
        ]
        let toneVariations: [(satScale: CGFloat, briScale: CGFloat)] = [
            (0.92, 0.94),
            (0.86, 1.02),
            (1.00, 0.92),
            (0.82, 1.08),
            (0.76, 1.12),
        ]

        var rng = SeededGenerator(seed: makeSeed(item: item))
        for (idx, blob) in blobs.enumerated() where specs.indices.contains(idx) {
            let spec = specs[idx]
            let source = paletteSlots[idx % paletteSlots.count]
            let (h, s, b) = source.screensaverHSB(minSaturation: 0.55, minBrightness: 0.55)
            let tone = toneVariations[idx % toneVariations.count]
            let gameJitter = rng.nextCGFloat(in: -0.015 ... 0.015)
            let rawHue = h + spec.hueJitter + gameJitter
            let hue = ((rawHue.truncatingRemainder(dividingBy: 1.0)) + 1.0).truncatingRemainder(dividingBy: 1.0)
            let color = NSColor(
                hue: hue,
                saturation: min(max(s * tone.satScale, 0.35), 1.0),
                brightness: min(max(b * tone.briScale, 0.40), 1.0),
                alpha: 1
            )
            let newColors = [
                color.withAlphaComponent(spec.coreAlpha).cgColor,
                color.withAlphaComponent(spec.midAlpha).cgColor,
                color.withAlphaComponent(spec.outerAlpha).cgColor,
                Theme.background.withAlphaComponent(0.0).cgColor,
            ]
            if animated {
                let anim = CABasicAnimation(keyPath: "colors")
                anim.fromValue = blob.colors
                anim.toValue = newColors
                anim.duration = 3.4
                anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                blob.add(anim, forKey: "blobColors")
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            blob.colors = newColors
            CATransaction.commit()
        }
    }

    func updatePalette(accent: NSColor, item: ScreensaverGameItem?, animated: Bool) {
        updatePalette(
            ScreensaverPalette(primary: accent, secondary: nil, tertiary: nil),
            item: item,
            animated: animated
        )
    }

    func clear() {
        for blob in blobs {
            blob.removeFromSuperlayer()
        }
        blobs.removeAll()
        vignetteLayer.removeFromSuperlayer()
    }

    private static func fnv1aHash(_ text: String, initial: UInt64 = 0xCBF2_9CE4_8422_2325) -> UInt64 {
        var hash = initial
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x0100_0000_01B3
        }
        return hash
    }

    private func makeSeed(item: ScreensaverGameItem?) -> UInt64 {
        var seed: UInt64 = 0xCBF2_9CE4_8422_2325
        if let item {
            seed = Self.fnv1aHash(item.entry.title, initial: seed)
            seed = Self.fnv1aHash(item.entry.titleID, initial: seed)
        }
        return seed
    }

    private func seedSpecs(item: ScreensaverGameItem?) {
        var rng = SeededGenerator(seed: makeSeed(item: item))
        let depthTiers: [(
            size: ClosedRange<CGFloat>,
            coreAlpha: CGFloat,
            midAlpha: CGFloat,
            outerAlpha: CGFloat,
            baseOpacity: CGFloat,
            opacityAmp: CGFloat
        )] = [
            (1.25 ... 1.45, 0.24, 0.14, 0.04, 0.70, 0.10),
            (0.95 ... 1.15, 0.28, 0.16, 0.05, 0.74, 0.11),
            (0.80 ... 0.98, 0.32, 0.18, 0.05, 0.80, 0.12),
            (0.65 ... 0.82, 0.34, 0.20, 0.06, 0.84, 0.12),
            (0.55 ... 0.70, 0.36, 0.21, 0.06, 0.86, 0.10),
        ]
        specs = depthTiers.enumerated().map { idx, tier in
            let spinSign: CGFloat = idx.isMultiple(of: 2) ? 1 : -1
            return BlobSpec(
                sizeFactor: rng.nextCGFloat(in: tier.size),
                cx: rng.nextCGFloat(in: 0.18 ... 0.82),
                cy: rng.nextCGFloat(in: 0.18 ... 0.82),
                fx: rng.nextCGFloat(in: 0.10 ... 0.22),
                fy: rng.nextCGFloat(in: 0.11 ... 0.24),
                rx: rng.nextCGFloat(in: 0.18 ... 0.30),
                ry: rng.nextCGFloat(in: 0.16 ... 0.28),
                phase: rng.nextCGFloat(in: 0.0 ... (.pi * 2)),
                scaleFreq: rng.nextCGFloat(in: 0.14 ... 0.28),
                spinSpeed: spinSign * rng.nextCGFloat(in: 0.04 ... 0.11),
                aspect: rng.nextCGFloat(in: 1.35 ... 1.95),
                hueJitter: rng.nextCGFloat(in: -0.02 ... 0.02),
                coreAlpha: tier.coreAlpha,
                midAlpha: tier.midAlpha,
                outerAlpha: tier.outerAlpha,
                baseOpacity: tier.baseOpacity,
                opacityAmp: tier.opacityAmp
            )
        }
    }
}
