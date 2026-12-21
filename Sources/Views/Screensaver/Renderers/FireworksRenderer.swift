import AppKit
import QuartzCore

/// Ambient firework display colored by the spotlighted game's 3-color icon palette,
/// with occasional crisp plain-white bursts, varied shell sizes, shapes, and volleys.
final class FireworksRenderer: ScreensaverRenderer {
    private enum ShellSize: CaseIterable {
        case small
        case medium
        case grand

        var speedScale: CGFloat {
            switch self {
            case .small: 0.58
            case .medium: 1.08
            case .grand: 1.72
            }
        }

        var sparkRange: ClosedRange<Int> {
            switch self {
            case .small: 34 ... 46
            case .medium: 58 ... 76
            case .grand: 88 ... 116
            }
        }

        var sparkSizeRange: ClosedRange<CGFloat> {
            switch self {
            case .small: 2.6 ... 4.2
            case .medium: 3.4 ... 5.6
            case .grand: 4.2 ... 7.0
            }
        }

        var flashSize: CGFloat? {
            switch self {
            case .small: nil
            case .medium: 28
            case .grand: 46
            }
        }
    }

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
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clear()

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
        let w = max(bounds.width, 1280)
        let h = max(bounds.height, 800)

        // Seed 3 staggered rockets so the sky fills right away.
        spawnRocket(width: w, height: h, initialYFraction: 0.55)
        spawnRocket(width: w, height: h, initialYFraction: 0.28)
        spawnRocket(width: w, height: h, initialYFraction: 0.05)
        nextLaunchCountdown = 0.45
        finaleCountdown = Double.random(in: 24 ... 32)
        elapsed = 0

