import Foundation

enum SortMode: String, Codable {
    case recent
    case alphabetical = "az"
    case reverseAlphabetical = "za"

    var label: String {
        switch self {
        case .recent: return "Recent"
        case .alphabetical: return "A–Z"
        case .reverseAlphabetical: return "Z–A"
        }
    }

    func toggled() -> SortMode {
        switch self {
        case .recent: return .alphabetical
        case .alphabetical: return .reverseAlphabetical
        case .reverseAlphabetical: return .recent
        }
    }
}

enum GridLayout: String, Codable {
    case compact = "5x4"
    case cozy = "4x3"
    case showcase = "3x2"
    case shelfMedium = "shelf_m"
    case shelf = "shelf"

    var isShelf: Bool {
        self == .shelf || self == .shelfMedium
    }

    var columns: Int {
        switch self {
        case .compact: return 5
        case .cozy: return 4
        case .showcase: return 3
        case .shelfMedium: return 6
        case .shelf: return 4
        }
    }

    var visibleRows: Int {
        switch self {
        case .compact: return 4
        case .cozy: return 3
        case .showcase: return 2
        case .shelfMedium, .shelf: return 1
        }
    }

    var label: String {
        switch self {
        case .compact: return "Grid S"
        case .cozy: return "Grid M"
        case .showcase: return "Grid L"
        case .shelfMedium: return "Shelf M"
        case .shelf: return "Shelf L"
        }
    }

    func toggled() -> GridLayout {
        switch self {
        case .compact: return .cozy
        case .cozy: return .showcase
        case .showcase: return .shelfMedium
        case .shelfMedium: return .shelf
        case .shelf: return .compact
        }
    }
}

struct LauncherState: Codable {
    var lastSelectedKey: String?
    var lastPlayed: [String: Double]
    var sortMode: SortMode
    var gridLayout: GridLayout
    var hasCompletedOnboarding: Bool

    enum CodingKeys: String, CodingKey {
        case lastSelectedKey = "last_selected"
        case lastPlayed = "last_played"
        case sortMode = "sort_mode"
        case gridLayout = "grid_layout"
        case hasCompletedOnboarding = "has_completed_onboarding"
    }

    static let empty = LauncherState(
        lastSelectedKey: nil,
        lastPlayed: [:],
        sortMode: .recent,
        gridLayout: .compact,
        hasCompletedOnboarding: false
    )

    init(
        lastSelectedKey: String?,
        lastPlayed: [String: Double],
        sortMode: SortMode,
        gridLayout: GridLayout = .compact,
        hasCompletedOnboarding: Bool = false
    ) {
        self.lastSelectedKey = lastSelectedKey
        self.lastPlayed = lastPlayed
        self.sortMode = sortMode
        self.gridLayout = gridLayout
        self.hasCompletedOnboarding = hasCompletedOnboarding
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        lastSelectedKey = try container.decodeIfPresent(String.self, forKey: .lastSelectedKey)
        lastPlayed = try container.decodeIfPresent([String: Double].self, forKey: .lastPlayed) ?? [:]
        sortMode = try container.decodeIfPresent(SortMode.self, forKey: .sortMode) ?? .recent
        gridLayout = try container.decodeIfPresent(GridLayout.self, forKey: .gridLayout) ?? .compact
        hasCompletedOnboarding = try container.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding)
            ?? !(lastPlayed.isEmpty && lastSelectedKey == nil)
    }

    static var stateURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config", isDirectory: true)
            .appendingPathComponent("nxlaunch", isDirectory: true)
            .appendingPathComponent("state.json", isDirectory: false)
    }

    private static var legacyStateURLs: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            home.appendingPathComponent(".config/nx.launch/state.json", isDirectory: false),
            home.appendingPathComponent(".config/nxlauncher/state.json", isDirectory: false),
        ]
    }

    static func load() -> LauncherState {
        let fm = FileManager.default
        let url = fm.fileExists(atPath: stateURL.path)
            ? stateURL
            : (legacyStateURLs.first(where: { fm.fileExists(atPath: $0.path) }) ?? stateURL)
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(LauncherState.self, from: data) else {
            return .empty
        }
        return decoded
    }

    func save() {
        let dir = Self.stateURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(self) {
            try? data.write(to: Self.stateURL, options: .atomic)
        }
    }

    static func key(for game: GameEntry) -> String {
        game.titleID.isEmpty ? game.appURL.path : game.titleID
    }
}
