import Foundation
@testable import nxLaunchCore
import Testing

@Suite("LibraryStore")
@MainActor
struct LibraryStoreTests {
    @Test("Normalizes legacy grid layout and sorts scanned games by recency and title")
    func sortingAndNormalization() {
        let initialState = LauncherState(
            lastSelectedKey: nil,
            lastPlayed: ["0100B": 200, "0100A": 100],
            playTimeSeconds: [:],
            sortMode: .recent,
            gridLayout: .hero,
            hasCompletedOnboarding: false
        )
        let store = LibraryStore(state: initialState, persistState: false)
        #expect(store.state.gridLayout == .cozy)

        let games = [
            Self.makeGame(title: "Zelda", titleID: "0100Z"),
            Self.makeGame(title: "Alpha", titleID: "0100A"),
            Self.makeGame(title: "Beta", titleID: "0100B"),
        ]

        let sortedRecent = store.updateScannedGames(games)
        #expect(sortedRecent.map(\.title) == ["Beta", "Alpha", "Zelda"])

        #expect(store.toggleSortMode() == .alphabetical)
        #expect(store.allGames.map(\.title) == ["Alpha", "Beta", "Zelda"])

        #expect(store.toggleSortMode() == .reverseAlphabetical)
        #expect(store.allGames.map(\.title) == ["Zelda", "Beta", "Alpha"])
    }

    @Test("Tracks launches, play time, grid layout toggles, and onboarding")
    func stateMutations() {
        let store = LibraryStore(state: .empty, persistState: false)

        store.recordLaunch(key: "0100A", timestamp: 500)
        #expect(store.state.lastSelectedKey == "0100A")
        #expect(store.state.lastPlayed["0100A"] == 500)

        store.recordPlayTime(key: "0100A", elapsed: 45)
        store.recordPlayTime(key: "0100A", elapsed: 15)
        #expect(store.state.playTimeSeconds["0100A"] == 60)

        store.completeOnboarding()
        #expect(store.state.hasCompletedOnboarding)
    }

    @Test("Keeps recents and play time isolated per profile slot with legacy slot-1 fallback")
    func perProfileStatsIsolation() throws {
        let legacyJSON = """
        {
          "last_played": { "0100A": 100 },
          "play_time_seconds": { "0100A": 300 },
          "sort_mode": "recent"
        }
        """
        let decoded = try JSONDecoder().decode(LauncherState.self, from: Data(legacyJSON.utf8))
        let store = LibraryStore(state: decoded, persistState: false)

        #expect(store.state.lastPlayed(for: 1)["0100A"] == 100)
        #expect(store.state.playTimeSeconds(for: 1)["0100A"] == 300)
        #expect(store.state.lastPlayed(for: 2).isEmpty)
        #expect(store.state.playTimeSeconds(for: 2).isEmpty)

        store.recordLaunch(key: "0100B", profileSlot: 2, timestamp: 500)
        store.recordPlayTime(key: "0100B", profileSlot: 2, elapsed: 120)

        #expect(store.state.lastPlayed(for: 1)["0100B"] == nil)
        #expect(store.state.lastPlayed(for: 2)["0100B"] == 500)
        #expect(store.state.playTimeSeconds(for: 1)["0100B"] == nil)
        #expect(store.state.playTimeSeconds(for: 2)["0100B"] == 120)

        let games = [
            Self.makeGame(title: "Alpha", titleID: "0100A"),
            Self.makeGame(title: "Beta", titleID: "0100B"),
        ]
        #expect(LibraryStore.sorted(games, state: store.state, profileSlot: 1).map(\.title) == ["Alpha", "Beta"])
        #expect(LibraryStore.sorted(games, state: store.state, profileSlot: 2).map(\.title) == ["Beta", "Alpha"])
    }

    @Test("Filters games by profile maxAge and hides unrated games when restricted")
    func ageGatingFiltering() {
        let games = [
            Self.makeGame(title: "Everyone", titleID: "0100E"),
            Self.makeGame(title: "E10", titleID: "0100E10"),
            Self.makeGame(title: "Teen", titleID: "0100T"),
            Self.makeGame(title: "Mature", titleID: "0100M"),
            Self.makeGame(title: "Unrated", titleID: "0100U"),
        ]
        let ages = [
            "0100E": 0,
            "0100E10": 10,
            "0100T": 13,
            "0100M": 17,
        ]

        #expect(LibraryStore.filterByAge(games, maxAge: nil, minimumAges: ages).map(\.title) == [
            "Everyone", "E10", "Teen", "Mature", "Unrated",
        ])
        #expect(LibraryStore.filterByAge(games, maxAge: 10, minimumAges: ages).map(\.title) == [
            "Everyone", "E10",
        ])
        #expect(LibraryStore.filterByAge(games, maxAge: 0, minimumAges: ages).map(\.title) == [
            "Everyone",
        ])
        #expect(LibraryStore.filterByAge(games, maxAge: 13, minimumAges: ages).map(\.title) == [
            "Everyone", "E10", "Teen",
        ])
    }

    private static func makeGame(title: String, titleID: String) -> GameEntry {
        GameEntry(
            title: title,
            titleID: titleID,
            bundleID: "com.example.\(titleID)",
            appURL: URL(fileURLWithPath: "/Applications/\(title).app"),
            iconURL: nil
        )
    }
}
