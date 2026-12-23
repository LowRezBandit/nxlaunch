import AppKit
import QuartzCore

/// Console-style **Save Data** modal matching `GameOptionsView` / `SettingsView`.
/// Supports per-game (all players/slots) and per-profile (all games with icons) views.
final class GameSavesModalView: NSView {
    private enum Scope {
        case allPlayers([PlayerProfile], [GameEntry])
        case game(GameEntry, [PlayerProfile])
        case profile(PlayerProfile, [GameEntry], [PlayerProfile])
    }

    private typealias SlotContext = SaveDataSectionBuilder.SlotContext
    private typealias RowItem = SaveDataSectionBuilder.RowItem

    private enum Screen {
        case overview
        case slotActions(SlotContext, [SaveBackupEntry])
        case confirmRestore(SlotContext, SaveBackupEntry)
        case copyTarget(SlotContext, [SlotSaveSummary])
        case confirmCopy(SlotContext, SlotSaveSummary)
    }

    var onClose: (() -> Void)?
    var onRevealInFinder: ((URL) -> Void)?
    var onToast: ((_ message: String, _ symbol: String) -> Void)?

    private let modalShell = ModalCardOverlayView(scrimAlpha: 0.70, dismissOnBackdropClick: false)

    private var card: NSView {
        modalShell.card
    }

