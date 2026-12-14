import CoreGraphics
import QuartzCore

struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func nextCGFloat(in range: ClosedRange<CGFloat>) -> CGFloat {
        let unit = CGFloat(next() >> 11) / CGFloat(1 << 53)
        return range.lowerBound + unit * (range.upperBound - range.lowerBound)
    }
}

enum KaleidoscopeMotif: CaseIterable {
    case lotus
    case crystal
    case crescent
    case chevron
    case spiroLoop
}

enum KaleidoscopeArcStyle: CaseIterable {
    case arc
    case chord
    case dashedOrbit
}

enum KaleidoscopePaths {
    static func motifPath(
        motif: KaleidoscopeMotif,
        center: CGPoint,
        radius: CGFloat,
        scale: CGFloat,
        morph: (a: CGFloat, b: CGFloat)
    ) -> CGPath {
        let morphA = morph.a
        let morphB = morph.b
        let path = CGMutablePath()
        switch motif {
        case .lotus:
            let len = radius * (0.50 + 0.22 * morphA) * scale
            let halfW = radius * (0.14 + 0.16 * (1.0 - morphA)) * scale
            let ctrlY = radius * 0.08 * (morphB - 0.5)
            let basePt = CGPoint(x: center.x, y: center.y + radius - len * 0.52)
            let tipPt = CGPoint(x: center.x, y: center.y + radius + len * 0.48)
            path.move(to: basePt)
            path.addQuadCurve(
                to: tipPt, control: CGPoint(x: center.x + halfW, y: center.y + radius + ctrlY)
            )
            path.addQuadCurve(
                to: basePt, control: CGPoint(x: center.x - halfW, y: center.y + radius + ctrlY)
            )
            path.closeSubpath()

        case .crystal:
            let dH = radius * (0.24 + 0.12 * morphB) * scale
            let dW = radius * (0.12 + 0.08 * morphA) * scale
            let pinch = 0.45 + 0.55 * morphB
            path.move(to: CGPoint(x: center.x, y: center.y + radius - dH))
            path.addQuadCurve(
                to: CGPoint(x: center.x + dW, y: center.y + radius),
                control: CGPoint(x: center.x + dW * pinch, y: center.y + radius - dH * pinch)
            )
            path.addQuadCurve(
                to: CGPoint(x: center.x, y: center.y + radius + dH),
                control: CGPoint(x: center.x + dW * pinch, y: center.y + radius + dH * pinch)
            )
            path.addQuadCurve(
                to: CGPoint(x: center.x - dW, y: center.y + radius),
                control: CGPoint(x: center.x - dW * pinch, y: center.y + radius + dH * pinch)
            )
            path.addQuadCurve(
                to: CGPoint(x: center.x, y: center.y + radius - dH),
                control: CGPoint(x: center.x - dW * pinch, y: center.y + radius - dH * pinch)
            )
            path.closeSubpath()

        case .crescent:
            let span = radius * (0.24 + 0.10 * morphA) * scale
            let outerArch = radius * (0.18 + 0.12 * morphB) * scale
            let innerArch = outerArch * (0.35 + 0.25 * morphA)
            let left = CGPoint(x: center.x - span, y: center.y + radius)
            let right = CGPoint(x: center.x + span, y: center.y + radius)
            path.move(to: left)
            path.addQuadCurve(to: right, control: CGPoint(x: center.x, y: center.y + radius + outerArch))
            path.addQuadCurve(to: left, control: CGPoint(x: center.x, y: center.y + radius + innerArch))
            path.closeSubpath()

        case .chevron:
            let wingW = radius * (0.20 + 0.12 * morphA) * scale
            let height = radius * (0.22 + 0.10 * morphB) * scale
            let notch = height * (0.45 + 0.25 * morphA)
            path.move(to: CGPoint(x: center.x, y: center.y + radius + height))
            path.addLine(to: CGPoint(x: center.x + wingW, y: center.y + radius - height * 0.4))
            path.addLine(to: CGPoint(x: center.x, y: center.y + radius + notch * 0.2))
            path.addLine(to: CGPoint(x: center.x - wingW, y: center.y + radius - height * 0.4))
            path.closeSubpath()

        case .spiroLoop:
            let loopW = radius * (0.16 + 0.10 * morphB) * scale
            let loopH = radius * (0.24 + 0.12 * morphA) * scale
            let waist = loopW * (0.22 + 0.28 * morphA)
            let cy = center.y + radius
            path.move(to: CGPoint(x: center.x, y: cy + loopH))
            path.addCurve(
                to: CGPoint(x: center.x, y: cy - loopH),
                control1: CGPoint(x: center.x + loopW, y: cy + loopH * 0.4),
                control2: CGPoint(x: center.x - waist, y: cy - loopH * 0.4)
            )
            path.addCurve(
                to: CGPoint(x: center.x, y: cy + loopH),
                control1: CGPoint(x: center.x + waist, y: cy - loopH * 0.4),
                control2: CGPoint(x: center.x - loopW, y: cy + loopH * 0.4)
            )
            path.closeSubpath()
        }
        return path
    }

    static func arcPath(
        style: KaleidoscopeArcStyle,
        center: CGPoint,
        radius: CGFloat,
        foldAngle: CGFloat,
        morph: (a: CGFloat, b: CGFloat)
    ) -> CGPath {
        let morphA = morph.a
        let morphB = morph.b
        let path = CGMutablePath()
        let halfSweep = foldAngle * (0.32 + 0.16 * morphB)
        let startA = CGFloat.pi * 0.5 - halfSweep
        let endA = CGFloat.pi * 0.5 + halfSweep

        switch style {
        case .arc, .dashedOrbit:
            path.addArc(center: center, radius: radius, startAngle: startA, endAngle: endA, clockwise: false)
        case .chord:
            let p1 = CGPoint(x: center.x + cos(startA) * radius, y: center.y + sin(startA) * radius)
            let p2 = CGPoint(x: center.x + cos(endA) * radius, y: center.y + sin(endA) * radius)
            let midR = radius * (0.86 + 0.20 * morphA)
            path.move(to: p1)
            path.addQuadCurve(to: p2, control: CGPoint(x: center.x, y: center.y + midR))
        }
        return path
    }

    static func morphingRosettePath(radius: CGFloat, pinch: CGFloat, points: Int) -> CGPath {
        let path = CGMutablePath()
        let steps = points * 2
        for i in 0 ..< steps {
            let angle = (CGFloat(i) / CGFloat(steps)) * CGFloat.pi * 2.0
            let r = i.isMultiple(of: 2) ? radius : radius * (1.0 - pinch)
            let pt = CGPoint(x: cos(angle) * r, y: sin(angle) * r)
            if i == 0 {
                path.move(to: pt)
            } else {
                path.addLine(to: pt)
            }
        }
        path.closeSubpath()
        return path
    }
}
