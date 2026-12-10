import Foundation
@testable import nxLaunchCore
import Testing

@Suite("Config")
struct ConfigTests {
    @Test("Background style decodes known values and falls back to dynamic")
    func backgroundStyleDecoding() throws {
        let json = #"["dynamic", "black", "pink", "unknown_theme"]"#
        let data = try #require(json.data(using: .utf8))
        let decoded = try JSONDecoder().decode([LauncherBackgroundStyle].self, from: data)
        #expect(decoded == [.dynamic, .black, .pink, .dynamic])
    }

    @Test("Background style neutral border and swatch tokens")
    func backgroundStyleProperties() {
        #expect(!LauncherBackgroundStyle.dynamic.usesNeutralBorder)
        #expect(!LauncherBackgroundStyle.black.usesNeutralBorder)
        #expect(!LauncherBackgroundStyle.slate.usesNeutralBorder)
        #expect(LauncherBackgroundStyle.red.usesNeutralBorder)
        #expect(LauncherBackgroundStyle.yellow.usesNeutralBorder)
        #expect(LauncherBackgroundStyle.pink.usesNeutralBorder)

        #expect(LauncherBackgroundStyle.dynamic.swatchColor == nil)
        for style in LauncherBackgroundStyle.allCases where style != .dynamic {
            #expect(style.swatchColor != nil)
        }
    }

    @Test("LauncherConfig decodes partial JSON with defaults")
    func configPartialDecode() throws {
        let json = #"{"only_nxnative": false, "background_style": "blue"}"#
        let data = try #require(json.data(using: .utf8))
        let config = try JSONDecoder().decode(LauncherConfig.self, from: data)

        #expect(config.gamesDir == ["~/Applications/nxnative"])
        #expect(config.onlyNxnative == false)
        #expect(config.soundsEnabled == true)
        #expect(config.hapticsEnabled == true)
        #expect(config.keepScreenAwake == true)
        #expect(config.showBatteryPercentage == true)
        #expect(config.fullscreen == true)
        #expect(config.backgroundStyle == .blue)
        #expect(config.onlineMetadataEnabled == true)
        #expect(config.heroBackdropEnabled == true)
        #expect(config.screensaverTimeout == .fiveMinutes)
        #expect(config.screensaverStyle == .constellation)
    }

    @Test("ScreensaverStyle decodes known values, falls back on unknown, cycles, and resolves random")
    func screensaverStyleBehavior() throws {
        let json = #"["constellation", "iconBounce", "attractMode", "pixelDust", "starfield", "mosaicWall", "colorAura", "waves", "kaleidoscope", "random", "unknown_style"]"#
        let data = try #require(json.data(using: .utf8))
        let decoded = try JSONDecoder().decode([ScreensaverStyle].self, from: data)
        #expect(decoded == [.constellation, .iconBounce, .attractMode, .pixelDust, .starfield, .mosaicWall, .colorAura, .waves, .kaleidoscope, .random, .constellation])

        #expect(ScreensaverStyle.constellation.cycled(by: 1) == .iconBounce)
        #expect(ScreensaverStyle.iconBounce.cycled(by: 1) == .attractMode)
        #expect(ScreensaverStyle.attractMode.cycled(by: 1) == .pixelDust)
        #expect(ScreensaverStyle.pixelDust.cycled(by: 1) == .starfield)
        #expect(ScreensaverStyle.starfield.cycled(by: 1) == .mosaicWall)
        #expect(ScreensaverStyle.mosaicWall.cycled(by: 1) == .colorAura)
        #expect(ScreensaverStyle.colorAura.cycled(by: 1) == .waves)
        #expect(ScreensaverStyle.waves.cycled(by: 1) == .kaleidoscope)
        #expect(ScreensaverStyle.kaleidoscope.cycled(by: 1) == .random)
        #expect(ScreensaverStyle.random.cycled(by: 1) == .constellation)
        #expect(ScreensaverStyle.constellation.cycled(by: -1) == .random)

        #expect(ScreensaverStyle.iconBounce.resolved() == .iconBounce)
        for _ in 0 ..< 10 {
            #expect(ScreensaverStyle.random.resolved() != .random)
        }
    }

    @Test("ScreensaverTimeout decodes known values, falls back on unknown, and cycles cleanly")
    func screensaverTimeoutBehavior() throws {
        let json = #"[0, 120, 300, 600, 999]"#
        let data = try #require(json.data(using: .utf8))
        let decoded = try JSONDecoder().decode([ScreensaverTimeout].self, from: data)
        #expect(decoded == [.off, .twoMinutes, .fiveMinutes, .tenMinutes, .fiveMinutes])

        #expect(ScreensaverTimeout.off.seconds == nil)
        #expect(ScreensaverTimeout.twoMinutes.seconds == 120)
        #expect(ScreensaverTimeout.off.cycled(by: 1) == .twoMinutes)
        #expect(ScreensaverTimeout.off.cycled(by: -1) == .tenMinutes)
        #expect(ScreensaverTimeout.tenMinutes.cycled(by: 1) == .off)
    }

    @Test("LauncherConfig round-trips and expands tilde directories")
    func configRoundTripAndExpand() throws {
        let original = LauncherConfig(
            gamesDir: ["~/Games", "/Applications/Games"],
            onlyNxnative: false,
            soundsEnabled: false,
            hapticsEnabled: false,
            keepScreenAwake: false,
            showBatteryPercentage: false,
            fullscreen: false,
            backgroundStyle: .purple,
            onlineMetadataEnabled: false,
            heroBackdropEnabled: false,
            screensaverTimeout: .tenMinutes,
            screensaverStyle: .iconBounce
        )
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(LauncherConfig.self, from: data)

        #expect(decoded.gamesDir == original.gamesDir)
        #expect(decoded.onlyNxnative == false)
        #expect(decoded.soundsEnabled == false)
        #expect(decoded.hapticsEnabled == false)
        #expect(decoded.keepScreenAwake == false)
        #expect(decoded.showBatteryPercentage == false)
        #expect(decoded.fullscreen == false)
        #expect(decoded.backgroundStyle == .purple)
        #expect(decoded.onlineMetadataEnabled == false)
        #expect(decoded.heroBackdropEnabled == false)
        #expect(decoded.screensaverTimeout == .tenMinutes)
        #expect(decoded.screensaverStyle == .iconBounce)

        let expanded = decoded.expandedDirectories()
        #expect(expanded.count == 2)
        #expect(!expanded[0].path.contains("~"))
        #expect(expanded[1].path == "/Applications/Games")
    }

    @Test("nxCompile bundle ID is com.nxcompile.app and resolves custom gamesRootPath")
    func nxCompileDefaultsResolution() throws {
        #expect(LauncherConfig.compileBundleID == "com.nxcompile.app")

        let suiteName = "com.nxlaunch.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { UserDefaults.standard.removePersistentDomain(forName: suiteName) }

        #expect(LauncherConfig.compileGamesDir(from: defaults) == "/Applications")

        defaults.set("custom", forKey: "outputMode")
        defaults.set("  /Volumes/Development/Games  ", forKey: "gamesRootPath")
        #expect(LauncherConfig.compileGamesDir(from: defaults) == "/Volumes/Development/Games")

        defaults.set("applications", forKey: "outputMode")
        #expect(LauncherConfig.compileGamesDir(from: defaults) == "/Applications")
    }
}
