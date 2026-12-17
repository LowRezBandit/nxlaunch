import AppKit

/// Lightweight snapshot of a game entry and its cached icon/accent for the screensaver.
struct ScreensaverGameItem: Sendable {
    let entry: GameEntry
    let icon: NSImage?
    let primaryColor: NSColor?
    let secondaryColor: NSColor?
    let tertiaryColor: NSColor?
    let playTimeSeconds: Double?

    init(
        entry: GameEntry,
        icon: NSImage?,
        primaryColor: NSColor?,
        secondaryColor: NSColor? = nil,
        tertiaryColor: NSColor? = nil,
        playTimeSeconds: Double?
    ) {
        self.entry = entry
        self.icon = icon
        self.primaryColor = primaryColor
        self.secondaryColor = secondaryColor
        self.tertiaryColor = tertiaryColor
        self.playTimeSeconds = playTimeSeconds
    }
}

enum ScreensaverIconLoader {
    static func loadMissingIcons(
        items: [ScreensaverGameItem],
        existingIcons: [Int: NSImage],
        onResolved: @escaping @MainActor (
            _ index: Int,
            _ image: NSImage,
            _ primary: NSColor?,
            _ secondary: NSColor?,
            _ tertiary: NSColor?
        ) -> Void
    ) -> Task<Void, Never>? {
        let missing = items.enumerated().compactMap { idx, item -> (Int, URL?, URL)? in
            guard existingIcons[idx] == nil else { return nil }
            return (idx, item.entry.iconURL, item.entry.appURL)
        }
        guard !missing.isEmpty else { return nil }

        return Task.detached(priority: .userInitiated) {
            await withTaskGroup(of: (Int, NSImage, NSColor?, NSColor?, NSColor?)?.self) { group in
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
                        guard let assets = await GameAssetStore.shared.assets(for: appURL, iconURL: iconURL) else {
                            return nil
                        }
                        if Task.isCancelled {
                            return nil
                        }
                        return (idx, assets.image, assets.primaryColor, assets.secondaryColor, assets.tertiaryColor)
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
                    if let (idx, image, primary, secondary, tertiary) = result {
                        await MainActor.run {
                            guard !Task.isCancelled else { return }
                            onResolved(idx, image, primary, secondary, tertiary)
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
