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

        return Task.detached(priority: .userInitiated) {
            await withTaskGroup(of: (Int, NSImage, NSColor?)?.self) { group in
                let maxConcurrent = 6
                var nextOffset = 0

                func enqueueNext() {
                    guard nextOffset < missing.count else { return }
                    let (idx, iconURL, appURL) = missing[nextOffset]
                    nextOffset += 1
                    group.addTask {
                        if Task.isCancelled {
                            return nil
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
                            return nil
                        }
                        return (idx, normalized.image, accent)
                    }
                }

                for _ in 0 ..< min(maxConcurrent, missing.count) {
                    enqueueNext()
                }

                for await result in group {
                    if Task.isCancelled {
                        group.cancelAll()
                        return
                    }
                    if let (idx, image, accent) = result {
                        await MainActor.run {
                            guard !Task.isCancelled else { return }
                            onResolved(idx, image, accent)
                        }
                    }
                    enqueueNext()
                }
            }
        }
    }
}

extension NSColor {
    /// Extracts HSB components for screensaver palettes, substituting a cool slate hue when monochrome.
    func screensaverHSB(
        minSaturation: CGFloat,
        minBrightness: CGFloat
    ) -> (hue: CGFloat, saturation: CGFloat, brightness: CGFloat) {
        let srgb = usingColorSpace(.sRGB) ?? self
        let rawSat = srgb.saturationComponent
        let hue = rawSat < 0.08 ? 0.60 : srgb.hueComponent
        let sat = rawSat < 0.08 ? 0.45 : max(rawSat, minSaturation)
        let bri = max(srgb.brightnessComponent, minBrightness)
        return (hue, sat, bri)
    }
}
