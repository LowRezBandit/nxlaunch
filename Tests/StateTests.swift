import AppKit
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

    @Test("GridLayout cycles between Grid M and Grid S and normalizes legacy values")
    func gridLayoutProperties() throws {
        #expect(GridLayout.compact.toggled() == .cozy)
        #expect(GridLayout.cozy.toggled() == .compact)
        #expect(GridLayout.hero.toggled() == .compact)

        #expect(GridLayout.showcase.normalized() == .cozy)
        #expect(GridLayout.shelfMedium.normalized() == .cozy)
        #expect(GridLayout.hero.normalized() == .cozy)
        #expect(GridLayout.compact.normalized() == .compact)

        let legacyShelfJSON = #"{"grid_layout": "shelf"}"#
        let legacyState = try JSONDecoder().decode(
            LauncherState.self, from: #require(legacyShelfJSON.data(using: .utf8))
        )
        #expect(legacyState.gridLayout == .cozy)

        #expect(!GridLayout.compact.isShelf)
        #expect(!GridLayout.cozy.isShelf)
        #expect(!GridLayout.showcase.isShelf)
        #expect(GridLayout.shelfMedium.isShelf)
        #expect(GridLayout.hero.isShelf)
        #expect(GridLayout.hero.isHero)
        #expect(!GridLayout.shelfMedium.isHero)

        #expect(GridLayout.shelfMedium.columns == 6)
        #expect(GridLayout.hero.columns == 6)
        #expect(GridLayout.shelfMedium.visibleRows == 1)
        #expect(GridLayout.hero.visibleRows == 1)
    }

    @Test("Home shelf MRU slicing caps at 12 and pins active game first")
    func homeShelfMruSlicing() {
        let games = (1 ... 15).map { idx in
            GameEntry(
                title: String(format: "Game %02d", idx),
                titleID: String(format: "010000000000%04d", idx),
                bundleID: "com.example.game\(idx)",
                appURL: URL(fileURLWithPath: "/Applications/Game\(idx).app"),
                iconURL: nil
            )
        }
        var lastPlayed: [String: Double] = [:]
        for (idx, game) in games.enumerated() {
            lastPlayed[LauncherState.key(for: game)] = Double(idx * 100)
        }

        let recent = LauncherState.recentHomeGames(from: games, lastPlayed: lastPlayed)
        #expect(recent.count == 12)
        #expect(recent.first?.title == "Game 15")
        #expect(recent.last?.title == "Game 04")

        let activeKey = LauncherState.key(for: games[0])
        let withActive = LauncherState.recentHomeGames(
            from: games, lastPlayed: lastPlayed, activeKey: activeKey
        )
        #expect(withActive.count == 12)
        #expect(withActive.first?.title == "Game 01")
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
        #expect(playedState.gridLayout == .cozy)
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

    @MainActor
    @Test("LauncherView preserves 16:9 fullscreen window frame without shrinking")
    func launcherViewPreservesFullscreenFrame() {
        let frame = NSRect(x: 0, y: 0, width: 1920, height: 1080)
        let window = LauncherWindow(
            contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false
        )
        let view = LauncherView(frame: NSRect(origin: .zero, size: frame.size))
        view.autoresizingMask = [.width, .height]
        window.contentView = view
        window.setFrame(frame, display: false)
        window.layoutIfNeeded()
        let superConstraints = view.superview?.constraints.map(\.description).joined(separator: " | ") ?? "none"
        #expect(window.frame.size == frame.size, Comment(rawValue: superConstraints))
        #expect(view.bounds.size == frame.size)
    }
}
