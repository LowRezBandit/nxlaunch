import AppKit
import QuartzCore

/// Color palette resolved for the currently spotlighted game.
struct ScreensaverPalette {
    let primary: NSColor
    let secondary: NSColor?
    let tertiary: NSColor?

    /// Returns normalized `(primary, secondary, tertiary)` colors, synthesizing harmonic
    /// fallbacks from `primary` when `secondary` or `tertiary` is missing.
    func resolvedColors(
        minSaturation: CGFloat = 0.65,
        minBrightness: CGFloat = 0.62
    ) -> (primary: NSColor, secondary: NSColor, tertiary: NSColor) {
        let (h, s, b) = primary.screensaverHSB(
            minSaturation: minSaturation,
            minBrightness: minBrightness
        )
        let normalizedPrimary = NSColor(hue: h, saturation: s, brightness: b, alpha: 1)

        let resolvedSecondary: NSColor =
            if let secondary {
                secondary.normalizedScreensaverColor(minSaturation: minSaturation, minBrightness: minBrightness)
            } else {
                NSColor(
                    hue: Self.warmGuardedHue(base: h, offset: -0.06),
                    saturation: s,
                    brightness: min(b * 1.05, 1),
                    alpha: 1
                )
            }

        let resolvedTertiary: NSColor =
            if let tertiary {
                tertiary.normalizedScreensaverColor(minSaturation: minSaturation, minBrightness: minBrightness)
            } else {
                NSColor(
                    hue: Self.warmGuardedHue(base: h, offset: 0.08),
                    saturation: s * 0.88,
                    brightness: min(b * 1.12, 1),
                    alpha: 1
                )
            }

        return (normalizedPrimary, resolvedSecondary, resolvedTertiary)
    }

    /// Picks one of the available icon colors (`primary`, `secondary`, `tertiary`) at random.
    func randomColor() -> NSColor {
        [primary, secondary, tertiary].compactMap { $0 }.randomElement() ?? primary
    }

    static func warmGuardedHue(base: CGFloat, offset: CGFloat) -> CGFloat {
        var shifted = ((base + offset).truncatingRemainder(dividingBy: 1.0) + 1.0)
            .truncatingRemainder(dividingBy: 1.0)
        if base <= 0.12 || base >= 0.90 {
            if offset < 0, shifted > 0.80, shifted < 0.96 {
                shifted = base >= 0.90 ? 0.02 : min(base + 0.035, 0.11)
            } else if offset > 0, shifted > 0.14, shifted < 0.45 {
                shifted = 0.13
            }
        }
        return shifted
    }
}

/// Snapshot of state passed when a renderer builds its layer tree.
struct ScreensaverRenderContext {
    let bounds: CGRect
    let items: [ScreensaverGameItem]
    let resolvedIcons: [Int: NSImage]
    let spotlightItem: ScreensaverGameItem?
    let palette: ScreensaverPalette
    let allowNetwork: Bool
    let spotlightStage: SpotlightStageLayer
}

/// Per-frame state passed on each `CADisplayLink` tick.
struct ScreensaverFrameContext {
    let now: CFTimeInterval
    let dt: CFTimeInterval
    let width: CGFloat
    let height: CGFloat
    let items: [ScreensaverGameItem]
    let resolvedIcons: [Int: NSImage]
    let resolvedPrimaries: [Int: NSColor]
    let currentPalette: ScreensaverPalette
    let spotlightStage: SpotlightStageLayer
    let auraLayer: CAGradientLayer
}

/// Uniform interface for discrete screensaver visual renderers.
@MainActor
protocol ScreensaverRenderer: AnyObject {
    var rootLayer: CALayer { get }
    var showsSpotlightStage: Bool { get }
    var breathesSpotlightStage: Bool { get }
    var usesElapsedSpotlightTimer: Bool { get }

    func build(in context: ScreensaverRenderContext)
    func layout(in bounds: CGRect)
    func step(frame: ScreensaverFrameContext)
    func updateIcon(index: Int, image: NSImage)
    func updatePalette(_ palette: ScreensaverPalette, item: ScreensaverGameItem?, animated: Bool)
    func transitionSpotlight(
        to item: ScreensaverGameItem,
        palette: ScreensaverPalette,
        bounds: CGRect,
        animated: Bool,
        isCurrentGame: @escaping (_ titleID: String) -> Bool
    )
    func clear()
}

extension ScreensaverRenderer {
    var showsSpotlightStage: Bool {
        true
    }

    var breathesSpotlightStage: Bool {
        false
    }

    var usesElapsedSpotlightTimer: Bool {
        true
    }

    func layout(in bounds: CGRect) {
        rootLayer.frame = bounds
    }

    func updateIcon(index: Int, image: NSImage) {}
    func updatePalette(_ palette: ScreensaverPalette, item: ScreensaverGameItem?, animated: Bool) {}
    func transitionSpotlight(
        to item: ScreensaverGameItem,
        palette: ScreensaverPalette,
        bounds: CGRect,
        animated: Bool,
        isCurrentGame: @escaping (_ titleID: String) -> Bool
    ) {}
}

@MainActor
extension ScreensaverStyle {
    func makeRenderer(
        onRequestAdvanceSpotlight: @escaping () -> Void
    ) -> any ScreensaverRenderer {
        switch resolved() {
        case .constellation, .random:
            ConstellationRenderer()
        case .iconBounce:
            IconBounceRenderer(onRequestAdvanceSpotlight: onRequestAdvanceSpotlight)
        case .attractMode:
            AttractModeRenderer()
        case .pixelDust:
            PixelDustRenderer()
        case .starfield:
            StarfieldRenderer()
        case .mosaicWall:
            MosaicWallRenderer()
        case .colorAura:
            ColorAuraRenderer()
        case .waves:
            WavesRenderer()
        case .kaleidoscope:
            KaleidoscopeRenderer()
        case .fireworks:
            FireworksRenderer()
        }
    }
}
