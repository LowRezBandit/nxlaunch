import AppKit
@testable import nxLaunchCore
import QuartzCore
import Testing

@Suite("ScreensaverRenderer")
struct ScreensaverRendererTests {
    @MainActor
    @Test("ScreensaverStyle.makeRenderer returns distinct concrete renderer per style")
    func factoryCreatesExpectedRendererTypes() {
        #expect(ScreensaverStyle.constellation.makeRenderer {} is ConstellationRenderer)
        #expect(ScreensaverStyle.iconBounce.makeRenderer {} is IconBounceRenderer)
        #expect(ScreensaverStyle.attractMode.makeRenderer {} is AttractModeRenderer)
        #expect(ScreensaverStyle.pixelDust.makeRenderer {} is PixelDustRenderer)
        #expect(ScreensaverStyle.starfield.makeRenderer {} is StarfieldRenderer)
        #expect(ScreensaverStyle.mosaicWall.makeRenderer {} is MosaicWallRenderer)
        #expect(ScreensaverStyle.colorAura.makeRenderer {} is ColorAuraRenderer)
        #expect(ScreensaverStyle.waves.makeRenderer {} is WavesRenderer)
        #expect(ScreensaverStyle.kaleidoscope.makeRenderer {} is KaleidoscopeRenderer)
    }

    @MainActor
    @Test("Spotlight stage visibility flags match renderer design")
    func spotlightStageVisibility() {
        #expect(!StarfieldRenderer().showsSpotlightStage)
        #expect(!MosaicWallRenderer().showsSpotlightStage)
        #expect(ConstellationRenderer().showsSpotlightStage)
        #expect(AttractModeRenderer().showsSpotlightStage)
        #expect(PixelDustRenderer().showsSpotlightStage)
        #expect(ColorAuraRenderer().showsSpotlightStage)
        #expect(WavesRenderer().showsSpotlightStage)
        #expect(KaleidoscopeRenderer().showsSpotlightStage)
        #expect(!IconBounceRenderer {}.usesElapsedSpotlightTimer)
    }

    @MainActor
    @Test("IconBounceRenderer reverses velocity at edges and advances spotlight every 3 bounces")
    func iconBouncePhysicsAndMilestone() {
        var advanceCalls = 0
        let renderer = IconBounceRenderer {
            advanceCalls += 1
        }
        let stage = SpotlightStageLayer()
        let auraLayer = CAGradientLayer()
        let bounds = CGRect(x: 0, y: 0, width: 800, height: 600)
        let dummyEntry = GameEntry(
            title: "Test Game",
            titleID: "0100000000000000",
            bundleID: "com.test.game",
            appURL: URL(fileURLWithPath: "/tmp/TestGame.app"),
            iconURL: nil
        )
        let item = ScreensaverGameItem(
            entry: dummyEntry,
            icon: nil,
            primaryColor: Theme.nxWhite,
            playTimeSeconds: nil
        )

        renderer.build(
            in: ScreensaverRenderContext(
                bounds: bounds,
                items: [item],
                resolvedIcons: [:],
                spotlightItem: item,
                palette: ScreensaverPalette(primary: Theme.nxWhite, secondary: nil, tertiary: nil),
                allowNetwork: false,
                spotlightStage: stage
            )
        )

        let half = stage.container.bounds.width * 0.5
        let vy = renderer.velocity.y

        for expectedBounce in 1 ... 3 {
            let beforeVx = renderer.velocity.x
            stage.container.position = CGPoint(
                x: beforeVx > 0 ? bounds.width - half - 1 : half + 1,
                y: bounds.height * 0.5
            )
            renderer.step(
                frame: ScreensaverFrameContext(
                    now: CFTimeInterval(expectedBounce),
                    dt: 0.1,
                    width: bounds.width,
                    height: bounds.height,
                    items: [item],
                    resolvedIcons: [:],
                    resolvedPrimaries: [:],
                    currentPalette: ScreensaverPalette(primary: Theme.nxWhite, secondary: nil, tertiary: nil),
                    spotlightStage: stage,
                    auraLayer: auraLayer
                )
            )
            #expect(renderer.bounceCount == expectedBounce)
            #expect(renderer.velocity.x == -beforeVx)
            #expect(renderer.velocity.y == vy)
        }

        #expect(advanceCalls == 1)
    }

