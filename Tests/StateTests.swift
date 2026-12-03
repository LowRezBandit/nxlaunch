import Foundation
@testable import nxLaunchCore
import Testing

@Suite("State")
struct StateTests {
    @Test("SortMode cycles through all modes")
    func sortModeToggle() {
        #expect(SortMode.recent.toggled() == .alphabetical)
        #expect(SortMode.alphabetical.toggled() == .reverseAlphabetical)
        #expect(SortMode.reverseAlphabetical.toggled() == .recent)
    }

    @Test("GridLayout cycles and reports dimensions")
    func gridLayoutProperties() {
        #expect(GridLayout.compact.toggled() == .cozy)
        #expect(GridLayout.cozy.toggled() == .showcase)
        #expect(GridLayout.showcase.toggled() == .shelfMedium)
        #expect(GridLayout.shelfMedium.toggled() == .shelf)
        #expect(GridLayout.shelf.toggled() == .compact)

        #expect(!GridLayout.compact.isShelf)
        #expect(!GridLayout.cozy.isShelf)
        #expect(!GridLayout.showcase.isShelf)
        #expect(GridLayout.shelfMedium.isShelf)
        #expect(GridLayout.shelf.isShelf)

        #expect(GridLayout.shelfMedium.columns == 6)
        #expect(GridLayout.shelf.columns == 4)
        #expect(GridLayout.shelfMedium.visibleRows == 1)
        #expect(GridLayout.shelf.visibleRows == 1)
    }

    @Test("LauncherState infers onboarding flag from legacy data")
    func legacyOnboardingInference() throws {
        let emptyJSON = #"{}"#
        let emptyState = try JSONDecoder().decode(
            LauncherState.self, from: #require(emptyJSON.data(using: .utf8))
        )
        #expect(emptyState.hasCompletedOnboarding == false)

        let playedJSON = #"{"last_played": {"0100000000010000": 1700000000}}"#
        let playedState = try JSONDecoder().decode(
            LauncherState.self, from: #require(playedJSON.data(using: .utf8))
        )
        #expect(playedState.hasCompletedOnboarding == true)
        #expect(playedState.sortMode == .recent)
        #expect(playedState.gridLayout == .compact)
    }

    @Test("LauncherState key prefers titleID and falls back to app path")
    func stateKeySelection() {
        let withTitleID = GameEntry(
            title: "Mario",
            titleID: "0100000000010000",
            bundleID: "com.example.mario",
            appURL: URL(fileURLWithPath: "/Applications/Mario.app"),
            iconURL: nil
        )
        #expect(LauncherState.key(for: withTitleID) == "0100000000010000")

        let withoutTitleID = GameEntry(
            title: "Hades",
            titleID: "",
            bundleID: "com.example.hades",
            appURL: URL(fileURLWithPath: "/Applications/Hades.app"),
            iconURL: nil
        )
        #expect(LauncherState.key(for: withoutTitleID) == "/Applications/Hades.app")
    }
}
