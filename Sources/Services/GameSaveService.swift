import Foundation

/// Summary of the active save and `nxLaunch` backup count for a single `(game, slot)` pair.
struct SlotSaveSummary: Equatable, Sendable {
    let slot: Int
    let profileName: String?
    let saveURL: URL
    let exists: Bool
    let byteSize: Int64
    let fileCount: Int
    let lastModified: Date?
    let backupCount: Int
}

/// Summary of the active save and `nxLaunch` backup count for a game belonging to a profile.
struct ProfileGameSaveSummary: Equatable, Sendable {
    let game: GameEntry
    let slot: Int
    let saveURL: URL
    let exists: Bool
    let byteSize: Int64
    let fileCount: Int
    let lastModified: Date?
    let backupCount: Int
}

/// A single restorable save backup (`latest` at the top level or a rotated snapshot in `history/`).
struct SaveBackupEntry: Equatable, Sendable {
    let id: String
    let slot: Int
    let label: String
    let snapshotURL: URL
    let payloadURL: URL
    let byteSize: Int64
    let createdAt: Date

    /// Human-readable backup type label.
    var displayType: String {
        let lower = label.lowercased()
        if lower == "latest" {
            return "Latest Backup"
        }
        if lower.hasSuffix("pre-restore") {
            return "Before Restore"
        }
        if lower.hasSuffix("pre-copy") {
            return "Before Copy"
        }
        return "Manual Backup"
    }

    /// Human-readable backup root name (`Backups` or the user's custom folder name).
    var displayLocation: String {
        let root: URL = if label.lowercased() == "latest" {
            // <root>/<Player (Slot N)>/<Game [TITLE_ID]>/<save>
            snapshotURL
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
        } else {
            // <root>/<Player (Slot N)>/<Game [TITLE_ID]>/history/<timestamp>
            snapshotURL
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
        }
        let name = root.lastPathComponent
        return name.isEmpty ? "This Mac" : name
    }
}

/// Aggregated summary of all active saves belonging to a profile across the game library.
struct ProfileSaveLibrarySummary: Equatable, Sendable {
    let games: [ProfileGameSaveSummary]
    let totalBytes: Int64
    let totalBackups: Int
    let liveGameCount: Int
    let lastSavedDate: Date?
    let customBackupReachable: Bool
}

enum GameSaveError: LocalizedError {
    case gameIdentifierMissing
    case saveNotFound(slot: Int)
    case backupFolderUnavailable(String)
    case backupPayloadMissing(URL)
    case destinationSameAsSource

    var errorDescription: String? {
        switch self {
        case .gameIdentifierMissing:
            "This game is missing a Title ID and DM_SAVE override."
        case let .saveNotFound(slot):
            "No active save found for Slot \(slot)."
        case let .backupFolderUnavailable(path):
            "Backup folder isn't reachable: \(path). Check that the drive or SMB share is mounted."
        case let .backupPayloadMissing(url):
            "Backup snapshot is missing its save folder at \(url.lastPathComponent)."
        case .destinationSameAsSource:
            "Choose a different player slot to copy to."
        }
    }
}

/// Manages `nxnative` active saves and player-first `nxLaunch` backups with automatic rotation:
/// `<BackupRoot>/<Player (Slot N)>/<Game Name [TITLE_ID]>/save/` (+ `history/`).
enum GameSaveService {
    /// Maximum total backups retained per `(game, slot)` (1 latest + up to 4 in `history/`).
    static let maxBackupsPerSlot = 5

    /// Resolves `<DM_SAVE>` (default `.../nxnative/<TITLE_ID>/save`) for Slot 1, or `<DM_SAVE>_userN` for Slots 2–8.
    nonisolated static func saveDirectoryURL(
        for game: GameEntry,
        slot: Int,
        appSupportBaseURL: URL? = nil
    ) -> URL? {
        guard let baseSaveURL = baseSaveURL(for: game, appSupportBaseURL: appSupportBaseURL) else {
            return nil
        }
        let clamped = max(1, min(8, slot))
        guard clamped > 1 else { return baseSaveURL }
        let dir = baseSaveURL.deletingLastPathComponent()
        return dir.appendingPathComponent("\(baseSaveURL.lastPathComponent)_user\(clamped)", isDirectory: true)
    }

