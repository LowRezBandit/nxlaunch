import Foundation

/// Raw, Sendable description of a CoreGraphics display mode.
///
/// Decoupled from `CGDisplayMode` (which is not Sendable and cannot be constructed in tests)
/// so the filtering, deduplication, and sorting logic in `DisplayModeCatalog` stays pure.
struct DisplayModeDescriptor: Sendable, Equatable {
    var modeID: Int32
    /// Logical size in points ("looks like").
    var width: Int
    var height: Int
    /// Backing size in physical pixels.
    var pixelWidth: Int
    var pixelHeight: Int
    var refreshRate: Double
    var isUsableForDesktopGUI: Bool
    var isNative: Bool = false
    var isDefault: Bool = false
}

/// A logical resolution shown in the Resolution row (points + backing pixels).
struct DisplayResolution: Sendable, Hashable {
    var width: Int
    var height: Int
    var pixelWidth: Int
    var pixelHeight: Int

    var isHiDPI: Bool {
        pixelWidth > width || pixelHeight > height
    }

    /// e.g. `1920×1080 (HiDPI)` or `3840×2160`.
    var label: String {
        let base = "\(width)×\(height)"
        return isHiDPI ? "\(base) (HiDPI)" : base
    }

    var isStandardTVResolution: Bool {
        tvTierName != nil
    }

    /// Console-style TV label (`1080p`, `1440p`, `4K`), preserving `(HiDPI)`,
    /// or falling back to `label` for non-TV resolutions.
    var consoleLabel: String {
        guard let tvTierName else { return label }
        return isHiDPI ? "\(tvTierName) (HiDPI)" : tvTierName
    }

    private var tvTierName: String? {
        switch (width, height) {
        case (1920, 1080): "1080p"
        case (2560, 1440): "1440p"
        case (3840, 2160): "4K"
        default: nil
        }
    }
}

/// A deduplicated, user-facing display mode preset.
struct DisplayModeOption: Sendable, Hashable {
    var modeID: Int32
    var resolution: DisplayResolution
    /// Refresh rate normalized to 0.01 Hz (built-in panels reporting `0` are treated as 60 Hz).
    var refreshRate: Double
    var isNative: Bool

    var refreshLabel: String {
        DisplayModeCatalog.refreshLabel(for: refreshRate)
    }

    /// e.g. `1920×1080 (HiDPI) @ 60Hz` or `3840×2160 @ 59.94Hz`.
    var label: String {
        "\(resolution.label) @ \(refreshLabel)"
    }

    /// Console-style summary, e.g. `1080p (HiDPI) @ 60Hz` or `4K @ 120Hz`.
    var consoleLabel: String {
        "\(resolution.consoleLabel) @ \(refreshLabel)"
    }
}

enum DisplayModeCatalog {
    static let fallbackRefreshRate = 60.0

    /// Rounds to 0.01 Hz so 59.94 and 60 stay distinct while float noise (59.940002) collapses.
    static func normalizedRefreshRate(_ rate: Double) -> Double {
        guard rate.isFinite, rate > 0 else { return fallbackRefreshRate }
        return (rate * 100).rounded() / 100
    }

    /// `60Hz`, `120Hz`, `59.94Hz`, `23.98Hz`.
    static func refreshLabel(for rate: Double) -> String {
        let normalized = normalizedRefreshRate(rate)
        if abs(normalized - normalized.rounded()) < 0.005 {
            return "\(Int(normalized.rounded()))Hz"
        }
        var text = String(format: "%.2f", normalized)
        while text.hasSuffix("0") {
            text.removeLast()
        }
        return "\(text)Hz"
    }

    private struct DedupKey: Hashable {
        var resolution: DisplayResolution
        var centiHertz: Int
    }

    /// Filters out modes unusable for the desktop, deduplicates by (points, pixels, refresh),
    /// preferring native/default modes, and sorts by resolution descending then refresh descending.
    static func options(from descriptors: [DisplayModeDescriptor]) -> [DisplayModeOption] {
        var best: [DedupKey: DisplayModeDescriptor] = [:]
        for descriptor in descriptors {
            guard descriptor.isUsableForDesktopGUI,
                  descriptor.width > 0, descriptor.height > 0,
                  descriptor.pixelWidth > 0, descriptor.pixelHeight > 0
            else { continue }
            let resolution = DisplayResolution(
                width: descriptor.width,
                height: descriptor.height,
                pixelWidth: descriptor.pixelWidth,
                pixelHeight: descriptor.pixelHeight
            )
            let refresh = normalizedRefreshRate(descriptor.refreshRate)
            let key = DedupKey(resolution: resolution, centiHertz: Int((refresh * 100).rounded()))
            if let existing = best[key], rank(existing) >= rank(descriptor) {
                continue
            }
            best[key] = descriptor
        }

        let options = best.map { key, descriptor in
            DisplayModeOption(
                modeID: descriptor.modeID,
                resolution: key.resolution,
                refreshRate: Double(key.centiHertz) / 100,
                isNative: descriptor.isNative
            )
        }
        return options.sorted(by: isOrderedBefore)
    }