    @MainActor
    @Test("StarfieldRenderer and PixelDustRenderer build and clear sublayers cleanly")
    func starfieldAndPixelDustLifecycle() {
        let stage = SpotlightStageLayer()
        let context = ScreensaverRenderContext(
            bounds: CGRect(x: 0, y: 0, width: 1280, height: 800),
            items: [],
            resolvedIcons: [:],
            spotlightItem: nil,
            palette: ScreensaverPalette(primary: Theme.nxWhite, secondary: nil, tertiary: nil),
            allowNetwork: false,
            spotlightStage: stage
        )

        let starfield = StarfieldRenderer()
        starfield.build(in: context)
        #expect(!(starfield.rootLayer.sublayers ?? []).isEmpty)
        starfield.clear()
        #expect((starfield.rootLayer.sublayers ?? []).isEmpty)

        let dust = PixelDustRenderer()
        dust.build(in: context)
        #expect(!(dust.rootLayer.sublayers ?? []).isEmpty)
        dust.clear()
        #expect((dust.rootLayer.sublayers ?? []).isEmpty)
    }

    @MainActor
    @Test("ScreensaverPalette preserves explicit 3 colors and synthesizes missing fallbacks")
    func paletteResolution() {
        let explicit = ScreensaverPalette(
            primary: NSColor(calibratedRed: 0.9, green: 0.1, blue: 0.1, alpha: 1),
            secondary: NSColor(calibratedRed: 0.1, green: 0.85, blue: 0.2, alpha: 1),
            tertiary: NSColor(calibratedRed: 0.1, green: 0.2, blue: 0.9, alpha: 1)
        )
        let resolvedExplicit = explicit.resolvedColors()
        let pHue = (resolvedExplicit.primary.usingColorSpace(.sRGB) ?? resolvedExplicit.primary).hueComponent
        let sHue = (resolvedExplicit.secondary.usingColorSpace(.sRGB) ?? resolvedExplicit.secondary).hueComponent
        let tHue = (resolvedExplicit.tertiary.usingColorSpace(.sRGB) ?? resolvedExplicit.tertiary).hueComponent
        #expect(abs(pHue - sHue) > 0.15)
        #expect(abs(sHue - tHue) > 0.15)

        let fallback = ScreensaverPalette(
            primary: NSColor(calibratedRed: 0.9, green: 0.1, blue: 0.1, alpha: 1),
            secondary: nil,
            tertiary: nil
        )
        let resolvedFallback = fallback.resolvedColors()
        #expect(resolvedFallback.secondary != resolvedFallback.primary)
        #expect(resolvedFallback.tertiary != resolvedFallback.primary)
        let fallbackSecondaryHue =
            (resolvedFallback.secondary.usingColorSpace(.sRGB) ?? resolvedFallback.secondary).hueComponent
        let fallbackTertiaryHue =
            (resolvedFallback.tertiary.usingColorSpace(.sRGB) ?? resolvedFallback.tertiary).hueComponent
        #expect(fallbackSecondaryHue <= 0.14 || fallbackSecondaryHue >= 0.96)
        #expect(fallbackTertiaryHue <= 0.14 || fallbackTertiaryHue >= 0.96)
    }

