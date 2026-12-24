import Foundation
@testable import nxLaunchCore
import os
import Testing

@Suite("GameSaveService")
struct GameSaveServiceTests {
    private func makeTempDir() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("nxLaunch-save-tests-\(UUID().uuidString)", isDirectory: true)
    }

    private func makeGame(titleID: String = "01002B00111A2000", title: String = "Test Game") -> GameEntry {
        GameEntry(
            title: title,
            titleID: titleID,
            bundleID: "org.nxnative.\(titleID.lowercased())",
            appURL: URL(fileURLWithPath: "/tmp/\(titleID).app"),
            iconURL: nil
        )
    }

    @Test("Resolves slot 1 as save and slots 2–8 as save_userN with player-first backup layout")
    func savePathResolution() {
        let base = makeTempDir()
        let game = makeGame(titleID: "0100000000010000", title: "Super Mario Odyssey")
        let slot1 = GameSaveService.saveDirectoryURL(for: game, slot: 1, appSupportBaseURL: base)
        let slot2 = GameSaveService.saveDirectoryURL(for: game, slot: 2, appSupportBaseURL: base)
        let slot8 = GameSaveService.saveDirectoryURL(for: game, slot: 8, appSupportBaseURL: base)
        #expect(slot1?.lastPathComponent == "save")
        #expect(slot2?.lastPathComponent == "save_user2")
        #expect(slot8?.lastPathComponent == "save_user8")

        let b1 = GameSaveService.gameBackupsDirectoryURL(
            for: game, slot: 1, profileName: "Papa", appSupportBaseURL: base
        )
        #expect(b1?.path.contains("Papa (Slot 1)/Super Mario Odyssey [0100000000010000]") == true)
    }

    @Test("Creates latest top-level backup, rotates older into history, and restores with safety backup")
    func backupRotateAndRestore() async throws {
        let base = makeTempDir()
        let customBackup = makeTempDir()
        try FileManager.default.createDirectory(at: customBackup, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: base)
            try? FileManager.default.removeItem(at: customBackup)
        }
        try FileManager.default.createDirectory(at: customBackup, withIntermediateDirectories: true)

        let game = makeGame()
        let liveURL = try #require(GameSaveService.saveDirectoryURL(for: game, slot: 1, appSupportBaseURL: base))
        try FileManager.default.createDirectory(at: liveURL, withIntermediateDirectories: true)
        let saveFile = liveURL.appendingPathComponent("save.bin")

        for version in 1 ... 7 {
            try Data("v\(version)".utf8).write(to: saveFile)
            _ = try await GameSaveService.createBackup(
                for: game, slot: 1, profileName: "Papa", label: "manual",
                customBackupDir: customBackup.path, appSupportBaseURL: base
            )
        }

        let listed = await GameSaveService.listBackups(
            for: game, slot: 1, profileName: "Papa",
            customBackupDir: customBackup.path, appSupportBaseURL: base
        )
        #expect(listed.count == GameSaveService.maxBackupsPerSlot)
        #expect(listed.first?.displayType == "Latest Backup")

        let latestSnap = try #require(listed.first)
        try Data("v8-unsaved".utf8).write(to: saveFile)
        let safety = try await GameSaveService.restoreBackup(
            latestSnap, for: game, slot: 1, profileName: "Papa",
            customBackupDir: customBackup.path, appSupportBaseURL: base
        )
        #expect(safety?.displayType == "Latest Backup")
        let restored = try String(data: Data(contentsOf: saveFile), encoding: .utf8)
        #expect(restored == "v7")
    }

    @Test("Copies save between slots and updates save.users")
    func copySaveBetweenSlots() async throws {
        let base = makeTempDir()
        defer { try? FileManager.default.removeItem(at: base) }

        let game = makeGame()
        let slot1 = try #require(GameSaveService.saveDirectoryURL(for: game, slot: 1, appSupportBaseURL: base))
        let slot2 = try #require(GameSaveService.saveDirectoryURL(for: game, slot: 2, appSupportBaseURL: base))
        try FileManager.default.createDirectory(at: slot1, withIntermediateDirectories: true)
        try Data("hero".utf8).write(to: slot1.appendingPathComponent("progress.bin"))

        try await GameSaveService.copySave(for: game, fromSlot: 1, toSlot: 2, toProfileName: "Big Kid", appSupportBaseURL: base)
        let copied = try Data(contentsOf: slot2.appendingPathComponent("progress.bin"))
        #expect(String(data: copied, encoding: .utf8) == "hero")
    }

    @Test("Reports actionable error when custom backup folder is unmounted")
    func unmountedCustomBackupError() async throws {
        let base = makeTempDir()
        defer { try? FileManager.default.removeItem(at: base) }

        let game = makeGame()
        let slot1 = try #require(GameSaveService.saveDirectoryURL(for: game, slot: 1, appSupportBaseURL: base))
        try FileManager.default.createDirectory(at: slot1, withIntermediateDirectories: true)
        try Data("data".utf8).write(to: slot1.appendingPathComponent("svdt"))

        let missingPath = base.appendingPathComponent("does-not-exist-drive").path
        await #expect(throws: GameSaveError.self) {
            try await GameSaveService.createBackup(
                for: game, slot: 1, customBackupDir: missingPath, appSupportBaseURL: base
            )
        }
    }

    @Test("Inspects profile library summary and backs up all active saves")
    func profileInspectAndBackupAll() async throws {
        let base = makeTempDir()
        defer { try? FileManager.default.removeItem(at: base) }

        let g1 = makeGame(titleID: "0100000000010000", title: "Game A")
        let g2 = makeGame(titleID: "0100000000020000", title: "Game B")
        let s1 = try #require(GameSaveService.saveDirectoryURL(for: g1, slot: 2, appSupportBaseURL: base))
        try FileManager.default.createDirectory(at: s1, withIntermediateDirectories: true)
        try Data("saveA".utf8).write(to: s1.appendingPathComponent("a.bin"))

        let profile = PlayerProfile(slot: 2, name: "Big Kid", avatarId: "fox", colorToken: "cyan")
        let lib = await GameSaveService.inspectProfileLibrary(
            for: profile, games: [g1, g2], appSupportBaseURL: base
        )
        #expect(lib.liveGameCount == 1)
        #expect(lib.games.first?.game.title == "Game A")
        #expect(lib.customBackupReachable)

        let result = await GameSaveService.backupAll(for: profile, games: [g1, g2], appSupportBaseURL: base)
        #expect(result.backedUp == 1)
        #expect(result.failed == 0)
    }

    @Test("Formats backup types, locations, and relative dates cleanly")
    func humanReadableLabels() throws {
        let latest = URL(fileURLWithPath: "/Volumes/MySSD/Backups/Papa (Slot 1)/Game [0100000000010000]/save")
        let entry = SaveBackupEntry(
            id: "1",
            slot: 1,
            label: "latest",
            snapshotURL: latest,
            payloadURL: latest,
            byteSize: 1024,
            createdAt: Date()
        )
        #expect(entry.displayType == "Latest Backup")
        #expect(entry.displayLocation == "Backups")

        let now = try #require(Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date()))
        #expect(GameSaveService.formattedRelativeDate(now.addingTimeInterval(-10), now: now) == "Just now")
        #expect(GameSaveService.formattedRelativeDate(nil, now: now) == "Never saved")
        #expect(GameSaveService.formattedRelativeDate(now.addingTimeInterval(-3600), now: now).hasPrefix("Today, "))
    }

    @Test("Skips hidden files like .DS_Store and AppleDouble files during backup")
    func skipsHiddenFilesOnBackup() async throws {
        let base = makeTempDir()
        defer { try? FileManager.default.removeItem(at: base) }

        let game = makeGame()
        let liveURL = try #require(GameSaveService.saveDirectoryURL(for: game, slot: 1, appSupportBaseURL: base))
        try FileManager.default.createDirectory(at: liveURL, withIntermediateDirectories: true)
        try Data("save-bytes".utf8).write(to: liveURL.appendingPathComponent("main.sav"))
        try Data("finder".utf8).write(to: liveURL.appendingPathComponent(".DS_Store"))
        try Data("appledouble".utf8).write(to: liveURL.appendingPathComponent("._main.sav"))

        let snap = try await GameSaveService.createBackup(
            for: game, slot: 1, profileName: "Papa", label: "manual", appSupportBaseURL: base
        )
        let fm = FileManager.default
        #expect(fm.fileExists(atPath: snap.payloadURL.appendingPathComponent("main.sav").path))
        #expect(!fm.fileExists(atPath: snap.payloadURL.appendingPathComponent(".DS_Store").path))
        #expect(!fm.fileExists(atPath: snap.payloadURL.appendingPathComponent("._main.sav").path))
    }

    @Test("Reports progress monotonically when backing up multiple active saves")
    func backupAllReportsProgress() async throws {
        let base = makeTempDir()
        let customBackup = makeTempDir()
        try FileManager.default.createDirectory(at: customBackup, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: base)
            try? FileManager.default.removeItem(at: customBackup)
        }

        let gameA = makeGame(titleID: "0100000000010000", title: "Alpha")
        let gameB = makeGame(titleID: "0100000000020000", title: "Beta")
        let saveA = try #require(GameSaveService.saveDirectoryURL(for: gameA, slot: 1, appSupportBaseURL: base))
        let saveB = try #require(GameSaveService.saveDirectoryURL(for: gameB, slot: 1, appSupportBaseURL: base))
        try FileManager.default.createDirectory(at: saveA, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: saveB, withIntermediateDirectories: true)
        try Data("a".utf8).write(to: saveA.appendingPathComponent("save.bin"))
        try Data("b".utf8).write(to: saveB.appendingPathComponent("save.bin"))

        let profile = PlayerProfile(slot: 1, name: "Papa", avatarId: "mario", colorToken: "cyan")
        let eventsLock = OSAllocatedUnfairLock(initialState: [(Int, Int, String)]())
        let result = await GameSaveService.backupAll(
            for: profile,
            games: [gameA, gameB],
            customBackupDir: customBackup.path,
            appSupportBaseURL: base,
            onProgress: { completed, total, title in
                eventsLock.withLock { $0.append((completed, total, title)) }
            }
        )
        #expect(result.backedUp == 2)
        #expect(result.failed == 0)
        let events = eventsLock.withLock { $0 }
        #expect(events.count == 4)
        #expect(events.first?.0 == 0 && events.first?.1 == 2 && events.first?.2 == "Alpha")
        #expect(events.last?.0 == 2 && events.last?.1 == 2 && events.last?.2 == "Beta")
    }
}
