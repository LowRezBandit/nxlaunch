import AppKit

enum LauncherBackgroundStyle: String, Codable, CaseIterable {
    case dynamic
    case black
    case slate
    case red
    case blue
    case green
    case orange
    case yellow
    case purple
    case pink

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = LauncherBackgroundStyle(rawValue: raw) ?? .dynamic
    }

    var usesNeutralBorder: Bool {
        switch self {
        case .dynamic, .black, .slate: return false
        case .red, .blue, .green, .orange, .yellow, .purple, .pink: return true
        }
    }

    var swatchColor: NSColor? {
        switch self {
        case .dynamic: return nil
        case .black: return NSColor.black
        case .slate: return NSColor(srgbRed: 0.32, green: 0.35, blue: 0.41, alpha: 1.0)
        case .red: return NSColor(srgbRed: 0.86, green: 0.16, blue: 0.18, alpha: 1.0)
        case .blue: return NSColor(srgbRed: 0.15, green: 0.42, blue: 0.94, alpha: 1.0)
        case .green: return NSColor(srgbRed: 0.10, green: 0.66, blue: 0.32, alpha: 1.0)
        case .orange: return NSColor(srgbRed: 0.94, green: 0.48, blue: 0.12, alpha: 1.0)
        case .yellow: return NSColor(srgbRed: 0.93, green: 0.76, blue: 0.14, alpha: 1.0)
        case .purple: return NSColor(srgbRed: 0.54, green: 0.25, blue: 0.92, alpha: 1.0)
        case .pink: return NSColor(srgbRed: 0.92, green: 0.28, blue: 0.60, alpha: 1.0)
        }
    }
}

struct LauncherConfig: Codable {
    static let builderSentinel = "@nxnative_builder"
    static let compileBundleIDs = ["com.nxnative.compile", "com.nxnative.builder"]
    static let compileAppNames = ["nxCompile.app", "NX.Compile.app", "NXNative Builder.app"]

    var gamesDir: [String]
    var onlyNxnative: Bool
    var soundsEnabled: Bool
    var hapticsEnabled: Bool
    var keepScreenAwake: Bool
    var showBatteryPercentage: Bool
    var fullscreen: Bool
    var backgroundStyle: LauncherBackgroundStyle

    enum CodingKeys: String, CodingKey {
        case gamesDir = "games_dir"
        case onlyNxnative = "only_nxnative"
        case soundsEnabled = "sounds_enabled"
        case hapticsEnabled = "haptics_enabled"
        case keepScreenAwake = "keep_screen_awake"
        case showBatteryPercentage = "show_battery_percentage"
        case fullscreen = "fullscreen"
        case backgroundStyle = "background_style"
    }

    static let defaultConfig = LauncherConfig(
        gamesDir: ["~/Applications/nxnative"],
        onlyNxnative: true,
        soundsEnabled: true,
        hapticsEnabled: true,
        keepScreenAwake: true,
        showBatteryPercentage: true,
        fullscreen: true,
        backgroundStyle: .dynamic
    )

    init(
        gamesDir: [String],
        onlyNxnative: Bool,
        soundsEnabled: Bool = true,
        hapticsEnabled: Bool = true,
        keepScreenAwake: Bool = true,
        showBatteryPercentage: Bool = true,
        fullscreen: Bool = true,
        backgroundStyle: LauncherBackgroundStyle = .dynamic
    ) {
        self.gamesDir = gamesDir
        self.onlyNxnative = onlyNxnative
        self.soundsEnabled = soundsEnabled
        self.hapticsEnabled = hapticsEnabled
        self.keepScreenAwake = keepScreenAwake
        self.showBatteryPercentage = showBatteryPercentage
        self.fullscreen = fullscreen
        self.backgroundStyle = backgroundStyle
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        gamesDir = try container.decodeIfPresent([String].self, forKey: .gamesDir) ?? ["~/Applications/nxnative"]
        onlyNxnative = try container.decodeIfPresent(Bool.self, forKey: .onlyNxnative) ?? true
        soundsEnabled = try container.decodeIfPresent(Bool.self, forKey: .soundsEnabled) ?? true
        hapticsEnabled = try container.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? true
        keepScreenAwake = try container.decodeIfPresent(Bool.self, forKey: .keepScreenAwake) ?? true
        showBatteryPercentage = try container.decodeIfPresent(Bool.self, forKey: .showBatteryPercentage) ?? true
        fullscreen = try container.decodeIfPresent(Bool.self, forKey: .fullscreen) ?? true
        backgroundStyle = try container.decodeIfPresent(LauncherBackgroundStyle.self, forKey: .backgroundStyle) ?? .dynamic
    }

