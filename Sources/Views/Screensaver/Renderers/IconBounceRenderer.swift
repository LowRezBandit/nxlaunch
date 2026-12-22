import AppKit
import QuartzCore

/// Classic DVD-logo bounce physics with GPU-animated 3-color ambient aura blobs,
/// a cached OLED-friendly dot matrix with edge vignette, and reactive wall-impact blooms.
final class IconBounceRenderer: ScreensaverRenderer {
    private struct AuraBlob {
        let layer: CAGradientLayer
        let baseX: CGFloat
        let baseY: CGFloat
        let driftX: CGFloat
        let driftY: CGFloat
        let duration: CFTimeInterval
        let sizeRatio: CGFloat
    }

    let rootLayer = CALayer()
    var usesElapsedSpotlightTimer: Bool {
        false
    }

    private(set) var velocity = CGPoint(x: 210, y: 155)
    private(set) var bounceCount = 0
    private let onRequestAdvanceSpotlight: () -> Void

    private var auraBlobs: [AuraBlob] = []
    private let dotGridLayer = CAShapeLayer()
    private let vignetteLayer = CAGradientLayer()
    private let edgeBloomLayer = CAGradientLayer()
    private var lastLayoutBounds: CGRect = .zero
    private var currentAccent: NSColor = Theme.nxWhite

    init(onRequestAdvanceSpotlight: @escaping () -> Void) {
        self.onRequestAdvanceSpotlight = onRequestAdvanceSpotlight
    }

    func build(in context: ScreensaverRenderContext) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clear()

        bounceCount = 0
        let speedX: CGFloat = Bool.random() ? 210 : -210
        let speedY: CGFloat = Bool.random() ? 155 : -155
        velocity = CGPoint(x: speedX, y: speedY)

        buildAuraBlobs()
        buildDotGrid()
        buildVignette()
        buildEdgeBloom()

