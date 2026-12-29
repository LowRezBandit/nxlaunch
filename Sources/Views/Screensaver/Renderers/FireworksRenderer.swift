import AppKit
import QuartzCore

/// Ambient firework display colored by the spotlighted game's 3-color icon palette,
/// with occasional crisp plain-white bursts, varied shell sizes, shapes, and volleys.
final class FireworksRenderer: ScreensaverRenderer {
    private typealias ShellSize = FireworksShellSize

    private enum BurstShape: CaseIterable {
        case chrysanthemum
        case ring
        case doubleRing
        case willow
        case star
        case palm
        case crossette
    }

    private struct Rocket {
        let headLayer: CALayer
        let tailLayer: CAShapeLayer
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
        var age: Double
        var trailPoints: [CGPoint]
        let maxTrailPoints: Int
        let tailWidth: CGFloat
        let wobbleAmplitude: CGFloat
        let wobbleFrequency: Double
        let wobblePhase: Double
        let targetY: CGFloat
        let color: NSColor
        let isWhite: Bool
        let size: ShellSize
        let shape: BurstShape
        let flickersAtEnd: Bool
        let isDistant: Bool
        let initialSpeed: CGFloat
    }

    private struct Spark {
        let layer: CALayer
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
        var age: CFTimeInterval
        let lifetime: CFTimeInterval
        let peakOpacity: Float
        let dragMultiplier: CGFloat
        let gravityMultiplier: CGFloat
        let flickersAtEnd: Bool
        let flickerPhase: Double
        let color: NSColor
        let isGlow: Bool
        var cooledToColor: Bool
        var splitAge: CFTimeInterval?
    }

    private struct Flash {
        let layer: CALayer
        var age: CFTimeInterval
        let lifetime: CFTimeInterval
    }

    let rootLayer = CALayer()
    private let nightSky = FireworksNightSky()
    private let horizonBounceLayer = CAGradientLayer()
    private let glowCache = FireworksGlowCache()
    private let smokeGlowCache = FireworksGlowCache(softHalo: true)
    private var sparkPool: [CALayer] = []
    private var rockets: [Rocket] = []
    private var sparks: [Spark] = []
    private var flashes: [Flash] = []
    private var activeColors: (primary: NSColor, secondary: NSColor, tertiary: NSColor) = (
        Theme.nxWhite,
        Theme.nxWhite,
        Theme.nxWhite
    )
    private var nextLaunchCountdown: CFTimeInterval = 0.1
    private var finaleCountdown: CFTimeInterval = Double.random(in: 24 ... 32)
    private var elapsed: CFTimeInterval = 0
    private var horizonPulse: Float = 0
    private var burstCount = 0
    private var uiScale: CGFloat = 1.0

    private static let maxSparks = 1000
    private static let gravity: CGFloat = 155
    private static let rocketDrag: CGFloat = 0.26
    private static let rocketGravity: CGFloat = 155 * 0.90
    private static let rocketBurstVy: CGFloat = 55
    private static let sparkDrag: CGFloat = 1.65
    private static let whiteColor = NSColor(white: 0.98, alpha: 1.0)

    func build(in context: ScreensaverRenderContext) {
        build(bounds: context.bounds, palette: context.palette)
    }

