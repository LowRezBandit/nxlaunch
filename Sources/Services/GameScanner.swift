import AppKit

struct GameEntry: Equatable, Sendable {
    let title: String
    let titleID: String
    let bundleID: String
    let appURL: URL
    let iconURL: URL?

    var platformLabel: String? {
        let upper = titleID.uppercased()
        if upper.hasPrefix("0400") {
            return "Switch 2"
        }
        if upper.hasPrefix("0100") {
            return "Switch 1"
        }
        return nil
    }

    static func == (lhs: GameEntry, rhs: GameEntry) -> Bool {
        lhs.appURL == rhs.appURL
    }
}

enum GameScanner {
    private struct ScanContext {
        let maxDepth: Int
        let onlyNxnative: Bool
        var seenResolvedPaths = Set<String>()
        var results: [GameEntry] = []
    }

    static func scan(config: LauncherConfig) -> [GameEntry] {
        var context = ScanContext(maxDepth: 2, onlyNxnative: config.onlyNxnative)

        for dir in config.expandedDirectories() {
            scanDirectory(at: dir, depth: 0, context: &context)
        }

        return context.results.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    private static func scanDirectory(at dir: URL, depth: Int, context: inout ScanContext) {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: dir.path, isDirectory: &isDir), isDir.boolValue,
              let items = try? fm.contentsOfDirectory(
                  at: dir,
                  includingPropertiesForKeys: [.isAliasFileKey, .isSymbolicLinkKey, .isDirectoryKey],
                  options: [.skipsHiddenFiles]
              )
        else {
            return
        }

        for item in items {
            if let resolved = resolveAppBundle(at: item) {
                let canonical = resolved.standardizedFileURL.path
                if !context.seenResolvedPaths.contains(canonical),
                   let entry = readEntry(appURL: resolved, onlyNxnative: context.onlyNxnative)
                {
                    context.seenResolvedPaths.insert(canonical)
                    context.results.append(entry)
                }
                continue
            }

            guard depth < context.maxDepth else { continue }
            let name = item.lastPathComponent
            guard !name.hasPrefix("_"), item.pathExtension.lowercased() != "app" else { continue }
            scanDirectory(at: item, depth: depth + 1, context: &context)
        }
    }

    private static func resolveAppBundle(at url: URL) -> URL? {
        let fm = FileManager.default
        var target = url

        if let resolved = try? URL(resolvingAliasFileAt: url, options: [.withoutUI, .withoutMounting]) {
            target = resolved
        } else {
            target = url.resolvingSymlinksInPath()
        }

        guard target.pathExtension.lowercased() == "app" else { return nil }
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: target.path, isDirectory: &isDir), isDir.boolValue else {
            return nil
        }
        return target
    }

    private static func readEntry(appURL: URL, onlyNxnative: Bool) -> GameEntry? {
        let infoURL = appURL
            .appendingPathComponent("Contents", isDirectory: true)
            .appendingPathComponent("Info.plist", isDirectory: false)

        guard let data = try? Data(contentsOf: infoURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else {
            return nil
        }

        let titleID = (plist["DMTitleID"] as? String) ?? ""
        if onlyNxnative && titleID.isEmpty {
            return nil
        }

        let displayName = (plist["CFBundleDisplayName"] as? String)
            ?? (plist["CFBundleName"] as? String)
            ?? appURL.deletingPathExtension().lastPathComponent
        let bundleID = (plist["CFBundleIdentifier"] as? String) ?? ""

        var iconURL: URL?
        let resourcesDir = appURL
            .appendingPathComponent("Contents", isDirectory: true)
            .appendingPathComponent("Resources", isDirectory: true)

        if let iconFile = plist["CFBundleIconFile"] as? String, !iconFile.isEmpty {
            let candidate = iconFile.hasSuffix(".icns")
                ? resourcesDir.appendingPathComponent(iconFile)
                : resourcesDir.appendingPathComponent("\(iconFile).icns")
            if FileManager.default.fileExists(atPath: candidate.path) {
                iconURL = candidate
            }
        }
        if iconURL == nil {
            let defaultIcon = resourcesDir.appendingPathComponent("AppIcon.icns")
            if FileManager.default.fileExists(atPath: defaultIcon.path) {
                iconURL = defaultIcon
            }
        }

        return GameEntry(
            title: displayName,
            titleID: titleID,
            bundleID: bundleID,
            appURL: appURL,
            iconURL: iconURL
        )
    }

    static func folderPresets(currentDir: String?) -> [String] {
        var list: [String] = []
        if LauncherConfig.nxCompileGamesDir() != nil {
            list.append(LauncherConfig.compileSentinel)
        }
        for dir in ["~/Applications/nxnative", "~/Applications", "/Applications"] {
            list.append(dir)
        }
        if let current = currentDir, !list.contains(current) {
            list.insert(current, at: 0)
        }
        return list
    }

    struct FolderScanSummary: Sendable {
        let count: Int
        let sampleGames: [GameEntry]
    }

    static func scanSummaries(
        presets: [String],
        onlyNxnative: Bool,
        sampleLimit: Int = 6
    ) async -> [String: FolderScanSummary] {
        await Task.detached(priority: .userInitiated) { () -> [String: FolderScanSummary] in
            var result: [String: FolderScanSummary] = [:]
            for preset in presets {
                if Task.isCancelled {
                    return result
                }
                let probeConfig = LauncherConfig(gamesDir: [preset], onlyNxnative: onlyNxnative)
                let games = scan(config: probeConfig)
                result[preset] = FolderScanSummary(
                    count: games.count,
                    sampleGames: Array(games.prefix(max(0, sampleLimit)))
                )
            }
            return result
        }.value
    }

    static func scanCounts(presets: [String], onlyNxnative: Bool) async -> [String: Int] {
        let summaries = await scanSummaries(presets: presets, onlyNxnative: onlyNxnative, sampleLimit: 0)
        return summaries.mapValues(\.count)
    }
}