        CATransaction.commit()
    }

    func layout(in bounds: CGRect) {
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
            let volleyChance = 0.10 + energy * 0.30
            let isVolley = Double.random(in: 0 ..< 1) < volleyChance && rockets.count <= 3
            let launchCount = isVolley ? Int.random(in: 2 ... 3) : 1
            for i in 0 ..< launchCount {
                spawnRocket(
                    width: w,
                    height: h,
                    initialYFraction: isVolley ? CGFloat(i) * 0.05 : 0.0
                )
            }
            let minInterval = 1.05 - energy * 0.73
            let maxInterval = 1.50 - energy * 0.92
            nextLaunchCountdown = isVolley
                ? Double.random(in: (minInterval + 0.45) ... (maxInterval + 0.50))
                : Double.random(in: minInterval ... maxInterval)
        }

        stepRockets(dt: dt)
        stepSparks(dt: dt, frameDt: frame.dt)
        stepFlashes(frameDt: frame.dt)

        CATransaction.commit()
    }

    private func spawnFinaleSalvo(width: CGFloat, height: CGFloat) {
        let salvoCount = Int.random(in: 4 ... 5)
        for i in 0 ..< salvoCount {
            let forcedSize: ShellSize = (i == salvoCount / 2) ? .grand : (i.isMultiple(of: 2) ? .medium : .grand)
            spawnRocket(
                width: width,
                height: height,
                initialYFraction: CGFloat(i) * 0.035,
                forcedSize: forcedSize,
                forcedColor: i == salvoCount - 1 ? Self.whiteColor : paletteColor(at: i)
            )
        }
    }

    func clear() {
        nightSky.clear()
        glowCache.clear()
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

    /// Solves for the initial upward speed needed so a rocket subject to `rocketDrag` and
    /// `rocketGravity` reaches `rise` points right as `vy` decelerates to `rocketBurstVy`.
    private static func launchVelocity(forRise rise: CGFloat) -> CGFloat {
        guard rise > 0 else { return 260 }
        let dt: CGFloat = 1.0 / 60.0
        let dragFactor = max(0, 1 - rocketDrag * dt)
        var lo: CGFloat = 200
        var hi: CGFloat = 2200
        for _ in 0 ..< 14 {
            let mid = (lo + hi) * 0.5
            var vy = mid
            var y: CGFloat = 0
            var steps = 0
            while vy > rocketBurstVy, steps < 360 {
                vy = vy * dragFactor - rocketGravity * dt
                y += vy * dt
                steps += 1
            }
            if y < rise {
                lo = mid
            } else {
                hi = mid
            }
        }
        return (lo + hi) * 0.5
    }

    private func spawnRocket(
        width: CGFloat,
        height: CGFloat,
        initialYFraction: CGFloat,
        forcedSize: ShellSize? = nil,
        forcedColor: NSColor? = nil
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
        let x = CGFloat.random(in: width * 0.12 ... width * 0.88)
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
        let vx = CGFloat.random(in: -48 ... 48)
        let vy = Self.launchVelocity(forRise: targetY - startY) * CGFloat.random(in: 0.96 ... 1.06)
        let flickersAtEnd = !isDistant && Int.random(in: 0 ..< 10) < 4

        let maxTrailPoints = switch size {
        case .small: Int.random(in: 10 ... 20)
        case .medium: Int.random(in: 14 ... 28)
        case .grand: Int.random(in: 20 ... 40)
        }
        let tailWidth = if isDistant {
            CGFloat.random(in: 1.5 ... 2.2)
        } else if size == .grand {
            CGFloat.random(in: 3.4 ... 4.4)
        } else {
            CGFloat.random(in: 2.4 ... 3.6)
        }
        let hasWobble = Int.random(in: 0 ..< 4) != 0
        let wobbleAmplitude: CGFloat = hasWobble ? CGFloat.random(in: 2.2 ... 6.5) : 0
        let wobbleFrequency = Double.random(in: 7.5 ... 15.0)
        let wobblePhase = Double.random(in: 0 ... (.pi * 2))

        let tail = CAShapeLayer()
        tail.fillColor = color.withAlphaComponent(isDistant ? 0.30 : 0.62).cgColor
        tail.strokeColor = nil
        tail.lineJoin = .round

        let headSize: CGFloat = isDistant ? 9.0 : (size == .grand ? 18.0 : 14.0)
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
            rocket.vy = rocket.vy * dragFactor - Self.rocketGravity * dt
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
            rocket.tailLayer.path = Self.buildTaperedTailPath(
                points: rocket.trailPoints,
                baseWidth: rocket.tailWidth * speedRatio
            )

            if rocket.y >= rocket.targetY || rocket.vy <= Self.rocketBurstVy {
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

    private static func buildTaperedTailPath(points: [CGPoint], baseWidth: CGFloat) -> CGPath? {
        guard points.count >= 2 else { return nil }
        let lastIndex = points.count - 1
        var leftSide: [CGPoint] = []
        var rightSide: [CGPoint] = []
        leftSide.reserveCapacity(points.count)
        rightSide.reserveCapacity(points.count)

        for i in 0 ..< points.count {
            let pPrev = points[max(0, i - 1)]
            let pNext = points[min(lastIndex, i + 1)]
            let dx = pNext.x - pPrev.x
            let dy = pNext.y - pPrev.y
            let len = max(0.001, hypot(dx, dy))
            let nx = -dy / len
            let ny = dx / len
            // Quadratic taper: crisp sharp tip at index 0, widest right behind the head.
            let tNorm = CGFloat(i) / CGFloat(lastIndex)
            let halfWidth = baseWidth * 0.5 * (tNorm * tNorm)
            leftSide.append(CGPoint(x: points[i].x + nx * halfWidth, y: points[i].y + ny * halfWidth))
            rightSide.append(CGPoint(x: points[i].x - nx * halfWidth, y: points[i].y - ny * halfWidth))
        }

        let path = CGMutablePath()
        path.move(to: leftSide[0])
        for pt in leftSide.dropFirst() {
            path.addLine(to: pt)
        }
        for pt in rightSide.reversed() {
            path.addLine(to: pt)
        }
        path.closeSubpath()
        return path
    }

    private func explode(rocket: Rocket) {
        let origin = CGPoint(x: rocket.x, y: rocket.y)
        let distanceScale: CGFloat = rocket.isDistant ? 0.48 : 1.0
        let baseSpeed = CGFloat.random(in: 240 ... 310) * rocket.size.speedScale * distanceScale
        let count = rocket.isDistant ? max(18, Int.random(in: rocket.size.sparkRange) / 2) : Int.random(in: rocket.size.sparkRange)
        let flickers = rocket.flickersAtEnd

        if !rocket.isDistant, let flashSize = rocket.size.flashSize {
            spawnFlash(at: origin, diameter: flashSize, color: rocket.color)
            if rocket.size == .grand {
                horizonBounceLayer.colors = [
                    rocket.color.withAlphaComponent(0.45).cgColor,
                    NSColor.clear.cgColor,
                ]
                horizonPulse = 0.42
            }
        }

        switch rocket.shape {
        case .chrysanthemum:
            let altColor = contrastingColor(for: rocket.color, isWhite: rocket.isWhite)
            spawnSparks(
                origin: origin, count: count, baseSpeed: baseSpeed, color: rocket.color,
                secondaryColor: Int.random(in: 0 ..< 3) == 0 ? altColor : nil,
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

    private func spawnFlash(at origin: CGPoint, diameter: CGFloat, color: NSColor) {
        let size = diameter * 2.1
        let layer = CALayer()
        layer.bounds = CGRect(x: 0, y: 0, width: size, height: size)
        layer.contents = glowCache.sprite(for: color)
        layer.opacity = 0.78
        layer.position = origin
        rootLayer.addSublayer(layer)
        flashes.append(Flash(layer: layer, age: 0, lifetime: 0.16))
    }

    private func spawnSparks(
        origin: CGPoint,
        count: Int,
        baseSpeed: CGFloat,
        color: NSColor,
        secondaryColor: NSColor? = nil,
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
                flickersAtEnd: flickersAtEnd
            )
        }
    }

    private func spawnRing(
        origin: CGPoint,
        count: Int,
        speed: CGFloat,
        color: NSColor,
        secondaryColor: NSColor? = nil,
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
                flickersAtEnd: flickersAtEnd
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
        splitAge: CFTimeInterval? = nil
    ) {
        let layer = dequeueSparkLayer()
        let renderSize = glow ? size * 2.6 : size
        layer.bounds = CGRect(x: 0, y: 0, width: renderSize, height: renderSize)
        if glow {
            layer.cornerRadius = 0
            layer.backgroundColor = nil
            // Incandescent cooling: start white-hot for the first 15% of life, then reveal shell color.
            layer.contents = glowCache.sprite(for: Self.whiteColor)
        } else {
            layer.contents = nil
            layer.cornerRadius = size * 0.5
            layer.backgroundColor = color.cgColor
        }
        layer.position = origin
        layer.opacity = 1.0
        layer.transform = CATransform3DIdentity

        sparks.append(
            Spark(
                layer: layer,
                x: origin.x,
                y: origin.y,
                vx: vx,
                vy: vy,
                age: 0,
                lifetime: Double.random(in: lifetime),
                peakOpacity: Float.random(in: 0.86 ... 1.0),
                dragMultiplier: drag,
                gravityMultiplier: gravity,
                flickersAtEnd: flickersAtEnd,
                flickerPhase: Double.random(in: 0 ... (.pi * 2)),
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
            var spark = sparks[idx]
            spark.age += frameDt
            if let splitAge = spark.splitAge, spark.age >= splitAge {
                let origin = CGPoint(x: spark.x, y: spark.y)
                let color = spark.color
                recycleSparkLayer(spark.layer)
                sparks.remove(at: idx)
                popCrossette(at: origin, color: color)
            } else if spark.age >= spark.lifetime {
                recycleSparkLayer(spark.layer)
                sparks.remove(at: idx)
            } else {
                let dragFactor = max(0, 1 - Self.sparkDrag * spark.dragMultiplier * dt)
                spark.vx *= dragFactor
                spark.vy = spark.vy * dragFactor - Self.gravity * spark.gravityMultiplier * dt
                spark.x += spark.vx * dt
                spark.y += spark.vy * dt

                let progress = spark.age / spark.lifetime
                if !spark.cooledToColor, spark.isGlow, progress >= 0.15 {
                    spark.cooledToColor = true
                    spark.layer.contents = glowCache.sprite(for: spark.color)
                }
                let baseFade = Float(max(0, 1 - progress * progress))
                let flicker: Float
                if spark.flickersAtEnd, progress >= 0.58 {
                    let wave = sin(spark.age * 34.0 + spark.flickerPhase)
                    flicker = wave > 0.05 ? 1.0 : 0.22
                } else {
                    flicker = 1.0
                }
                let scale = CGFloat(max(0.32, 1 - progress * 0.58))
                let speed = hypot(spark.vx, spark.vy)
                let stretchX = scale * (1.0 + min(2.4, speed / 140.0))
                let angle = atan2(spark.vy, spark.vx)

                var transform = CATransform3DMakeRotation(angle, 0, 0, 1)
                transform = CATransform3DScale(transform, stretchX, scale, 1)

                spark.layer.position = CGPoint(x: spark.x, y: spark.y)
                spark.layer.opacity = spark.peakOpacity * baseFade * flicker
                spark.layer.transform = transform
                sparks[idx] = spark
            }
            idx -= 1
        }
    }

    private func stepFlashes(frameDt: CFTimeInterval) {
        var idx = flashes.count - 1
        while idx >= 0 {
            var flash = flashes[idx]
            flash.age += frameDt
            if flash.age >= flash.lifetime {
                flash.layer.removeFromSuperlayer()
                flashes.remove(at: idx)
            } else {
                let progress = flash.age / flash.lifetime
                let scale = CGFloat(1.0 + progress * 1.4)
                flash.layer.opacity = Float(max(0, 1 - progress))
                flash.layer.transform = CATransform3DMakeScale(scale, scale, 1)
                flashes[idx] = flash
            }
            idx -= 1
        }
    }
}
