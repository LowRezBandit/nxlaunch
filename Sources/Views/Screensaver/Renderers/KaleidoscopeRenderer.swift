import AppKit
import QuartzCore

/// Symmetric geometric mandala renderer seeded by the spotlighted game.
final class KaleidoscopeRenderer: ScreensaverRenderer {
    private struct Ring {
        let replicator: CAReplicatorLayer
        let shardLayer: CAShapeLayer
        let accentShardLayer: CAShapeLayer
        let arcLayer: CAShapeLayer
        let motif: KaleidoscopeMotif
        let accentMotif: KaleidoscopeMotif
        let arcStyle: KaleidoscopeArcStyle
        let baseRadiusRatio: CGFloat
        let rotationSpeed: CGFloat
        let baseScale: CGFloat
        let phase: CGFloat
    }

    let rootLayer = CALayer()
    private let nightSky = FireworksNightSky()
    private let glowCache = FireworksGlowCache()
    private let mandalaContainer = CALayer()
    private let coreGlowLayer = CALayer()
    private var rings: [Ring] = []
    private var coreLayer: CAShapeLayer?
    private var foldCount = 8
    private var corePoints = 8
    private var transitionToken = UUID()
    private var lastFrameTime: CFTimeInterval?

    init() {
        nightSky.container.zPosition = -1
        nightSky.container.opacity = 0.34
        rootLayer.addSublayer(nightSky.container)
        rootLayer.addSublayer(mandalaContainer)
        coreGlowLayer.opacity = 0.18
        mandalaContainer.addSublayer(coreGlowLayer)
    }

    func build(in context: ScreensaverRenderContext) {
        build(
            bounds: context.bounds,
            seedTitle: context.spotlightItem?.entry.title ?? "nxLaunch",
            primary: context.palette.primary,
            secondary: context.palette.secondary,
            tertiary: context.palette.tertiary
        )
    }

    func build(
        bounds: CGRect,
        seedTitle: String,
        primary: NSColor,
        secondary: NSColor? = nil,
        tertiary: NSColor? = nil
    ) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clear()

        var rng = SeededGenerator(seed: kaleidoscopeSeed(title: seedTitle))
        let foldOptions = [6, 8, 10, 12]
        foldCount = foldOptions.randomElement(using: &rng) ?? 8
        corePoints = foldOptions.randomElement(using: &rng) ?? foldCount
        let foldAngle = (CGFloat.pi * 2.0) / CGFloat(foldCount)

        let ringCount = Int.random(in: 3 ... 4, using: &rng)
        let radiusSpan: [CGFloat] = ringCount == 4 ? [0.14, 0.24, 0.35, 0.45] : [0.16, 0.30, 0.44]
        let motifs = KaleidoscopeMotif.allCases
        let arcStyles = KaleidoscopeArcStyle.allCases

        nightSky.build(in: bounds, count: 26, minYFraction: 0.02)
        nightSky.container.zPosition = -1
        nightSky.container.opacity = 0.34

        let core = CAShapeLayer()
        core.lineWidth = 1.8
        mandalaContainer.addSublayer(core)
        coreLayer = core

        for idx in 0 ..< ringCount {
            let replicator = CAReplicatorLayer()
            replicator.instanceCount = foldCount
            replicator.instanceTransform = CATransform3DMakeRotation(foldAngle, 0, 0, 1)
            mandalaContainer.addSublayer(replicator)

            let shardLayer = CAShapeLayer()
            shardLayer.lineWidth = 1.9
            replicator.addSublayer(shardLayer)

            let accentShardLayer = CAShapeLayer()
            accentShardLayer.lineWidth = 1.1
            replicator.addSublayer(accentShardLayer)

            let arcStyle = arcStyles.randomElement(using: &rng) ?? .arc
            let arcLayer = CAShapeLayer()
            arcLayer.fillColor = nil
            arcLayer.lineWidth = 1.25
            arcLayer.lineCap = .round
            if arcStyle == .dashedOrbit {
                arcLayer.lineDashPattern = [4, 7]
            }
            replicator.addSublayer(arcLayer)

            let direction: CGFloat = idx.isMultiple(of: 2) ? 1.0 : -1.0
            rings.append(
                Ring(
                    replicator: replicator,
                    shardLayer: shardLayer,
                    accentShardLayer: accentShardLayer,
                    arcLayer: arcLayer,
                    motif: motifs.randomElement(using: &rng) ?? .lotus,
                    accentMotif: motifs.randomElement(using: &rng) ?? .crystal,
                    arcStyle: arcStyle,
                    baseRadiusRatio: radiusSpan[idx] + CGFloat.random(in: -0.015 ... 0.015, using: &rng),
                    rotationSpeed: direction * CGFloat.random(in: 0.04 ... 0.13, using: &rng),
                    baseScale: 1.0,
                    phase: CGFloat.random(in: 0 ... (CGFloat.pi * 2.0), using: &rng)
                )
            )
        }

