import AppKit
import CoreGraphics

/// Pre-rendered radial glow sprites keyed by color so sparks render as single textured quads
/// with zero live CoreAnimation `shadowRadius` blur passes per frame.
@MainActor
final class FireworksGlowCache {
    private var cache: [ObjectIdentifier: CGImage] = [:]
    private var fallback: CGImage?
    private let size: Int = 32
    private let softHalo: Bool

    init(softHalo: Bool = false) {
        self.softHalo = softHalo
    }

    func sprite(for color: NSColor) -> CGImage? {
        let key = ObjectIdentifier(color)
        if let existing = cache[key] {
            return existing
        }
        guard let image = Self.makeSprite(color: color, size: size, softHalo: softHalo) else {
            return fallback
        }
        cache[key] = image
        return image
    }

    func rebuild(primary: NSColor, secondary: NSColor, tertiary: NSColor, white: NSColor) {
        cache.removeAll(keepingCapacity: true)
        fallback = Self.makeSprite(color: white, size: size, softHalo: softHalo)
        _ = sprite(for: primary)
        _ = sprite(for: secondary)
        _ = sprite(for: tertiary)
        _ = sprite(for: white)
    }

    func clear() {
        cache.removeAll()
        fallback = nil
    }

    private static func makeSprite(color: NSColor, size: Int, softHalo: Bool) -> CGImage? {
        let srgb = color.usingColorSpace(.sRGB) ?? color
        let r = srgb.redComponent
        let g = srgb.greenComponent
        let b = srgb.blueComponent
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        let colors: CFArray
        let locations: [CGFloat]
        if softHalo {
            colors = [
                CGColor(srgbRed: r, green: g, blue: b, alpha: 0.65),
                CGColor(srgbRed: r, green: g, blue: b, alpha: 0.32),
                CGColor(srgbRed: r, green: g, blue: b, alpha: 0.0),
            ] as CFArray
            locations = [0.0, 0.45, 1.0]
        } else {
            colors = [
                CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1.0),
                CGColor(srgbRed: r, green: g, blue: b, alpha: 0.92),
                CGColor(srgbRed: r, green: g, blue: b, alpha: 0.30),
                CGColor(srgbRed: r, green: g, blue: b, alpha: 0.0),
            ] as CFArray
            locations = [0.0, 0.24, 0.56, 1.0]
        }
        guard let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: locations) else {
            return nil
        }

        let center = CGPoint(x: CGFloat(size) * 0.5, y: CGFloat(size) * 0.5)
        let radius = CGFloat(size) * 0.5
        context.drawRadialGradient(
            gradient,
            startCenter: center,
            startRadius: 0,
            endCenter: center,
            endRadius: radius,
            options: []
        )
        return context.makeImage()
    }
}
