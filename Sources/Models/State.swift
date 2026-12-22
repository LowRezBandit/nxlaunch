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
    case hero

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        if raw == "shelf" {
            self = .cozy
        } else {
            self = GridLayout(rawValue: raw) ?? .cozy
        }
    }

    var isShelf: Bool {
        self == .shelfMedium || self == .hero
    }

    var isHero: Bool {
        self == .hero
    }

    var columns: Int {
        switch self {
        case .compact: 5
        case .cozy: 4
        case .showcase: 3
        case .shelfMedium, .hero: 6
        }
    }

    var visibleRows: Int {
        switch self {
        case .compact: 4
        case .cozy: 3
        case .showcase: 2
        case .shelfMedium, .hero: 1
        }
    }

    var label: String {
        switch self {
        case .compact: "Grid S"
        case .cozy: "Grid M"
        case .showcase: "Grid L"
        case .shelfMedium: "Shelf M"
        case .hero: "Hero"
        }
    }

    /// Toggles All Games density between Grid M (`4x3`) and Grid S (`5x4`).
    func toggled() -> GridLayout {
        switch self {
        case .compact: .cozy
        case .cozy, .showcase, .shelfMedium, .hero: .compact
        }
    }

    /// Normalizes persisted layout to a valid All Games grid density (`cozy` or `compact`).
    func normalized() -> GridLayout {
        switch self {
        case .compact: .compact
        case .cozy, .showcase, .shelfMedium, .hero: .cozy
        }
    }
}

struct LauncherState: Codable {
    var lastSelectedKey: String?
    var lastPlayed: [String: Double]
    var playTimeSeconds: [String: Double]
    var lastPlayedByProfile: [String: [String: Double]]
    var playTimeSecondsByProfile: [String: [String: Double]]
    var sortMode: SortMode
    var gridLayout: GridLayout
    var hasCompletedOnboarding: Bool

    enum CodingKeys: String, CodingKey {
        case lastSelectedKey = "last_selected"
        case lastPlayed = "last_played"
        case playTimeSeconds = "play_time_seconds"
        case lastPlayedByProfile = "last_played_by_profile"
        case playTimeSecondsByProfile = "play_time_seconds_by_profile"
        case sortMode = "sort_mode"
        case gridLayout = "grid_layout"
        case hasCompletedOnboarding = "has_completed_onboarding"
    }

    static let homeShelfLimit = 12

    static let empty = LauncherState(
        lastSelectedKey: nil,
        lastPlayed: [:],
        playTimeSeconds: [:],
        sortMode: .recent,
        gridLayout: .cozy,
        hasCompletedOnboarding: false
    )

    init(
        lastSelectedKey: String?,
        lastPlayed: [String: Double],
        playTimeSeconds: [String: Double] = [:],
        lastPlayedByProfile: [String: [String: Double]] = [:],
        playTimeSecondsByProfile: [String: [String: Double]] = [:],
        sortMode: SortMode,
        gridLayout: GridLayout = .cozy,
        hasCompletedOnboarding: Bool = false
    ) {
        self.lastSelectedKey = lastSelectedKey
        self.lastPlayed = lastPlayed
        self.playTimeSeconds = playTimeSeconds
        self.lastPlayedByProfile = lastPlayedByProfile
        self.playTimeSecondsByProfile = playTimeSecondsByProfile
        self.sortMode = sortMode
        self.gridLayout = gridLayout
        self.hasCompletedOnboarding = hasCompletedOnboarding
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        lastSelectedKey = try container.decodeIfPresent(String.self, forKey: .lastSelectedKey)
        lastPlayed = try container.decodeIfPresent([String: Double].self, forKey: .lastPlayed) ?? [:]
        playTimeSeconds = try container.decodeIfPresent([String: Double].self, forKey: .playTimeSeconds) ?? [:]
        lastPlayedByProfile = try container.decodeIfPresent(
            [String: [String: Double]].self,
            forKey: .lastPlayedByProfile
        ) ?? [:]
        playTimeSecondsByProfile = try container.decodeIfPresent(
            [String: [String: Double]].self,
            forKey: .playTimeSecondsByProfile
        ) ?? [:]
        sortMode = try container.decodeIfPresent(SortMode.self, forKey: .sortMode) ?? .recent
        gridLayout = try container.decodeIfPresent(GridLayout.self, forKey: .gridLayout) ?? .cozy
        hasCompletedOnboarding = try container.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding)
            ?? !(lastPlayed.isEmpty && lastSelectedKey == nil)
    }

    func lastPlayed(for profile: PlayerProfile) -> [String: Double] {
        if let scoped = lastPlayedByProfile[profile.statsKey] {
            return scoped
        }
        return lastPlayed(for: profile.slot)
    }

    func playTimeSeconds(for profile: PlayerProfile) -> [String: Double] {
        if let scoped = playTimeSecondsByProfile[profile.statsKey] {
            return scoped
        }
        return playTimeSeconds(for: profile.slot)
    }

    func lastPlayed(for profileSlot: Int) -> [String: Double] {
        let key = String(max(1, profileSlot))
        if let scoped = lastPlayedByProfile[key] {
            return scoped
        }
        return profileSlot <= 1 ? lastPlayed : [:]
    }

    func playTimeSeconds(for profileSlot: Int) -> [String: Double] {
        let key = String(max(1, profileSlot))
        if let scoped = playTimeSecondsByProfile[key] {
            return scoped
        }
        return profileSlot <= 1 ? playTimeSeconds : [:]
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

    /// Returns up to `limit` games ordered strictly by most-recently-played (with any active game pinned first).
    static func recentHomeGames(
        from games: [GameEntry],
        lastPlayed: [String: Double],
        activeKey: String? = nil,
        limit: Int = homeShelfLimit
    ) -> [GameEntry] {
        guard limit > 0, !games.isEmpty else { return [] }
        let sorted = games.sorted { a, b in
            let ka = key(for: a)
            let kb = key(for: b)
            if let activeKey {
                if ka == activeKey, kb != activeKey {
                    return true
                }
                if kb == activeKey, ka != activeKey {
                    return false
                }
            }
            let ta = lastPlayed[ka] ?? 0
            let tb = lastPlayed[kb] ?? 0
            if ta != tb {
                return ta > tb
            }
            return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
        }
        return Array(sorted.prefix(limit))
    }

    static func formattedLastPlayed(timestamp: Double?, now: Date = Date()) -> String? {
        guard let timestamp, timestamp > 0 else { return nil }
        let playedDate = Date(timeIntervalSince1970: timestamp)
        let calendar = Calendar.current
        if calendar.isDateInToday(playedDate) {
            return "Played today"
        }
        if calendar.isDateInYesterday(playedDate) {
            return "Played yesterday"
        }
        let startOfPlayed = calendar.startOfDay(for: playedDate)
        let startOfNow = calendar.startOfDay(for: now)
        let days = max(1, calendar.dateComponents([.day], from: startOfPlayed, to: startOfNow).day ?? 1)
        if days < 14 {
            return "Played \(days)d ago"
        }
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("MMM d")
        return "Played \(formatter.string(from: playedDate))"
    }

    static func formattedPlayTime(seconds: Double?) -> String? {
        guard let seconds, seconds >= 60 else { return nil }
        let totalMinutes = Int(seconds / 60)
        if totalMinutes < 60 {
            return "\(totalMinutes)m played"
        }
        let hours = totalMinutes / 60
        let mins = totalMinutes % 60
        if hours >= 100 || mins == 0 {
            return "\(hours)h played"
        }
        return "\(hours)h \(mins)m played"
    }
}
