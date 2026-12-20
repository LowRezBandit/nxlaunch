import AppKit
import Foundation
@testable import nxLaunchCore
import Testing

@Suite("GameAssetStore")
struct GameAssetStoreTests {
    @Test("Loads assets, persists icon-colors.json, and retains colors across releaseImageCaches")
    func diskPersistenceAndCacheRelease() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("nxlaunch-asset-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let iconURL = tempRoot.appendingPathComponent("icon.png")
        let appURL = tempRoot.appendingPathComponent("TestGame.app")
        try Self.writeSolidPNG(to: iconURL, color: NSColor(srgbRed: 0.9, green: 0.2, blue: 0.1, alpha: 1.0))

        let store = GameAssetStore(cacheRoot: tempRoot, maxCachedImages: 4)
        let loaded = await store.assets(for: appURL, iconURL: iconURL)
        #expect(loaded != nil)
        #expect(loaded?.averageColor != nil)
        #expect(loaded?.primaryColor != nil)

        await store.releaseImageCaches()

        let colorsURL = tempRoot.appendingPathComponent("icon-colors.json")
        #expect(FileManager.default.fileExists(atPath: colorsURL.path))

        let cachedAfterRelease = await store.cachedColors(for: appURL, iconURL: iconURL)
        #expect(cachedAfterRelease != nil)
        #expect(cachedAfterRelease?.average != nil)

        // New store instance should hydrate colors directly from disk without decoding the PNG
        let coldStore = GameAssetStore(cacheRoot: tempRoot, maxCachedImages: 4)
        let coldColors = await coldStore.cachedColors(for: appURL, iconURL: iconURL)
        #expect(coldColors != nil)
        #expect(coldColors?.average != nil)
        #expect(coldColors?.primary != nil)
    }

    @Test("Invalidates disk color cache when icon mtime changes")
    func mtimeInvalidation() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("nxlaunch-mtime-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let iconURL = tempRoot.appendingPathComponent("icon.png")
        let appURL = tempRoot.appendingPathComponent("MtimeGame.app")
        try Self.writeSolidPNG(to: iconURL, color: NSColor(srgbRed: 0.1, green: 0.5, blue: 0.9, alpha: 1.0))

        let store = GameAssetStore(cacheRoot: tempRoot, maxCachedImages: 4)
        _ = await store.assets(for: appURL, iconURL: iconURL)
        await store.flushColorCacheToDisk()

        let validColors = await store.cachedColors(for: appURL, iconURL: iconURL)
        #expect(validColors != nil)

        // Update icon modification date
        let futureDate = Date().addingTimeInterval(120)
        try FileManager.default.setAttributes([.modificationDate: futureDate], ofItemAtPath: iconURL.path)

        let invalidatedColors = await store.cachedColors(for: appURL, iconURL: iconURL)
        #expect(invalidatedColors == nil)
    }

    @Test("Hydrates screensaver items from in-memory assets and disk colors after cache release")
    func screensaverHydration() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("nxlaunch-hydrate-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let iconURL = tempRoot.appendingPathComponent("icon.png")
        let appURL = tempRoot.appendingPathComponent("HydrateGame.app")
        try Self.writeTriColorPNG(
            to: iconURL,
            colors: [
                NSColor(srgbRed: 0.9, green: 0.2, blue: 0.2, alpha: 1.0),
                NSColor(srgbRed: 0.2, green: 0.8, blue: 0.3, alpha: 1.0),
                NSColor(srgbRed: 0.2, green: 0.3, blue: 0.9, alpha: 1.0),
            ]
        )

        let entry = GameEntry(
            title: "Hydrate Game",
            titleID: "0100H",
            bundleID: "com.example.hydrate",
            appURL: appURL,
            iconURL: iconURL
        )
        let unhydrated = [ScreensaverGameItem(entry: entry, icon: nil, primaryColor: nil, playTimeSeconds: 120)]

        let store = GameAssetStore(cacheRoot: tempRoot, maxCachedImages: 4)
        _ = await store.assets(for: appURL, iconURL: iconURL)

        let warmHydrated = await store.hydratedScreensaverItems(unhydrated)
        #expect(warmHydrated.count == 1)
        #expect(warmHydrated[0].icon != nil)
        #expect(warmHydrated[0].primaryColor != nil)
        #expect(warmHydrated[0].secondaryColor != nil)
        #expect(warmHydrated[0].tertiaryColor != nil)

        await store.releaseImageCaches()

        let colorOnlyHydrated = await store.hydratedScreensaverItems(unhydrated)
        #expect(colorOnlyHydrated.count == 1)
        #expect(colorOnlyHydrated[0].icon == nil)
        #expect(colorOnlyHydrated[0].primaryColor != nil)
        #expect(colorOnlyHydrated[0].secondaryColor != nil)
        #expect(colorOnlyHydrated[0].tertiaryColor != nil)
    }

