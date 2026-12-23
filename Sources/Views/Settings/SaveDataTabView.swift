import AppKit
import QuartzCore

/// Embedded "Save Data" tab inside `SettingsView` reusing `SaveDataSectionBuilder`,
/// `SaveDataRowView`, `SaveProgressBannerView`, and `SaveBackupActionRunner`.
final class SaveDataTabView: NSView {
    private typealias SlotContext = SaveDataSectionBuilder.SlotContext
    private typealias RowItem = SaveDataSectionBuilder.RowItem

    private enum Screen {
        case allPlayers
        case profile(PlayerProfile)
        case slotActions(SlotContext, [SaveBackupEntry])
        case confirmRestore(SlotContext, SaveBackupEntry)
        case copyTarget(SlotContext, [SlotSaveSummary])
        case confirmCopy(SlotContext, SlotSaveSummary)
    }

    var onChooseBackupFolder: (() -> Void)?
    var onBackupFolderChanged: ((String?) -> Void)?
    var onRevealInFinder: ((URL) -> Void)?
    var onToast: ((_ message: String, _ symbol: String) -> Void)?
    var onHintsChanged: (() -> Void)?
    var contextProvider: (() -> (profiles: [PlayerProfile], games: [GameEntry], isGameRunning: Bool))?

    private let stack = NSStackView()
    private let breadcrumbLabel = NSTextField(labelWithString: "")
    private let statusLabel = NSTextField(labelWithString: "")
    private let progressBanner = SaveProgressBannerView()
    private let innerScrollView = NSScrollView()
    private let innerDocumentView = FlippedView()
    private let rowsStack = NSStackView()

    private var breadcrumbHeightConstraint: NSLayoutConstraint?
    private var statusHeightConstraint: NSLayoutConstraint?
    private var scrollHeightConstraint: NSLayoutConstraint?

    private var screen: Screen = .allPlayers
    private var items: [RowItem] = []
    private var rowViews: [SaveDataRowView] = []
    private var selectedIndex = 0
    private var currentScale: CGFloat = 1.0
    private var customBackupDir: String?
    private var lastCustomBackupDir: String?
    private var isBusy = false
    private var pendingSuccessBanner: String?
    private var loadTask: Task<Void, Never>?
    private var actionTask: Task<Void, Never>?
    private var mouseGuard = MouseJitterGuard()
    private var pendingTransition: ModalTransitionDirection = .crossfade
    private var isBackupRowAtIndexZero = false

    // Session cache so entering Save Data or stepping back up is instant with zero rescan flash.
    private var cachedAllPlayers: [(profile: PlayerProfile, summary: ProfileSaveLibrarySummary)]?
    private var cachedProfiles: [Int: ProfileSaveLibrarySummary] = [:]
    private var cachedBackups: [String: [SaveBackupEntry]] = [:]
    private var cachedBackupReachable: Bool?

    private static let baseScrollHeight: CGFloat = 460

    var isBackupFolderRowSelected: Bool {
        if case .allPlayers = screen {
            return isBackupRowAtIndexZero && selectedIndex == 0
        }
        return false
    }

    var confirmHintLabel: String {
        guard items.indices.contains(selectedIndex) else { return "Select" }
        let title = items[selectedIndex].title
        if title == "Backup Location" {
            return "Browse"
        }
        if title == "Cancel" {
            return "Cancel"
        }
        return items[selectedIndex].showChevron ? "Open" : "Select"
    }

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
        isHidden = true

        stack.orientation = .vertical
        stack.spacing = 8
        stack.alignment = .leading
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        breadcrumbLabel.font = .systemFont(ofSize: 15, weight: .medium)
        breadcrumbLabel.textColor = Theme.mutedText
        breadcrumbLabel.lineBreakMode = .byTruncatingTail
        breadcrumbLabel.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.font = .systemFont(ofSize: 14, weight: .medium)
        statusLabel.textColor = Theme.mutedText
        statusLabel.alignment = .center
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        innerScrollView.wantsLayer = true
        innerScrollView.drawsBackground = false
        innerScrollView.borderType = .noBorder
        innerScrollView.hasVerticalScroller = false
        innerScrollView.hasHorizontalScroller = false
        innerScrollView.autohidesScrollers = true
        innerScrollView.scrollerStyle = .overlay
        innerScrollView.translatesAutoresizingMaskIntoConstraints = false

