import AppKit
import ImageIO

/// Lightweight, disk-backed metadata and artwork service.
/// Checks TitleDB (`blawar/titledb`) first, then falls back to `ec.nintendo.com`
/// for unmatched Title IDs (such as Switch 2 `0400...` titles).
actor MetadataService {
    static let shared = MetadataService()

    private static let titleDBURL = URL(string: "https://raw.githubusercontent.com/blawar/titledb/master/US.en.json")!
    private static let countryCodes = ["US", "GB", "JP"]
    private static let retryInterval: TimeInterval = 60 * 60 * 24 * 7 // 7 days for missing entries

    private let cacheRoot: URL
    private let metadataDir: URL
    private let imagesDir: URL
    private let session: URLSession

    private var metadataByTitleID: [String: GameMetadata] = [:]
    private var artworkCache: [String: (banner: NSImage?, screenshots: [NSImage])] = [:]
    private var artworkOrder: [String] = []
    private let maxCachedGames = 3
    private var inFlightSyncTask: Task<[String: GameMetadata], Never>?

    init(cacheRoot: URL? = nil) {
        let root = cacheRoot ?? FileManager.default
            .urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("nxLaunch", isDirectory: true)
        self.cacheRoot = root
        self.metadataDir = root.appendingPathComponent("metadata", isDirectory: true)
        self.imagesDir = root.appendingPathComponent("images", isDirectory: true)

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 30
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpAdditionalHeaders = [
            "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
            "Accept-Language": "en-US,en;q=0.9",
        ]
        self.session = URLSession(configuration: config)
    }

    /// Loads any already-cached metadata from disk for the given `titleIDs`.
    func loadCachedMetadata(for titleIDs: [String]) -> [String: GameMetadata] {
        let normalized = Set(titleIDs.map { $0.uppercased() }.filter { !$0.isEmpty })
        var loaded: [String: GameMetadata] = [:]
        let decoder = JSONDecoder()

        for id in normalized {
            if let existing = metadataByTitleID[id] {
                loaded[id] = existing
                continue
            }
            let fileURL = metadataDir.appendingPathComponent("\(id).json")
            guard let data = try? Data(contentsOf: fileURL),
                  let decoded = try? decoder.decode(GameMetadata.self, from: data)
            else {
                continue
            }
            metadataByTitleID[id] = decoded
            loaded[id] = decoded
        }

        return loaded
    }

    func cachedMetadata(for titleID: String) -> GameMetadata? {
        let id = titleID.uppercased()
        guard !id.isEmpty else { return nil }
        if let existing = metadataByTitleID[id] {
            return existing
        }
        let fileURL = metadataDir.appendingPathComponent("\(id).json")
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode(GameMetadata.self, from: data)
        else {
            return nil
        }
        metadataByTitleID[id] = decoded
        return decoded
    }

    /// Fetches Nintendo eShop metadata in the background for any `titleIDs` not yet cached
    /// at the current schema version, persisting matched entries to disk.
    func syncMissingMetadata(for titleIDs: [String], forceRefresh: Bool = false) async -> [String: GameMetadata] {
        let normalized = Set(titleIDs.map { $0.uppercased() }.filter { !$0.isEmpty })
        guard !normalized.isEmpty else { return [:] }

        _ = loadCachedMetadata(for: Array(normalized))
        let now = Date()
        let missing: Set<String>
        if forceRefresh {
            inFlightSyncTask?.cancel()
            inFlightSyncTask = nil
            missing = normalized
        } else {
            missing = normalized.filter { id in
                guard let existing = metadataByTitleID[id] else { return true }
                if existing.schemaVersion < GameMetadata.currentSchemaVersion {
                    return true
                }
                let isNegativeOnly = existing.name == nil && existing.bannerURL == nil && existing.screenshotURLs.isEmpty
                return isNegativeOnly && now.timeIntervalSince(existing.fetchedAt) > Self.retryInterval
            }
        }

        guard !missing.isEmpty else {
            return metadataByTitleID
        }

        if let existingTask = inFlightSyncTask {
            return await existingTask.value
        }

        let task = Task<[String: GameMetadata], Never> { [weak self] in
            guard let self else { return [:] }
            return await self.performSync(targetIDs: missing, clearExistingImages: forceRefresh)
        }
        inFlightSyncTask = task
        let result = await task.value
        inFlightSyncTask = nil
        return result
    }

    private func performSync(targetIDs: Set<String>, clearExistingImages: Bool = false) async -> [String: GameMetadata] {
        var fetchedRecords: [String: GameMetadata] = [:]

        // Tier 1: TitleDB (exact match for Switch 1 0100... titles)
        do {
            let (data, response) = try await session.data(from: Self.titleDBURL)
            if let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) {
                let now = Date()
                let titleDBMatched = await Task.detached(priority: .utility) {
                    GameMetadata.filterTitleDBData(data, matching: targetIDs, fetchedAt: now)
                }.value
                for (id, record) in titleDBMatched {
                    fetchedRecords[id] = record
                }
            }
        } catch {
            // Transient TitleDB failure: continue to eShop fallback for unmatched IDs.
        }

        // Tier 2: Direct Nintendo eShop fallback for any remaining unmatched Title IDs (e.g., Switch 2 0400...)
        let remainingIDs = targetIDs.filter { fetchedRecords[$0] == nil }
        if !remainingIDs.isEmpty {
            let ids = Array(remainingIDs)
            let maxConcurrent = 4

            await withTaskGroup(of: (String, GameMetadata?).self) { group in
                var index = 0
                for _ in 0 ..< min(maxConcurrent, ids.count) {
                    let id = ids[index]
                    index += 1
                    group.addTask {
                        let record = await self.fetchStoreMetadata(for: id)
                        return (id, record)
                    }
                }

                while let (id, record) = await group.next() {
                    if let record {
                        fetchedRecords[id] = record
                    }
                    if index < ids.count {
                        let nextID = ids[index]
                        index += 1
                        group.addTask {
                            let nextRecord = await self.fetchStoreMetadata(for: nextID)
                            return (nextID, nextRecord)
                        }
                    }
                }
            }
        }

        try? FileManager.default.createDirectory(at: metadataDir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let now = Date()

        if clearExistingImages && !fetchedRecords.isEmpty {
            releaseImageCaches()
            for id in fetchedRecords.keys {
                let gameImgDir = imagesDir.appendingPathComponent(id, isDirectory: true)
                try? FileManager.default.removeItem(at: gameImgDir)
            }
        }

        for id in targetIDs {
            if fetchedRecords[id] == nil,
               let existing = metadataByTitleID[id],
               existing.name != nil || existing.bannerURL != nil || !existing.screenshotURLs.isEmpty
            {
                // Preserve valid cached metadata if a forced refresh fails offline
                continue
            }
            let record = fetchedRecords[id] ?? GameMetadata(
                titleID: id,
                name: nil,
                publisher: nil,
                description: nil,
                bannerURL: nil,
                screenshotURLs: [],
                fetchedAt: now
            )
            metadataByTitleID[id] = record
            let fileURL = metadataDir.appendingPathComponent("\(id).json")
            if let encoded = try? encoder.encode(record) {
                try? encoded.write(to: fileURL, options: .atomic)
            }
        }

        return metadataByTitleID
    }

    private func fetchStoreMetadata(for titleID: String) async -> GameMetadata? {
        for country in Self.countryCodes {
            guard let url = URL(string: "https://ec.nintendo.com/apps/\(titleID)/\(country)") else {
                continue
            }
            do {
                let (data, response) = try await session.data(from: url)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                    continue
                }
                guard let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
                    continue
                }
                let parsed = await Task.detached(priority: .utility) {
                    GameMetadata.fromNintendoStoreHTML(html, titleID: titleID)
                }.value
                if let parsed {
                    return parsed
                }
            } catch {
                // Offline or transient failure: stop trying additional regions for this title.
                return nil
            }
        }
        return nil
    }

    /// Loads and downsamples the hero banner and up to 5 screenshots for `titleID`.
    /// Keeps at most 3 recent games' decoded artwork in RAM at a time.
    func cachedArtwork(for titleID: String) -> (banner: NSImage?, screenshots: [NSImage])? {
        let id = titleID.uppercased()
        guard !id.isEmpty,
              let cached = artworkCache[id],
              cached.banner != nil || !cached.screenshots.isEmpty
        else {
            return nil
        }
        return cached
    }

    func loadArtwork(
        for titleID: String,
        allowNetwork: Bool
    ) async -> (banner: NSImage?, screenshots: [NSImage]) {
        let id = titleID.uppercased()
        guard !id.isEmpty else { return (nil, []) }

        if let cached = artworkCache[id], (cached.banner != nil || !cached.screenshots.isEmpty) {
            artworkOrder.removeAll { $0 == id }
            artworkOrder.append(id)
            return cached
        }

        guard let meta = cachedMetadata(for: id) else {
            return (nil, [])
        }

        let gameImgDir = imagesDir.appendingPathComponent(id, isDirectory: true)
        let bannerFile = gameImgDir.appendingPathComponent("banner.dat")

        let bannerData = await fetchOrReadImageData(
            localURL: bannerFile,
            remoteURL: meta.bannerURL,
            allowNetwork: allowNetwork,
            directory: gameImgDir
        )

        var screenshotDataList: [Data] = []
        for (index, remoteURL) in meta.screenshotURLs.prefix(5).enumerated() {
            let localURL = gameImgDir.appendingPathComponent("screen_\(index).dat")
            if let data = await fetchOrReadImageData(
                localURL: localURL,
                remoteURL: remoteURL,
                allowNetwork: allowNetwork,
                directory: gameImgDir
            ) {
                screenshotDataList.append(data)
            }
        }

        let decoded = await Task.detached(priority: .userInitiated) { () -> (NSImage?, [NSImage]) in
            let banner = bannerData.flatMap { Self.downsampleImage(data: $0, maxPixelSize: 1600) }
            let screens = screenshotDataList.compactMap { Self.downsampleImage(data: $0, maxPixelSize: 560) }
            return (banner, screens)
        }.value

        artworkCache[id] = decoded
        artworkOrder.removeAll { $0 == id }
        artworkOrder.append(id)
        while artworkOrder.count > maxCachedGames {
            let evicted = artworkOrder.removeFirst()
            artworkCache.removeValue(forKey: evicted)
        }
        return decoded
    }

    /// Lazily decodes a full-HD (`1920px`) screenshot from the disk cache (or remote URL)
    /// for the fullscreen lightbox without retaining it in idle memory.
    func loadFullResolutionScreenshot(
        for titleID: String,
        index: Int,
        allowNetwork: Bool
    ) async -> NSImage? {
        let id = titleID.uppercased()
        guard !id.isEmpty, index >= 0 else { return nil }
        let gameImgDir = imagesDir.appendingPathComponent(id, isDirectory: true)
        let localURL = gameImgDir.appendingPathComponent("screen_\(index).dat")
        let remoteURL: URL? = cachedMetadata(for: id).flatMap { meta in
            meta.screenshotURLs.indices.contains(index) ? meta.screenshotURLs[index] : nil
        }
        guard let data = await fetchOrReadImageData(
            localURL: localURL,
            remoteURL: remoteURL,
            allowNetwork: allowNetwork,
            directory: gameImgDir
        ) else {
            return nil
        }
        return await Task.detached(priority: .userInitiated) {
            Self.downsampleImage(data: data, maxPixelSize: 1920)
        }.value
    }

    private func fetchOrReadImageData(
        localURL: URL,
        remoteURL: URL?,
        allowNetwork: Bool,
        directory: URL
    ) async -> Data? {
        if let cached = try? Data(contentsOf: localURL), !cached.isEmpty {
            return cached
        }
        guard allowNetwork, let remoteURL else { return nil }
        do {
            let (data, response) = try await session.data(from: remoteURL)
            guard let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  !data.isEmpty
            else {
                return nil
            }
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try? data.write(to: localURL, options: .atomic)
            return data
        } catch {
            return nil
        }
    }

    /// Drops in-memory decoded artwork while keeping disk cache intact (called on game launch).
    func releaseImageCaches() {
        artworkCache.removeAll()
        artworkOrder.removeAll()
    }

    /// Removes all cached metadata and images from disk and RAM.
    func clearCache() {
        inFlightSyncTask?.cancel()
        inFlightSyncTask = nil
        metadataByTitleID.removeAll()
        releaseImageCaches()
        try? FileManager.default.removeItem(at: metadataDir)
        try? FileManager.default.removeItem(at: imagesDir)
    }

    private nonisolated static func downsampleImage(data: Data, maxPixelSize: Int) -> NSImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }
}
