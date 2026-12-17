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

        #expect(store.toggleGridLayout() == .compact)
        #expect(store.toggleGridLayout() == .cozy)

        store.completeOnboarding()
        #expect(store.state.hasCompletedOnboarding)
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
