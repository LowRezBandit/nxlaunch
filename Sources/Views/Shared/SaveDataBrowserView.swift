import AppKit
import QuartzCore

/// Shared controller-navigable Save Data browser backing both `SaveDataTabView` (Settings)
/// and `GameSavesModalView` (per-game / per-profile / all-players modal).
@MainActor
final class SaveDataBrowserView: NSView {
    typealias SlotContext = SaveDataSectionBuilder.SlotContext
    typealias RowItem = SaveDataSectionBuilder.RowItem

    enum Scope {
        case allPlayers([PlayerProfile], [GameEntry])
        case game(GameEntry, [PlayerProfile])
        case profile(PlayerProfile, [GameEntry], [PlayerProfile])
    }

    struct HeaderState {
        let iconGame: GameEntry?
        let title: String
        let subtitle: String
        let breadcrumb: String
    }

    private enum Screen {
        case overview
        case slotActions(SlotContext, [SaveBackupEntry])
        case confirmRestore(SlotContext, SaveBackupEntry)
        case copyTarget(SlotContext, [SlotSaveSummary])
        case confirmCopy(SlotContext, SlotSaveSummary)
    }

    var onRevealInFinder: ((URL) -> Void)?
    var onToast: ((_ message: String, _ symbol: String) -> Void)?
    var onHeaderChanged: ((HeaderState) -> Void)?
    var onSelectionChanged: ((_ note: String) -> Void)?
    var onStateChanged: (() -> Void)?
    /// Optional provider returning a leading section (used by `SaveDataTabView` for Backup Location).
    var leadingSectionProvider: ((_ reachable: Bool) -> SaveDataSectionBuilder.Section?)?
    var showsAllPlayersBreadcrumb = false
    var useSessionCache = false
    var isGameRunningProvider: () -> Bool = { false }

    let statusLabel = NSTextField(labelWithString: "")
    let progressBanner = SaveProgressBannerView()
    let scrollView = NSScrollView()
    let documentView = FlippedView()
    let rowsStack = NSStackView()

    private var scope: Scope?
    private var screen: Screen = .overview
    private var items: [RowItem] = []
    private var rowViews: [SaveDataRowView] = []
    private(set) var selectedIndex = 0
    private(set) var isBusy = false
    private var currentScale: CGFloat = 1.0
    private var customBackupDir: String?
    private var pendingSuccessBanner: String?
    private var cameFromAllPlayers = false
    private var loadTask: Task<Void, Never>?
    private var actionTask: Task<Void, Never>?
    private var mouseGuard = MouseJitterGuard()
    private var pendingTransition: ModalTransitionDirection = .crossfade

    // Session cache (only populated when `useSessionCache == true`).
    private var cachedAllPlayers: [(profile: PlayerProfile, summary: ProfileSaveLibrarySummary)]?
    private var cachedProfiles: [Int: ProfileSaveLibrarySummary] = [:]
    private var cachedBackups: [String: [SaveBackupEntry]] = [:]
    private var cachedBackupReachable: Bool?

    var isOverviewRoot: Bool {
        if case .overview = screen, !cameFromAllPlayers {
            return true
        }
        return false
    }

    var selectedItem: RowItem? {
        items.indices.contains(selectedIndex) ? items[selectedIndex] : nil
    }