    static var configURL: URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home
            .appendingPathComponent(".config", isDirectory: true)
            .appendingPathComponent("nxlaunch", isDirectory: true)
            .appendingPathComponent("config.json", isDirectory: false)
    }

    private static var legacyConfigURLs: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            home.appendingPathComponent(".config/nx.launch/config.json", isDirectory: false),
            home.appendingPathComponent(".config/nxlauncher/config.json", isDirectory: false),
        ]
    }

    static func loadOrCreate() -> LauncherConfig {
        let url = configURL
        let fm = FileManager.default

        if !fm.fileExists(atPath: url.path) {
            for legacyURL in legacyConfigURLs where fm.fileExists(atPath: legacyURL.path) {
                if let legacyData = try? Data(contentsOf: legacyURL),
                   let decoded = try? JSONDecoder().decode(LauncherConfig.self, from: legacyData) {
                    decoded.save()
                    return decoded
                }
            }
            let initialConfig = nxnativeBuilderGamesDir() != nil
                ? LauncherConfig(
                    gamesDir: [builderSentinel],
                    onlyNxnative: defaultConfig.onlyNxnative,
                    soundsEnabled: defaultConfig.soundsEnabled,
                    hapticsEnabled: defaultConfig.hapticsEnabled,
                    keepScreenAwake: defaultConfig.keepScreenAwake,
                    showBatteryPercentage: defaultConfig.showBatteryPercentage,
                    fullscreen: defaultConfig.fullscreen,
                    backgroundStyle: defaultConfig.backgroundStyle
                )
                : defaultConfig
            let dir = url.deletingLastPathComponent()
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            if let data = try? encoder.encode(initialConfig) {
                try? data.write(to: url, options: .atomic)
            }
            return initialConfig
        }

        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(LauncherConfig.self, from: data) else {
            return defaultConfig
        }
        return decoded
    }

    func save() {
        let dir = Self.configURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(self) {
            try? data.write(to: Self.configURL, options: .atomic)
        }
    }

    /// Returns the NX.Compile (or legacy NXNative Builder) output directory if installed, or nil otherwise.
    static func nxnativeBuilderGamesDir() -> String? {
        let fm = FileManager.default
        let homeApps = fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)

        var matchedBundleID: String?
        for bundleID in compileBundleIDs {
            if NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil {
                matchedBundleID = bundleID
                break
            }
        }
        if matchedBundleID == nil {
            for appName in compileAppNames {
                let systemPath = "/Applications/\(appName)"
                let userPath = homeApps.appendingPathComponent(appName).path
                if fm.fileExists(atPath: systemPath) || fm.fileExists(atPath: userPath) {
                    matchedBundleID = appName == "NXNative Builder.app" ? "com.nxnative.builder" : "com.nxnative.compile"
                    break
                }
            }
        }
        guard let suiteID = matchedBundleID else { return nil }

        let defaults = UserDefaults(suiteName: suiteID)
        let outputMode = defaults?.string(forKey: "outputMode") ?? "applications"
        let customPath = defaults?.string(forKey: "gamesRootPath")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if outputMode == "custom", !customPath.isEmpty {
            return customPath
        }
        return "/Applications"
    }

    func expandedDirectories() -> [URL] {
        gamesDir.map { raw in
            let resolved = raw == Self.builderSentinel
                ? (Self.nxnativeBuilderGamesDir() ?? "/Applications")
                : raw
            let expanded = (resolved as NSString).expandingTildeInPath
            return URL(fileURLWithPath: expanded, isDirectory: true)
        }
    }
}