    func build(bounds: CGRect, palette: ScreensaverPalette) {
        CATransaction.withoutActions {
            clear()

            uiScale = UIScale.factor(for: bounds.size)
            rootLayer.frame = bounds
            nightSky.build(in: bounds)
            rootLayer.addSublayer(nightSky.container)
            horizonBounceLayer.type = .axial
            horizonBounceLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
            horizonBounceLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
            horizonBounceLayer.frame = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height * 0.36)
            horizonBounceLayer.opacity = 0
            rootLayer.addSublayer(horizonBounceLayer)
            activeColors = palette.resolvedColors(minSaturation: 0.70, minBrightness: 0.78)
            glowCache.rebuild(
                primary: activeColors.primary,
                secondary: activeColors.secondary,
                tertiary: activeColors.tertiary,
                white: Self.whiteColor
            )
            smokeGlowCache.rebuild(
                primary: activeColors.primary,
                secondary: activeColors.secondary,
                tertiary: activeColors.tertiary,
                white: Self.whiteColor
            )
            let w = max(bounds.width, 1280)
            let h = max(bounds.height, 800)

            // Seed 3 staggered rockets so the sky fills right away.
            spawnRocket(width: w, height: h, initialYFraction: 0.55)
            spawnRocket(width: w, height: h, initialYFraction: 0.28)
            spawnRocket(width: w, height: h, initialYFraction: 0.05)
            nextLaunchCountdown = 0.45
            finaleCountdown = Double.random(in: 18 ... 28)
            elapsed = 0

        }
    }

    func layout(in bounds: CGRect) {
        uiScale = UIScale.factor(for: bounds.size)
        rootLayer.frame = bounds
        nightSky.layout(in: bounds)
        horizonBounceLayer.frame = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height * 0.36)
    }

    func updatePalette(_ palette: ScreensaverPalette, item: ScreensaverGameItem?, animated: Bool) {
        activeColors = palette.resolvedColors(minSaturation: 0.70, minBrightness: 0.78)
        glowCache.rebuild(
            primary: activeColors.primary,
            secondary: activeColors.secondary,
            tertiary: activeColors.tertiary,
            white: Self.whiteColor
        )
        smokeGlowCache.rebuild(
            primary: activeColors.primary,
            secondary: activeColors.secondary,
            tertiary: activeColors.tertiary,
            white: Self.whiteColor
        )
    }

    func step(frame: ScreensaverFrameContext) {
        let dt = CGFloat(min(frame.dt, 0.05))
        guard dt > 0 else { return }

        let w = max(frame.width, 1280)
        let h = max(frame.height, 800)

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        nightSky.step(now: frame.now, dt: dt)

        if horizonPulse > 0 {
            horizonPulse = max(0, horizonPulse - Float(frame.dt / 0.34))
            horizonBounceLayer.opacity = horizonPulse
        } else if horizonBounceLayer.opacity != 0 {
            horizonBounceLayer.opacity = 0
        }

        elapsed += frame.dt
        let energy = 0.5 + 0.5 * sin(elapsed * (2 * .pi / 28.0))

        finaleCountdown -= frame.dt
        nextLaunchCountdown -= frame.dt
        if finaleCountdown <= 0, rockets.count <= 4 {
            spawnFinaleSalvo(width: w, height: h)
            finaleCountdown = Double.random(in: 26 ... 34)
            nextLaunchCountdown = 1.65
        } else if nextLaunchCountdown <= 0, rockets.count < 6 {
            let volleyChance = 0.14 + energy * 0.34
            let isVolley = Double.random(in: 0 ..< 1) < volleyChance && rockets.count <= 3
            if isVolley, Double.random(in: 0 ..< 1) < 0.55 {
                // Synchronized 3-shell fan salute angled outward from center.
                let fanSpecs: [(xFrac: CGFloat, vx: CGFloat, size: ShellSize)] = [
                    (0.30, -95, .medium),
                    (0.50, 0, .grand),
                    (0.70, 95, .medium),
                ]
                for (i, spec) in fanSpecs.enumerated() {
                    spawnRocket(
                        width: w,
                        height: h,
                        initialYFraction: CGFloat(i == 1 ? 0.04 : 0.0),
                        forcedSize: spec.size,
                        forcedColor: i == 1 ? Self.whiteColor : paletteColor(at: i),
                        forcedXFraction: spec.xFrac,
                        forcedVx: spec.vx
                    )
                }
            } else {
                let launchCount = isVolley ? Int.random(in: 2 ... 3) : 1
                for i in 0 ..< launchCount {
                    spawnRocket(
                        width: w,
                        height: h,
                        initialYFraction: isVolley ? CGFloat(i) * 0.05 : 0.0
                    )
                }
            }
            let minInterval = 1.05 - energy * 0.73
            let maxInterval = 1.50 - energy * 0.92
            nextLaunchCountdown = isVolley
                ? Double.random(in: (minInterval + 0.55) ... (maxInterval + 0.60))
                : Double.random(in: minInterval ... maxInterval)
        }

        stepRockets(dt: dt)
        stepSparks(dt: dt, frameDt: frame.dt)
        stepFlashes(frameDt: frame.dt)

        CATransaction.commit()
    }

    private func spawnFinaleSalvo(width: CGFloat, height: CGFloat) {
        // Choreographed wide fan sweep with grand white centerpiece.
        let count = Int.random(in: 5 ... 7)
        let centerIndex = count / 2
        for i in 0 ..< count {
            let t = count > 1 ? CGFloat(i) / CGFloat(count - 1) : 0.5
            let xFrac = 0.14 + t * 0.72
            let fanVx = (t - 0.5) * 180
            let isCenter = i == centerIndex
            let forcedSize: ShellSize = isCenter || i.isMultiple(of: 2) ? .grand : .medium
            let yStagger = (1.0 - abs(t - 0.5) * 2.0) * 0.07
            spawnRocket(
                width: width,
                height: height,
                initialYFraction: yStagger,
                forcedSize: forcedSize,
                forcedColor: isCenter ? Self.whiteColor : paletteColor(at: i),
                forcedXFraction: xFrac,
                forcedVx: fanVx
            )
        }
    }

    func clear() {
        nightSky.clear()
        glowCache.clear()
        smokeGlowCache.clear()
        for rocket in rockets {
            rocket.headLayer.removeFromSuperlayer()
            rocket.tailLayer.removeFromSuperlayer()
        }
        for spark in sparks {
            spark.layer.removeFromSuperlayer()
        }
        for layer in sparkPool {
            layer.removeFromSuperlayer()
        }
        for flash in flashes {
            flash.layer.removeFromSuperlayer()
        }
        rockets.removeAll()
        sparks.removeAll()
        sparkPool.removeAll()
        flashes.removeAll()
        rootLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
        burstCount = 0
        elapsed = 0
        nextLaunchCountdown = 0.1
    }

    private func pickBurstColor() -> (color: NSColor, isWhite: Bool) {
        burstCount += 1
        // Roughly 1 in 5 bursts is crisp plain white.
        if burstCount.isMultiple(of: 5) {
            return (Self.whiteColor, true)
        }
        return (paletteColor(at: Int.random(in: 0 ..< 3)), false)
    }

    private func paletteColor(at index: Int) -> NSColor {
        switch index % 3 {
        case 0: activeColors.primary
        case 1: activeColors.secondary
        default: activeColors.tertiary
        }
    }

    private func pickShellSize() -> ShellSize {
        let roll = Int.random(in: 0 ..< 10)
        if roll < 3 {
            return .small
        }
        if roll < 8 {
            return .medium
        }
        return .grand
    }

    private static func launchVelocity(forRise rise: CGFloat) -> CGFloat {
        FireworksSparkAnimator.launchVelocity(
            forRise: rise,
            rocketDrag: rocketDrag,
            rocketGravity: rocketGravity,
            rocketBurstVy: rocketBurstVy
        )
    }

    private func spawnRocket(
        width: CGFloat,
        height: CGFloat,
        initialYFraction: CGFloat,
        forcedSize: ShellSize? = nil,
        forcedColor: NSColor? = nil,
        forcedXFraction: CGFloat? = nil,
        forcedVx: CGFloat? = nil
    ) {
        let color: NSColor
        let isWhite: Bool
        if let forcedColor {
            color = forcedColor
            isWhite = forcedColor == Self.whiteColor
        } else {
            (color, isWhite) = pickBurstColor()
        }
        let size = forcedSize ?? pickShellSize()
        let isDistant = forcedSize == nil && Int.random(in: 0 ..< 5) == 0
        let shape = BurstShape.allCases.randomElement() ?? .chrysanthemum
        let x = forcedXFraction.map { width * $0 } ?? CGFloat.random(in: width * 0.12 ... width * 0.88)
        let targetY = if isDistant {
            CGFloat.random(in: height * 0.68 ... height * 0.90)
        } else {
            switch size {
            case .small: CGFloat.random(in: height * 0.48 ... height * 0.70)
            case .medium: CGFloat.random(in: height * 0.60 ... height * 0.82)
            case .grand: CGFloat.random(in: height * 0.70 ... height * 0.88)
            }
        }
        let startY = max(0, targetY * initialYFraction)
        let vx = (forcedVx ?? CGFloat.random(in: -48 ... 48)) * uiScale
        let scaledRise = uiScale > 0 ? (targetY - startY) / uiScale : (targetY - startY)
        let vy = Self.launchVelocity(forRise: scaledRise) * uiScale * CGFloat.random(in: 0.96 ... 1.06)
        let flickersAtEnd = !isDistant && Int.random(in: 0 ..< 10) < 4

        let maxTrailPoints = switch size {
        case .small: Int.random(in: 10 ... 20)
        case .medium: Int.random(in: 14 ... 28)
        case .grand: Int.random(in: 20 ... 40)
        }
        let baseTailWidth = if isDistant {
            CGFloat.random(in: 1.5 ... 2.2)
        } else if size == .grand {
            CGFloat.random(in: 3.4 ... 4.4)
        } else {
            CGFloat.random(in: 2.4 ... 3.6)
        }
        let tailWidth = baseTailWidth * uiScale
        let hasWobble = Int.random(in: 0 ..< 4) != 0
        let wobbleAmplitude: CGFloat = hasWobble ? CGFloat.random(in: 2.2 ... 6.5) * uiScale : 0
        let wobbleFrequency = Double.random(in: 7.5 ... 15.0)
        let wobblePhase = Double.random(in: 0 ... (.pi * 2))

        let tail = CAShapeLayer()
        tail.fillColor = color.withAlphaComponent(isDistant ? 0.30 : 0.62).cgColor
        tail.strokeColor = nil
        tail.lineJoin = .round

        let headSize: CGFloat = (isDistant ? 9.0 : (size == .grand ? 18.0 : 14.0)) * uiScale
        let head = CALayer()
        head.bounds = CGRect(x: 0, y: 0, width: headSize, height: headSize)
        head.contents = glowCache.sprite(for: color)
        head.opacity = isDistant ? 0.55 : 1.0
        head.position = CGPoint(x: x, y: startY)

        rootLayer.addSublayer(tail)
        rootLayer.addSublayer(head)

        rockets.append(
            Rocket(
                headLayer: head,
                tailLayer: tail,
                x: x,
                y: startY,
                vx: vx,
                vy: vy,
                age: 0,
                trailPoints: [CGPoint(x: x, y: startY)],
                maxTrailPoints: maxTrailPoints,
                tailWidth: tailWidth,
                wobbleAmplitude: wobbleAmplitude,
                wobbleFrequency: wobbleFrequency,
                wobblePhase: wobblePhase,
                targetY: targetY,
                color: color,
                isWhite: isWhite,
                size: size,
                shape: shape,
                flickersAtEnd: flickersAtEnd,
                isDistant: isDistant,
                initialSpeed: vy
            )
        )
    }

    private func stepRockets(dt: CGFloat) {
        let dragFactor = max(0, 1 - Self.rocketDrag * dt)
        var idx = rockets.count - 1
        while idx >= 0 {
            var rocket = rockets[idx]
            rocket.age += Double(dt)
            rocket.vx *= dragFactor
            rocket.vy = rocket.vy * dragFactor - (Self.rocketGravity * uiScale) * dt
            rocket.x += rocket.vx * dt
            rocket.y += rocket.vy * dt

            // Subtle perpendicular wave/wriggle for organic ascent trails.
            let speed = max(1, hypot(rocket.vx, rocket.vy))
            let nx = -rocket.vy / speed
            let ny = rocket.vx / speed
            let wobble = rocket.wobbleAmplitude * CGFloat(sin(rocket.age * rocket.wobbleFrequency + rocket.wobblePhase))
            let renderPoint = CGPoint(x: rocket.x + nx * wobble, y: rocket.y + ny * wobble)
            rocket.headLayer.position = renderPoint

            rocket.trailPoints.append(renderPoint)
            let speedRatio = max(0.45, min(1.0, rocket.vy / rocket.initialSpeed))
            let desiredTrail = max(6, Int((CGFloat(rocket.maxTrailPoints) * speedRatio).rounded()))
            while rocket.trailPoints.count > desiredTrail {
                rocket.trailPoints.removeFirst()
            }
            rocket.tailLayer.path = FireworksSparkAnimator.buildTaperedTailPath(
                points: rocket.trailPoints,
                baseWidth: rocket.tailWidth * speedRatio
            )

            if rocket.y >= rocket.targetY || rocket.vy <= Self.rocketBurstVy * uiScale {
                rocket.headLayer.removeFromSuperlayer()
                rocket.tailLayer.removeFromSuperlayer()
                rockets.remove(at: idx)
                explode(rocket: rocket)
            } else {
                rockets[idx] = rocket
            }
            idx -= 1
        }
    }

    private func explode(rocket: Rocket) {
        let origin = CGPoint(x: rocket.x, y: rocket.y)
        let distanceScale: CGFloat = rocket.isDistant ? 0.48 : 1.0
        let baseSpeed = CGFloat.random(in: 240 ... 310) * rocket.size.speedScale * distanceScale * uiScale
        let count = rocket.isDistant ? max(18, Int.random(in: rocket.size.sparkRange) / 2) : Int.random(in: rocket.size.sparkRange)
        let flickers = rocket.flickersAtEnd

        if !rocket.isDistant, let flashSize = rocket.size.flashSize {
            spawnFlash(at: origin, diameter: flashSize * uiScale, color: rocket.color)
            spawnSmokeClouds(at: origin, color: rocket.color, size: rocket.size)
            if rocket.size == .grand {
                horizonBounceLayer.colors = [
                    rocket.color.withAlphaComponent(0.52).cgColor,
                    NSColor.clear.cgColor,
                ]
                horizonPulse = 0.50
                // Double-pop inner core for grand shells.
                let coreColor = contrastingColor(for: rocket.color, isWhite: rocket.isWhite)
                spawnRing(
                    origin: origin,
                    count: 20,
                    speed: baseSpeed * 0.38,
                    color: coreColor,
                    sizeRange: 3.0 ... 5.0,
                    lifetime: 0.85 ... 1.25,
                    flickersAtEnd: true
                )
            }
        }

        let shiftTarget: NSColor? = (!rocket.isDistant && Int.random(in: 0 ..< 5) < 2)
            ? contrastingColor(for: rocket.color, isWhite: rocket.isWhite)
            : nil

        switch rocket.shape {
        case .chrysanthemum:
            let altColor = contrastingColor(for: rocket.color, isWhite: rocket.isWhite)
            spawnSparks(
                origin: origin, count: count, baseSpeed: baseSpeed, color: rocket.color,
                secondaryColor: Int.random(in: 0 ..< 3) == 0 ? altColor : nil,
                shiftToColor: shiftTarget,
                isWhite: rocket.isWhite, sizeRange: rocket.size.sparkSizeRange,
                speedSpread: 0.36 ... 1.08, drag: 1.0, gravity: 1.0, lifetime: 1.0 ... 1.75,
                flickersAtEnd: flickers
            )
        case .ring:
            let altColor = contrastingColor(for: rocket.color, isWhite: rocket.isWhite)
            spawnRing(
                origin: origin, count: max(28, count - 8), speed: baseSpeed * 0.92,
                color: rocket.color,
                secondaryColor: Int.random(in: 0 ..< 3) == 0 ? altColor : nil,
                shiftToColor: shiftTarget,
                sizeRange: rocket.size.sparkSizeRange, lifetime: 1.05 ... 1.55,
                flickersAtEnd: flickers
            )
        case .doubleRing:
            let outerCount = max(32, count / 2 + 12)
            spawnRing(
                origin: origin, count: outerCount, speed: baseSpeed * 0.98,
                color: rocket.color, sizeRange: rocket.size.sparkSizeRange, lifetime: 1.15 ... 1.65,
                flickersAtEnd: flickers
            )
            let innerColor = rocket.isWhite ? paletteColor(at: Int.random(in: 0 ..< 3)) : Self.whiteColor
            spawnRing(
                origin: origin, count: max(20, outerCount - 10), speed: baseSpeed * 0.54,
                color: innerColor, sizeRange: rocket.size.sparkSizeRange, lifetime: 0.95 ... 1.40,
                flickersAtEnd: flickers
            )
        case .willow:
            spawnSparks(
                origin: origin, count: max(36, count - 4), baseSpeed: baseSpeed * 0.85,
                color: rocket.isWhite ? Self.whiteColor : rocket.color, isWhite: rocket.isWhite,
                sizeRange: rocket.size.sparkSizeRange, speedSpread: 0.52 ... 1.05,
                drag: 0.72, gravity: 1.25, lifetime: 1.85 ... 2.60, flickersAtEnd: flickers
            )
        case .star:
            spawnStar(
                origin: origin, count: max(40, count), baseSpeed: baseSpeed,
                color: rocket.color, sizeRange: rocket.size.sparkSizeRange, points: 5,
                flickersAtEnd: flickers
            )
        case .palm:
            let frondCount = rocket.size == .grand ? 18 : 13
            let perFrond = 4
            trimSparks(forAdding: frondCount * perFrond)
            for frondIdx in 0 ..< frondCount {
                let angle = (CGFloat(frondIdx) / CGFloat(frondCount)) * 2 * .pi + CGFloat.random(in: -0.10 ... 0.10)
                for stepIdx in 0 ..< perFrond {
                    let speed = baseSpeed * (0.66 + CGFloat(stepIdx) * 0.16)
                    addSpark(
                        origin: origin,
                        vx: cos(angle) * speed,
                        vy: sin(angle) * speed + 35,
                        color: stepIdx == perFrond - 1 && !rocket.isWhite ? Self.whiteColor : rocket.color,
                        size: CGFloat.random(in: 3.6 ... 6.2),
                        lifetime: 1.35 ... 2.05,
                        drag: 0.85,
                        gravity: 1.15,
                        glow: stepIdx == perFrond - 1,
                        flickersAtEnd: flickers
                    )
                }
            }
        case .crossette:
            spawnCrossette(origin: origin, baseSpeed: baseSpeed, color: rocket.color, size: rocket.size)
        }
    }

    private func contrastingColor(for primary: NSColor, isWhite: Bool) -> NSColor {
        if isWhite {
            return paletteColor(at: Int.random(in: 0 ..< 3))
        }
        if Int.random(in: 0 ..< 3) == 0 {
            return Self.whiteColor
        }
        let candidates = [activeColors.primary, activeColors.secondary, activeColors.tertiary].filter { $0 != primary }
        return candidates.randomElement() ?? Self.whiteColor
    }

    private func spawnCrossette(origin: CGPoint, baseSpeed: CGFloat, color: NSColor, size: ShellSize) {
        let emberCount = size == .grand ? 14 : (size == .medium ? 11 : 8)
        trimSparks(forAdding: emberCount)
        for i in 0 ..< emberCount {
            let angle = (CGFloat(i) / CGFloat(emberCount)) * 2 * .pi + CGFloat.random(in: -0.14 ... 0.14)
            let speed = baseSpeed * CGFloat.random(in: 0.56 ... 0.78)
            addSpark(
                origin: origin,
                vx: cos(angle) * speed,
                vy: sin(angle) * speed,
                color: color,
                size: CGFloat.random(in: 5.0 ... 7.2),
                lifetime: 0.85 ... 1.10,
                drag: 0.95,
                gravity: 0.85,
                glow: true,
                flickersAtEnd: false,
                splitAge: Double.random(in: 0.42 ... 0.58)
            )
        }
    }

    private func popCrossette(at origin: CGPoint, color: NSColor) {
        let subCount = 6
        trimSparks(forAdding: subCount)
        let speed = CGFloat.random(in: 95 ... 145)
        let subColor = Int.random(in: 0 ..< 4) == 0 ? Self.whiteColor : color
        for i in 0 ..< subCount {
            let angle = (CGFloat(i) / CGFloat(subCount)) * 2 * .pi + CGFloat.random(in: -0.22 ... 0.22)
            addSpark(
                origin: origin,
                vx: cos(angle) * speed,
                vy: sin(angle) * speed,
                color: subColor,
                size: CGFloat.random(in: 2.6 ... 4.0),
                lifetime: 0.65 ... 1.05,
                drag: 1.45,
                gravity: 1.15,
                glow: i.isMultiple(of: 2),
                flickersAtEnd: true
            )
        }
    }

    private func spawnSmokeClouds(at origin: CGPoint, color: NSColor, size: ShellSize) {
        let clouds = FireworksSparkAnimator.makeSmokeLayers(
            at: origin, color: color, whiteColor: Self.whiteColor,
            isGrand: size == .grand, uiScale: uiScale, smokeGlowCache: smokeGlowCache
        )
        for (layer, lifetime) in clouds {
            rootLayer.insertSublayer(layer, above: horizonBounceLayer)
            flashes.append(Flash(layer: layer, age: 0, lifetime: lifetime))
        }
    }

    private func spawnFlash(at origin: CGPoint, diameter: CGFloat, color: NSColor) {
        let size = diameter * 2.1
        let lifetime: CFTimeInterval = 0.16
        let layer = CALayer()
        layer.bounds = CGRect(x: 0, y: 0, width: size, height: size)
        layer.contents = glowCache.sprite(for: color)
        layer.opacity = 0.0
        layer.position = origin
        FireworksSparkAnimator.attachFlashAnimation(to: layer, duration: lifetime)
        rootLayer.addSublayer(layer)
        flashes.append(Flash(layer: layer, age: 0, lifetime: lifetime))
    }

    private func spawnSparks(
        origin: CGPoint,
        count: Int,
        baseSpeed: CGFloat,
        color: NSColor,
        secondaryColor: NSColor? = nil,
        shiftToColor: NSColor? = nil,
        isWhite: Bool,
        sizeRange: ClosedRange<CGFloat>,
        speedSpread: ClosedRange<CGFloat>,
        drag: CGFloat,
        gravity: CGFloat,
        lifetime: ClosedRange<CFTimeInterval>,
        flickersAtEnd: Bool
    ) {
        trimSparks(forAdding: count)
        for i in 0 ..< count {
            let angle = (CGFloat(i) / CGFloat(count)) * 2 * .pi + CGFloat.random(in: -0.14 ... 0.14)
            let speed = baseSpeed * CGFloat.random(in: speedSpread)
            let isWhiteTip = !isWhite && secondaryColor == nil && Int.random(in: 0 ..< 6) == 0
            let chosenColor: NSColor = if isWhiteTip {
                Self.whiteColor
            } else if let secondaryColor, i >= count / 2 {
                secondaryColor
            } else {
                color
            }
            addSpark(
                origin: origin,
                vx: cos(angle) * speed,
                vy: sin(angle) * speed,
                color: chosenColor,
                size: CGFloat.random(in: sizeRange),
                lifetime: lifetime,
                drag: drag,
                gravity: gravity,
                glow: i.isMultiple(of: 3),
                flickersAtEnd: flickersAtEnd,
                shiftToColor: shiftToColor
            )
        }
    }

    private func spawnRing(
        origin: CGPoint,
        count: Int,
        speed: CGFloat,
        color: NSColor,
        secondaryColor: NSColor? = nil,
        shiftToColor: NSColor? = nil,
        sizeRange: ClosedRange<CGFloat>,
        lifetime: ClosedRange<CFTimeInterval>,
        flickersAtEnd: Bool
    ) {
        trimSparks(forAdding: count)
        for i in 0 ..< count {
            let angle = (CGFloat(i) / CGFloat(count)) * 2 * .pi
            let jitter = CGFloat.random(in: 0.94 ... 1.06)
            let chosenColor = (secondaryColor != nil && !i.isMultiple(of: 2)) ? (secondaryColor ?? color) : color
            addSpark(
                origin: origin,
                vx: cos(angle) * speed * jitter,
                vy: sin(angle) * speed * jitter,
                color: chosenColor,
                size: CGFloat.random(in: sizeRange),
                lifetime: lifetime,
                drag: 1.05,
                gravity: 0.90,
                glow: i.isMultiple(of: 3),
                flickersAtEnd: flickersAtEnd,
                shiftToColor: shiftToColor
            )
        }
    }

    private func spawnStar(
        origin: CGPoint,
        count: Int,
        baseSpeed: CGFloat,
        color: NSColor,
        sizeRange: ClosedRange<CGFloat>,
        points: Int,
        flickersAtEnd: Bool
    ) {
        trimSparks(forAdding: count)
        let rotationOffset = CGFloat.random(in: 0 ... (.pi * 2))
        for i in 0 ..< count {
            let angle = (CGFloat(i) / CGFloat(count)) * 2 * .pi
            let starMod = 0.48 + 0.56 * abs(cos(CGFloat(points) * 0.5 * angle))
            let finalAngle = angle + rotationOffset
            let speed = baseSpeed * starMod * CGFloat.random(in: 0.94 ... 1.06)
            addSpark(
                origin: origin,
                vx: cos(finalAngle) * speed,
                vy: sin(finalAngle) * speed,
                color: color,
                size: CGFloat.random(in: sizeRange),
                lifetime: 1.05 ... 1.60,
                drag: 1.05,
                gravity: 0.88,
                glow: i.isMultiple(of: 2),
                flickersAtEnd: flickersAtEnd
            )
        }
    }

    private func trimSparks(forAdding incoming: Int) {
        let overflow = (sparks.count + incoming) - Self.maxSparks
        guard overflow > 0 else { return }
        let removeCount = min(overflow, sparks.count)
        for i in 0 ..< removeCount {
            recycleSparkLayer(sparks[i].layer)
        }
        sparks.removeFirst(removeCount)
    }

    private func dequeueSparkLayer() -> CALayer {
        if let reused = sparkPool.popLast() {
            reused.isHidden = false
            return reused
        }
        let layer = CALayer()
        rootLayer.addSublayer(layer)
        return layer
    }

    private func recycleSparkLayer(_ layer: CALayer) {
        layer.removeAllAnimations()
        layer.isHidden = true
        sparkPool.append(layer)
    }

    private func addSpark(
        origin: CGPoint,
        vx: CGFloat,
        vy: CGFloat,
        color: NSColor,
        size: CGFloat,
        lifetime: ClosedRange<CFTimeInterval>,
        drag: CGFloat,
        gravity: CGFloat,
        glow: Bool,
        flickersAtEnd: Bool,
        splitAge: CFTimeInterval? = nil,
        shiftToColor: NSColor? = nil
    ) {
        let layer = dequeueSparkLayer()
        let scaledSize = size * uiScale
        let renderSize = glow ? scaledSize * 2.6 : scaledSize
        let resolvedLifetime = Double.random(in: lifetime)
        let peakOpacity = Float.random(in: 0.86 ... 1.0)
        let flickerPhase = Double.random(in: 0 ... (.pi * 2))

        layer.bounds = CGRect(x: 0, y: 0, width: renderSize, height: renderSize)
        if glow {
            layer.cornerRadius = 0
            layer.backgroundColor = nil
            // Incandescent cooling: start white-hot for the first 15% of life, then reveal shell color.
            layer.contents = glowCache.sprite(for: Self.whiteColor)
        } else {
            layer.contents = nil
            layer.cornerRadius = scaledSize * 0.5
            layer.backgroundColor = color.cgColor
        }
        layer.position = origin
        layer.opacity = 0.0
        layer.transform = CATransform3DIdentity

        let animDuration = splitAge ?? resolvedLifetime
        FireworksSparkAnimator.attachSparkAnimation(
            to: layer,
            params: .init(
                origin: origin,
                vx: vx,
                vy: vy,
                duration: animDuration,
                lifetime: resolvedLifetime,
                drag: drag,
                gravity: gravity,
                sparkDrag: Self.sparkDrag,
                worldGravity: Self.gravity * uiScale,
                peakOpacity: peakOpacity,
                flickersAtEnd: flickersAtEnd,
                flickerPhase: flickerPhase,
                shiftFromColor: (!glow && shiftToColor != nil) ? color.cgColor : nil,
                shiftToColor: (!glow && shiftToColor != nil) ? shiftToColor?.cgColor : nil
            )
        )

        sparks.append(
            Spark(
                layer: layer,
                x: origin.x,
                y: origin.y,
                vx: vx,
                vy: vy,
                age: 0,
                lifetime: resolvedLifetime,
                peakOpacity: peakOpacity,
                dragMultiplier: drag,
                gravityMultiplier: gravity,
                flickersAtEnd: flickersAtEnd,
                flickerPhase: flickerPhase,
                color: color,
                isGlow: glow,
                cooledToColor: !glow || color == Self.whiteColor,
                splitAge: splitAge
            )
        )
    }

    private func stepSparks(dt: CGFloat, frameDt: CFTimeInterval) {
        var idx = sparks.count - 1
        while idx >= 0 {
            sparks[idx].age += frameDt
            let age = sparks[idx].age
            if let splitAge = sparks[idx].splitAge, age >= splitAge {
                let origin = sparks[idx].layer.presentation()?.position
                    ?? CGPoint(x: sparks[idx].x, y: sparks[idx].y)
                let color = sparks[idx].color
                recycleSparkLayer(sparks[idx].layer)
                sparks.remove(at: idx)
                popCrossette(at: origin, color: color)
            } else if age >= sparks[idx].lifetime {
                recycleSparkLayer(sparks[idx].layer)
                sparks.remove(at: idx)
            } else if !sparks[idx].cooledToColor, sparks[idx].isGlow,
                      age / sparks[idx].lifetime >= 0.15
            {
                sparks[idx].cooledToColor = true
                sparks[idx].layer.contents = glowCache.sprite(for: sparks[idx].color)
            }
            idx -= 1
        }
    }

    private func stepFlashes(frameDt: CFTimeInterval) {
        var idx = flashes.count - 1
        while idx >= 0 {
            flashes[idx].age += frameDt
            if flashes[idx].age >= flashes[idx].lifetime {
                flashes[idx].layer.removeFromSuperlayer()
                flashes.remove(at: idx)
            }
            idx -= 1
        }
    }
}
