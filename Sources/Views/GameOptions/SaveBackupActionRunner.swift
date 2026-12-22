import Foundation

/// Runs single-profile and multi-profile batch backups off the main actor with progress callbacks.
enum SaveBackupActionRunner {
    struct BatchOutcome: Sendable {
        let backedUp: Int
        let failed: Int
        let lastError: String?
        let message: String
    }

    static func backupProfile(
        _ profile: PlayerProfile,
        games: [GameEntry],
        customBackupDir: String?,
        onProgress: @escaping @Sendable (_ message: String, _ completed: Int, _ total: Int) -> Void
    ) async -> BatchOutcome {
        let result = await GameSaveService.backupAll(
            for: profile,
            games: games,
            customBackupDir: customBackupDir,
            onProgress: { completed, total, gameTitle in
                let displayIndex = min(completed + 1, max(1, total))
                onProgress(
                    "Backing up \(gameTitle) (\(displayIndex) of \(total))…",
                    completed,
                    total
                )
            }
        )
        let noun = result.backedUp == 1 ? "save" : "saves"
        return BatchOutcome(
            backedUp: result.backedUp,
            failed: result.failed,
            lastError: result.lastError,
            message: "Backed up \(result.backedUp) \(noun) for \(profile.name)"
        )
    }

    static func backupAllPlayers(
        profiles: [PlayerProfile],
        games: [GameEntry],
        customBackupDir: String?,
        onProgress: @escaping @Sendable (_ message: String, _ completed: Int, _ total: Int) -> Void
    ) async -> BatchOutcome {
        let profileCounts = await Task.detached(priority: .userInitiated) {
            profiles.map { profile in
                (profile, GameSaveService.gamesWithActiveSaves(for: profile.slot, games: games).count)
            }
        }.value
        let grandTotal = profileCounts.reduce(0) { $0 + $1.1 }
        var completedSoFar = 0
        var totalBackedUp = 0
        var totalFailed = 0
        var lastError: String?
        for (profile, profileTotal) in profileCounts {
            if Task.isCancelled {
                break
            }
            guard profileTotal > 0 else { continue }
            let baseCompleted = completedSoFar
            let result = await GameSaveService.backupAll(
                for: profile,
                games: games,
                customBackupDir: customBackupDir,
                onProgress: { completed, _, gameTitle in
                    let overallCompleted = baseCompleted + completed
                    let displayIndex = min(overallCompleted + 1, max(1, grandTotal))
                    onProgress(
                        "Backing up \(profile.name) — \(gameTitle) (\(displayIndex) of \(grandTotal))…",
                        overallCompleted,
                        grandTotal
                    )
                }
            )
            completedSoFar += profileTotal
            totalBackedUp += result.backedUp
            totalFailed += result.failed
            if let err = result.lastError {
                lastError = err
            }
        }
        let noun = totalBackedUp == 1 ? "save" : "saves"
        return BatchOutcome(
            backedUp: totalBackedUp,
            failed: totalFailed,
            lastError: lastError,
            message: "Backed up \(totalBackedUp) \(noun) across all players"
        )
    }
}