    @MainActor
    @Test("PixelDustRenderer uses all 3 palette colors and updates motes on updatePalette")
    func pixelDustThreeColorPalette() {
        let initialPalette = ScreensaverPalette(
            primary: NSColor(calibratedRed: 0.95, green: 0.15, blue: 0.15, alpha: 1),
            secondary: NSColor(calibratedRed: 0.15, green: 0.90, blue: 0.25, alpha: 1),
            tertiary: NSColor(calibratedRed: 0.15, green: 0.30, blue: 0.95, alpha: 1)
        )
        let dust = PixelDustRenderer()
        dust.build(
            in: ScreensaverRenderContext(
                bounds: CGRect(x: 0, y: 0, width: 1280, height: 800),
                items: [],
                resolvedIcons: [:],
                spotlightItem: nil,
                palette: initialPalette,
                allowNetwork: false,
                spotlightStage: SpotlightStageLayer()
            )
        )

        let resolvedInitial = initialPalette.resolvedColors()
        let initialCGColors = (dust.rootLayer.sublayers ?? []).compactMap(\.backgroundColor)
        #expect(initialCGColors.contains { $0 == resolvedInitial.primary.cgColor })
        #expect(initialCGColors.contains { $0 == resolvedInitial.secondary.cgColor })
        #expect(initialCGColors.contains { $0 == resolvedInitial.tertiary.cgColor })

        let nextPalette = ScreensaverPalette(
            primary: NSColor(calibratedRed: 0.95, green: 0.85, blue: 0.10, alpha: 1),
            secondary: NSColor(calibratedRed: 0.70, green: 0.15, blue: 0.90, alpha: 1),
            tertiary: NSColor(calibratedRed: 0.10, green: 0.85, blue: 0.90, alpha: 1)
        )
        dust.updatePalette(nextPalette, item: nil, animated: false)
        let resolvedNext = nextPalette.resolvedColors()
        let updatedCGColors = (dust.rootLayer.sublayers ?? []).compactMap(\.backgroundColor)
        #expect(updatedCGColors.contains { $0 == resolvedNext.primary.cgColor })
        #expect(updatedCGColors.contains { $0 == resolvedNext.secondary.cgColor })
        #expect(updatedCGColors.contains { $0 == resolvedNext.tertiary.cgColor })
    }

    @MainActor
    @Test("ScreensaverPalette.randomColor selects from available colors and WavesRenderer avoids red-to-purple wrap")
    func wavesRandomColorAndWarmGuard() {
        let primary = NSColor(calibratedRed: 0.92, green: 0.08, blue: 0.08, alpha: 1)
        let secondary = NSColor(calibratedRed: 0.95, green: 0.55, blue: 0.08, alpha: 1)
        let tertiary = NSColor(calibratedRed: 0.95, green: 0.80, blue: 0.10, alpha: 1)
        let palette = ScreensaverPalette(primary: primary, secondary: secondary, tertiary: tertiary)

        for _ in 0 ..< 20 {
            let picked = palette.randomColor()
            #expect(picked == primary || picked == secondary || picked == tertiary)
        }

        let waves = WavesRenderer()
        waves.build(
            in: ScreensaverRenderContext(
                bounds: CGRect(x: 0, y: 0, width: 1280, height: 800),
                items: [],
                resolvedIcons: [:],
                spotlightItem: nil,
                palette: palette,
                allowNetwork: false,
                spotlightStage: SpotlightStageLayer()
            )
        )
        let layers = waves.rootLayer.sublayers ?? []
        #expect(layers.count == 15)
        for case let shape as CAShapeLayer in layers {
            if let stroke = shape.strokeColor, let nsStroke = NSColor(cgColor: stroke)?.usingColorSpace(.sRGB) {
                #expect(!(0.80 ..< 0.96).contains(nsStroke.hueComponent))
            }
        }

        // Also verify pure-red base never wraps into purple or yellow-green.
        waves.updatePalette(accent: primary, animated: false)
        for case let shape as CAShapeLayer in waves.rootLayer.sublayers ?? [] {
            if let stroke = shape.strokeColor, let nsStroke = NSColor(cgColor: stroke)?.usingColorSpace(.sRGB) {
                #expect(nsStroke.hueComponent <= 0.14 || nsStroke.hueComponent >= 0.96)
            }
        }
    }