    private let headerTitleStack = NSStackView()
    private let headerIconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "Save Data")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let closeButton = ModalCloseButton(accessibilityDescription: "Close Save Data")
    private let statusLabel = NSTextField(wrappingLabelWithString: "")
    private let progressBanner = SaveProgressBannerView()
    private let scrollView = NSScrollView()
    private let documentView = FlippedView()
    private let rowsStack = NSStackView()
    private let noteDivider = NSView()
    private let noteLabel = NSTextField(wrappingLabelWithString: "")
    private let hintsStack = NSStackView()

    private var scope: Scope?
    private var screen: Screen = .overview
    private var items: [RowItem] = []
    private var rowViews: [SaveDataRowView] = []
    private var selectedIndex = 0
    private var currentScale: CGFloat = 1.0
    private var scaledConstraints: [String: NSLayoutConstraint] = [:]
    private var customBackupDir: String?
    private var isGameRunning = false
    private var pendingSuccessBanner: String?
    private var cameFromAllPlayers = false
    private var isBusy = false
    private var controllerStatus = ControllerStatus(connected: false, glyphs: ControllerGlyphs())
    private var loadTask: Task<Void, Never>?
    private var actionTask: Task<Void, Never>?
    private var mouseGuard = MouseJitterGuard()
    private var pendingTransition: ModalTransitionDirection = .crossfade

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
        isHidden = true
        modalShell.install(in: self)

        titleLabel.font = .systemFont(ofSize: 28, weight: .semibold)
        titleLabel.textColor = Theme.nxWhite
        titleLabel.alignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        subtitleLabel.font = .systemFont(ofSize: 15, weight: .regular)
        subtitleLabel.textColor = Theme.mutedText
        subtitleLabel.alignment = .center
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false

        closeButton.onClose = { [weak self] in self?.onClose?() }

        statusLabel.font = .systemFont(ofSize: 15, weight: .medium)
        statusLabel.textColor = Theme.mutedText
        statusLabel.alignment = .center
        statusLabel.isHidden = true
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        scrollView.wantsLayer = true
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        documentView.translatesAutoresizingMaskIntoConstraints = false
        rowsStack.wantsLayer = true
        rowsStack.orientation = .vertical
        rowsStack.spacing = 8
        rowsStack.alignment = .leading
        rowsStack.translatesAutoresizingMaskIntoConstraints = false
        documentView.addSubview(rowsStack)
        scrollView.documentView = documentView

        noteDivider.wantsLayer = true
        noteDivider.layer?.backgroundColor = Theme.subtleBorder.cgColor
        noteDivider.translatesAutoresizingMaskIntoConstraints = false

        noteLabel.font = .systemFont(ofSize: 14, weight: .regular)
        noteLabel.textColor = Theme.mutedText
        noteLabel.maximumNumberOfLines = 2
        noteLabel.lineBreakMode = .byWordWrapping
        noteLabel.isSelectable = false
        noteLabel.translatesAutoresizingMaskIntoConstraints = false

        hintsStack.orientation = .horizontal
        hintsStack.spacing = 20
        hintsStack.alignment = .centerY
        hintsStack.translatesAutoresizingMaskIntoConstraints = false

        headerIconView.imageScaling = .scaleProportionallyUpOrDown
        headerIconView.wantsLayer = true
        headerIconView.layer?.cornerRadius = 8
        headerIconView.layer?.cornerCurve = .continuous
        headerIconView.layer?.masksToBounds = true
        headerIconView.isHidden = true
        headerIconView.translatesAutoresizingMaskIntoConstraints = false

        headerTitleStack.orientation = .horizontal
        headerTitleStack.spacing = 12
        headerTitleStack.alignment = .centerY
        headerTitleStack.translatesAutoresizingMaskIntoConstraints = false
        headerTitleStack.addArrangedSubview(headerIconView)
        headerTitleStack.addArrangedSubview(titleLabel)

        [headerTitleStack, subtitleLabel, closeButton, statusLabel, progressBanner, scrollView, noteDivider, noteLabel, hintsStack]
            .forEach { card.addSubview($0) }

        let cardW = card.widthAnchor.constraint(equalToConstant: 780)
        let cardMaxH = card.heightAnchor.constraint(lessThanOrEqualTo: heightAnchor, constant: -64)
        let titleTop = headerTitleStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 24)
        let iconW = headerIconView.widthAnchor.constraint(equalToConstant: 34)
        let iconH = headerIconView.heightAnchor.constraint(equalToConstant: 34)
        let closeTrail = closeButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -24)
        let scrollH = scrollView.heightAnchor.constraint(equalToConstant: 360)
        let hintsBot = hintsStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -22)
        scaledConstraints = [
            "cardW": cardW, "cardMaxH": cardMaxH, "titleTop": titleTop,
            "closeTrail": closeTrail, "scrollH": scrollH, "hintsBot": hintsBot,
            "iconW": iconW, "iconH": iconH,
        ]

        NSLayoutConstraint.activate([
            cardW, cardMaxH,
            titleTop,
            headerTitleStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            headerTitleStack.trailingAnchor.constraint(lessThanOrEqualTo: closeButton.leadingAnchor, constant: -12),
            iconW, iconH,
            closeButton.centerYAnchor.constraint(equalTo: headerTitleStack.centerYAnchor),
            closeTrail,
            subtitleLabel.topAnchor.constraint(equalTo: headerTitleStack.bottomAnchor, constant: 4),
            subtitleLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 32),
            subtitleLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -32),
            statusLabel.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 10),
            statusLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 32),
            statusLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -32),
            progressBanner.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 8),
            progressBanner.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 32),
            progressBanner.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -32),
            scrollView.topAnchor.constraint(equalTo: progressBanner.bottomAnchor, constant: 10),
            scrollView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 32),
            scrollView.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -32),
            scrollH,
            documentView.leadingAnchor.constraint(equalTo: scrollView.contentView.leadingAnchor),
            documentView.trailingAnchor.constraint(equalTo: scrollView.contentView.trailingAnchor),
            rowsStack.topAnchor.constraint(equalTo: documentView.topAnchor),
            rowsStack.leadingAnchor.constraint(equalTo: documentView.leadingAnchor),
            rowsStack.trailingAnchor.constraint(equalTo: documentView.trailingAnchor),
            rowsStack.bottomAnchor.constraint(equalTo: documentView.bottomAnchor),
            noteDivider.topAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: 14),
            noteDivider.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 32),
            noteDivider.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -32),
            noteDivider.heightAnchor.constraint(equalToConstant: 1),
            noteLabel.topAnchor.constraint(equalTo: noteDivider.bottomAnchor, constant: 10),
            noteLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 32),
            noteLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -32),
            noteLabel.heightAnchor.constraint(greaterThanOrEqualToConstant: 20),
            hintsStack.topAnchor.constraint(equalTo: noteLabel.bottomAnchor, constant: 14),
            hintsStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            hintsBot,
        ])
    }

    override func layout() {
        super.layout()
        let scale = UIScale.factor(for: bounds.size)
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale
        GameSavesModalLayout.applyScale(
            scale,
            to: .init(
                card: card, viewportWidth: bounds.width, scaledConstraints: scaledConstraints,
                titleLabel: titleLabel, subtitleLabel: subtitleLabel, statusLabel: statusLabel,
                noteLabel: noteLabel, closeButton: closeButton, progressBanner: progressBanner,
                scrollView: scrollView, noteDivider: noteDivider, rowsStack: rowsStack, hintsStack: hintsStack
            )
        )
        headerIconView.layer?.cornerRadius = round(8 * scale)
        headerTitleStack.spacing = round(12 * scale)
        updateHints()
    }

    func present(
        for game: GameEntry,
        profiles: [PlayerProfile],
        customBackupDir: String?,
        controllerStatus: ControllerStatus,
        isGameRunning: Bool
    ) {
        cameFromAllPlayers = false
        scope = .game(game, profiles)
        configureAndReveal(customBackupDir: customBackupDir, controllerStatus: controllerStatus, isGameRunning: isGameRunning)
    }

    func presentAllPlayers(
        profiles: [PlayerProfile],
        games: [GameEntry],
        customBackupDir: String?,
        controllerStatus: ControllerStatus,
        isGameRunning: Bool
    ) {
        cameFromAllPlayers = false
        scope = .allPlayers(profiles, games)
        configureAndReveal(customBackupDir: customBackupDir, controllerStatus: controllerStatus, isGameRunning: isGameRunning)
    }

    func present(
        for profile: PlayerProfile,
        games: [GameEntry],
        allProfiles: [PlayerProfile] = [],
        customBackupDir: String?,
        controllerStatus: ControllerStatus,
        isGameRunning: Bool
    ) {
        cameFromAllPlayers = false
        scope = .profile(profile, games, allProfiles.isEmpty ? [profile] : allProfiles)
        configureAndReveal(customBackupDir: customBackupDir, controllerStatus: controllerStatus, isGameRunning: isGameRunning)
    }

    private func configureAndReveal(
        customBackupDir: String?,
        controllerStatus: ControllerStatus,
        isGameRunning: Bool
    ) {
        self.customBackupDir = customBackupDir
        self.controllerStatus = controllerStatus
        self.isGameRunning = isGameRunning
        pendingSuccessBanner = nil
        isBusy = false
        progressBanner.hide()
        screen = .overview
        selectedIndex = 0
        pendingTransition = .crossfade
        mouseGuard.reset()
        clearRowsImmediate()
        modalShell.present(in: self)
        updateHints()
        reloadOverview()
    }

    func updateBackupFolder(_ path: String?) {
        customBackupDir = path
        if case .overview = screen {
            reloadOverview()
        }
    }

    func updateControllerStatus(_ status: ControllerStatus) {
        controllerStatus = status
        updateHints()
    }

    func setScrimVisible(_ visible: Bool) {
        modalShell.setScrimVisible(visible)
    }

    func dismiss() {
        loadTask?.cancel()
        actionTask?.cancel()
        isBusy = false
        progressBanner.hide()
        modalShell.dismiss(from: self)
    }

    func moveSelection(_ delta: Int) {
        guard !isBusy, !rowViews.isEmpty else { return }
        let next = selectedIndex + delta
        guard next >= 0, next < rowViews.count else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        selectedIndex = next
        SoundFX.play(.hover)
        Haptics.play(.tick)
        refreshSelection()
    }

    func confirmCurrentRow() {
        guard !isBusy, items.indices.contains(selectedIndex) else { return }
        items[selectedIndex].onActivate()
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
            if cameFromAllPlayers, case let .profile(_, games, profiles) = scope {
                cameFromAllPlayers = false
                scope = .allPlayers(profiles, games)
                selectedIndex = 0
                pendingTransition = .back
                SoundFX.play(.back)
                Haptics.play(.tick)
                reloadOverview()
                return true
            }
            return false
        case .slotActions:
            screen = .overview
            selectedIndex = 0
            pendingTransition = .back
            SoundFX.play(.back)
            Haptics.play(.tick)
            reloadOverview()
            return true
        case let .copyTarget(context, _), let .confirmRestore(context, _):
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

    private func allProfiles() -> [PlayerProfile] {
        switch scope {
        case let .allPlayers(profiles, _): profiles
        case let .game(_, profiles): profiles
        case let .profile(_, _, profiles): profiles
        case nil: []
        }
    }

    private func setHeaderIcon(_ game: GameEntry?) {
        guard let game else {
            headerIconView.image = nil
            headerIconView.isHidden = true
            return
        }
        headerIconView.image = GameSavesModalLayout.loadGameIcon(for: game)
        headerIconView.isHidden = false
    }

    private func reloadOverview() {
        loadTask?.cancel()
        guard let scope else { return }
        let backupDir = customBackupDir

        switch scope {
        case let .allPlayers(profiles, games):
            setHeaderIcon(nil)
            titleLabel.stringValue = "Save Data"
            subtitleLabel.stringValue = "Choose a player or back up all profiles."
            showLoading("Scanning player saves…")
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
                guard !Task.isCancelled, let self else { return }
                let reachable = GameSaveService.isCustomBackupFolderReachable(backupDir)
                await MainActor.run {
                    applyBannerIfNeeded(reachable: reachable)
                    let sections = SaveDataSectionBuilder.allPlayersSections(
                        entries: results,
                        onBackupAllPlayers: { [weak self] in
                            self?.runBackupAllPlayers(profiles: profiles, games: games)
                        },
                        onSelectProfile: { [weak self] profile in
                            guard let self else { return }
                            SoundFX.play(.select)
                            Haptics.play(.tick)
                            pendingSuccessBanner = nil
                            cameFromAllPlayers = true
                            self.scope = .profile(profile, games, profiles)
                            selectedIndex = 0
                            pendingTransition = .forward
                            reloadOverview()
                        }
                    )
                    applySections(sections, emptyMessage: nil)
                }
            }

        case let .game(game, profiles):
            setHeaderIcon(game)
            titleLabel.stringValue = game.title
            let platformPart = game.platformLabel.map { "  ·  \($0)" } ?? ""
            subtitleLabel.stringValue = "Save Data\(platformPart)"
            showLoading("Checking player saves…")
            loadTask = Task { [weak self] in
                let summaries = await GameSaveService.inspectSlots(
                    for: game, profiles: profiles, customBackupDir: backupDir
                )
                let reachable = GameSaveService.isCustomBackupFolderReachable(backupDir)
                guard !Task.isCancelled, let self else { return }
                let bySlot = Dictionary(uniqueKeysWithValues: profiles.map { ($0.slot, $0) })
                await MainActor.run {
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
            }

        case let .profile(profile, games, _):
            setHeaderIcon(nil)
            titleLabel.stringValue = cameFromAllPlayers ? "Save Data › \(profile.name)" : "\(profile.name)'s Save Data"
            subtitleLabel.stringValue = "Scanning games…"
            showLoading("Checking save library…")
            loadTask = Task { [weak self] in
                let lib = await GameSaveService.inspectProfileLibrary(
                    for: profile, games: games, customBackupDir: backupDir
                )
                guard !Task.isCancelled, let self else { return }
                await MainActor.run {
                    let gameNoun = lib.liveGameCount == 1 ? "game" : "games"
                    let backupNoun = lib.totalBackups == 1 ? "backup" : "backups"
                    subtitleLabel.stringValue = lib.liveGameCount > 0
                        ? "\(lib.liveGameCount) \(gameNoun) · \(GameSaveService.formattedByteCount(lib.totalBytes)) · \(lib.totalBackups) \(backupNoun)"
                        : "Linked to Player Slot \(profile.slot)"
                    applyBannerIfNeeded(reachable: lib.customBackupReachable)
                    let sections = SaveDataSectionBuilder.profileOverviewSections(
                        profile: profile,
                        library: lib,
                        onBackupAll: { [weak self] in self?.runBackupAll(profile: profile, games: games) },
                        onSelectGame: { [weak self] ctx in
                            SoundFX.play(.select)
                            Haptics.play(.tick)
                            self?.showSlotActions(ctx)
                        }
                    )
                    let emptyMsg = lib.games.isEmpty
                        ? "No saves found yet for \(profile.name) (Slot \(profile.slot)). Play a game to create save data."
                        : nil
                    applySections(sections, emptyMessage: emptyMsg)
                }
            }
        }
    }

    private func showSlotActions(_ context: SlotContext) {
        if pendingTransition == .crossfade {
            pendingTransition = .forward
        }
        loadTask?.cancel()
        let who = context.profile?.name ?? "Slot \(context.summary.slot)"
        setHeaderIcon(context.game)
        titleLabel.stringValue = context.game.title
        let platformPart = context.game.platformLabel.map { " · \($0)" } ?? ""
        subtitleLabel.stringValue = context.summary.exists
            ? "\(who)\(platformPart) · \(GameSaveService.formattedByteCount(context.summary.byteSize)) · Last saved \(GameSaveService.formattedRelativeDate(context.summary.lastModified))"
            : "\(who)\(platformPart) · No active save data"
        statusLabel.isHidden = true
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
            await MainActor.run {
                screen = .slotActions(context, entries)
                selectedIndex = 0
                let sections = SaveDataSectionBuilder.slotActionSections(
                    context: context,
                    backups: entries,
                    onBackup: { [weak self] in self?.runBackup(context) },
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
                let emptyMsg = sections.isEmpty
                    ? "No active save or backups found yet for \(who)."
                    : nil
                statusLabel.isHidden = true
                applySections(sections, emptyMessage: emptyMsg)
            }
        }
    }

    private func showConfirmRestore(_ context: SlotContext, entry: SaveBackupEntry) {
        if pendingTransition == .crossfade {
            pendingTransition = .forward
        }
        screen = .confirmRestore(context, entry)
        titleLabel.stringValue = "Confirm Restore"
        subtitleLabel.stringValue = "\(entry.displayType) from \(GameSaveService.formattedRelativeDate(entry.createdAt))"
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
        titleLabel.stringValue = "Copy to Another Player"
        subtitleLabel.stringValue = "Choose a destination for \(context.game.title)'s save."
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
            await MainActor.run {
                screen = .copyTarget(context, targets)
                selectedIndex = 0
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
    }

    private func showConfirmCopy(_ context: SlotContext, target: SlotSaveSummary) {
        if pendingTransition == .crossfade {
            pendingTransition = .forward
        }
        screen = .confirmCopy(context, target)
        let targetName = target.profileName.map { "\($0) (Slot \(target.slot))" } ?? "Slot \(target.slot)"
        titleLabel.stringValue = "Confirm Copy"
        subtitleLabel.stringValue = "Copy \(context.game.title) save to \(targetName)"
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

    private func runBackup(_ context: SlotContext) {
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

    private func runBackupAll(profile: PlayerProfile, games: [GameEntry]) {
        runBatchBackup(initialStatus: "Preparing backup for \(profile.name)…") { [backupDir = customBackupDir] progress in
            await SaveBackupActionRunner.backupProfile(
                profile, games: games, customBackupDir: backupDir, onProgress: progress
            )
        }
    }

    private func runBackupAllPlayers(profiles: [PlayerProfile], games: [GameEntry]) {
        runBatchBackup(initialStatus: "Scanning active saves across all players…") { [backupDir = customBackupDir] progress in
            await SaveBackupActionRunner.backupAllPlayers(
                profiles: profiles, games: games, customBackupDir: backupDir, onProgress: progress
            )
        }
    }

    private func runBatchBackup(
        initialStatus: String,
        work: @escaping (
            @escaping @Sendable (_ message: String, _ completed: Int, _ total: Int) -> Void
        ) async -> SaveBackupActionRunner.BatchOutcome
    ) {
        guard !isBusy else { return }
        actionTask?.cancel()
        pendingSuccessBanner = nil
        setBusy(true, indeterminate: initialStatus)
        actionTask = Task { [weak self] in
            let outcome = await work { message, completed, total in
                Task { @MainActor [weak self] in
                    guard let self, isBusy else { return }
                    progressBanner.showDeterminate(message, completed: completed, total: total)
                }
            }
            await MainActor.run {
                guard let self else { return }
                setBusy(false)
                if Task.isCancelled {
                    return
                }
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
        if blockWhenGameRunning, isGameRunning {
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
                await MainActor.run {
                    guard let self else { return }
                    setBusy(false)
                    if Task.isCancelled {
                        return
                    }
                    SoundFX.play(.success)
                    Haptics.play(.tick)
                    pendingSuccessBanner = outcome.toast
                    onToast?(outcome.toast, outcome.symbol)
                    screen = .overview
                    selectedIndex = 0
                    reloadOverview()
                }
            } catch {
                await MainActor.run {
                    guard let self else { return }
                    setBusy(false)
                    if Task.isCancelled {
                        return
                    }
                    SoundFX.play(.blocked)
                    Haptics.play(.bump)
                    showStatus(error.localizedDescription, isError: true)
                }
            }
        }
    }

    private func setBusy(_ busy: Bool, indeterminate message: String? = nil) {
        isBusy = busy
        if busy {
            statusLabel.isHidden = true
            progressBanner.showIndeterminate(message ?? "Working…")
        } else {
            progressBanner.hide()
        }
        updateHints()
    }

    private func applyBannerIfNeeded(reachable: Bool) {
        if !reachable {
            showStatus("Custom backup folder isn't reachable — check that your drive or SMB share is mounted.", isError: true)
        } else if let banner = pendingSuccessBanner {
            statusLabel.stringValue = "✓ \(banner)"
            statusLabel.textColor = NSColor.systemGreen
            statusLabel.isHidden = false
        } else {
            statusLabel.isHidden = true
        }
    }

    private func showLoading(_ text: String) {
        if let banner = pendingSuccessBanner {
            statusLabel.stringValue = "✓ \(banner)"
            statusLabel.textColor = NSColor.systemGreen
            statusLabel.isHidden = false
        } else {
            showStatus(text, isError: false)
        }
    }

    private func clearRowsImmediate() {
        items = []
        rowViews = []
        for view in rowsStack.arrangedSubviews {
            rowsStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
    }

    private func showStatus(_ text: String, isError: Bool) {
        statusLabel.stringValue = text
        statusLabel.textColor = isError ? NSColor.systemRed : Theme.mutedText
        statusLabel.isHidden = false
    }

    private func applySections(_ sections: [SaveDataSectionBuilder.Section], emptyMessage: String?) {
        let transition = pendingTransition
        pendingTransition = .crossfade
        let shouldAnimate = window != nil && !isHidden && (!rowViews.isEmpty || !sections.isEmpty)
        if shouldAnimate {
            rowsStack.layer?.animateContentTransition(direction: transition)
        }
        clearRowsImmediate()
        scrollView.contentView.setBoundsOrigin(.zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
        if let emptyMessage {
            showStatus(emptyMessage, isError: false)
        }
        for (sectionIdx, section) in sections.enumerated() {
            if sectionIdx > 0 {
                let spacer = NSView()
                spacer.translatesAutoresizingMaskIntoConstraints = false
                spacer.heightAnchor.constraint(equalToConstant: 8).isActive = true
                rowsStack.addArrangedSubview(spacer)
            }
            let header = ModalSectionHeaderLabel(section.title)
            header.updateScale(currentScale)
            rowsStack.addArrangedSubview(header)
            for item in section.items {
                let index = items.count
                items.append(item)
                let row = SaveDataRowView(
                    title: item.title, subtitle: item.subtitle, badge: item.badge,
                    artwork: item.artwork, showChevron: item.showChevron, accent: item.accent
                )
                row.updateScale(currentScale)
                row.onSelect = { [weak self] in
                    guard let self, mouseGuard.shouldAcceptHover(), selectedIndex != index else { return }
                    selectedIndex = index
                    SoundFX.play(.focus)
                    refreshSelection()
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
        selectedIndex = min(selectedIndex, max(0, rowViews.count - 1))
        refreshSelection()
        updateHints()
    }

    private func refreshSelection() {
        for (idx, row) in rowViews.enumerated() {
            row.setSelected(idx == selectedIndex)
        }
        noteLabel.stringValue = items.indices.contains(selectedIndex) ? items[selectedIndex].note : ""
        scrollSelectedRowIntoView()
    }

    private func scrollSelectedRowIntoView() {
        guard rowViews.indices.contains(selectedIndex) else { return }
        layoutSubtreeIfNeeded()
        scrollView.scrollSubviewIntoView(rowViews[selectedIndex], in: documentView, padding: 8)
    }

    private func updateHints() {
        let isOverviewRoot = if case .overview = screen, !cameFromAllPlayers {
            true
        } else {
            false
        }
        GameSavesModalLayout.populateHints(
            in: hintsStack, isBusy: isBusy, isOverviewRoot: isOverviewRoot,
            status: controllerStatus, scale: currentScale
        )
    }
}
