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
    }

    let rootLayer = CALayer()
    private var blobs: [CAGradientLayer] = []
    private var specs: [BlobSpec] = []

    func build(in context: ScreensaverRenderContext) {
        build(
            bounds: context.bounds,
            item: context.spotlightItem ?? context.items.first,
            accent: context.palette.primary
        )
    }

    func build(bounds: CGRect, item: ScreensaverGameItem?, accent: NSColor) {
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
        layout(in: bounds)
        updatePalette(accent: accent, item: item, animated: false)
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

            blob.opacity = Float(0.84 + 0.16 * sin(t * (spec.scaleFreq * 0.85) + spec.phase * 0.7))
        }
        CATransaction.commit()
    }

    func updatePalette(_ palette: ScreensaverPalette, item: ScreensaverGameItem?, animated: Bool) {
        updatePalette(accent: palette.primary, item: item, animated: animated)
    }

    func updatePalette(accent: NSColor, item: ScreensaverGameItem?, animated: Bool) {
        let (h, s, b) = accent.screensaverHSB(minSaturation: 0.55, minBrightness: 0.55)

        let baseOffsets: [(hue: CGFloat, satScale: CGFloat, briScale: CGFloat)] = [
            (0.00, 1.00, 1.00),
            (0.05, 0.88, 1.08),
            (-0.06, 1.04, 0.82),
            (0.09, 0.76, 1.12),
            (-0.03, 0.60, 1.18),
        ]

        var rng = SeededGenerator(seed: makeSeed(item: item))
        for (idx, blob) in blobs.enumerated() {
            let offset = baseOffsets[idx % baseOffsets.count]
            let specJitter = specs.indices.contains(idx) ? specs[idx].hueJitter : 0
            let gameJitter = rng.nextCGFloat(in: -0.02 ... 0.02)
            let rawHue = h + offset.hue + specJitter + gameJitter
            let hue = ((rawHue.truncatingRemainder(dividingBy: 1.0)) + 1.0).truncatingRemainder(dividingBy: 1.0)
            let color = NSColor(
                hue: hue,
                saturation: min(max(s * offset.satScale, 0.35), 1.0),
                brightness: min(max(b * offset.briScale, 0.40), 1.0),
                alpha: 1
            )
            let newColors = [
                color.withAlphaComponent(0.38).cgColor,
                color.withAlphaComponent(0.22).cgColor,
                color.withAlphaComponent(0.06).cgColor,
                Theme.background.withAlphaComponent(0.0).cgColor,
            ]
            if animated {
                let anim = CABasicAnimation(keyPath: "colors")
                anim.fromValue = blob.colors
                anim.toValue = newColors
                anim.duration = 2.4
                anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                blob.add(anim, forKey: "blobColors")
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            blob.colors = newColors
            CATransaction.commit()
        }
    }

    func clear() {
        for blob in blobs {
            blob.removeFromSuperlayer()
        }
        blobs.removeAll()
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
        var seed = UInt64(bitPattern: Int64(Date().timeIntervalSinceReferenceDate))
        if let item {
            seed = Self.fnv1aHash(item.entry.title, initial: seed)
            seed = Self.fnv1aHash(item.entry.titleID, initial: seed)
            if let playTime = item.playTimeSeconds {
                seed ^= UInt64(playTime.bitPattern)
            }
        }
        return seed
    }

    private func seedSpecs(item: ScreensaverGameItem?) {
        var rng = SeededGenerator(seed: makeSeed(item: item))
        let sizeTiers: [ClosedRange<CGFloat>] = [
            1.25 ... 1.45,
            0.95 ... 1.15,
            0.80 ... 0.98,
            0.65 ... 0.82,
            0.55 ... 0.70,
        ]
        specs = sizeTiers.enumerated().map { idx, sizeRange in
            let spinSign: CGFloat = idx.isMultiple(of: 2) ? 1 : -1
            return BlobSpec(
                sizeFactor: rng.nextCGFloat(in: sizeRange),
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
                hueJitter: rng.nextCGFloat(in: -0.025 ... 0.025)
            )
        }
    }
}
