import AppKit

/// Pure row/section builders for `GameSavesModalView` to keep the modal compact and readable.
enum SaveDataSectionBuilder {
    struct RowItem {
        let title: String
        let subtitle: String?
        let badge: String?
        let artwork: SaveDataRowView.Artwork
        let showChevron: Bool
        let accent: Bool
        let note: String
        let onActivate: () -> Void
    }

    struct SlotContext {
        let game: GameEntry
        let summary: SlotSaveSummary
        let profile: PlayerProfile?
    }

    struct Section {
        let title: String
        let items: [RowItem]
    }

    static func backupBadge(_ count: Int) -> String {
        if count == 0 {
            return "No backups"
        }
        return count == 1 ? "1 backup" : "\(count) backups"
    }

    static func gameOverviewSections(
        game: GameEntry,
        summaries: [SlotSaveSummary],
        profilesBySlot: [Int: PlayerProfile],
        onSelectSlot: @escaping (SlotContext) -> Void
    ) -> [Section] {
        let rows = summaries.map { summary -> RowItem in
            let profile = profilesBySlot[summary.slot]
            let displayName = profile?.name ?? "Slot \(summary.slot)"
            let subtitle = summary.exists
                ? "Last saved \(GameSaveService.formattedRelativeDate(summary.lastModified)) · \(GameSaveService.formattedByteCount(summary.byteSize))"
                : "No save data yet"
            let artwork: SaveDataRowView.Artwork = profile.map { .profile($0) }
                ?? .symbol("person.crop.circle", tint: Theme.mutedText)
            let context = SlotContext(game: game, summary: summary, profile: profile)
            let note = summary.exists
                ? "Select to back up, restore a backup, copy to another player, or reveal in Finder."
                : "No active save in Slot \(summary.slot). You can still restore from a backup if one exists."
            return RowItem(
                title: profile != nil ? "\(displayName) (Slot \(summary.slot))" : "Slot \(summary.slot) · Unlinked",
                subtitle: subtitle,
                badge: backupBadge(summary.backupCount),
                artwork: artwork,
                showChevron: true,
                accent: summary.exists,
                note: note,
                onActivate: { onSelectSlot(context) }
            )
        }
        return [Section(title: "PLAYER SAVES", items: rows)]
    }

    static func profileOverviewSections(
        profile: PlayerProfile,
        library: ProfileSaveLibrarySummary,
        onBackupAll: @escaping () -> Void,
        onSelectGame: @escaping (SlotContext) -> Void
    ) -> [Section] {
        var sections: [Section] = []
        if library.liveGameCount > 0 {
            let noun = library.liveGameCount == 1 ? "game" : "games"
            sections.append(Section(title: "QUICK ACTIONS", items: [
                RowItem(
                    title: "Back Up All Saves",
                    subtitle: "Save a snapshot for every game with active save data",
                    badge: "\(library.liveGameCount) \(noun)",
                    artwork: .symbol("arrow.down.doc.fill", tint: Theme.nxWhite),
                    showChevron: false,
                    accent: true,
                    note: "Backups are saved to your Backup Location in Settings → Library.",
                    onActivate: onBackupAll
                ),
            ]))
        }

        let sortedGames = library.games.sorted {
            $0.game.title.localizedCaseInsensitiveCompare($1.game.title) == .orderedAscending
        }
        let gameRows = sortedGames.map { entry -> RowItem in
            let summary = SlotSaveSummary(
                slot: entry.slot,
                profileName: profile.name,
                saveURL: entry.saveURL,
                exists: entry.exists,
                byteSize: entry.byteSize,
                fileCount: entry.fileCount,
                lastModified: entry.lastModified,
                backupCount: entry.backupCount
            )
            let context = SlotContext(game: entry.game, summary: summary, profile: profile)
            let subtitle = entry.exists
                ? "Last saved \(GameSaveService.formattedRelativeDate(entry.lastModified)) · \(GameSaveService.formattedByteCount(entry.byteSize))"
                : "No active save — backups available"
            return RowItem(
                title: entry.game.title,
                subtitle: subtitle,
                badge: backupBadge(entry.backupCount),
                artwork: .game(appURL: entry.game.appURL, iconURL: entry.game.iconURL),
                showChevron: true,
                accent: entry.exists,
                note: "Each backup is a restorable snapshot in your Backup Location.",
                onActivate: { onSelectGame(context) }
            )
        }
        if !gameRows.isEmpty {
            sections.append(Section(title: "GAMES", items: gameRows))
        }
        return sections
    }