    @MainActor
    @Test("FireworksRenderer builds, steps, updates palette, and clears cleanly")
    func fireworksLifecycle() {
        #expect(ScreensaverStyle.fireworks.displayName == "Fireworks")
        #expect(ScreensaverStyle.fireworks.makeRenderer(onRequestAdvanceSpotlight: {}) is FireworksRenderer)

        let stage = SpotlightStageLayer()
        let aura = CAGradientLayer()
        let palette = ScreensaverPalette(
            primary: NSColor(srgbRed: 0.95, green: 0.20, blue: 0.25, alpha: 1),
            secondary: NSColor(srgbRed: 0.15, green: 0.65, blue: 0.95, alpha: 1),
            tertiary: NSColor(srgbRed: 0.98, green: 0.80, blue: 0.15, alpha: 1)
        )
        let renderer = FireworksRenderer()
        renderer.build(
            in: ScreensaverRenderContext(
                bounds: CGRect(x: 0, y: 0, width: 1280, height: 800),
                items: [],
                resolvedIcons: [:],
                spotlightItem: nil,
                palette: palette,
                allowNetwork: false,
                spotlightStage: stage
            )
        )
        #expect(!(renderer.rootLayer.sublayers ?? []).isEmpty)

        renderer.updatePalette(
            ScreensaverPalette(
                primary: NSColor(srgbRed: 0.20, green: 0.90, blue: 0.50, alpha: 1),
                secondary: nil,
                tertiary: nil
            ),
            item: nil,
            animated: true
        )

        // Advance long enough for initial rockets to burst into sparks.
        for i in 0 ..< 45 {
            renderer.step(
                frame: ScreensaverFrameContext(
                    now: CFTimeInterval(i) * 0.04,
                    dt: 0.04,
                    width: 1280,
                    height: 800,
                    items: [],
                    resolvedIcons: [:],
                    resolvedPrimaries: [:],
                    currentPalette: palette,
                    spotlightStage: stage,
                    auraLayer: aura
                )
            )
        }
        #expect(!(renderer.rootLayer.sublayers ?? []).isEmpty)

        renderer.clear()
        #expect((renderer.rootLayer.sublayers ?? []).isEmpty)
    }

    @MainActor
    @Test("ColorAuraRenderer builds 5 blobs plus vignette, uses 3 palette colors, and clears cleanly")
    func colorAuraThreeColorPaletteAndLifecycle() {
        let palette = ScreensaverPalette(
            primary: NSColor(calibratedRed: 0.95, green: 0.15, blue: 0.15, alpha: 1),
            secondary: NSColor(calibratedRed: 0.15, green: 0.90, blue: 0.25, alpha: 1),
            tertiary: NSColor(calibratedRed: 0.15, green: 0.30, blue: 0.95, alpha: 1)
        )
        let aura = ColorAuraRenderer()
        aura.build(
            in: ScreensaverRenderContext(
                bounds: CGRect(x: 0, y: 0, width: 1280, height: 800),
                items: [],
                resolvedIcons: [:],
                spotlightItem: nil,
                palette: palette,
                allowNetwork: false,
                spotlightStage: SpotlightStageLayer()
            )
        )

        let layers = aura.rootLayer.sublayers ?? []
        #expect(layers.count == 6)

        let blobHues = layers.prefix(5).compactMap { layer -> CGFloat? in
            guard let gradient = layer as? CAGradientLayer,
                  let colors = gradient.colors as? [CGColor],
                  let first = colors.first
            else {
                return nil
            }
            return NSColor(cgColor: first)?.usingColorSpace(.sRGB)?.hueComponent
        }
        #expect(blobHues.count == 5)
        #expect(blobHues.contains { $0 <= 0.08 || $0 >= 0.92 })
        #expect(blobHues.contains { (0.25 ... 0.45).contains($0) })
        #expect(blobHues.contains { (0.55 ... 0.72).contains($0) })

        aura.clear()
        #expect((aura.rootLayer.sublayers ?? []).isEmpty)
    }
}