        layout(in: bounds)
        updatePalette(primary: primary, secondary: secondary, tertiary: tertiary, animated: false)
        step(now: CACurrentMediaTime(), width: max(bounds.width, 1280), height: max(bounds.height, 800))
        CATransaction.commit()
    }

    func transitionSpotlight(
        to item: ScreensaverGameItem,
        palette: ScreensaverPalette,
        bounds: CGRect,
        animated: Bool,
        isCurrentGame: @escaping (_ titleID: String) -> Bool
    ) {
        let titleID = item.entry.titleID
        if animated {
            transition(
                bounds: bounds,
                seedTitle: item.entry.title,
                primary: palette.primary,
                secondary: palette.secondary,
                tertiary: palette.tertiary,
                shouldContinue: { isCurrentGame(titleID) }
            )
        } else {
            build(
                bounds: bounds,
                seedTitle: item.entry.title,
                primary: palette.primary,
                secondary: palette.secondary,
                tertiary: palette.tertiary
            )
        }
    }

    func transition(
        bounds: CGRect,
        seedTitle: String,
        primary: NSColor,
        secondary: NSColor? = nil,
        tertiary: NSColor? = nil,
        shouldContinue: @escaping () -> Bool
    ) {
        let token = UUID()
        transitionToken = token

        let fadeOut = CABasicAnimation(keyPath: "opacity")
        fadeOut.fromValue = mandalaContainer.presentation()?.opacity ?? mandalaContainer.opacity
        fadeOut.toValue = 0.0
        fadeOut.duration = 0.45
        fadeOut.timingFunction = CAMediaTimingFunction(name: .easeOut)
        fadeOut.fillMode = .forwards
        fadeOut.isRemovedOnCompletion = false

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, shouldContinue(), transitionToken == token else { return }
            let fadeIn = CABasicAnimation(keyPath: "opacity")
            fadeIn.fromValue = 0.0
            fadeIn.toValue = 1.0
            fadeIn.duration = 0.65
            fadeIn.timingFunction = CAMediaTimingFunction(name: .easeIn)

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            build(bounds: bounds, seedTitle: seedTitle, primary: primary, secondary: secondary, tertiary: tertiary)
            mandalaContainer.opacity = 1.0
            mandalaContainer.add(fadeIn, forKey: "kaleidoscopeMorphFade")
            CATransaction.commit()
        }
        mandalaContainer.opacity = 0.0
        mandalaContainer.add(fadeOut, forKey: "kaleidoscopeMorphFade")
        CATransaction.commit()
    }

    func layout(in bounds: CGRect) {
        rootLayer.frame = bounds
        let w = max(bounds.width, 1280)
        let h = max(bounds.height, 800)
        let minDim = min(w, h)
        let center = CGPoint(x: minDim * 0.5, y: minDim * 0.5)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        nightSky.layout(in: bounds)
        mandalaContainer.bounds = CGRect(x: 0, y: 0, width: minDim, height: minDim)
        // Slightly offset right so the left-side clock and HUD remain unobstructed
        mandalaContainer.position = CGPoint(x: w * 0.60, y: h * 0.50)

        let glowSide = minDim * 0.36
        coreGlowLayer.bounds = CGRect(x: 0, y: 0, width: glowSide, height: glowSide)
        coreGlowLayer.position = center

        if let core = coreLayer {
            let coreRadius = minDim * 0.065
            core.bounds = CGRect(
                x: -coreRadius, y: -coreRadius, width: coreRadius * 2, height: coreRadius * 2
            )
            core.position = center
        }

        for ring in rings {
            ring.replicator.bounds = mandalaContainer.bounds
            ring.replicator.position = center
            ring.shardLayer.frame = mandalaContainer.bounds
            ring.accentShardLayer.frame = mandalaContainer.bounds
            ring.arcLayer.frame = mandalaContainer.bounds
        }
        CATransaction.commit()
    }

    func updatePalette(_ palette: ScreensaverPalette, item: ScreensaverGameItem?, animated: Bool) {
        updatePalette(
            primary: palette.primary,
            secondary: palette.secondary,
            tertiary: palette.tertiary,
            animated: animated
        )
    }

    func updatePalette(
        primary: NSColor,
        secondary: NSColor? = nil,
        tertiary: NSColor? = nil,
        animated: Bool
    ) {
        let (h, s, b) = primary.screensaverHSB(minSaturation: 0.65, minBrightness: 0.62)

        let slot0: NSColor = if let secondary {
            Self.normalizedPaletteColor(secondary)
        } else {
            NSColor(
                hue: (h + 0.94).truncatingRemainder(dividingBy: 1.0),
                saturation: s,
                brightness: min(b * 1.05, 1),
                alpha: 1
            )
        }
        let slot1 = NSColor(hue: h, saturation: s, brightness: b, alpha: 1)
        let slot2: NSColor = if let tertiary {
            Self.normalizedPaletteColor(tertiary)
        } else {
            NSColor(
                hue: (h + 0.08).truncatingRemainder(dividingBy: 1.0),
                saturation: s * 0.88,
                brightness: min(b * 1.12, 1),
                alpha: 1
            )
        }

        let palette: [NSColor] = [slot0, slot1, slot2]
        glowCache.rebuild(primary: palette[1], secondary: palette[0], tertiary: palette[2], white: Theme.nxWhite)
        coreGlowLayer.contents = glowCache.sprite(for: palette[1])

        let coreFill = palette[1].withAlphaComponent(0.22).cgColor
        let coreStroke = palette[1].withAlphaComponent(0.75).cgColor
        if let core = coreLayer {
            if animated {
                animateShapeColor(layer: core, keyPath: "fillColor", to: coreFill)
                animateShapeColor(layer: core, keyPath: "strokeColor", to: coreStroke)
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            core.fillColor = coreFill
            core.strokeColor = coreStroke
            CATransaction.commit()
        }

        for (idx, ring) in rings.enumerated() {
            let color = palette[idx % palette.count]
            let secondary = palette[(idx + 1) % palette.count]
            let shardFill = color.withAlphaComponent(0.15 + CGFloat(idx) * 0.03).cgColor
            let shardStroke = color.withAlphaComponent(0.58 + CGFloat(idx) * 0.08).cgColor
            let accentFill = secondary.withAlphaComponent(0.22).cgColor
            let accentStroke = secondary.withAlphaComponent(0.50).cgColor
            let arcStroke = secondary.withAlphaComponent(0.38).cgColor

            if animated {
                animateShapeColor(layer: ring.shardLayer, keyPath: "fillColor", to: shardFill)
                animateShapeColor(layer: ring.shardLayer, keyPath: "strokeColor", to: shardStroke)
                animateShapeColor(layer: ring.accentShardLayer, keyPath: "fillColor", to: accentFill)
                animateShapeColor(layer: ring.accentShardLayer, keyPath: "strokeColor", to: accentStroke)
                animateShapeColor(layer: ring.arcLayer, keyPath: "strokeColor", to: arcStroke)
            }

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            ring.shardLayer.fillColor = shardFill
            ring.shardLayer.strokeColor = shardStroke
            ring.accentShardLayer.fillColor = accentFill
            ring.accentShardLayer.strokeColor = accentStroke
            ring.arcLayer.strokeColor = arcStroke
            CATransaction.commit()
        }
    }

    func step(frame: ScreensaverFrameContext) {
        step(now: frame.now, width: frame.width, height: frame.height)
    }

    func step(now: CFTimeInterval, width: CGFloat, height: CGFloat) {
        let dt = lastFrameTime.map { max(0, min(now - $0, 0.05)) } ?? 0
        lastFrameTime = now
        let t = CGFloat(now)
        let minDim = min(width, height)
        let center = CGPoint(x: minDim * 0.5, y: minDim * 0.5)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        nightSky.step(now: now, dt: CGFloat(dt))
        if let core = coreLayer {
            let coreRadius = minDim * 0.065
            let coreMorph = 0.5 + 0.5 * sin(t * 0.45)
            core.path = KaleidoscopePaths.morphingRosettePath(
                radius: coreRadius,
                pinch: 0.34 * coreMorph,
                points: corePoints
            )
            core.setAffineTransform(CGAffineTransform(rotationAngle: t * 0.09))
        }

        let foldAngle = (CGFloat.pi * 2.0) / CGFloat(max(foldCount, 1))
        for (idx, ring) in rings.enumerated() {
            let angle = t * ring.rotationSpeed + ring.phase
            let sign: CGFloat = idx.isMultiple(of: 2) ? 1.0 : -1.0
            let breath = ring.baseScale + sign * 0.065 * sin(t * 0.42 + ring.phase)
            ring.replicator.transform = CATransform3DScale(
                CATransform3DMakeRotation(angle, 0, 0, 1),
                breath,
                breath,
                1
            )
            if ring.arcStyle == .dashedOrbit {
                ring.arcLayer.lineDashPhase = t * (sign * 10.0)
            }

            let morphA = 0.5 + 0.5 * sin(t * 0.30 + ring.phase)
            let morphB = 0.5 + 0.5 * cos(t * 0.22 + ring.phase * 1.4)
            let radius = minDim * ring.baseRadiusRatio * (0.94 + 0.12 * morphB)
            let morph = (a: morphA, b: morphB)

            ring.shardLayer.path = KaleidoscopePaths.motifPath(
                motif: ring.motif, center: center, radius: radius, scale: 1.0, morph: morph
            )
            ring.accentShardLayer.path = KaleidoscopePaths.motifPath(
                motif: ring.accentMotif,
                center: center,
                radius: radius * (0.72 + 0.08 * morphA),
                scale: 0.55,
                morph: (a: 1.0 - morphB, b: morphA)
            )
            ring.arcLayer.path = KaleidoscopePaths.arcPath(
                style: ring.arcStyle,
                center: center,
                radius: radius * (0.88 + 0.10 * morphA),
                foldAngle: foldAngle,
                morph: morph
            )
        }
        CATransaction.commit()
    }

    func clear() {
        transitionToken = UUID()
        lastFrameTime = nil
        nightSky.clear()
        glowCache.clear()
        coreGlowLayer.contents = nil
        mandalaContainer.removeAllAnimations()
        mandalaContainer.opacity = 1.0
        for ring in rings {
            ring.replicator.removeFromSuperlayer()
        }
        rings.removeAll()
        coreLayer?.removeFromSuperlayer()
        coreLayer = nil
    }

    private static func normalizedPaletteColor(_ color: NSColor) -> NSColor {
        let (h, s, b) = color.screensaverHSB(minSaturation: 0.65, minBrightness: 0.62)
        return NSColor(hue: h, saturation: s, brightness: b, alpha: 1)
    }

    private func kaleidoscopeSeed(title: String, date: Date = Date()) -> UInt64 {
        let input = "\(Int(date.timeIntervalSince1970)):\(title)"
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in input.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return hash
    }

    private func animateShapeColor(layer: CAShapeLayer, keyPath: String, to target: CGColor) {
        let anim = CABasicAnimation(keyPath: keyPath)
        anim.fromValue = layer.value(forKey: keyPath)
        anim.toValue = target
        anim.duration = 2.2
        anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(anim, forKey: "kaleidoscope_\(keyPath)")
    }
}
