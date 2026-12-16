import Foundation

enum FolderPickerEntryKind {
    case selectCurrent
    case parent(URL)
    case shortcut(title: String, url: URL, symbol: String)
    case folder(title: String, url: URL)
}

struct FolderPickerEntry {
    let kind: FolderPickerEntryKind
    let title: String
    let subtitle: String?
    let symbol: String
    let isPrimary: Bool
}

enum FolderBrowserLoader {
    static func displayPath(for url: URL) -> String {
        let homePath = FileManager.default.homeDirectoryForCurrentUser.path
        if url.path == homePath {
            return "~"
        }
        if url.path.hasPrefix(homePath + "/") {
            return "~" + String(url.path.dropFirst(homePath.count))
        }
        return url.path
    }

    static func initialEntries(for url: URL) -> [FolderPickerEntry] {
        var entries: [FolderPickerEntry] = [
            FolderPickerEntry(
                kind: .selectCurrent,
                title: "Use This Folder",
                subtitle: url.lastPathComponent.isEmpty ? "/" : url.lastPathComponent,
                symbol: "checkmark.circle.fill",
                isPrimary: true
            ),
        ]
        let parent = url.deletingLastPathComponent()
        if parent.path != url.path {
            entries.append(
                FolderPickerEntry(
                    kind: .parent(parent),
                    title: ".. (Parent Folder)",
                    subtitle: nil,
                    symbol: "arrow.up.left.square",
                    isPrimary: false
                )
            )
        }
        if url.path != "/Volumes", !url.path.hasPrefix("/Volumes/") {
            entries.append(
                FolderPickerEntry(
                    kind: .shortcut(
                        title: "Drives",
                        url: URL(fileURLWithPath: "/Volumes", isDirectory: true),
                        symbol: "externaldrive.fill"
                    ),
                    title: "External Drives",
                    subtitle: "/Volumes",
                    symbol: "externaldrive.fill",
                    isPrimary: false
                )
            )
        }
        return entries
    }

    static func loadSubdirectories(at targetURL: URL) async -> Result<[URL], Error> {
        await Task.detached(priority: .userInitiated) {
            do {
                let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey, .isHiddenKey]
                let items = try FileManager.default.contentsOfDirectory(
                    at: targetURL,
                    includingPropertiesForKeys: keys,
                    options: [.skipsHiddenFiles]
                )
                let filtered = items.filter { item in
                    let values = try? item.resourceValues(forKeys: Set(keys))
                    let isDir = values?.isDirectory == true
                    let isPackage = values?.isPackage == true || item.pathExtension.lowercased() == "app"
                    return isDir && !isPackage
                }
                var dirs = filtered.sorted {
                    $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending
                }
                if targetURL.path == "/" {
                    let volumesURL = URL(fileURLWithPath: "/Volumes", isDirectory: true)
                    if !dirs.contains(where: { $0.path == "/Volumes" }) {
                        dirs.append(volumesURL)
                        dirs.sort {
                            $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending
                        }
                    }
                }
                return .success(dirs)
            } catch {
                return .failure(error)
            }
        }.value
    }
}