    /// Unique resolutions in display order.
    static func resolutions(in options: [DisplayModeOption]) -> [DisplayResolution] {
        var seen = Set<DisplayResolution>()
        var result: [DisplayResolution] = []
        for option in options where seen.insert(option.resolution).inserted {
            result.append(option.resolution)
        }
        return result
    }

    /// Standard console/TV 16:9 resolutions (1080p, 1440p, 4K), keeping both HiDPI
    /// and non-HiDPI variants when available; falls back to all resolutions if none match.
    static func consoleResolutions(in options: [DisplayModeOption]) -> [DisplayResolution] {
        let all = resolutions(in: options)
        let tv = all.filter(\.isStandardTVResolution)
        return tv.isEmpty ? all : tv
    }

    /// All refresh-rate variants of `resolution`, highest first.
    static func refreshOptions(for resolution: DisplayResolution, in options: [DisplayModeOption]) -> [DisplayModeOption] {
        options
            .filter { $0.resolution == resolution }
            .sorted { $0.refreshRate > $1.refreshRate }
    }

    /// The variant of `resolution` whose refresh rate is closest to `preferredRefreshRate`
    /// (ties resolved toward the higher rate).
    static func closestOption(
        for resolution: DisplayResolution,
        preferredRefreshRate: Double,
        in options: [DisplayModeOption]
    ) -> DisplayModeOption? {
        refreshOptions(for: resolution, in: options).min { lhs, rhs in
            let lhsDistance = abs(lhs.refreshRate - preferredRefreshRate)
            let rhsDistance = abs(rhs.refreshRate - preferredRefreshRate)
            if abs(lhsDistance - rhsDistance) < 0.001 {
                return lhs.refreshRate > rhs.refreshRate
            }
            return lhsDistance < rhsDistance
        }
    }

    /// Finds the option matching a descriptor's geometry and refresh rate.
    static func option(matching descriptor: DisplayModeDescriptor, in options: [DisplayModeOption]) -> DisplayModeOption? {
        let resolution = DisplayResolution(
            width: descriptor.width,
            height: descriptor.height,
            pixelWidth: descriptor.pixelWidth,
            pixelHeight: descriptor.pixelHeight
        )
        let refresh = normalizedRefreshRate(descriptor.refreshRate)
        return options.first { $0.resolution == resolution && abs($0.refreshRate - refresh) < 0.005 }
    }

    /// Whether a descriptor describes the same mode as `option` (geometry + refresh, mode ID optional).
    static func descriptor(_ descriptor: DisplayModeDescriptor, matches option: DisplayModeOption, requireModeID: Bool) -> Bool {
        if requireModeID, descriptor.modeID != option.modeID {
            return false
        }
        return descriptor.width == option.resolution.width
            && descriptor.height == option.resolution.height
            && descriptor.pixelWidth == option.resolution.pixelWidth
            && descriptor.pixelHeight == option.resolution.pixelHeight
            && abs(normalizedRefreshRate(descriptor.refreshRate) - option.refreshRate) < 0.005
    }

    private static func rank(_ descriptor: DisplayModeDescriptor) -> Int {
        (descriptor.isNative ? 2 : 0) + (descriptor.isDefault ? 1 : 0)
    }

    private static func isOrderedBefore(_ lhs: DisplayModeOption, _ rhs: DisplayModeOption) -> Bool {
        let lhsPoints = lhs.resolution.width * lhs.resolution.height
        let rhsPoints = rhs.resolution.width * rhs.resolution.height
        if lhsPoints != rhsPoints {
            return lhsPoints > rhsPoints
        }
        if lhs.resolution.width != rhs.resolution.width {
            return lhs.resolution.width > rhs.resolution.width
        }
        let lhsPixels = lhs.resolution.pixelWidth * lhs.resolution.pixelHeight
        let rhsPixels = rhs.resolution.pixelWidth * rhs.resolution.pixelHeight
        if lhsPixels != rhsPixels {
            return lhsPixels > rhsPixels
        }
        if lhs.refreshRate != rhs.refreshRate {
            return lhs.refreshRate > rhs.refreshRate
        }
        return lhs.modeID < rhs.modeID
    }
}
