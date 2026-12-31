import AppKit

struct GameVisualAssets: Sendable {
    let image: NSImage
    let isNearSquare: Bool
    let averageColor: NSColor?
    let primaryColor: NSColor?
    let secondaryColor: NSColor?
    let tertiaryColor: NSColor?
}

struct RGBAColor: Codable, Sendable, Equatable {
    let r: Double
    let g: Double
    let b: Double
    let a: Double

    init?(nsColor: NSColor?) {
        guard let srgb = nsColor?.usingColorSpace(.sRGB) else { return nil }
        r = Double(srgb.redComponent)
        g = Double(srgb.greenComponent)
        b = Double(srgb.blueComponent)
        a = Double(srgb.alphaComponent)
    }

    var nsColor: NSColor {
        NSColor(srgbRed: r, green: g, blue: b, alpha: a)
    }
}

struct CachedIconColors: Codable, Sendable, Equatable {
    static let currentPaletteVersion = 6

    let average: RGBAColor?
    let primary: RGBAColor?
    let secondary: RGBAColor?
    let tertiary: RGBAColor?
    let paletteVersion: Int?
    let isNearSquare: Bool
    let iconMtime: TimeInterval?

    var isCurrentPalette: Bool {
        paletteVersion == Self.currentPaletteVersion
    }

    var averageColor: NSColor? {
        average?.nsColor
    }

    var primaryColor: NSColor? {
        primary?.nsColor
    }

    var secondaryColor: NSColor? {
        secondary?.nsColor
    }

    var tertiaryColor: NSColor? {
        tertiary?.nsColor
    }
}