        let bounds = context.bounds
        let w = max(bounds.width, 640)
        let h = max(bounds.height, 480)
        layout(in: CGRect(x: 0, y: 0, width: w, height: h))
        updatePalette(context.palette, item: context.spotlightItem, animated: false)
        context.spotlightStage.container.position = CGPoint(x: w * 0.5, y: h * 0.5)
        CATransaction.commit()
    }

    func layout(in bounds: CGRect) {
        rootLayer.frame = bounds
        let scale = NSScreen.main?.backingScaleFactor ?? 2.0

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        let maxDim = max(bounds.width, bounds.height)
        let boundsChanged = bounds != lastLayoutBounds
        if boundsChanged {
            lastLayoutBounds = bounds
            dotGridLayer.frame = bounds
            dotGridLayer.path = Self.makeDotGridPath(in: bounds, spacing: 44, radius: 1.5)
            dotGridLayer.shouldRasterize = true
            dotGridLayer.rasterizationScale = scale

            vignetteLayer.frame = bounds
            vignetteLayer.shouldRasterize = true
            vignetteLayer.rasterizationScale = scale

            let bloomSize = min(maxDim * 0.52, 620)
            edgeBloomLayer.bounds = CGRect(x: 0, y: 0, width: bloomSize, height: bloomSize)
        }

        for blob in auraBlobs {
            let size = maxDim * blob.sizeRatio
            blob.layer.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            let start = CGPoint(
                x: bounds.width * (blob.baseX - blob.driftX),
                y: bounds.height * (blob.baseY - blob.driftY)
            )
            let end = CGPoint(
                x: bounds.width * (blob.baseX + blob.driftX),
                y: bounds.height * (blob.baseY + blob.driftY)
            )
            blob.layer.position = start
            if boundsChanged || blob.layer.animation(forKey: "blobDrift") == nil {
                blob.layer.removeAnimation(forKey: "blobDrift")
                let drift = CABasicAnimation(keyPath: "position")
                drift.fromValue = start
                drift.toValue = end
                drift.duration = blob.duration
                drift.autoreverses = true
                drift.repeatCount = .infinity
                drift.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                blob.layer.add(drift, forKey: "blobDrift")
            }
        }
        CATransaction.commit()
    }

    func step(frame: ScreensaverFrameContext) {
        let half = frame.spotlightStage.container.bounds.width * 0.5
        var pos = frame.spotlightStage.container.position
        pos.x += velocity.x * frame.dt
        pos.y += velocity.y * frame.dt

        var bouncedX = false
        var bouncedY = false
        var contactX = pos.x
        var contactY = pos.y

        if pos.x <= half {
            pos.x = half
            velocity.x = abs(velocity.x)
            bouncedX = true
            contactX = 0
        } else if pos.x >= frame.width - half {
            pos.x = frame.width - half
            velocity.x = -abs(velocity.x)
            bouncedX = true
            contactX = frame.width
        }
        if pos.y <= half {
            pos.y = half
            velocity.y = abs(velocity.y)
            bouncedY = true
            contactY = 0
        } else if pos.y >= frame.height - half {
            pos.y = frame.height - half
            velocity.y = -abs(velocity.y)
            bouncedY = true
            contactY = frame.height
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        frame.spotlightStage.container.position = pos
        CATransaction.commit()

        if bouncedX || bouncedY {
            triggerEdgeBloom(
                at: CGPoint(x: contactX, y: contactY),
                isCornerHit: bouncedX && bouncedY
            )
            if !frame.items.isEmpty {
                bounceCount += 1
                if bounceCount.isMultiple(of: 3) {
                    onRequestAdvanceSpotlight()
                }
            }
        }
    }

    func updatePalette(_ palette: ScreensaverPalette, item: ScreensaverGameItem?, animated: Bool) {
        let resolved = palette.resolvedColors(minSaturation: 0.48, minBrightness: 0.52)
        currentAccent = resolved.primary
        let colors = [resolved.primary, resolved.secondary, resolved.tertiary]

        for (idx, blob) in auraBlobs.enumerated() {
            let color = colors[idx % colors.count]
            let target: [CGColor] = [
                color.withAlphaComponent(0.16).cgColor,
                color.withAlphaComponent(0.06).cgColor,
                NSColor.clear.cgColor,
            ]
            if animated {
                let from = blob.layer.presentation()?.colors ?? blob.layer.colors ?? target
                blob.layer.animateKeyPath(
                    "colors",
                    from: from,
                    to: target,
                    duration: 1.6,
                    timing: CAMediaTimingFunction(name: .easeInEaseOut)
                )
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            blob.layer.colors = target
            CATransaction.commit()
        }
    }

    func clear() {
        edgeBloomLayer.removeAllAnimations()
        edgeBloomLayer.removeFromSuperlayer()
        vignetteLayer.removeFromSuperlayer()
        dotGridLayer.removeFromSuperlayer()
        for blob in auraBlobs {
            blob.layer.removeAllAnimations()
            blob.layer.removeFromSuperlayer()
        }
        auraBlobs.removeAll()
        lastLayoutBounds = .zero
        bounceCount = 0
    }

    private func buildAuraBlobs() {
        let specs: [(bx: CGFloat, by: CGFloat, dx: CGFloat, dy: CGFloat, dur: CFTimeInterval, size: CGFloat)] = [
            (0.28, 0.62, 0.08, 0.06, 14.0, 0.58),
            (0.72, 0.36, 0.07, 0.08, 17.5, 0.54),
            (0.50, 0.70, 0.10, 0.05, 19.0, 0.50),
        ]
        for spec in specs {
            let gradient = CAGradientLayer()
            gradient.type = .radial
            gradient.startPoint = CGPoint(x: 0.5, y: 0.5)
            gradient.endPoint = CGPoint(x: 1.0, y: 1.0)
            gradient.locations = [0.0, 0.52, 1.0]
            rootLayer.addSublayer(gradient)
            auraBlobs.append(
                AuraBlob(
                    layer: gradient,
                    baseX: spec.bx,
                    baseY: spec.by,
                    driftX: spec.dx,
                    driftY: spec.dy,
                    duration: spec.dur,
                    sizeRatio: spec.size
                )
            )
        }
    }

    private func buildDotGrid() {
        dotGridLayer.fillColor = NSColor(white: 1.0, alpha: 0.055).cgColor
        dotGridLayer.strokeColor = nil
        rootLayer.addSublayer(dotGridLayer)
    }

    private func buildVignette() {
        vignetteLayer.type = .radial
        vignetteLayer.startPoint = CGPoint(x: 0.5, y: 0.5)
        vignetteLayer.endPoint = CGPoint(x: 1.05, y: 1.05)
        vignetteLayer.locations = [0.0, 0.62, 1.0]
        vignetteLayer.colors = [
            NSColor.clear.cgColor,
            NSColor.black.withAlphaComponent(0.18).cgColor,
            NSColor.black.withAlphaComponent(0.58).cgColor,
        ]
        rootLayer.addSublayer(vignetteLayer)
    }

    private func buildEdgeBloom() {
        edgeBloomLayer.type = .radial
        edgeBloomLayer.startPoint = CGPoint(x: 0.5, y: 0.5)
        edgeBloomLayer.endPoint = CGPoint(x: 1.0, y: 1.0)
        edgeBloomLayer.locations = [0.0, 0.48, 1.0]
        edgeBloomLayer.opacity = 0
        rootLayer.addSublayer(edgeBloomLayer)
    }

    private func triggerEdgeBloom(at point: CGPoint, isCornerHit: Bool) {
        let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
        let peakOpacity: Float = isCornerHit ? 0.62 : 0.42
        let endScale: CGFloat = isCornerHit ? 1.45 : 1.15
        let duration: CFTimeInterval = isCornerHit ? 1.1 : 0.85

        edgeBloomLayer.removeAllAnimations()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        edgeBloomLayer.colors = [
            currentAccent.withAlphaComponent(0.45).cgColor,
            currentAccent.withAlphaComponent(0.16).cgColor,
            NSColor.clear.cgColor,
        ]
        edgeBloomLayer.position = point
        edgeBloomLayer.opacity = 0
        edgeBloomLayer.transform = CATransform3DIdentity
        CATransaction.commit()

        edgeBloomLayer.animateKeyPath(
            "opacity",
            from: peakOpacity,
            to: Float(0.0),
            duration: duration,
            timing: timing
        )
        edgeBloomLayer.animateKeyPath(
            "transform",
            from: NSValue(caTransform3D: CATransform3DMakeScale(0.85, 0.85, 1)),
            to: NSValue(caTransform3D: CATransform3DMakeScale(endScale, endScale, 1)),
            duration: duration,
            timing: timing
        )
    }

    private static func makeDotGridPath(in bounds: CGRect, spacing: CGFloat, radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let diameter = radius * 2
        let startX = (bounds.width.truncatingRemainder(dividingBy: spacing)) * 0.5
        let startY = (bounds.height.truncatingRemainder(dividingBy: spacing)) * 0.5
        var y = startY
        while y < bounds.height {
            var x = startX
            while x < bounds.width {
                path.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: diameter, height: diameter))
                x += spacing
            }
            y += spacing
        }
        return path
    }
}
