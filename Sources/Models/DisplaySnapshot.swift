import Foundation

/// The user's original desktop display configuration, captured before nxLaunch makes its first
/// display change. Persisted to disk so it can be restored after a crash or force-quit.
struct DisplaySnapshot: Codable, Equatable, Sendable {
    var displayID: UInt32
    /// EDID identity used to re-find the display if its `CGDirectDisplayID` changed.
    var vendorNumber: UInt32
    var modelNumber: UInt32
    var serialNumber: UInt32
    var modeID: Int32
    var width: Int
    var height: Int
    var pixelWidth: Int
    var pixelHeight: Int
    var refreshRate: Double
    /// `nil` when HDR state could not be read (unsupported display or missing CoreDisplay symbols).
    var hdrEnabled: Bool?

    enum CodingKeys: String, CodingKey {
        case displayID = "display_id"
        case vendorNumber = "vendor_number"
        case modelNumber = "model_number"
        case serialNumber = "serial_number"
        case modeID = "mode_id"
        case width
        case height
        case pixelWidth = "pixel_width"
        case pixelHeight = "pixel_height"
        case refreshRate = "refresh_rate"
        case hdrEnabled = "hdr_enabled"
    }

    var option: DisplayModeOption {
        DisplayModeOption(
            modeID: modeID,
            resolution: DisplayResolution(
                width: width, height: height, pixelWidth: pixelWidth, pixelHeight: pixelHeight
            ),
            refreshRate: DisplayModeCatalog.normalizedRefreshRate(refreshRate),
            isNative: false
        )
    }

    static var defaultURL: URL {
        LauncherConfig.configURL
            .deletingLastPathComponent()
            .appendingPathComponent("display-snapshot.json", isDirectory: false)
    }

    static func load(from url: URL = defaultURL) -> DisplaySnapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(DisplaySnapshot.self, from: data)
    }

    func save(to url: URL = Self.defaultURL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: url, options: .atomic)
    }

    static func remove(at url: URL = defaultURL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.removeItem(at: url)
    }
}
