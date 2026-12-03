import Foundation

enum SortMode: String, Codable {
    case recent
    case alphabetical = "az"
    case reverseAlphabetical = "za"

    var label: String {
        switch self {
        case .recent: "Recent"
        case .alphabetical: "A–Z"
        case .reverseAlphabetical: "Z–A"
        }
    }

    func toggled() -> SortMode {
        switch self {
        case .recent: .alphabetical
        case .alphabetical: .reverseAlphabetical
        case .reverseAlphabetical: .recent
        }
    }
}

enum GridLayout: String, Codable {
    case compact = "5x4"
    case cozy = "4x3"
    case showcase = "3x2"
    case shelfMedium = "shelf_m"
    case shelf

    var isShelf: Bool {
        self == .shelf || self == .shelfMedium
    }

    var columns: Int {
        switch self {
        case .compact: 5
        case .cozy: 4
        case .showcase: 3
        case .shelfMedium: 6
        case .shelf: 4
        }
    }

    var visibleRows: Int {
        switch self {
        case .compact: 4
        case .cozy: 3
        case .showcase: 2
        case .shelfMedium, .shelf: 1
        }
    }

    var label: String {
        switch self {
        case .compact: "Grid S"
        case .cozy: "Grid M"
        case .showcase: "Grid L"
        case .shelfMedium: "Shelf M"
        case .shelf: "Shelf L"
        }
    }

    func toggled() -> GridLayout {
        switch self {
        case .compact: .cozy
        case .cozy: .showcase
        case .showcase: .shelfMedium
        case .shelfMedium: .shelf
        case .shelf: .compact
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

    static func load() -> LauncherState {
        guard let data = try? Data(contentsOf: stateURL),
              let decoded = try? JSONDecoder().decode(LauncherState.self, from: data)
        else {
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
