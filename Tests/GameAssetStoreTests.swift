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
        #expect(loaded?.accentColor != nil)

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
        #expect(coldColors?.accent != nil)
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
        try Self.writeSolidPNG(to: iconURL, color: NSColor(srgbRed: 0.2, green: 0.8, blue: 0.3, alpha: 1.0))

        let entry = GameEntry(
            title: "Hydrate Game",
            titleID: "0100H",
            bundleID: "com.example.hydrate",
            appURL: appURL,
            iconURL: iconURL
        )
        let unhydrated = [ScreensaverGameItem(entry: entry, icon: nil, accentColor: nil, playTimeSeconds: 120)]

        let store = GameAssetStore(cacheRoot: tempRoot, maxCachedImages: 4)
        _ = await store.assets(for: appURL, iconURL: iconURL)

        let warmHydrated = await store.hydratedScreensaverItems(unhydrated)
        #expect(warmHydrated.count == 1)
        #expect(warmHydrated[0].icon != nil)
        #expect(warmHydrated[0].accentColor != nil)

        await store.releaseImageCaches()

        let colorOnlyHydrated = await store.hydratedScreensaverItems(unhydrated)
        #expect(colorOnlyHydrated.count == 1)
        #expect(colorOnlyHydrated[0].icon == nil)
        #expect(colorOnlyHydrated[0].accentColor != nil)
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
