import AppKit

/// Lightweight snapshot of a game entry and its cached icon/accent for the screensaver.
struct ScreensaverGameItem {
    let entry: GameEntry
    let icon: NSImage?
    let accentColor: NSColor?
    let playTimeSeconds: Double?
}

enum ScreensaverIconLoader {
    static func loadMissingIcons(
        items: [ScreensaverGameItem],
        existingIcons: [Int: NSImage],
        onResolved: @escaping @MainActor (_ index: Int, _ image: NSImage, _ accent: NSColor?) -> Void
    ) -> Task<Void, Never>? {
        let missing = items.enumerated().compactMap { idx, item -> (Int, URL?, URL)? in
            guard existingIcons[idx] == nil else { return nil }
            return (idx, item.entry.iconURL, item.entry.appURL)
        }
        guard !missing.isEmpty else { return nil }

        return Task.detached(priority: .utility) {
            for (idx, iconURL, appURL) in missing {
                if Task.isCancelled {
                    return
                }
                let raw: NSImage =
                    if let iconURL, let img = NSImage(contentsOf: iconURL) {
                        img
                    } else {
                        NSWorkspace.shared.icon(forFile: appURL.path)
                    }
                let normalized = raw.trimmedToOpaqueBounds().aspectFilledSquareIfNearSquare()
                let accent = normalized.image.vibrantAccentColor()
                if Task.isCancelled {
                    return
                }

                await MainActor.run {
                    guard !Task.isCancelled else { return }
                    onResolved(idx, normalized.image, accent)
                }
            }
        }
    }
}
