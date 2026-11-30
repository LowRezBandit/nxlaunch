import AppKit
import Foundation

struct GameEntry: Equatable {
    let title: String
    let titleID: String
    let bundleID: String
    let appURL: URL
    let iconURL: URL?

    static func == (lhs: GameEntry, rhs: GameEntry) -> Bool {
        lhs.appURL == rhs.appURL
    }
}

enum GameScanner {
    static func scan(config: LauncherConfig) -> [GameEntry] {
        var results: [GameEntry] = []
        var seenResolvedPaths = Set<String>()

        for dir in config.expandedDirectories() {
            scanDirectory(
                at: dir,
                depth: 0,
                maxDepth: 2,
                onlyNxnative: config.onlyNxnative,
                seenResolvedPaths: &seenResolvedPaths,
                results: &results
            )
        }

        return results.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    private static func scanDirectory(
        at dir: URL,
        depth: Int,
        maxDepth: Int,
        onlyNxnative: Bool,
        seenResolvedPaths: inout Set<String>,
        results: inout [GameEntry]
    ) {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: dir.path, isDirectory: &isDir), isDir.boolValue,
              let items = try? fm.contentsOfDirectory(
                  at: dir,
                  includingPropertiesForKeys: [.isAliasFileKey, .isSymbolicLinkKey, .isDirectoryKey],
                  options: [.skipsHiddenFiles]
              ) else {
            return
        }

        for item in items {
            if let resolved = resolveAppBundle(at: item) {
                let canonical = resolved.standardizedFileURL.path
                if !seenResolvedPaths.contains(canonical),
                   let entry = readEntry(appURL: resolved, onlyNxnative: onlyNxnative) {
                    seenResolvedPaths.insert(canonical)
                    results.append(entry)
                }
                continue
            }

            guard depth < maxDepth else { continue }
            let name = item.lastPathComponent
            guard !name.hasPrefix("_"), item.pathExtension.lowercased() != "app" else { continue }
            scanDirectory(
                at: item,
                depth: depth + 1,
                maxDepth: maxDepth,
                onlyNxnative: onlyNxnative,
                seenResolvedPaths: &seenResolvedPaths,
                results: &results
            )
        }
    }

    private static func resolveAppBundle(at url: URL) -> URL? {
        let fm = FileManager.default
        var target = url

        // Resolve Finder aliases and symlinks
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
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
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
}
