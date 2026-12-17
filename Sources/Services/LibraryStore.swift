import Foundation

/// Single source of truth for the scanned game library and persisted `LauncherState`.
@MainActor
final class LibraryStore {
    private(set) var allGames: [GameEntry] = []
    var state: LauncherState
    private let persistState: Bool

    init(state: LauncherState = .load(), persistState: Bool = true) {
        var normalized = state
        normalized.gridLayout = normalized.gridLayout.normalized()
        self.state = normalized
        self.persistState = persistState
    }

    @discardableResult
    func updateScannedGames(_ scannedGames: [GameEntry]) -> [GameEntry] {
        allGames = Self.sorted(scannedGames, state: state)
        return allGames
    }

    func recordLaunch(key: String, timestamp: TimeInterval = Date().timeIntervalSince1970) {
        state.lastSelectedKey = key
        state.lastPlayed[key] = timestamp
        saveIfEnabled()
    }

    func recordPlayTime(key: String, elapsed: TimeInterval) {
        state.playTimeSeconds[key, default: 0] += elapsed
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

    @discardableResult
    func toggleSortMode() -> SortMode {
        state.sortMode = state.sortMode.toggled()
        state.lastSelectedKey = nil
        allGames = Self.sorted(allGames, state: state)
        saveIfEnabled()
        return state.sortMode
    }

    @discardableResult
    func toggleGridLayout() -> GridLayout {
        state.gridLayout = state.gridLayout.toggled()
        saveIfEnabled()
        return state.gridLayout
    }

    static func sorted(_ games: [GameEntry], state: LauncherState) -> [GameEntry] {
        switch state.sortMode {
        case .recent:
            games.sorted { a, b in
                let ta = state.lastPlayed[LauncherState.key(for: a)] ?? 0
                let tb = state.lastPlayed[LauncherState.key(for: b)] ?? 0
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