    @Test("Extracts and persists up to 2 distinct secondary dominant colors for multi-color icons")
    func multiColorSecondaryExtraction() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("nxlaunch-secondary-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let iconURL = tempRoot.appendingPathComponent("tri-icon.png")
        let appURL = tempRoot.appendingPathComponent("TriGame.app")
        try Self.writeTriColorPNG(
            to: iconURL,
            colors: [
                NSColor(srgbRed: 0.95, green: 0.15, blue: 0.15, alpha: 1.0),
                NSColor(srgbRed: 0.15, green: 0.85, blue: 0.25, alpha: 1.0),
                NSColor(srgbRed: 0.15, green: 0.35, blue: 0.95, alpha: 1.0),
            ]
        )

        let store = GameAssetStore(cacheRoot: tempRoot, maxCachedImages: 4)
        let loaded = try #require(await store.assets(for: appURL, iconURL: iconURL))
        #expect(loaded.primaryColor != nil)
        #expect(loaded.secondaryColor != nil)
        #expect(loaded.tertiaryColor != nil)

        await store.flushColorCacheToDisk()

        let coldStore = GameAssetStore(cacheRoot: tempRoot, maxCachedImages: 4)
        let coldColors = try #require(await coldStore.cachedColors(for: appURL, iconURL: iconURL))
        #expect(coldColors.secondary != nil)
        #expect(coldColors.tertiary != nil)
    }

    @Test("Generates distinct harmonic secondary and tertiary fallbacks for a solid single-color icon")
    func singleColorGeneratesHarmonicFallbacks() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("nxlaunch-solid-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let iconURL = tempRoot.appendingPathComponent("solid.png")
        let appURL = tempRoot.appendingPathComponent("SolidGame.app")
        try Self.writeSolidPNG(to: iconURL, color: NSColor(srgbRed: 0.2, green: 0.6, blue: 0.9, alpha: 1.0))

        let store = GameAssetStore(cacheRoot: tempRoot, maxCachedImages: 4)
        let loaded = try #require(await store.assets(for: appURL, iconURL: iconURL))
        #expect(loaded.primaryColor != nil)
        #expect(loaded.secondaryColor != nil)
        #expect(loaded.tertiaryColor != nil)
        #expect(loaded.secondaryColor != loaded.primaryColor)
        #expect(loaded.tertiaryColor != loaded.primaryColor)
        #expect(loaded.tertiaryColor != loaded.secondaryColor)
    }

    @Test("Pure-red icon fallbacks stay in warm red/amber range without wrapping into purple")
    func pureRedIconDoesNotWrapIntoPurple() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("nxlaunch-red-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let iconURL = tempRoot.appendingPathComponent("red.png")
        let appURL = tempRoot.appendingPathComponent("RedGame.app")
        try Self.writeSolidPNG(to: iconURL, color: NSColor(srgbRed: 0.92, green: 0.08, blue: 0.08, alpha: 1.0))

        let store = GameAssetStore(cacheRoot: tempRoot, maxCachedImages: 4)
        let loaded = try #require(await store.assets(for: appURL, iconURL: iconURL))
        for color in [loaded.primaryColor, loaded.secondaryColor, loaded.tertiaryColor] {
            let resolved = try #require(color?.usingColorSpace(.sRGB))
            let hue = resolved.hueComponent
            #expect(hue <= 0.14 || hue >= 0.96)
        }
    }

    @Test("Split red-and-blue icon picks distinct red and blue rather than blending to purple")
    func splitColorDoesNotBlendToPurple() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("nxlaunch-split-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let iconURL = tempRoot.appendingPathComponent("split.png")
        let appURL = tempRoot.appendingPathComponent("SplitGame.app")
        try Self.writeTriColorPNG(
            to: iconURL,
            colors: [
                NSColor(srgbRed: 0.95, green: 0.10, blue: 0.10, alpha: 1.0),
                NSColor(srgbRed: 0.95, green: 0.10, blue: 0.10, alpha: 1.0),
                NSColor(srgbRed: 0.10, green: 0.30, blue: 0.95, alpha: 1.0),
            ]
        )

        let store = GameAssetStore(cacheRoot: tempRoot, maxCachedImages: 4)
        let loaded = try #require(await store.assets(for: appURL, iconURL: iconURL))
        let primary = try #require(loaded.primaryColor?.usingColorSpace(.sRGB))
        let secondary = try #require(loaded.secondaryColor?.usingColorSpace(.sRGB))

        #expect(primary.redComponent > 0.7 && primary.blueComponent < 0.3)
        #expect(secondary.blueComponent > 0.7 && secondary.redComponent < 0.3)
    }

    private static func writeTriColorPNG(to url: URL, colors: [NSColor]) throws {
        let rep = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: 48,
                pixelsHigh: 48,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
            )
        )
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        for (idx, color) in colors.enumerated() {
            color.setFill()
            NSRect(x: idx * 16, y: 0, width: 16, height: 48).fill()
        }
        NSGraphicsContext.restoreGraphicsState()

        let data = try #require(rep.representation(using: .png, properties: [:]))
        try data.write(to: url)
    }

    private static func writeSolidPNG(to url: URL, color: NSColor) throws {
        let rep = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: 32,
                pixelsHigh: 32,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
            )
        )
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        color.setFill()
        NSRect(x: 0, y: 0, width: 32, height: 32).fill()
        NSGraphicsContext.restoreGraphicsState()

        let data = try #require(rep.representation(using: .png, properties: [:]))
        try data.write(to: url)
    }
}