        innerDocumentView.translatesAutoresizingMaskIntoConstraints = false
        rowsStack.wantsLayer = true
        rowsStack.orientation = .vertical
        rowsStack.spacing = 8
        rowsStack.alignment = .leading
        rowsStack.translatesAutoresizingMaskIntoConstraints = false
        innerDocumentView.addSubview(rowsStack)
        innerScrollView.documentView = innerDocumentView

        stack.addArrangedSubview(breadcrumbLabel)
        stack.addArrangedSubview(statusLabel)
        stack.addArrangedSubview(progressBanner)
        stack.addArrangedSubview(innerScrollView)

        let bcH = breadcrumbLabel.heightAnchor.constraint(equalToConstant: 20)
        let stH = statusLabel.heightAnchor.constraint(equalToConstant: 20)
        let scH = innerScrollView.heightAnchor.constraint(equalToConstant: Self.baseScrollHeight)
        breadcrumbHeightConstraint = bcH
        statusHeightConstraint = stH
        scrollHeightConstraint = scH

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            breadcrumbLabel.widthAnchor.constraint(equalTo: stack.widthAnchor),
            bcH,
            statusLabel.widthAnchor.constraint(equalTo: stack.widthAnchor),
            stH,
            progressBanner.widthAnchor.constraint(equalTo: stack.widthAnchor),
            innerScrollView.widthAnchor.constraint(equalTo: stack.widthAnchor),
            scH,
            innerDocumentView.topAnchor.constraint(equalTo: innerScrollView.contentView.topAnchor),
            innerDocumentView.leadingAnchor.constraint(equalTo: innerScrollView.contentView.leadingAnchor),
            innerDocumentView.trailingAnchor.constraint(equalTo: innerScrollView.contentView.trailingAnchor),
            innerDocumentView.widthAnchor.constraint(equalTo: innerScrollView.contentView.widthAnchor),
            rowsStack.topAnchor.constraint(equalTo: innerDocumentView.topAnchor),
            rowsStack.leadingAnchor.constraint(equalTo: innerDocumentView.leadingAnchor),
            rowsStack.trailingAnchor.constraint(equalTo: innerDocumentView.trailingAnchor),
            rowsStack.bottomAnchor.constraint(equalTo: innerDocumentView.bottomAnchor),
        ])
    }

    func updateScale(_ scale: CGFloat) {
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale
        stack.spacing = round(8 * scale)
        rowsStack.spacing = round(8 * scale)
        breadcrumbLabel.font = .systemFont(ofSize: round(15 * scale), weight: .medium)
        statusLabel.font = .systemFont(ofSize: round(14 * scale), weight: .medium)
        breadcrumbHeightConstraint?.constant = round(20 * scale)
        statusHeightConstraint?.constant = round(20 * scale)
        scrollHeightConstraint?.constant = round(Self.baseScrollHeight * scale)
        progressBanner.updateScale(scale)
        for view in rowsStack.arrangedSubviews {
            if let header = view as? ModalSectionHeaderLabel {
                header.updateScale(scale)
            } else if let row = view as? SaveDataRowView {
                row.updateScale(scale)
            }
        }
    }

    func configure(customBackupDir: String?) {
        let changed = self.customBackupDir != customBackupDir
        self.customBackupDir = customBackupDir
        if let dir = customBackupDir, !dir.isEmpty {
            lastCustomBackupDir = dir
        }
        if changed {
            invalidateCache()
        }
    }

    func activate() {
        mouseGuard.reset()
        rowViews.forEach { $0.clearHoverState() }
        screen = .allPlayers
        selectedIndex = 0
        pendingSuccessBanner = nil
        pendingTransition = .crossfade
        reloadCurrentScreen()
    }

    func deactivate() {
        loadTask?.cancel()
        actionTask?.cancel()
        isBusy = false
        progressBanner.hide()
    }

    func updateBackupFolder(_ path: String?) {
        if let path, !path.isEmpty {
            lastCustomBackupDir = path
            customBackupDir = path
        } else {
            customBackupDir = nil
        }
        invalidateCache()
        if !isHidden {
            reloadCurrentScreen()
        }
    }

    func invalidateCache() {
        cachedAllPlayers = nil
        cachedProfiles.removeAll()
        cachedBackups.removeAll()
        cachedBackupReachable = nil
    }

    private func backupCacheKey(game: GameEntry, slot: Int) -> String {
        "\(LauncherState.key(for: game)):\(slot)"
    }

    // MARK: - Navigation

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
        rowViews[selectedIndex].scrollToVisible(rowViews[selectedIndex].bounds.insetBy(dx: 0, dy: -8))
        onHintsChanged?()
    }

    func cycleCurrentRow(step: Int, isRepeat: Bool = false) {
        guard !isRepeat, !isBusy, isBackupFolderRowSelected else { return }
        if customBackupDir != nil {
            lastCustomBackupDir = customBackupDir
            customBackupDir = nil
        } else if let prev = lastCustomBackupDir {
            customBackupDir = prev
        } else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        SoundFX.play(.check)
        Haptics.play(.tick)
        invalidateCache()
        onBackupFolderChanged?(customBackupDir)
        reloadCurrentScreen()
    }

    func confirmCurrentRow() {
        guard !isBusy, items.indices.contains(selectedIndex) else { return }
        items[selectedIndex].onActivate()
    }

    /// Returns `true` when stepping back inside the Save Data tab, `false` at its top level.
    func handleBack() -> Bool {
        if isBusy {
            actionTask?.cancel()
            isBusy = false
            progressBanner.hide()
            return true
        }
        switch screen {
        case .allPlayers:
            return false
        case .profile:
            SoundFX.play(.back)
            Haptics.play(.tick)
            pendingTransition = .back
            screen = .allPlayers
            selectedIndex = 0
            reloadCurrentScreen()
            return true
        case let .slotActions(context, _):
            SoundFX.play(.back)
            Haptics.play(.tick)
            pendingTransition = .back
            screen = context.profile.map { .profile($0) } ?? .allPlayers
            selectedIndex = 0
            reloadCurrentScreen()
            return true
        case let .confirmRestore(context, _), let .copyTarget(context, _):
            SoundFX.play(.back)
            Haptics.play(.tick)
            pendingTransition = .back
            showSlotActions(context)
            return true
        case let .confirmCopy(context, _):
            SoundFX.play(.back)
            Haptics.play(.tick)
            pendingTransition = .back
            showCopyTargets(context)
            return true
        }
    }

    // MARK: - Screens

    private func currentContext() -> (profiles: [PlayerProfile], games: [GameEntry], isGameRunning: Bool) {
        contextProvider?() ?? ([], [], false)
    }

    private func reloadCurrentScreen() {
        loadTask?.cancel()
        switch screen {
        case .allPlayers:
            showAllPlayers()
        case let .profile(profile):
            showProfile(profile)
        case let .slotActions(context, _):
            showSlotActions(context)
        case let .confirmRestore(context, entry):
            showConfirmRestore(context, entry: entry)
        case let .copyTarget(context, _):
            showCopyTargets(context)
        case let .confirmCopy(context, target):
            showConfirmCopy(context, target: target)
        }
    }

    private func showAllPlayers() {
        let ctx = currentContext()
        let backupDir = customBackupDir
        breadcrumbLabel.stringValue = "Manage backups and player saves across your library."
        isBackupRowAtIndexZero = true

        if let cached = cachedAllPlayers {
            let reachable = cachedBackupReachable ?? GameSaveService.isCustomBackupFolderReachable(backupDir)
            renderAllPlayers(cached, reachable: reachable, ctx: ctx, backupDir: backupDir)
            return
        }

        let backupSection = makeBackupLocationSection(backupDir: backupDir, reachable: true)
        showStatus("Scanning player saves…", isError: false)
        applySections([backupSection], emptyMessage: nil)

        loadTask = Task { [weak self] in
            var results: [(profile: PlayerProfile, summary: ProfileSaveLibrarySummary)] = []
            for profile in ctx.profiles {
                if Task.isCancelled {
                    return
                }
                let summary = await GameSaveService.inspectProfileLibrary(
                    for: profile, games: ctx.games, customBackupDir: backupDir
                )
                results.append((profile, summary))
            }
            let reachable = GameSaveService.isCustomBackupFolderReachable(backupDir)
            guard !Task.isCancelled, let self else { return }
            await MainActor.run {
                self.cachedAllPlayers = results
                self.cachedBackupReachable = reachable
                for entry in results {
                    self.cachedProfiles[entry.profile.slot] = entry.summary
                }
                if case .allPlayers = self.screen {
                    self.renderAllPlayers(results, reachable: reachable, ctx: ctx, backupDir: backupDir)
                }
            }
        }
    }

    private func renderAllPlayers(
        _ results: [(profile: PlayerProfile, summary: ProfileSaveLibrarySummary)],
        reachable: Bool,
        ctx: (profiles: [PlayerProfile], games: [GameEntry], isGameRunning: Bool),
        backupDir: String?
    ) {
        applyBannerIfNeeded(reachable: reachable)
        var sections = [makeBackupLocationSection(backupDir: backupDir, reachable: reachable)]
        sections.append(contentsOf: SaveDataSectionBuilder.allPlayersSections(
            entries: results,
            onBackupAllPlayers: { [weak self] in
                self?.runBatchBackup(status: "Backing up all saves…") { onProgress in
                    await SaveBackupActionRunner.backupAllPlayers(
                        profiles: ctx.profiles, games: ctx.games, customBackupDir: backupDir, onProgress: onProgress
                    )
                }
            },
            onSelectProfile: { [weak self] profile in
                guard let self else { return }
                SoundFX.play(.select)
                Haptics.play(.tick)
                pendingSuccessBanner = nil
                pendingTransition = .forward
                screen = .profile(profile)
                selectedIndex = 0
                showProfile(profile)
            }
        ))
        applySections(sections, emptyMessage: nil)
    }

    private func makeBackupLocationSection(backupDir: String?, reachable: Bool) -> SaveDataSectionBuilder.Section {
        let hasCustom = (backupDir?.isEmpty == false)
        let label = SettingsConfigController.backupLocationLabel(for: backupDir)
        let tint: NSColor = (hasCustom && !reachable) ? Theme.lowBattery : Theme.nxWhite
        let item = RowItem(
            title: "Backup Location",
            subtitle: label,
            badge: hasCustom ? (reachable ? "Connected" : "Offline") : "Default",
            artwork: .symbol("externaldrive.fill", tint: tint),
            showChevron: true,
            accent: false,
            note: "Press Return to browse, or Left/Right to toggle between default and custom backup folder.",
            onActivate: { [weak self] in
                SoundFX.play(.check)
                Haptics.play(.tick)
                self?.onChooseBackupFolder?()
            }
        )
        return SaveDataSectionBuilder.Section(title: "BACKUP LOCATION", items: [item])
    }

    private func showProfile(_ profile: PlayerProfile) {
        let ctx = currentContext()
        let backupDir = customBackupDir
        isBackupRowAtIndexZero = false

        if let cached = cachedProfiles[profile.slot] {
            renderProfile(profile, library: cached, ctx: ctx, backupDir: backupDir)
            return
        }

        breadcrumbLabel.stringValue = "All Players › \(profile.name)"
        showStatus("Checking save library…", isError: false)
        loadTask = Task { [weak self] in
            let lib = await GameSaveService.inspectProfileLibrary(
                for: profile, games: ctx.games, customBackupDir: backupDir
            )
            guard !Task.isCancelled, let self else { return }
            await MainActor.run {
                self.cachedProfiles[profile.slot] = lib
                self.cachedBackupReachable = lib.customBackupReachable
                if case let .profile(active) = self.screen, active.slot == profile.slot {
                    self.renderProfile(profile, library: lib, ctx: ctx, backupDir: backupDir)
                }
            }
        }
    }

    private func renderProfile(
        _ profile: PlayerProfile,
        library lib: ProfileSaveLibrarySummary,
        ctx: (profiles: [PlayerProfile], games: [GameEntry], isGameRunning: Bool),
        backupDir: String?
    ) {
        let gameNoun = lib.liveGameCount == 1 ? "game" : "games"
        let backupNoun = lib.totalBackups == 1 ? "backup" : "backups"
        breadcrumbLabel.stringValue = lib.liveGameCount > 0
            ? "All Players › \(profile.name) · \(lib.liveGameCount) \(gameNoun) · \(lib.totalBackups) \(backupNoun)"
            : "All Players › \(profile.name) · Slot \(profile.slot)"
        applyBannerIfNeeded(reachable: lib.customBackupReachable)
        let sections = SaveDataSectionBuilder.profileOverviewSections(
            profile: profile,
            library: lib,
            onBackupAll: { [weak self] in
                self?.runBatchBackup(status: "Backing up \(profile.name)'s saves…") { onProgress in
                    await SaveBackupActionRunner.backupProfile(
                        profile, games: ctx.games, customBackupDir: backupDir, onProgress: onProgress
                    )
                }
            },
            onSelectGame: { [weak self] slotCtx in
                SoundFX.play(.select)
                Haptics.play(.tick)
                self?.pendingTransition = .forward
                self?.showSlotActions(slotCtx)
            }
        )
        let emptyMsg = lib.games.isEmpty ? "No saves found yet for \(profile.name) (Slot \(profile.slot))." : nil
        applySections(sections, emptyMessage: emptyMsg)
    }

    private func showSlotActions(_ context: SlotContext) {
        loadTask?.cancel()
        isBackupRowAtIndexZero = false
        let who = context.profile?.name ?? "Slot \(context.summary.slot)"
        breadcrumbLabel.stringValue = "All Players › \(who) › \(context.game.title)"
        let key = backupCacheKey(game: context.game, slot: context.summary.slot)

        if let cached = cachedBackups[key] {
            renderSlotActions(context, backups: cached)
            return
        }

        showStatus("Loading backups…", isError: false)
        let backupDir = customBackupDir
        loadTask = Task { [weak self] in
            let entries = await GameSaveService.listBackups(
                for: context.game,
                slot: context.summary.slot,
                profileName: context.profile?.name,
                customBackupDir: backupDir
            )
            guard !Task.isCancelled, let self else { return }
            await MainActor.run {
                self.cachedBackups[key] = entries
                self.renderSlotActions(context, backups: entries)
            }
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
            onCopy: { [weak self] in
                self?.pendingTransition = .forward
                self?.showCopyTargets(context)
            },
            onReveal: { [weak self] in
                SoundFX.play(.open)
                Haptics.play(.tick)
                self?.onRevealInFinder?(context.summary.saveURL)
            },
            onSelectBackup: { [weak self] entry in
                SoundFX.play(.checkpoint)
                Haptics.play(.tick)
                self?.pendingTransition = .forward
                self?.showConfirmRestore(context, entry: entry)
            }
        )
        let emptyMsg = sections.isEmpty ? "No active save or backups yet for \(who)." : nil
        applySections(sections, emptyMessage: emptyMsg)
    }

    private func showConfirmRestore(_ context: SlotContext, entry: SaveBackupEntry) {
        screen = .confirmRestore(context, entry)
        breadcrumbLabel.stringValue = "Confirm Restore · \(entry.displayType) (\(GameSaveService.formattedRelativeDate(entry.createdAt)))"
        selectedIndex = 1
        let items = [
            RowItem(
                title: "Restore This Backup",
                subtitle: "Active save will be backed up first as 'Before Restore'",
                badge: GameSaveService.formattedByteCount(entry.byteSize),
                artwork: .symbol("arrow.counterclockwise.circle.fill", tint: Theme.nxWhite),
                showChevron: false,
                accent: true,
                note: "Replaces the active save in Slot \(context.summary.slot).",
                onActivate: { [weak self] in self?.runRestore(entry, context: context) }
            ),
            RowItem(
                title: "Cancel", subtitle: nil, badge: nil, artwork: .none, showChevron: false, accent: false,
                note: "Return without changing any save data.",
                onActivate: { [weak self] in _ = self?.handleBack() }
            ),
        ]
        applySections([SaveDataSectionBuilder.Section(title: "CONFIRM ACTION", items: items)], emptyMessage: nil)
    }

    private func showCopyTargets(_ context: SlotContext) {
        loadTask?.cancel()
        breadcrumbLabel.stringValue = "Copy \(context.game.title) to Another Player"
        showStatus("Checking player slots…", isError: false)
        let profiles = currentContext().profiles
        let backupDir = customBackupDir
        loadTask = Task { [weak self] in
            let allSlots = await GameSaveService.inspectSlots(
                for: context.game, profiles: profiles, customBackupDir: backupDir
            )
            guard !Task.isCancelled, let self else { return }
            let targets = allSlots.filter { $0.slot != context.summary.slot }
            let profileBySlot = Dictionary(uniqueKeysWithValues: profiles.map { ($0.slot, $0) })
            await MainActor.run {
                self.screen = .copyTarget(context, targets)
                self.selectedIndex = 0
                self.clearStatus()
                let sections = SaveDataSectionBuilder.copyTargetSections(
                    targets: targets, profileBySlot: profileBySlot
                ) { [weak self] target in
                    SoundFX.play(.checkpoint)
                    Haptics.play(.tick)
                    self?.pendingTransition = .forward
                    self?.showConfirmCopy(context, target: target)
                }
                self.applySections(sections, emptyMessage: nil)
            }
        }
    }

    private func showConfirmCopy(_ context: SlotContext, target: SlotSaveSummary) {
        screen = .confirmCopy(context, target)
        let targetName = target.profileName ?? "Slot \(target.slot)"
        breadcrumbLabel.stringValue = "Confirm Copy · \(context.game.title) → \(targetName)"
        selectedIndex = 1
        let items = [
            RowItem(
                title: "Copy Save to \(targetName)",
                subtitle: target.exists ? "Existing save backed up first as 'Before Copy'" : "Destination is currently empty",
                badge: GameSaveService.formattedByteCount(context.summary.byteSize),
                artwork: .symbol("doc.on.doc.fill", tint: Theme.nxWhite),
                showChevron: false,
                accent: true,
                note: "Your original save in Slot \(context.summary.slot) is unchanged.",
                onActivate: { [weak self] in self?.runCopy(context, toSlot: target.slot) }
            ),
            RowItem(
                title: "Cancel", subtitle: nil, badge: nil, artwork: .none, showChevron: false, accent: false,
                note: "Return without copying.",
                onActivate: { [weak self] in _ = self?.handleBack() }
            ),
        ]
        applySections([SaveDataSectionBuilder.Section(title: "CONFIRM ACTION", items: items)], emptyMessage: nil)
    }

    // MARK: - Actions

    private func runBatchBackup(
        status: String,
        work: @escaping (_ onProgress: @escaping @Sendable (String, Int, Int) -> Void) async -> SaveBackupActionRunner.BatchOutcome
    ) {
        guard !isBusy else { return }
        actionTask?.cancel()
        isBusy = true
        clearStatus()
        progressBanner.showIndeterminate(status)
        actionTask = Task { [weak self] in
            let outcome = await work { message, completed, total in
                Task { @MainActor [weak self] in
                    guard let self, isBusy else { return }
                    progressBanner.showDeterminate(message, completed: completed, total: total)
                }
            }
            guard !Task.isCancelled, let self else { return }
            await MainActor.run {
                self.isBusy = false
                self.progressBanner.hide()
                self.invalidateCache()
                if outcome.failed > 0 {
                    SoundFX.play(.blocked)
                    Haptics.play(.bump)
                    self.showStatus(outcome.lastError ?? "Backed up \(outcome.backedUp), failed \(outcome.failed).", isError: true)
                } else {
                    SoundFX.play(.success)
                    Haptics.play(.tick)
                    self.pendingSuccessBanner = outcome.message
                    self.onToast?(outcome.message, "checkmark.circle.fill")
                    self.reloadCurrentScreen()
                }
            }
        }
    }

    private func runSingleBackup(_ context: SlotContext) {
        runAction(status: "Backing up save…", blockWhenGameRunning: false) { [backupDir = customBackupDir] in
            _ = try await GameSaveService.createBackup(
                for: context.game,
                slot: context.summary.slot,
                profileName: context.profile?.name,
                customBackupDir: backupDir
            )
            return ("Save backed up", "checkmark.circle.fill")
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
        let targetName = currentContext().profiles.first { $0.slot == toSlot }?.name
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
        if blockWhenGameRunning, currentContext().isGameRunning {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            showStatus("Quit the running game before changing save data.", isError: true)
            return
        }
        actionTask?.cancel()
        isBusy = true
        clearStatus()
        progressBanner.showIndeterminate(status)
        actionTask = Task { [weak self] in
            do {
                let outcome = try await work()
                guard !Task.isCancelled, let self else { return }
                await MainActor.run {
                    self.isBusy = false
                    self.progressBanner.hide()
                    self.invalidateCache()
                    SoundFX.play(.success)
                    Haptics.play(.tick)
                    self.pendingSuccessBanner = outcome.toast
                    self.onToast?(outcome.toast, outcome.symbol)
                    self.reloadCurrentScreen()
                }
            } catch {
                guard !Task.isCancelled, let self else { return }
                await MainActor.run {
                    self.isBusy = false
                    self.progressBanner.hide()
                    SoundFX.play(.blocked)
                    Haptics.play(.bump)
                    self.showStatus(error.localizedDescription, isError: true)
                }
            }
        }
    }

    // MARK: - Rendering

    private func showStatus(_ message: String, isError: Bool) {
        statusLabel.textColor = isError ? Theme.lowBattery : Theme.mutedText
        statusLabel.stringValue = message
    }

    private func clearStatus() {
        statusLabel.stringValue = ""
    }

    private func applyBannerIfNeeded(reachable: Bool) {
        if let banner = pendingSuccessBanner {
            pendingSuccessBanner = nil
            statusLabel.textColor = NSColor(srgbRed: 0.44, green: 0.88, blue: 0.60, alpha: 1.0)
            statusLabel.stringValue = banner
        } else if !reachable {
            showStatus("Backup location is offline. Reconnect the drive or choose another folder.", isError: true)
        } else {
            clearStatus()
        }
    }

    private func applySections(_ sections: [SaveDataSectionBuilder.Section], emptyMessage: String?) {
        let transition = pendingTransition
        pendingTransition = .crossfade
        if window != nil, !isHidden, !rowViews.isEmpty || !sections.isEmpty {
            rowsStack.layer?.animateContentTransition(direction: transition)
        }
        for view in rowsStack.arrangedSubviews {
            rowsStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        rowViews.removeAll()
        items.removeAll()

        innerScrollView.contentView.setBoundsOrigin(.zero)
        innerScrollView.reflectScrolledClipView(innerScrollView.contentView)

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
                    guard let self, mouseGuard.shouldAcceptHover() else { return }
                    if selectedIndex != index {
                        selectedIndex = index
                        SoundFX.play(.hover)
                        refreshSelection()
                        onHintsChanged?()
                    }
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
        onHintsChanged?()
    }

    private func refreshSelection() {
        for (index, row) in rowViews.enumerated() {
            row.setSelected(index == selectedIndex)
        }
    }
}