/// Centralized, actor-isolated store for decoded game icons and sampled colors.
/// Deduplicates concurrent loads per app URL, bounds in-memory decoded images,
/// and persists lightweight color metadata (`icon-colors.json`) across launches.
actor GameAssetStore {
    static let shared = GameAssetStore()

    private let cacheRoot: URL
    private let colorsFileURL: URL
    private let maxCachedImages: Int

    private var assetCache: [URL: GameVisualAssets] = [:]
    private var assetOrder: [URL] = []
    private var colorCache: [String: CachedIconColors] = [:]
    private var inFlightTasks: [URL: Task<GameVisualAssets?, Never>] = [:]
    private var isColorCacheLoaded = false
    private var isColorCacheDirty = false

    init(cacheRoot: URL? = nil, maxCachedImages: Int = 120) {
        let root = cacheRoot ?? FileManager.default
            .urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("nxLaunch", isDirectory: true)
        self.cacheRoot = root
        colorsFileURL = root.appendingPathComponent("icon-colors.json", isDirectory: false)
        self.maxCachedImages = max(1, maxCachedImages)
    }

    /// Returns cached colors synchronously on the actor if present and `mtime`-valid.
    func cachedColors(
        for appURL: URL,
        iconURL: URL?
    ) -> (average: NSColor?, primary: NSColor?, secondary: NSColor?, tertiary: NSColor?, isNearSquare: Bool)? {
        ensureColorCacheLoaded()
        guard let cached = colorCache[appURL.path], cached.isCurrentPalette else { return nil }
        let currentMtime = Self.iconModificationTimestamp(iconURL: iconURL, appURL: appURL)
        guard cached.iconMtime == currentMtime else { return nil }
        return (cached.averageColor, cached.primaryColor, cached.secondaryColor, cached.tertiaryColor, cached.isNearSquare)
    }

    /// Returns an already-decoded asset from memory without triggering disk I/O or decoding.
    func cachedAsset(for appURL: URL) -> GameVisualAssets? {
        guard let cached = assetCache[appURL] else { return nil }
        touchOrder(appURL)
        return cached
    }

    /// Populates any missing `icon` or palette colors on screensaver items from already-cached
    /// in-memory assets or `mtime`-valid disk color entries without triggering new decodes.
    func hydratedScreensaverItems(_ items: [ScreensaverGameItem]) -> [ScreensaverGameItem] {
        ensureColorCacheLoaded()
        return items.map { item in
            let cachedAsset = assetCache[item.entry.appURL]
            let diskColors = cachedColors(for: item.entry.appURL, iconURL: item.entry.iconURL)
            let icon = item.icon ?? cachedAsset?.image
            let primary = item.primaryColor
                ?? cachedAsset?.primaryColor
                ?? diskColors?.primary
            let secondary = item.secondaryColor
                ?? cachedAsset?.secondaryColor
                ?? diskColors?.secondary
            let tertiary = item.tertiaryColor
                ?? cachedAsset?.tertiaryColor
                ?? diskColors?.tertiary
            return ScreensaverGameItem(
                entry: item.entry,
                icon: icon,
                primaryColor: primary,
                secondaryColor: secondary,
                tertiaryColor: tertiary,
                playTimeSeconds: item.playTimeSeconds
            )
        }
    }

    /// Loads, trims, and samples visual assets for a game, deduplicating concurrent requests.
    func assets(for appURL: URL, iconURL: URL?) async -> GameVisualAssets? {
        ensureColorCacheLoaded()

        if let cached = assetCache[appURL] {
            touchOrder(appURL)
            return cached
        }

        if let existingTask = inFlightTasks[appURL] {
            return await existingTask.value
        }

        let currentMtime = Self.iconModificationTimestamp(iconURL: iconURL, appURL: appURL)
        let validDiskColors: CachedIconColors? = {
            guard let entry = colorCache[appURL.path],
                  entry.iconMtime == currentMtime,
                  entry.isCurrentPalette
            else {
                return nil
            }
            return entry
        }()

        let task = Task.detached(priority: .userInitiated) { () -> GameVisualAssets? in
            let rawIcon: NSImage = if let iconURL, let img = NSImage(contentsOf: iconURL) {
                img
            } else {
                NSWorkspace.shared.icon(forFile: appURL.path)
            }
            if Task.isCancelled {
                return nil
            }

            let normalized = rawIcon.trimmedToOpaqueBounds().aspectFilledSquareIfNearSquare()
            if Task.isCancelled {
                return nil
            }

            let avg = validDiskColors?.averageColor ?? normalized.image.averageColor()
            let palette: (primary: NSColor?, secondary: NSColor?, tertiary: NSColor?) = if let validDiskColors {
                (validDiskColors.primaryColor, validDiskColors.secondaryColor, validDiskColors.tertiaryColor)
            } else {
                normalized.image.extractPaletteColors()
            }
            if Task.isCancelled {
                return nil
            }

            return GameVisualAssets(
                image: normalized.image,
                isNearSquare: normalized.isNearSquare,
                averageColor: avg,
                primaryColor: palette.primary,
                secondaryColor: palette.secondary,
                tertiaryColor: palette.tertiary
            )
        }

        inFlightTasks[appURL] = task
        let result = await task.value
        inFlightTasks[appURL] = nil

        guard let result else { return nil }

        storeImageAsset(result, for: appURL)
        if validDiskColors == nil {
            colorCache[appURL.path] = CachedIconColors(
                average: RGBAColor(nsColor: result.averageColor),
                primary: RGBAColor(nsColor: result.primaryColor),
                secondary: RGBAColor(nsColor: result.secondaryColor),
                tertiary: RGBAColor(nsColor: result.tertiaryColor),
                paletteVersion: CachedIconColors.currentPaletteVersion,
                isNearSquare: result.isNearSquare,
                iconMtime: currentMtime
            )
            isColorCacheDirty = true
        }

        return result
    }

    /// Pre-warms missing icons and color metadata in the background with bounded concurrency.
    func prewarm(games: [GameEntry], maxConcurrent: Int = 4) async {
        ensureColorCacheLoaded()
        let pending = games.filter { assetCache[$0.appURL] == nil }
        guard !pending.isEmpty else { return }

        let limit = max(1, maxConcurrent)
        var nextIndex = 0

        await withTaskGroup(of: Void.self) { group in
            while nextIndex < min(limit, pending.count) {
                let game = pending[nextIndex]
                nextIndex += 1
                group.addTask {
                    _ = await self.assets(for: game.appURL, iconURL: game.iconURL)
                }
            }

            while await group.next() != nil {
                if Task.isCancelled {
                    group.cancelAll()
                    break
                }
                if nextIndex < pending.count {
                    let game = pending[nextIndex]
                    nextIndex += 1
                    group.addTask {
                        _ = await self.assets(for: game.appURL, iconURL: game.iconURL)
                    }
                }
            }
        }

        flushColorCacheToDisk()
    }

    /// Releases decoded `NSImage` instances (e.g., while a game is running) while
    /// retaining lightweight sampled color metadata in memory and on disk.
    func releaseImageCaches() {
        for task in inFlightTasks.values {
            task.cancel()
        }
        inFlightTasks.removeAll()
        assetCache.removeAll()
        assetOrder.removeAll()
        flushColorCacheToDisk()
    }

    func flushColorCacheToDisk() {
        guard isColorCacheDirty else { return }
        do {
            try FileManager.default.createDirectory(at: cacheRoot, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let data = try encoder.encode(colorCache)
            try data.write(to: colorsFileURL, options: .atomic)
            isColorCacheDirty = false
        } catch {
            NSLog("GameAssetStore: failed to write icon-colors.json: %@", error.localizedDescription)
        }
    }

    private func ensureColorCacheLoaded() {
        guard !isColorCacheLoaded else { return }
        isColorCacheLoaded = true
        guard FileManager.default.fileExists(atPath: colorsFileURL.path) else { return }
        do {
            let data = try Data(contentsOf: colorsFileURL)
            colorCache = try JSONDecoder().decode([String: CachedIconColors].self, from: data)
        } catch {
            NSLog("GameAssetStore: failed to read icon-colors.json: %@", error.localizedDescription)
        }
    }

    private func storeImageAsset(_ assets: GameVisualAssets, for appURL: URL) {
        assetCache[appURL] = assets
        touchOrder(appURL)
        while assetOrder.count > maxCachedImages {
            let oldest = assetOrder.removeFirst()
            assetCache.removeValue(forKey: oldest)
        }
    }

    private func touchOrder(_ appURL: URL) {
        if let idx = assetOrder.firstIndex(of: appURL) {
            assetOrder.remove(at: idx)
        }
        assetOrder.append(appURL)
    }

    private static func iconModificationTimestamp(iconURL: URL?, appURL: URL) -> TimeInterval? {
        let targetURL = iconURL ?? appURL
        let attrs = try? FileManager.default.attributesOfItem(atPath: targetURL.path)
        return (attrs?[.modificationDate] as? Date)?.timeIntervalSince1970
    }
}