    /// Resolves the backup root directory (`customBackupDir` or `Application Support/nxLaunch/Backups`).
    nonisolated static func backupsRootURL(
        customBackupDir: String?,
        appSupportBaseURL: URL? = nil
    ) -> URL? {
        if let custom = expandPath(customBackupDir) {
            return custom
        }
        let base = appSupportBaseURL ?? FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first
        return base?
            .appendingPathComponent("nxLaunch", isDirectory: true)
            .appendingPathComponent("Backups", isDirectory: true)
    }

    /// Resolves `<BackupRoot>/<Player (Slot N)>/<Game Name [TITLE_ID]>`, matching existing slot/TitleID folders.
    nonisolated static func gameBackupsDirectoryURL(
        for game: GameEntry,
        slot: Int,
        profileName: String? = nil,
        customBackupDir: String? = nil,
        appSupportBaseURL: URL? = nil
    ) -> URL? {
        guard !game.titleID.isEmpty,
              let root = backupsRootURL(customBackupDir: customBackupDir, appSupportBaseURL: appSupportBaseURL)
        else { return nil }
        let playerDir = resolvePlayerFolder(under: root, slot: slot, profileName: profileName)
        return resolveGameFolder(under: playerDir, game: game)
    }

    nonisolated static func isCustomBackupFolderReachable(_ customBackupDir: String?) -> Bool {
        guard let root = expandPath(customBackupDir) else { return true }
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: root.path, isDirectory: &isDir) && isDir.boolValue
    }

    /// Inspects active saves and backup counts across all `nxLaunch` profiles plus any occupied `nxnative` slots.
    nonisolated static func inspectSlots(
        for game: GameEntry,
        profiles: [PlayerProfile],
        customBackupDir: String? = nil,
        appSupportBaseURL: URL? = nil
    ) async -> [SlotSaveSummary] {
        await Task.detached(priority: .userInitiated) {
            let profilesBySlot = Dictionary(uniqueKeysWithValues: profiles.map { ($0.slot, $0) })
            var result: [SlotSaveSummary] = []

            for slot in 1 ... 8 {
                guard let saveURL = saveDirectoryURL(for: game, slot: slot, appSupportBaseURL: appSupportBaseURL) else {
                    continue
                }
                let stats = directoryStats(at: saveURL)
                let profileName = profilesBySlot[slot]?.name
                let backups = listBackupsSync(
                    for: game,
                    slot: slot,
                    profileName: profileName,
                    customBackupDir: customBackupDir,
                    appSupportBaseURL: appSupportBaseURL
                )
                if profilesBySlot[slot] != nil || stats.exists || !backups.isEmpty {
                    result.append(SlotSaveSummary(
                        slot: slot,
                        profileName: profileName,
                        saveURL: saveURL,
                        exists: stats.exists,
                        byteSize: stats.byteSize,
                        fileCount: stats.fileCount,
                        lastModified: stats.lastModified,
                        backupCount: backups.count
                    ))
                }
            }
            return result
        }.value
    }

    /// Inspects all games that have active saves or backups for a specific player profile.
    nonisolated static func inspectProfileGames(
        for profile: PlayerProfile,
        games: [GameEntry],
        customBackupDir: String? = nil,
        appSupportBaseURL: URL? = nil
    ) async -> [ProfileGameSaveSummary] {
        await Task.detached(priority: .userInitiated) {
            var summaries: [ProfileGameSaveSummary] = []
            for game in games {
                if Task.isCancelled {
                    return []
                }
                guard let saveURL = saveDirectoryURL(
                    for: game, slot: profile.slot, appSupportBaseURL: appSupportBaseURL
                ) else { continue }
                let stats = directoryStats(at: saveURL)
                let backups = listBackupsSync(
                    for: game,
                    slot: profile.slot,
                    profileName: profile.name,
                    customBackupDir: customBackupDir,
                    appSupportBaseURL: appSupportBaseURL
                )
                if stats.exists || !backups.isEmpty {
                    summaries.append(ProfileGameSaveSummary(
                        game: game,
                        slot: profile.slot,
                        saveURL: saveURL,
                        exists: stats.exists,
                        byteSize: stats.byteSize,
                        fileCount: stats.fileCount,
                        lastModified: stats.lastModified,
                        backupCount: backups.count
                    ))
                }
            }
            return summaries.sorted { lhs, rhs in
                let lt = lhs.lastModified ?? .distantPast
                let rt = rhs.lastModified ?? .distantPast
                if lt != rt {
                    return lt > rt
                }
                return lhs.game.title.localizedCaseInsensitiveCompare(rhs.game.title) == .orderedAscending
            }
        }.value
    }

    /// Returns an aggregated summary for `profile` across `games`, including backup folder reachability.
    nonisolated static func inspectProfileLibrary(
        for profile: PlayerProfile,
        games: [GameEntry],
        customBackupDir: String? = nil,
        appSupportBaseURL: URL? = nil
    ) async -> ProfileSaveLibrarySummary {
        let summaries = await inspectProfileGames(
            for: profile,
            games: games,
            customBackupDir: customBackupDir,
            appSupportBaseURL: appSupportBaseURL
        )
        return ProfileSaveLibrarySummary(
            games: summaries,
            totalBytes: summaries.reduce(Int64(0)) { $0 + $1.byteSize },
            totalBackups: summaries.reduce(0) { $0 + $1.backupCount },
            liveGameCount: summaries.filter(\.exists).count,
            lastSavedDate: summaries.compactMap(\.lastModified).max(),
            customBackupReachable: isCustomBackupFolderReachable(customBackupDir)
        )
    }

    /// Lists backups for `(game, slot)`: latest top-level `save/` first, then rotated `history/` snapshots newest first.
    nonisolated static func listBackups(
        for game: GameEntry,
        slot: Int,
        profileName: String? = nil,
        customBackupDir: String? = nil,
        appSupportBaseURL: URL? = nil
    ) async -> [SaveBackupEntry] {
        await Task.detached(priority: .userInitiated) {
            listBackupsSync(
                for: game,
                slot: slot,
                profileName: profileName,
                customBackupDir: customBackupDir,
                appSupportBaseURL: appSupportBaseURL
            )
        }.value
    }

    /// Creates a backup as the top-level `save/` (or `save_userN/`), rotates the previous latest into `history/`,
    /// and prunes oldest snapshots beyond `maxBackupsPerSlot` only after the new backup succeeds.
    nonisolated static func createBackup(
        for game: GameEntry,
        slot: Int,
        profileName: String? = nil,
        label: String = "manual",
        customBackupDir: String? = nil,
        appSupportBaseURL: URL? = nil
    ) async throws -> SaveBackupEntry {
        try await Task.detached(priority: .userInitiated) {
            try createBackupSync(
                for: game,
                slot: slot,
                profileName: profileName,
                label: label,
                customBackupDir: customBackupDir,
                appSupportBaseURL: appSupportBaseURL
            )
        }.value
    }

    /// Returns games that currently have an active save directory for `slot`.
    nonisolated static func gamesWithActiveSaves(
        for slot: Int,
        games: [GameEntry],
        appSupportBaseURL: URL? = nil
    ) -> [GameEntry] {
        games.filter { game in
            guard let saveURL = saveDirectoryURL(
                for: game, slot: slot, appSupportBaseURL: appSupportBaseURL
            ) else { return false }
            return directoryStats(at: saveURL).exists
        }
    }

    /// Backs up every game that has an active save for the given profile.
    nonisolated static func backupAll(
        for profile: PlayerProfile,
        games: [GameEntry],
        customBackupDir: String? = nil,
        appSupportBaseURL: URL? = nil,
        onProgress: (@Sendable (_ completed: Int, _ total: Int, _ currentGameTitle: String) -> Void)? = nil
    ) async -> (backedUp: Int, failed: Int, lastError: String?) {
        await Task.detached(priority: .userInitiated) {
            let activeGames = gamesWithActiveSaves(
                for: profile.slot,
                games: games,
                appSupportBaseURL: appSupportBaseURL
            )
            let total = activeGames.count
            var backedUp = 0
            var failed = 0
            var lastError: String?
            for (index, game) in activeGames.enumerated() {
                if Task.isCancelled {
                    break
                }
                onProgress?(index, total, game.title)
                do {
                    _ = try createBackupSync(
                        for: game,
                        slot: profile.slot,
                        profileName: profile.name,
                        label: "manual",
                        customBackupDir: customBackupDir,
                        appSupportBaseURL: appSupportBaseURL
                    )
                    backedUp += 1
                } catch {
                    failed += 1
                    lastError = error.localizedDescription
                }
                onProgress?(index + 1, total, game.title)
            }
            return (backedUp, failed, lastError)
        }.value
    }

    /// Restores a snapshot into the active save folder after creating a `pre-restore` safety backup.
    @discardableResult
    nonisolated static func restoreBackup(
        _ entry: SaveBackupEntry,
        for game: GameEntry,
        slot: Int,
        profileName: String? = nil,
        customBackupDir: String? = nil,
        appSupportBaseURL: URL? = nil
    ) async throws -> SaveBackupEntry? {
        try await Task.detached(priority: .userInitiated) {
            guard let liveURL = saveDirectoryURL(for: game, slot: slot, appSupportBaseURL: appSupportBaseURL) else {
                throw GameSaveError.gameIdentifierMissing
            }
            let fm = FileManager.default
            guard fm.fileExists(atPath: entry.payloadURL.path) else {
                throw GameSaveError.backupPayloadMissing(entry.snapshotURL)
            }
            // Stage the snapshot payload before creating the pre-restore safety backup so
            // backup rotation/pruning cannot overwrite or remove the source we are restoring.
            let staged = try stageSaveDirectory(copying: entry.payloadURL, nextTo: liveURL)
            defer { try? fm.removeItem(at: staged) }
            var safetyBackup: SaveBackupEntry?
            if directoryStats(at: liveURL).exists {
                safetyBackup = try createBackupSync(
                    for: game,
                    slot: slot,
                    profileName: profileName,
                    label: "pre-restore",
                    customBackupDir: customBackupDir,
                    appSupportBaseURL: appSupportBaseURL
                )
            }
            try swapStagedDirectory(staged, into: liveURL)
            return safetyBackup
        }.value
    }

    /// Copies an active save from `fromSlot` to `toSlot`, backing up the destination first if non-empty.
    nonisolated static func copySave(
        for game: GameEntry,
        fromSlot: Int,
        toSlot: Int,
        toProfileName: String? = nil,
        customBackupDir: String? = nil,
        appSupportBaseURL: URL? = nil
    ) async throws {
        guard fromSlot != toSlot else {
            throw GameSaveError.destinationSameAsSource
        }
        try await Task.detached(priority: .userInitiated) {
            guard let sourceURL = saveDirectoryURL(for: game, slot: fromSlot, appSupportBaseURL: appSupportBaseURL),
                  let destURL = saveDirectoryURL(for: game, slot: toSlot, appSupportBaseURL: appSupportBaseURL)
            else {
                throw GameSaveError.gameIdentifierMissing
            }
            guard directoryStats(at: sourceURL).exists else {
                throw GameSaveError.saveNotFound(slot: fromSlot)
            }
            if directoryStats(at: destURL).exists {
                _ = try createBackupSync(
                    for: game,
                    slot: toSlot,
                    profileName: toProfileName,
                    label: "pre-copy",
                    customBackupDir: customBackupDir,
                    appSupportBaseURL: appSupportBaseURL
                )
            }
            try replaceDirectoryAtomically(target: destURL, withCopyOf: sourceURL)
            GameOptionsLoader.syncAccountUsersRegistry(
                profiles: [PlayerProfile.defaultProfile(slot: toSlot)],
                for: game,
                appSupportBaseURL: appSupportBaseURL
            )
        }.value
    }

    nonisolated static func formattedRelativeDate(_ date: Date?, now: Date = Date()) -> String {
        guard let date else { return "Never saved" }
        let calendar = Calendar.current
        let timeFormatter = DateFormatter()
        timeFormatter.timeStyle = .short
        timeFormatter.dateStyle = .none

        let elapsed = now.timeIntervalSince(date)
        if elapsed >= 0, elapsed < 60 {
            return "Just now"
        }
        if calendar.isDate(date, inSameDayAs: now) {
            return "Today, \(timeFormatter.string(from: date))"
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(date, inSameDayAs: yesterday)
        {
            return "Yesterday, \(timeFormatter.string(from: date))"
        }
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = calendar.component(.year, from: date) == calendar.component(.year, from: now)
            ? "MMM d, h:mm a"
            : "MMM d, yyyy"
        return dateFormatter.string(from: date)
    }

    nonisolated static func formattedByteCount(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useBytes, .useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }

    // MARK: - Path & Name Helpers

    private nonisolated static func sanitizedFolderName(_ raw: String) -> String {
        let forbidden = CharacterSet(charactersIn: "/\\:?*\"<>|").union(.controlCharacters)
        let cleaned = raw
            .components(separatedBy: forbidden)
            .joined(separator: " ")
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Unknown" : cleaned
    }

    private nonisolated static func resolvePlayerFolder(
        under root: URL,
        slot: Int,
        profileName: String?
    ) -> URL {
        let clamped = max(1, min(8, slot))
        let suffix = "(Slot \(clamped))"
        if let children = try? FileManager.default.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ), let existing = children.first(where: { $0.lastPathComponent.hasSuffix(suffix) }) {
            return existing
        }
        let folderName = if let profileName, !profileName.trimmingCharacters(in: .whitespaces).isEmpty {
            "\(sanitizedFolderName(profileName)) \(suffix)"
        } else {
            "Slot \(clamped)"
        }
        return root.appendingPathComponent(folderName, isDirectory: true)
    }

    private nonisolated static func resolveGameFolder(under playerDir: URL, game: GameEntry) -> URL {
        let tag = "[\(game.titleID)]"
        if let children = try? FileManager.default.contentsOfDirectory(
            at: playerDir,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ), let existing = children.first(where: { $0.lastPathComponent.contains(tag) }) {
            return existing
        }
        let title = sanitizedFolderName(game.title)
        return playerDir.appendingPathComponent("\(title) \(tag)", isDirectory: true)
    }

    private nonisolated static func baseSaveURL(for game: GameEntry, appSupportBaseURL: URL?) -> URL? {
        let envData = EnvFileData.load(
            appURL: game.appURL,
            titleID: game.titleID,
            appSupportBaseURL: appSupportBaseURL
        )
        if let rawSave = envData.values["DM_SAVE"]?.trimmingCharacters(in: .whitespaces), !rawSave.isEmpty {
            var trimmed = rawSave
            while trimmed.count > 1, trimmed.hasSuffix("/") {
                trimmed.removeLast()
            }
            return URL(fileURLWithPath: trimmed, isDirectory: true)
        }
        guard !game.titleID.isEmpty else { return nil }
        let base = appSupportBaseURL ?? FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first
        return base?
            .appendingPathComponent("nxnative", isDirectory: true)
            .appendingPathComponent(game.titleID, isDirectory: true)
            .appendingPathComponent("save", isDirectory: true)
    }

    private nonisolated static func expandPath(_ raw: String?) -> URL? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return URL(fileURLWithPath: (trimmed as NSString).expandingTildeInPath, isDirectory: true)
    }

    private nonisolated static func directoryStats(
        at url: URL
    ) -> (exists: Bool, byteSize: Int64, fileCount: Int, lastModified: Date?) {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else {
            return (false, 0, 0, nil)
        }
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        ) else { return (false, 0, 0, nil) }
        var totalBytes: Int64 = 0
        var count = 0
        var newest: Date?
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true
            else { continue }
            count += 1
            totalBytes += Int64(values.fileSize ?? 0)
            if let modified = values.contentModificationDate, newest == nil || modified > (newest ?? .distantPast) {
                newest = modified
            }
        }
        return (count > 0, totalBytes, count, newest)
    }

    private nonisolated static func listBackupsSync(
        for game: GameEntry,
        slot: Int,
        profileName: String?,
        customBackupDir: String?,
        appSupportBaseURL: URL?
    ) -> [SaveBackupEntry] {
        guard let gameDir = gameBackupsDirectoryURL(
            for: game,
            slot: slot,
            profileName: profileName,
            customBackupDir: customBackupDir,
            appSupportBaseURL: appSupportBaseURL
        ) else { return [] }
        let fm = FileManager.default
        let expectedName = saveDirectoryURL(
            for: game, slot: slot, appSupportBaseURL: appSupportBaseURL
        )?.lastPathComponent ?? (slot == 1 ? "save" : "save_user\(slot)")

        var results: [SaveBackupEntry] = []

        let latestURL = gameDir.appendingPathComponent(expectedName, isDirectory: true)
        let latestStats = directoryStats(at: latestURL)
        if latestStats.exists {
            results.append(SaveBackupEntry(
                id: "latest:\(latestURL.path)",
                slot: slot,
                label: "latest",
                snapshotURL: latestURL,
                payloadURL: latestURL,
                byteSize: latestStats.byteSize,
                createdAt: latestStats.lastModified ?? .distantPast
            ))
        }

        let historyDir = gameDir.appendingPathComponent("history", isDirectory: true)
        if let children = try? fm.contentsOfDirectory(
            at: historyDir,
            includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) {
            var historyEntries: [SaveBackupEntry] = []
            for child in children {
                guard (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { continue }
                let preferred = child.appendingPathComponent(expectedName, isDirectory: true)
                let fallback = child.appendingPathComponent("save", isDirectory: true)
                let payloadURL = fm.fileExists(atPath: preferred.path) ? preferred : fallback
                guard fm.fileExists(atPath: payloadURL.path) else { continue }
                let stats = directoryStats(at: payloadURL)
                let created = (try? child.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
                    ?? stats.lastModified
                    ?? .distantPast
                historyEntries.append(SaveBackupEntry(
                    id: child.path,
                    slot: slot,
                    label: child.lastPathComponent,
                    snapshotURL: child,
                    payloadURL: payloadURL,
                    byteSize: stats.byteSize,
                    createdAt: created
                ))
            }
            results.append(contentsOf: historyEntries.sorted { $0.createdAt > $1.createdAt })
        }

        return results
    }

    private nonisolated static func createBackupSync(
        for game: GameEntry,
        slot: Int,
        profileName: String?,
        label: String,
        customBackupDir: String?,
        appSupportBaseURL: URL?
    ) throws -> SaveBackupEntry {
        guard let saveURL = saveDirectoryURL(for: game, slot: slot, appSupportBaseURL: appSupportBaseURL) else {
            throw GameSaveError.gameIdentifierMissing
        }
        let stats = directoryStats(at: saveURL)
        guard stats.exists else {
            throw GameSaveError.saveNotFound(slot: slot)
        }

        let fm = FileManager.default
        if let customRoot = expandPath(customBackupDir) {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: customRoot.path, isDirectory: &isDir), isDir.boolValue else {
                throw GameSaveError.backupFolderUnavailable(customBackupDir ?? customRoot.path)
            }
        }
        guard let gameDir = gameBackupsDirectoryURL(
            for: game,
            slot: slot,
            profileName: profileName,
            customBackupDir: customBackupDir,
            appSupportBaseURL: appSupportBaseURL
        ) else { throw GameSaveError.gameIdentifierMissing }

        let saveFolderName = saveURL.lastPathComponent
        let latestURL = gameDir.appendingPathComponent(saveFolderName, isDirectory: true)
        let historyDir = gameDir.appendingPathComponent("history", isDirectory: true)

        try fm.createDirectory(at: gameDir, withIntermediateDirectories: true)

        // Stage the new backup completely before rotating the previous latest backup.
        let staging = gameDir.appendingPathComponent(".\(saveFolderName).nxlaunch-staging-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: staging) }
        try copySaveDirectorySkippingHidden(from: saveURL, to: staging)

        if fm.fileExists(atPath: latestURL.path) {
            try fm.createDirectory(at: historyDir, withIntermediateDirectories: true)
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
            let baseName = "\(formatter.string(from: Date())) \(label)"
            var archiveURL = historyDir.appendingPathComponent(baseName, isDirectory: true)
            var counter = 2
            while fm.fileExists(atPath: archiveURL.path) {
                archiveURL = historyDir.appendingPathComponent("\(baseName) \(counter)", isDirectory: true)
                counter += 1
            }
            try fm.createDirectory(at: archiveURL, withIntermediateDirectories: true)
            let archivePayload = archiveURL.appendingPathComponent(saveFolderName, isDirectory: true)
            try fm.moveItem(at: latestURL, to: archivePayload)
        }

        try fm.moveItem(at: staging, to: latestURL)
        pruneHistoryIfNeeded(at: historyDir, maxHistoryCount: max(0, maxBackupsPerSlot - 1))

        return SaveBackupEntry(
            id: "latest:\(latestURL.path)",
            slot: slot,
            label: "latest",
            snapshotURL: latestURL,
            payloadURL: latestURL,
            byteSize: stats.byteSize,
            createdAt: Date()
        )
    }

    private nonisolated static func pruneHistoryIfNeeded(at historyDir: URL, maxHistoryCount: Int) {
        let fm = FileManager.default
        guard let children = try? fm.contentsOfDirectory(
            at: historyDir,
            includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        let dirs = children.compactMap { url -> (URL, Date)? in
            guard let vals = try? url.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey]),
                  vals.isDirectory == true
            else { return nil }
            return (url, vals.contentModificationDate ?? .distantPast)
        }
        .sorted { $0.1 > $1.1 }

        guard dirs.count > maxHistoryCount else { return }
        for (oldURL, _) in dirs.dropFirst(maxHistoryCount) {
            try? fm.removeItem(at: oldURL)
        }
    }

    private nonisolated static func copySaveDirectorySkippingHidden(from source: URL, to destination: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: destination, withIntermediateDirectories: true)
        let children = try fm.contentsOfDirectory(
            at: source,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )
        for child in children {
            let name = child.lastPathComponent
            if name == ".DS_Store" || name.hasPrefix("._") {
                continue
            }
            let targetChild = destination.appendingPathComponent(name)
            let isDir = (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
            if isDir {
                try copySaveDirectorySkippingHidden(from: child, to: targetChild)
            } else {
                try fm.copyItem(at: child, to: targetChild)
            }
        }
    }

    private nonisolated static func stageSaveDirectory(copying source: URL, nextTo target: URL) throws -> URL {
        let fm = FileManager.default
        let parent = target.deletingLastPathComponent()
        try fm.createDirectory(at: parent, withIntermediateDirectories: true)
        let staging = parent.appendingPathComponent(".\(target.lastPathComponent).nxlaunch-staging-\(UUID().uuidString)")
        do {
            try copySaveDirectorySkippingHidden(from: source, to: staging)
            return staging
        } catch {
            try? fm.removeItem(at: staging)
            throw error
        }
    }

    private nonisolated static func swapStagedDirectory(_ staging: URL, into target: URL) throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: target.path) {
            _ = try fm.replaceItemAt(target, withItemAt: staging)
        } else {
            try fm.moveItem(at: staging, to: target)
        }
    }

    private nonisolated static func replaceDirectoryAtomically(target: URL, withCopyOf source: URL) throws {
        let staging = try stageSaveDirectory(copying: source, nextTo: target)
        defer { try? FileManager.default.removeItem(at: staging) }
        try swapStagedDirectory(staging, into: target)
    }
}
