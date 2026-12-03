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
        #expect(GridLayout.compact.toggled(onlineMetadataEnabled: true) == .cozy)
        #expect(GridLayout.cozy.toggled(onlineMetadataEnabled: true) == .hero)
        #expect(GridLayout.hero.toggled(onlineMetadataEnabled: true) == .compact)

        #expect(GridLayout.compact.toggled(onlineMetadataEnabled: false) == .cozy)
        #expect(GridLayout.cozy.toggled(onlineMetadataEnabled: false) == .shelf)
        #expect(GridLayout.shelf.toggled(onlineMetadataEnabled: false) == .compact)

        #expect(GridLayout.showcase.normalized(onlineMetadataEnabled: true) == .cozy)
        #expect(GridLayout.shelf.normalized(onlineMetadataEnabled: true) == .hero)
        #expect(GridLayout.hero.normalized(onlineMetadataEnabled: false) == .shelf)

        #expect(!GridLayout.compact.isShelf)
        #expect(!GridLayout.cozy.isShelf)
        #expect(!GridLayout.showcase.isShelf)
        #expect(GridLayout.shelfMedium.isShelf)
        #expect(GridLayout.shelf.isShelf)
        #expect(GridLayout.hero.isShelf)
        #expect(GridLayout.hero.isHero)
        #expect(!GridLayout.shelf.isHero)

        #expect(GridLayout.shelfMedium.columns == 6)
        #expect(GridLayout.shelf.columns == 4)
        #expect(GridLayout.hero.columns == 7)
        #expect(GridLayout.shelfMedium.visibleRows == 1)
        #expect(GridLayout.shelf.visibleRows == 1)
        #expect(GridLayout.hero.visibleRows == 1)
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

    @Test("Formats lastPlayed timestamps into readable labels")
    func formattedLastPlayedLabels() {
        let now = Date()
        #expect(LauncherState.formattedLastPlayed(timestamp: nil, now: now) == nil)
        #expect(LauncherState.formattedLastPlayed(timestamp: now.timeIntervalSince1970, now: now) == "Played today")
        let threeDaysAgo = now.addingTimeInterval(-3 * 86400).timeIntervalSince1970
        #expect(LauncherState.formattedLastPlayed(timestamp: threeDaysAgo, now: now) == "Played 3d ago")
    }

    @Test("Formats total playtime seconds into compact labels")
    func formattedPlayTimeLabels() {
        #expect(LauncherState.formattedPlayTime(seconds: nil) == nil)
        #expect(LauncherState.formattedPlayTime(seconds: 45) == nil)
        #expect(LauncherState.formattedPlayTime(seconds: 60) == "1m played")
        #expect(LauncherState.formattedPlayTime(seconds: 42 * 60) == "42m played")
        #expect(LauncherState.formattedPlayTime(seconds: 3600) == "1h played")
        #expect(LauncherState.formattedPlayTime(seconds: 3600 + 25 * 60) == "1h 25m played")
        #expect(LauncherState.formattedPlayTime(seconds: 124 * 3600 + 1800) == "124h played")
    }
}