    var currentHeader = HeaderState(iconGame: nil, title: "Save Data", subtitle: "", breadcrumb: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        loadTask?.cancel()
        actionTask?.cancel()
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false
        statusLabel.font = .systemFont(ofSize: 15, weight: .medium)
        statusLabel.textColor = Theme.mutedText
        statusLabel.alignment = .center
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        scrollView.configureTVStyle(documentView: documentView)
        rowsStack.wantsLayer = true
        rowsStack.orientation = .vertical
        rowsStack.spacing = 8
        rowsStack.alignment = .leading
        rowsStack.translatesAutoresizingMaskIntoConstraints = false
        documentView.addSubview(rowsStack)

        NSLayoutConstraint.activate([
            documentView.topAnchor.constraint(equalTo: scrollView.contentView.topAnchor),
            documentView.leadingAnchor.constraint(equalTo: scrollView.contentView.leadingAnchor),
            documentView.trailingAnchor.constraint(equalTo: scrollView.contentView.trailingAnchor),
            documentView.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),
            rowsStack.topAnchor.constraint(equalTo: documentView.topAnchor),
            rowsStack.leadingAnchor.constraint(equalTo: documentView.leadingAnchor),
            rowsStack.trailingAnchor.constraint(equalTo: documentView.trailingAnchor),
            rowsStack.bottomAnchor.constraint(equalTo: documentView.bottomAnchor),
        ])
    }

    func updateScale(_ scale: CGFloat) {
        currentScale = scale
        statusLabel.font = .systemFont(ofSize: round((useSessionCache ? 14 : 15) * scale), weight: .medium)
        rowsStack.spacing = round(8 * scale)
        progressBanner.updateScale(scale)
        for view in rowsStack.arrangedSubviews {
            if let header = view as? ModalSectionHeaderLabel {
                header.updateScale(scale)
            } else if let row = view as? SaveDataRowView {
                row.updateScale(scale)
            }
        }
    }

    func present(scope: Scope, customBackupDir: String?) {
        let dirChanged = self.customBackupDir != customBackupDir
        self.customBackupDir = customBackupDir
        if dirChanged {
            invalidateCache()
        }
        self.scope = scope
        cameFromAllPlayers = false
        pendingSuccessBanner = nil
        isBusy = false
        progressBanner.hide()
        screen = .overview
        selectedIndex = 0
        pendingTransition = .crossfade
        mouseGuard.reset()
        clearRows()
        onStateChanged?()
        reloadOverview()
    }

    func updateBackupFolder(_ path: String?, reloadIfVisible: Bool = true) {
        customBackupDir = path
        invalidateCache()
        if reloadIfVisible, case .overview = screen {
            reloadOverview()
        }
    }

    func invalidateCache() {
        cachedAllPlayers = nil
        cachedProfiles.removeAll()
        cachedBackups.removeAll()
        cachedBackupReachable = nil
    }

    func cancelWork() {
        loadTask?.cancel()
        actionTask?.cancel()
        isBusy = false
        progressBanner.hide()
    }

    func moveSelection(_ delta: Int) {
        guard !isBusy, !items.isEmpty else { return }
        let next = selectedIndex + delta
        guard items.indices.contains(next) else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        selectedIndex = next
        mouseGuard.reset()
        rowViews.forEach { $0.clearHoverState() }
        SoundFX.play(.hover)
        Haptics.play(.tick)
        refreshSelection()
        onStateChanged?()
    }

    func confirmCurrentRow() {
        guard !isBusy, let item = selectedItem else { return }
        item.onActivate()
    }

    func handleBack() -> Bool {
        if isBusy {
            actionTask?.cancel()
            actionTask = nil
            setBusy(false)
            showStatus("Operation cancelled.", isError: false)
            return true
        }
        pendingSuccessBanner = nil
        switch screen {
        case .overview:
            guard cameFromAllPlayers, case let .profile(_, games, profiles) = scope else { return false }
            cameFromAllPlayers = false
            scope = .allPlayers(profiles, games)
            selectedIndex = 0
            pendingTransition = .back
            playBack()
            reloadOverview()
            return true
        case .slotActions:
            screen = .overview
            selectedIndex = 0
            pendingTransition = .back
            playBack()
            reloadOverview()
            return true
        case let .copyTarget(context, _), let .confirmRestore(context, _):
            pendingTransition = .back
            playBack()
            showSlotActions(context)
            return true
        case let .confirmCopy(context, _):
            pendingTransition = .back
            playBack()
            showCopyTargets(context)
            return true
        }
    }

    private func playBack() {
        SoundFX.play(.back)
        Haptics.play(.tick)
    }

    private func allProfiles() -> [PlayerProfile] {
        switch scope {
        case let .allPlayers(profiles, _): profiles
        case let .game(_, profiles): profiles
        case let .profile(_, _, profiles): profiles
        case nil: []
        }
    }

    private func emitHeader(iconGame: GameEntry?, title: String, subtitle: String, breadcrumb: String) {
        let state = HeaderState(iconGame: iconGame, title: title, subtitle: subtitle, breadcrumb: breadcrumb)
        currentHeader = state
        onHeaderChanged?(state)
    }

    private func backupCacheKey(game: GameEntry, slot: Int) -> String {
        "\(LauncherState.key(for: game)):\(slot)"
    }

    // MARK: - Screens

    private func reloadOverview() {
        loadTask?.cancel()
        guard let scope else { return }
        let backupDir = customBackupDir

        switch scope {
        case let .allPlayers(profiles, games):
            emitHeader(
                iconGame: nil,
                title: "Save Data",
                subtitle: "Choose a player or back up all profiles.",
                breadcrumb: "Manage backups and player saves across your library."
            )
            if useSessionCache, let cached = cachedAllPlayers {
                let reachable = cachedBackupReachable ?? GameSaveService.isCustomBackupFolderReachable(backupDir)
                renderAllPlayers(cached, reachable: reachable, profiles: profiles, games: games, backupDir: backupDir)
                return
            }
            showLoading("Scanning player saves…")
            if let leading = leadingSectionProvider?(true) {
                applySections([leading], emptyMessage: nil)
            }
            loadTask = Task { [weak self] in
                var results: [(profile: PlayerProfile, summary: ProfileSaveLibrarySummary)] = []
                for profile in profiles {
                    if Task.isCancelled {
                        return
                    }
                    let summary = await GameSaveService.inspectProfileLibrary(
                        for: profile, games: games, customBackupDir: backupDir
                    )
                    results.append((profile, summary))
                }
                let reachable = GameSaveService.isCustomBackupFolderReachable(backupDir)
                guard !Task.isCancelled, let self else { return }
                if useSessionCache {
                    cachedAllPlayers = results
                    cachedBackupReachable = reachable
                    for entry in results {
                        cachedProfiles[entry.profile.slot] = entry.summary
                    }
                }
                renderAllPlayers(results, reachable: reachable, profiles: profiles, games: games, backupDir: backupDir)
            }

        case let .game(game, profiles):
            let platformPart = game.platformLabel.map { "  ·  \($0)" } ?? ""
            emitHeader(iconGame: game, title: game.title, subtitle: "Save Data\(platformPart)", breadcrumb: game.title)
            showLoading("Checking player saves…")
            loadTask = Task { [weak self] in
                let summaries = await GameSaveService.inspectSlots(
                    for: game, profiles: profiles, customBackupDir: backupDir
                )
                let reachable = GameSaveService.isCustomBackupFolderReachable(backupDir)
                guard !Task.isCancelled, let self else { return }
                let bySlot = Dictionary(uniqueKeysWithValues: profiles.map { ($0.slot, $0) })
                applyBannerIfNeeded(reachable: reachable)
                let sections = SaveDataSectionBuilder.gameOverviewSections(
                    game: game,
                    summaries: summaries,
                    profilesBySlot: bySlot,
                    onSelectSlot: { [weak self] ctx in
                        SoundFX.play(.select)
                        Haptics.play(.tick)
                        self?.showSlotActions(ctx)
                    }
                )
                applySections(sections, emptyMessage: nil)
            }

        case let .profile(profile, games, allProfiles):
            if useSessionCache, let cached = cachedProfiles[profile.slot] {
                renderProfile(profile, library: cached, games: games, backupDir: backupDir)
                return
            }
            let title = cameFromAllPlayers ? "Save Data › \(profile.name)" : "\(profile.name)'s Save Data"
            emitHeader(
                iconGame: nil,
                title: title,
                subtitle: "Scanning games…",
                breadcrumb: "All Players › \(profile.name)"
            )
            showLoading("Checking save library…")
            loadTask = Task { [weak self] in
                let lib = await GameSaveService.inspectProfileLibrary(
                    for: profile, games: games, customBackupDir: backupDir
                )
                guard !Task.isCancelled, let self else { return }
                if useSessionCache {
                    cachedProfiles[profile.slot] = lib
                    cachedBackupReachable = lib.customBackupReachable
                }
                if case let .profile(active, _, _) = self.scope, active.slot == profile.slot {
                    _ = allProfiles
                    renderProfile(profile, library: lib, games: games, backupDir: backupDir)
                }
            }
        }
    }

    private func renderAllPlayers(
        _ results: [(profile: PlayerProfile, summary: ProfileSaveLibrarySummary)],
        reachable: Bool,
        profiles: [PlayerProfile],
        games: [GameEntry],
        backupDir: String?
    ) {
        applyBannerIfNeeded(reachable: reachable)
        var sections: [SaveDataSectionBuilder.Section] = []
        if let leading = leadingSectionProvider?(reachable) {
            sections.append(leading)
        }
        sections.append(contentsOf: SaveDataSectionBuilder.allPlayersSections(
            entries: results,
            onBackupAllPlayers: { [weak self] in
                self?.runBatchBackup(status: "Backing up all saves…") { progress in
                    await SaveBackupActionRunner.backupAllPlayers(
                        profiles: profiles, games: games, customBackupDir: backupDir, onProgress: progress
                    )
                }
            },
            onSelectProfile: { [weak self] profile in
                guard let self else { return }
                SoundFX.play(.select)
                Haptics.play(.tick)
                pendingSuccessBanner = nil
                cameFromAllPlayers = true
                scope = .profile(profile, games, profiles)
                selectedIndex = 0
                pendingTransition = .forward
                reloadOverview()
            }
        ))
        applySections(sections, emptyMessage: nil)
    }

    private func renderProfile(
        _ profile: PlayerProfile,
        library lib: ProfileSaveLibrarySummary,
        games: [GameEntry],
        backupDir: String?
    ) {
        let gameNoun = lib.liveGameCount == 1 ? "game" : "games"
        let backupNoun = lib.totalBackups == 1 ? "backup" : "backups"
        let subtitle = lib.liveGameCount > 0
            ? "\(lib.liveGameCount) \(gameNoun) · \(GameSaveService.formattedByteCount(lib.totalBytes)) · \(lib.totalBackups) \(backupNoun)"
            : "Linked to Player Slot \(profile.slot)"
        let breadcrumb = lib.liveGameCount > 0
            ? "All Players › \(profile.name) · \(lib.liveGameCount) \(gameNoun) · \(lib.totalBackups) \(backupNoun)"
            : "All Players › \(profile.name) · Slot \(profile.slot)"
        let title = cameFromAllPlayers ? "Save Data › \(profile.name)" : "\(profile.name)'s Save Data"
        emitHeader(iconGame: nil, title: title, subtitle: subtitle, breadcrumb: breadcrumb)
        applyBannerIfNeeded(reachable: lib.customBackupReachable)
        let sections = SaveDataSectionBuilder.profileOverviewSections(
            profile: profile,
            library: lib,
            onBackupAll: { [weak self] in
                self?.runBatchBackup(status: "Backing up \(profile.name)'s saves…") { progress in
                    await SaveBackupActionRunner.backupProfile(
                        profile, games: games, customBackupDir: backupDir, onProgress: progress
                    )
                }
            },
            onSelectGame: { [weak self] ctx in
                SoundFX.play(.select)
                Haptics.play(.tick)
                self?.pendingTransition = .forward
                self?.showSlotActions(ctx)
            }
        )
        let emptyMsg = lib.games.isEmpty
            ? "No saves found yet for \(profile.name) (Slot \(profile.slot)). Play a game to create save data."
            : nil
        applySections(sections, emptyMessage: emptyMsg)
    }

    private func showSlotActions(_ context: SlotContext) {
        if pendingTransition == .crossfade {
            pendingTransition = .forward
        }
        loadTask?.cancel()
        let who = context.profile?.name ?? "Slot \(context.summary.slot)"
        let platformPart = context.game.platformLabel.map { " · \($0)" } ?? ""
        let subtitle = context.summary.exists
            ? "\(who)\(platformPart) · \(GameSaveService.formattedByteCount(context.summary.byteSize)) · Last saved \(GameSaveService.formattedRelativeDate(context.summary.lastModified))"
            : "\(who)\(platformPart) · No active save data"
        emitHeader(
            iconGame: context.game,
            title: context.game.title,
            subtitle: subtitle,
            breadcrumb: "All Players › \(who) › \(context.game.title)"
        )
        let key = backupCacheKey(game: context.game, slot: context.summary.slot)
        if useSessionCache, let cached = cachedBackups[key] {
            renderSlotActions(context, backups: cached)
            return
        }
        showLoading("Loading save details…")
        let backupDir = customBackupDir
        loadTask = Task { [weak self] in
            let entries = await GameSaveService.listBackups(
                for: context.game,
                slot: context.summary.slot,
                profileName: context.profile?.name,
                customBackupDir: backupDir
            )
            guard !Task.isCancelled, let self else { return }
            if useSessionCache {
                cachedBackups[key] = entries
            }
            renderSlotActions(context, backups: entries)
        }
    }

    private func renderSlotActions(_ context: SlotContext, backups entries: [SaveBackupEntry]) {
        let who = context.profile?.name ?? "Slot \(context.summary.slot)"
        screen = .slotActions(context, entries)
        selectedIndex = 0
        clearStatus()
        let sections = SaveDataSectionBuilder.slotActionSections(
            context: context,
            backups: entries,
            onBackup: { [weak self] in self?.runSingleBackup(context) },
            onCopy: { [weak self] in self?.showCopyTargets(context) },
            onReveal: { [weak self] in
                SoundFX.play(.open)
                Haptics.play(.tick)
                self?.onRevealInFinder?(context.summary.saveURL)
            },
            onSelectBackup: { [weak self] entry in
                SoundFX.play(.checkpoint)
                Haptics.play(.tick)
                self?.showConfirmRestore(context, entry: entry)
            }
        )
        let emptyMsg = sections.isEmpty ? "No active save or backups found yet for \(who)." : nil
        applySections(sections, emptyMessage: emptyMsg)
    }

    private func showConfirmRestore(_ context: SlotContext, entry: SaveBackupEntry) {
        if pendingTransition == .crossfade {
            pendingTransition = .forward
        }
        screen = .confirmRestore(context, entry)
        let rel = GameSaveService.formattedRelativeDate(entry.createdAt)
        emitHeader(
            iconGame: context.game,
            title: "Confirm Restore",
            subtitle: "\(entry.displayType) from \(rel)",
            breadcrumb: "Confirm Restore · \(entry.displayType) (\(rel))"
        )
        selectedIndex = 1
        let sections = GameSavesModalLayout.configureConfirmItems(
            title: "Restore This Backup",
            subtitle: "Your active save will be backed up first as 'Before Restore'",
            badge: GameSaveService.formattedByteCount(entry.byteSize),
            symbol: "arrow.counterclockwise.circle.fill",
            note: "Replaces the active save in Slot \(context.summary.slot) with this backup.",
            cancelNote: "Return without changing any save data.",
            onConfirm: { [weak self] in self?.runRestore(entry, context: context) },
            onCancel: { [weak self] in _ = self?.handleBack() }
        )
        applySections(sections, emptyMessage: nil)
    }

    private func showCopyTargets(_ context: SlotContext) {
        if pendingTransition == .crossfade {
            pendingTransition = .forward
        }
        loadTask?.cancel()
        emitHeader(
            iconGame: context.game,
            title: "Copy to Another Player",
            subtitle: "Choose a destination for \(context.game.title)'s save.",
            breadcrumb: "Copy \(context.game.title) to Another Player"
        )
        showLoading("Checking player slots…")
        let profiles = allProfiles()
        let backupDir = customBackupDir
        loadTask = Task { [weak self] in
            let allSlots = await GameSaveService.inspectSlots(
                for: context.game, profiles: profiles, customBackupDir: backupDir
            )
            guard !Task.isCancelled, let self else { return }
            let bySlot = Dictionary(uniqueKeysWithValues: allSlots.map { ($0.slot, $0) })
            let profileBySlot = Dictionary(uniqueKeysWithValues: profiles.map { ($0.slot, $0) })
            let targets = (1 ... 8).filter { $0 != context.summary.slot }.map { slot in
                bySlot[slot] ?? SlotSaveSummary(
                    slot: slot,
                    profileName: profileBySlot[slot]?.name,
                    saveURL: GameSaveService.saveDirectoryURL(for: context.game, slot: slot) ?? context.summary.saveURL,
                    exists: false,
                    byteSize: 0,
                    fileCount: 0,
                    lastModified: nil,
                    backupCount: 0
                )
            }
            screen = .copyTarget(context, targets)
            selectedIndex = 0
            clearStatus()
            let sections = SaveDataSectionBuilder.copyTargetSections(
                targets: targets, profileBySlot: profileBySlot
            ) { [weak self] target in
                SoundFX.play(.checkpoint)
                Haptics.play(.tick)
                self?.showConfirmCopy(context, target: target)
            }
            applySections(sections, emptyMessage: nil)
        }
    }

    private func showConfirmCopy(_ context: SlotContext, target: SlotSaveSummary) {
        if pendingTransition == .crossfade {
            pendingTransition = .forward
        }
        screen = .confirmCopy(context, target)
        let targetName = target.profileName.map { "\($0) (Slot \(target.slot))" } ?? "Slot \(target.slot)"
        emitHeader(
            iconGame: context.game,
            title: "Confirm Copy",
            subtitle: "Copy \(context.game.title) save to \(targetName)",
            breadcrumb: "Confirm Copy · \(context.game.title) → \(targetName)"
        )
        selectedIndex = 1
        let sections = GameSavesModalLayout.configureConfirmItems(
            title: "Copy Save to \(targetName)",
            subtitle: target.exists
                ? "Existing save will be backed up first as 'Before Copy'"
                : "Destination is currently empty",
            badge: GameSaveService.formattedByteCount(context.summary.byteSize),
            symbol: "doc.on.doc.fill",
            note: "Your original save in Slot \(context.summary.slot) will not be changed.",
            cancelNote: "Return without copying.",
            onConfirm: { [weak self] in self?.runCopy(context, toSlot: target.slot) },
            onCancel: { [weak self] in _ = self?.handleBack() }
        )
        applySections(sections, emptyMessage: nil)
    }

    // MARK: - Actions

    private func runBatchBackup(
        status: String,
        work: @escaping (@escaping @Sendable (String, Int, Int) -> Void) async -> SaveBackupActionRunner.BatchOutcome
    ) {
        guard !isBusy else { return }
        actionTask?.cancel()
        pendingSuccessBanner = nil
        setBusy(true, indeterminate: status)
        actionTask = Task { [weak self] in
            let outcome = await work { message, completed, total in
                Task { @MainActor [weak self] in
                    guard let self, isBusy else { return }
                    progressBanner.showDeterminate(message, completed: completed, total: total)
                }
            }
            guard !Task.isCancelled, let self else { return }
            setBusy(false)
            invalidateCache()
            if outcome.failed > 0 {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
                showStatus(outcome.lastError ?? "Backed up \(outcome.backedUp), failed \(outcome.failed).", isError: true)
            } else {
                SoundFX.play(.success)
                Haptics.play(.tick)
                pendingSuccessBanner = outcome.message
                onToast?(outcome.message, "checkmark.circle.fill")
                reloadOverview()
            }
        }
    }

    private func runSingleBackup(_ context: SlotContext) {
        runAction(status: "Backing up \(context.game.title)…", blockWhenGameRunning: false) { [backupDir = customBackupDir] in
            let created = try await GameSaveService.createBackup(
                for: context.game,
                slot: context.summary.slot,
                profileName: context.profile?.name,
                label: "manual",
                customBackupDir: backupDir
            )
            return ("Saved backup to \(created.displayLocation)", "checkmark.circle.fill")
        }
    }

    private func runRestore(_ entry: SaveBackupEntry, context: SlotContext) {
        runAction(status: "Restoring backup…", blockWhenGameRunning: true) { [backupDir = customBackupDir] in
            _ = try await GameSaveService.restoreBackup(
                entry,
                for: context.game,
                slot: context.summary.slot,
                profileName: context.profile?.name,
                customBackupDir: backupDir
            )
            return ("Restored \(context.game.title)", "arrow.counterclockwise.circle.fill")
        }
    }

    private func runCopy(_ context: SlotContext, toSlot: Int) {
        let targetName = allProfiles().first { $0.slot == toSlot }?.name
        runAction(status: "Copying save data…", blockWhenGameRunning: true) { [backupDir = customBackupDir] in
            try await GameSaveService.copySave(
                for: context.game,
                fromSlot: context.summary.slot,
                toSlot: toSlot,
                toProfileName: targetName,
                customBackupDir: backupDir
            )
            return ("Copied save to Slot \(toSlot)", "doc.on.doc.fill")
        }
    }

    private func runAction(
        status: String,
        blockWhenGameRunning: Bool,
        work: @escaping () async throws -> (toast: String, symbol: String)
    ) {
        guard !isBusy else { return }
        if blockWhenGameRunning, isGameRunningProvider() {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            showStatus("Quit the running game before changing save data.", isError: true)
            return
        }
        actionTask?.cancel()
        pendingSuccessBanner = nil
        setBusy(true, indeterminate: status)
        actionTask = Task { [weak self] in
            do {
                let outcome = try await work()
                guard !Task.isCancelled, let self else { return }
                setBusy(false)
                invalidateCache()
                SoundFX.play(.success)
                Haptics.play(.tick)
                pendingSuccessBanner = outcome.toast
                onToast?(outcome.toast, outcome.symbol)
                screen = .overview
                selectedIndex = 0
                reloadOverview()
            } catch {
                guard !Task.isCancelled, let self else { return }
                setBusy(false)
                SoundFX.play(.blocked)
                Haptics.play(.bump)
                showStatus(error.localizedDescription, isError: true)
            }
        }
    }

    // MARK: - Rendering

    private func setBusy(_ busy: Bool, indeterminate message: String? = nil) {
        isBusy = busy
        if busy {
            statusLabel.isHidden = true
            progressBanner.showIndeterminate(message ?? "Working…")
        } else {
            progressBanner.hide()
        }
        onStateChanged?()
    }

    private func applyBannerIfNeeded(reachable: Bool) {
        if !reachable {
            showStatus("Custom backup folder isn't reachable — check that your drive or SMB share is mounted.", isError: true)
        } else if let banner = pendingSuccessBanner {
            pendingSuccessBanner = nil
            statusLabel.stringValue = "✓ \(banner)"
            statusLabel.textColor = .systemGreen
            statusLabel.isHidden = false
        } else {
            clearStatus()
        }
    }

    private func showLoading(_ text: String) {
        if let banner = pendingSuccessBanner {
            statusLabel.stringValue = "✓ \(banner)"
            statusLabel.textColor = .systemGreen
            statusLabel.isHidden = false
        } else {
            showStatus(text, isError: false)
        }
    }

    private func showStatus(_ text: String, isError: Bool) {
        statusLabel.stringValue = text
        statusLabel.textColor = isError ? Theme.lowBattery : Theme.mutedText
        statusLabel.isHidden = false
    }

    private func clearStatus() {
        statusLabel.stringValue = ""
        statusLabel.isHidden = !useSessionCache
    }

    private func clearRows() {
        items.removeAll()
        rowViews.removeAll()
        rowsStack.removeAllArrangedSubviews()
    }

    private func applySections(_ sections: [SaveDataSectionBuilder.Section], emptyMessage: String?) {
        let transition = pendingTransition
        pendingTransition = .crossfade
        if window != nil, !isHidden, !rowViews.isEmpty || !sections.isEmpty {
            rowsStack.layer?.animateContentTransition(direction: transition)
        }
        clearRows()
        scrollView.contentView.setBoundsOrigin(.zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
        if let emptyMessage {
            showStatus(emptyMessage, isError: false)
        }
        for (sectionIndex, section) in sections.enumerated() {
            let header = ModalSectionHeaderLabel(section.title)
            header.updateScale(currentScale)
            if sectionIndex > 0, let prev = rowsStack.arrangedSubviews.last {
                rowsStack.setCustomSpacing(round(16 * currentScale), after: prev)
            }
            rowsStack.addArrangedSubview(header)
            rowsStack.setCustomSpacing(round(6 * currentScale), after: header)
            for item in section.items {
                let index = items.count
                items.append(item)
                let row = SaveDataRowView(
                    title: item.title,
                    subtitle: item.subtitle,
                    badge: item.badge,
                    artwork: item.artwork,
                    showChevron: item.showChevron,
                    accent: item.accent
                )
                row.updateScale(currentScale)
                row.onSelect = { [weak self] in
                    guard let self, mouseGuard.shouldAcceptHover(), selectedIndex != index else { return }
                    selectedIndex = index
                    SoundFX.play(.hover)
                    refreshSelection()
                    onStateChanged?()
                }
                row.onActivate = { [weak self] in
                    guard let self else { return }
                    selectedIndex = index
                    confirmCurrentRow()
                }
                rowsStack.addArrangedSubview(row)
                row.widthAnchor.constraint(equalTo: rowsStack.widthAnchor).isActive = true
                rowViews.append(row)
            }
        }
        selectedIndex = items.isEmpty ? 0 : min(selectedIndex, items.count - 1)
        refreshSelection()
        onStateChanged?()
    }

    private func refreshSelection() {
        for (index, row) in rowViews.enumerated() {
            row.setSelected(index == selectedIndex)
        }
        onSelectionChanged?(selectedItem?.note ?? "")
        if rowViews.indices.contains(selectedIndex) {
            layoutSubtreeIfNeeded()
            scrollView.scrollSubviewIntoView(rowViews[selectedIndex], in: documentView, padding: 8)
        }
    }
}
