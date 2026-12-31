import Foundation

/// Single source of truth for the scanned game library and persisted `LauncherState`.
@MainActor
final class LibraryStore {
    private(set) var allGames: [GameEntry] = []
    private(set) var minimumAgeByTitleID: [String: Int] = [:]
    var state: LauncherState
    private let persistState: Bool

    init(state: LauncherState = .load(), persistState: Bool = true) {
        var normalized = state
        normalized.gridLayout = normalized.gridLayout.normalized()
        self.state = normalized
        self.persistState = persistState
    }

    @discardableResult
    func updateScannedGames(_ scannedGames: [GameEntry], profile: PlayerProfile) -> [GameEntry] {
        allGames = Self.sorted(scannedGames, state: state, profile: profile)
        return allGames
    }

    @discardableResult
    func updateScannedGames(_ scannedGames: [GameEntry], profileSlot: Int = 1) -> [GameEntry] {
        allGames = Self.sorted(scannedGames, state: state, profileSlot: profileSlot)
        return allGames
    }

    func updateMinimumAges(from metadata: [String: GameMetadata]) {
        for (titleID, entry) in metadata {
            let key = titleID.uppercased()
            if let age = entry.minimumAge {
                minimumAgeByTitleID[key] = age
            } else {
                minimumAgeByTitleID.removeValue(forKey: key)
            }
        }
    }

    func visibleGames(for profile: PlayerProfile) -> [GameEntry] {
        let filtered = Self.filterByAge(allGames, maxAge: profile.maxAge, minimumAges: minimumAgeByTitleID)
        return Self.sorted(filtered, state: state, profile: profile)
    }

    func isGameAllowed(_ game: GameEntry, for profile: PlayerProfile) -> Bool {
        !Self.filterByAge([game], maxAge: profile.maxAge, minimumAges: minimumAgeByTitleID).isEmpty
    }

    static func filterByAge(
        _ games: [GameEntry],
        maxAge: Int?,
        minimumAges: [String: Int]
    ) -> [GameEntry] {
        guard let maxAge else { return games }
        return games.filter { game in
            guard !game.titleID.isEmpty,
                  let minimumAge = minimumAges[game.titleID.uppercased()]
            else {
                return false
            }
            return minimumAge <= maxAge
        }
    }

    func recordLaunch(key: String, profile: PlayerProfile, timestamp: TimeInterval = Date().timeIntervalSince1970) {
        state.lastSelectedKey = key
        var map = state.lastPlayed(for: profile)
        map[key] = timestamp
        state.lastPlayedByProfile[profile.statsKey] = map
        if profile.slot == 1 {
            state.lastPlayed[key] = timestamp
        }
        saveIfEnabled()
    }

    func recordPlayTime(key: String, profile: PlayerProfile, elapsed: TimeInterval) {
        var map = state.playTimeSeconds(for: profile)
        map[key, default: 0] += elapsed
        state.playTimeSecondsByProfile[profile.statsKey] = map
        if profile.slot == 1 {
            state.playTimeSeconds[key, default: 0] += elapsed
        }
        saveIfEnabled()
    }

    func recordLaunch(key: String, profileSlot: Int = 1, timestamp: TimeInterval = Date().timeIntervalSince1970) {
        let slot = max(1, profileSlot)
        let slotKey = String(slot)
        state.lastSelectedKey = key
        var map = state.lastPlayed(for: slot)
        map[key] = timestamp
        state.lastPlayedByProfile[slotKey] = map
        if slot == 1 {
            state.lastPlayed[key] = timestamp
        }
        saveIfEnabled()
    }

    func recordPlayTime(key: String, profileSlot: Int = 1, elapsed: TimeInterval) {
        let slot = max(1, profileSlot)
        let slotKey = String(slot)
        var map = state.playTimeSeconds(for: slot)
        map[key, default: 0] += elapsed
        state.playTimeSecondsByProfile[slotKey] = map
        if slot == 1 {
            state.playTimeSeconds[key, default: 0] += elapsed
        }
        saveIfEnabled()
    }

    func updateLastSelected(key: String?) {
        state.lastSelectedKey = key
        saveIfEnabled()
    }

    func completeOnboarding() {
        state.hasCompletedOnboarding = true
        saveIfEnabled()
    }

    func mostRecentVisibleGameWithTimestamp(for profile: PlayerProfile) -> (game: GameEntry, timestamp: Double)? {
        let played = state.lastPlayed(for: profile)
        return visibleGames(for: profile)
            .compactMap { game -> (game: GameEntry, timestamp: Double)? in
                guard let timestamp = played[LauncherState.key(for: game)] else { return nil }
                return (game, timestamp)
            }
            .max { $0.timestamp < $1.timestamp }
    }

    func mostRecentVisibleGame(for profile: PlayerProfile) -> GameEntry? {
        mostRecentVisibleGameWithTimestamp(for: profile)?.game
    }

    @discardableResult
    func toggleSortMode(profileSlot: Int = 1) -> SortMode {
        state.sortMode = state.sortMode.toggled()
        state.lastSelectedKey = nil
        allGames = Self.sorted(allGames, state: state, profileSlot: profileSlot)
        saveIfEnabled()
        return state.sortMode
    }

    static func sorted(_ games: [GameEntry], state: LauncherState, profile: PlayerProfile) -> [GameEntry] {
        sorted(games, sortMode: state.sortMode, played: state.lastPlayed(for: profile))
    }

    static func sorted(_ games: [GameEntry], state: LauncherState, profileSlot: Int = 1) -> [GameEntry] {
        sorted(games, sortMode: state.sortMode, played: state.lastPlayed(for: profileSlot))
    }

    private static func sorted(
        _ games: [GameEntry],
        sortMode: SortMode,
        played: [String: Double]
    ) -> [GameEntry] {
        switch sortMode {
        case .recent:
            games.sorted { a, b in
                let ta = played[LauncherState.key(for: a)] ?? 0
                let tb = played[LauncherState.key(for: b)] ?? 0
                if ta != tb {
                    return ta > tb
                }
                return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
            }
        case .alphabetical:
            games.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .reverseAlphabetical:
            games.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedDescending }
        }
    }

    private func saveIfEnabled() {
        if persistState {
            state.save()
        }
    }
}