    static func slotActionSections(
        context: SlotContext,
        backups: [SaveBackupEntry],
        onBackup: @escaping () -> Void,
        onCopy: @escaping () -> Void,
        onReveal: @escaping () -> Void,
        onSelectBackup: @escaping (SaveBackupEntry) -> Void
    ) -> [Section] {
        var sections: [Section] = []
        var rows: [RowItem] = []
        if context.summary.exists {
            rows.append(RowItem(
                title: "Back Up Now",
                subtitle: "Save a restorable snapshot of your active save",
                badge: nil,
                artwork: .symbol("externaldrive.badge.plus", tint: Theme.nxWhite),
                showChevron: false,
                accent: true,
                note: "Saves to your Backup Location (Settings → Library → Backup Location).",
                onActivate: onBackup
            ))
            rows.append(RowItem(
                title: "Copy to Another Player…",
                subtitle: "Clone this save into another player slot (1–8)",
                badge: nil,
                artwork: .symbol("doc.on.doc", tint: Theme.nxWhite),
                showChevron: true,
                accent: false,
                note: "Any existing save in the destination slot is backed up automatically first.",
                onActivate: onCopy
            ))
            rows.append(RowItem(
                title: "Reveal Save in Finder",
                subtitle: context.summary.saveURL.lastPathComponent,
                badge: nil,
                artwork: .symbol("folder", tint: Theme.mutedText),
                showChevron: false,
                accent: false,
                note: "Opens the active save folder on disk in Finder.",
                onActivate: onReveal
            ))
        }
        if !rows.isEmpty {
            sections.append(Section(title: "ACTIONS", items: rows))
        }
        if !backups.isEmpty {
            let dateTimeFormatter = DateFormatter()
            dateTimeFormatter.dateStyle = .medium
            dateTimeFormatter.timeStyle = .short
            let backupRows = backups.enumerated().map { index, entry in
                let isLatest = index == 0 || entry.label.lowercased() == "latest"
                let timestamp = dateTimeFormatter.string(from: entry.createdAt)
                let size = GameSaveService.formattedByteCount(entry.byteSize)
                return RowItem(
                    title: timestamp,
                    subtitle: size,
                    badge: isLatest ? "Latest" : nil,
                    artwork: .symbol("clock.arrow.circlepath", tint: Theme.nxWhite),
                    showChevron: true,
                    accent: isLatest,
                    note: "Select to confirm restoring this backup. Your active save will be backed up first.",
                    onActivate: { onSelectBackup(entry) }
                )
            }
            let title = backups.count == 1 ? "BACKUP (1)" : "BACKUPS (\(backups.count))"
            sections.append(Section(title: title, items: backupRows))
        }
        return sections
    }

    static func allPlayersSections(
        entries: [(profile: PlayerProfile, summary: ProfileSaveLibrarySummary)],
        onBackupAllPlayers: @escaping () -> Void,
        onSelectProfile: @escaping (PlayerProfile) -> Void
    ) -> [Section] {
        var sections: [Section] = []
        let totalLiveSaves = entries.reduce(0) { $0 + $1.summary.liveGameCount }
        if totalLiveSaves > 0 {
            let noun = totalLiveSaves == 1 ? "save" : "saves"
            sections.append(Section(title: "QUICK ACTIONS", items: [
                RowItem(
                    title: "Back Up All Players",
                    subtitle: "Create a snapshot for every active save across all profiles",
                    badge: "\(totalLiveSaves) \(noun)",
                    artwork: .symbol("arrow.down.doc.fill", tint: Theme.nxWhite),
                    showChevron: false,
                    accent: true,
                    note: "Saves to your Backup Location in Settings → Library.",
                    onActivate: onBackupAllPlayers
                ),
            ]))
        }
        let playerRows = entries.map { item -> RowItem in
            let s = item.summary
            let subtitle: String
            if s.liveGameCount > 0 {
                let gNoun = s.liveGameCount == 1 ? "game" : "games"
                subtitle = "\(s.liveGameCount) \(gNoun) · \(GameSaveService.formattedByteCount(s.totalBytes))"
            } else {
                subtitle = "No active saves yet"
            }
            return RowItem(
                title: "\(item.profile.name) (Slot \(item.profile.slot))",
                subtitle: subtitle,
                badge: backupBadge(s.totalBackups),
                artwork: .profile(item.profile),
                showChevron: true,
                accent: s.liveGameCount > 0,
                note: "Select to inspect \(item.profile.name)'s saves or back up their library.",
                onActivate: { onSelectProfile(item.profile) }
            )
        }
        sections.append(Section(title: "PLAYERS", items: playerRows))
        return sections
    }

    static func copyTargetSections(
        targets: [SlotSaveSummary],
        profileBySlot: [Int: PlayerProfile],
        onSelectTarget: @escaping (SlotSaveSummary) -> Void
    ) -> [Section] {
        let rows = targets.map { target in
            let profile = profileBySlot[target.slot]
            let title = if let profile {
                "\(profile.name) (Slot \(target.slot))"
            } else if target.exists {
                "Slot \(target.slot) · Unlinked"
            } else {
                "Slot \(target.slot) · Empty"
            }
            let subtitle = target.exists
                ? "Has save (\(GameSaveService.formattedByteCount(target.byteSize))) — will back up first"
                : "Empty slot"
            let artwork: SaveDataRowView.Artwork = profile.map { .profile($0) }
                ?? .symbol("person.crop.circle", tint: Theme.mutedText)
            return RowItem(
                title: title,
                subtitle: subtitle,
                badge: target.exists ? "Overwrite" : "Empty",
                artwork: artwork,
                showChevron: true,
                accent: !target.exists,
                note: target.exists
                    ? "Copying backs up \(title)'s existing save before replacing it."
                    : "Clones the save into \(title).",
                onActivate: { onSelectTarget(target) }
            )
        }
        return [Section(title: "DESTINATION", items: rows)]
    }
}
