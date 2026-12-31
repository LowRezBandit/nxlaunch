import AppKit
import QuartzCore

/// Console-style modal for switching, creating, editing, and deleting up to 4 player profiles.
final class ProfileModalView: NSView {
    private enum Mode {
        case switcher
        case editor(slot: Int?)
        case namePicker(slot: Int?)
        case avatarPicker(slot: Int?)
    }

    var onClose: (() -> Void)?
    var onCloseSilently: (() -> Void)?
    var onActiveProfileChanged: ((PlayerProfile) -> Void)?
    var onProfileToast: ((_ message: String, _ symbol: String) -> Void)?
    var onProfileAvatarToast: ((_ message: String, _ profile: PlayerProfile) -> Void)?
    var onCreatedFromStartup: ((PlayerProfile) -> Void)?
    var onDeletedActiveProfile: ((_ deletedName: String) -> Void)?
    var onOpenSaves: ((PlayerProfile) -> Void)?

    private let modalShell = ModalCardOverlayView(scrimAlpha: 0.70, dismissOnBackdropClick: true)

    private var cardView: NSView {
        modalShell.card
    }

    private let titleLabel = NSTextField(labelWithString: "Player Profiles")
    private let closeButton = ModalCloseButton(accessibilityDescription: "Close")
    private let contentContainer = NSView()
    private let cardsRow = NSStackView()
    private let editorView = ProfileEditorView()
    private let pickerView = ProfilePickerView()
    private let hintBar = NSStackView()

    private weak var store: ProfileStore?
    private var controllerStatus = ControllerStatus(connected: false, glyphs: ControllerGlyphs())
    private var mode: Mode = .switcher
    private var cardTiles: [ProfileCardTileView] = []
    private var focusedIndex = 0
    private var currentScale: CGFloat = 1.0
    private var cardWidthConstraint: NSLayoutConstraint?
    private var cardHeightConstraint: NSLayoutConstraint?
    private var titleTopConstraint: NSLayoutConstraint?
    private var closeTopConstraint: NSLayoutConstraint?
    private var closeTrailingConstraint: NSLayoutConstraint?
    private var hintBottomConstraint: NSLayoutConstraint?
    private var pendingFocusedSlot: Int?
    private var isOpen = false
    private var isGameRunning = false
    private var isCreatingFromStartup = false
    private var isEditingFromOnboarding = false
    private var gamesProvider: (() -> [GameEntry])?
    private var slotDiscoveryTask: Task<Void, Never>?

    deinit {
        slotDiscoveryTask?.cancel()
    }

    func setGamesProvider(_ provider: @escaping () -> [GameEntry]) {
        gamesProvider = provider
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        isHidden = true
        alphaValue = 0

        modalShell.onBackdropClick = { [weak self] in
            self?.onClose?()
        }
        modalShell.install(in: self)

        titleLabel.font = .systemFont(ofSize: 28, weight: .semibold)
        titleLabel.textColor = Theme.nxWhite
        titleLabel.alignment = .center
        titleLabel.setContentCompressionResistancePriority(.required, for: .vertical)
        titleLabel.setContentHuggingPriority(.required, for: .vertical)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(titleLabel)

        closeButton.onClose = { [weak self] in
            self?.handleCloseButton()
        }
        cardView.addSubview(closeButton)

        cardsRow.orientation = .horizontal
        cardsRow.spacing = 16
        cardsRow.alignment = .centerY
        contentContainer.wantsLayer = true
        contentContainer.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(contentContainer)

        cardsRow.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addSubview(cardsRow)

        editorView.isHidden = true
        editorView.onSave = { [weak self] name, avatarId, colorToken, maxAge, selectedSlot in
            self?.handleEditorSave(
                name: name,
                avatarId: avatarId,
                colorToken: colorToken,
                maxAge: maxAge,
                selectedSlot: selectedSlot
            )
        }
        editorView.onDelete = { [weak self] in
            self?.handleEditorDelete()
        }
        editorView.onOpenNamePicker = { [weak self] currentName, accent in
            self?.enterNamePickerMode(selectedName: currentName, accent: accent)
        }
        editorView.onOpenAvatarPicker = { [weak self] currentAvatarId, accent in
            self?.enterAvatarPickerMode(selectedAvatarId: currentAvatarId, accent: accent)
        }
        editorView.onStateChanged = { [weak self] in
            self?.rebuildHints()
        }
        contentContainer.addSubview(editorView)

        pickerView.isHidden = true
        pickerView.onSelectName = { [weak self] name in
            self?.handlePickerSelectName(name)
        }
        pickerView.onSelectAvatar = { [weak self] avatarId in
            self?.handlePickerSelectAvatar(avatarId)
        }
        contentContainer.addSubview(pickerView)

        hintBar.orientation = .horizontal
        hintBar.spacing = 20
        hintBar.alignment = .centerY
        hintBar.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(hintBar)

        let cardW = cardView.widthAnchor.constraint(equalToConstant: 760)
        let cardH = cardView.heightAnchor.constraint(equalToConstant: 600)
        let titleTop = titleLabel.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 28)
        let closeTop = closeButton.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 22)
        let closeTrail = closeButton.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -22)
        let hintBot = hintBar.bottomAnchor.constraint(equalTo: cardView.bottomAnchor, constant: -24)
        cardWidthConstraint = cardW
        cardHeightConstraint = cardH
        titleTopConstraint = titleTop
        closeTopConstraint = closeTop
        closeTrailingConstraint = closeTrail
        hintBottomConstraint = hintBot

        NSLayoutConstraint.activate([
            cardW,
            cardH,

            titleTop,
            titleLabel.centerXAnchor.constraint(equalTo: cardView.centerXAnchor),

            closeTop,
            closeTrail,

            contentContainer.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 16),
            contentContainer.bottomAnchor.constraint(equalTo: hintBar.topAnchor, constant: -16),
            contentContainer.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 32),
            contentContainer.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -32),

            cardsRow.centerXAnchor.constraint(equalTo: contentContainer.centerXAnchor),
            cardsRow.centerYAnchor.constraint(equalTo: contentContainer.centerYAnchor),
            cardsRow.leadingAnchor.constraint(greaterThanOrEqualTo: contentContainer.leadingAnchor),
            cardsRow.trailingAnchor.constraint(lessThanOrEqualTo: contentContainer.trailingAnchor),

            editorView.centerXAnchor.constraint(equalTo: contentContainer.centerXAnchor),
            editorView.topAnchor.constraint(equalTo: contentContainer.topAnchor, constant: 12),
            editorView.bottomAnchor.constraint(lessThanOrEqualTo: contentContainer.bottomAnchor),
            editorView.leadingAnchor.constraint(greaterThanOrEqualTo: contentContainer.leadingAnchor),
            editorView.trailingAnchor.constraint(lessThanOrEqualTo: contentContainer.trailingAnchor),

            pickerView.topAnchor.constraint(equalTo: contentContainer.topAnchor),
            pickerView.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor),
            pickerView.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
            pickerView.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),

            hintBot,
            hintBar.centerXAnchor.constraint(equalTo: cardView.centerXAnchor),
            hintBar.leadingAnchor.constraint(greaterThanOrEqualTo: cardView.leadingAnchor, constant: 24),
            hintBar.trailingAnchor.constraint(lessThanOrEqualTo: cardView.trailingAnchor, constant: -24),
        ])
    }

    override func layout() {
        super.layout()
        let scale = UIScale.factor(for: bounds.size)
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale

        let targetW = round(760 * scale)
        let targetH = round(600 * scale)
        cardWidthConstraint?.constant = bounds.width > 0 ? min(targetW, bounds.width - 64) : targetW
        cardHeightConstraint?.constant = bounds.height > 0 ? min(targetH, bounds.height - 64) : targetH
        titleLabel.font = .systemFont(ofSize: round(28 * scale), weight: .semibold)
        titleTopConstraint?.constant = round(28 * scale)
        closeButton.updateScale(scale)
        closeTopConstraint?.constant = round(22 * scale)
        closeTrailingConstraint?.constant = -round(22 * scale)
        cardsRow.spacing = round(16 * scale)
        hintBar.spacing = round(20 * scale)
        hintBottomConstraint?.constant = -round(24 * scale)
        for tile in cardTiles {
            tile.updateScale(scale)
        }
        editorView.updateScale(scale)
        pickerView.updateScale(scale)
        rebuildHints()
    }

    @objc private func handleCloseButton() {
        onClose?()
    }

    func present(store: ProfileStore, controllerStatus: ControllerStatus, isGameRunning: Bool = false) {
        self.store = store
        self.controllerStatus = controllerStatus
        self.isGameRunning = isGameRunning
        isCreatingFromStartup = false
        isEditingFromOnboarding = false
        isOpen = true
        enterSwitcherMode(animated: false)
        modalShell.present(in: self)
    }

    func presentNewProfile(store: ProfileStore, controllerStatus: ControllerStatus) {
        self.store = store
        self.controllerStatus = controllerStatus
        isGameRunning = false
        isCreatingFromStartup = true
        isEditingFromOnboarding = false
        isOpen = true
        enterEditorMode(slot: nil)
        modalShell.present(in: self)
    }

    func presentEditProfile(slot: Int, store: ProfileStore, controllerStatus: ControllerStatus) {
        self.store = store
        self.controllerStatus = controllerStatus
        isGameRunning = false
        isCreatingFromStartup = false
        isEditingFromOnboarding = true
        isOpen = true
        enterEditorMode(slot: slot)
        modalShell.present(in: self)
    }

    func setSuspendedForChildModal(_ suspended: Bool) {
        modalShell.setCardSuspended(suspended)
    }

    func dismiss() {
        slotDiscoveryTask?.cancel()
        slotDiscoveryTask = nil
        isOpen = false
        isCreatingFromStartup = false
        isEditingFromOnboarding = false
        modalShell.dismiss(from: self) { [weak self] in
            guard let self, !isOpen else { return }
            releaseCachedImages()
        }
    }

    func releaseCachedImages() {
        editorView.releaseCachedImages()
        pickerView.releaseCachedImages()
    }

    func updateControllerStatus(_ status: ControllerStatus) {
        controllerStatus = status
        pickerView.updateControllerStatus(status)
        rebuildHints()
    }

    func moveSelection(_ dir: NavDirection) {
        switch mode {
        case .switcher:
            guard !cardTiles.isEmpty else { return }
            guard dir == .left || dir == .right else {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
                return
            }
            let delta = dir == .right ? 1 : -1
            focusedIndex = (focusedIndex + delta + cardTiles.count) % cardTiles.count
            SoundFX.play(.hover)
            Haptics.play(.tick)
            updateSwitcherFocus()
        case .editor:
            editorView.navigate(dir)
        case .namePicker, .avatarPicker:
            pickerView.navigate(dir)
        }
    }

    func switchTab(_ delta: Int) {
        switch mode {
        case .namePicker, .avatarPicker:
            pickerView.switchTab(delta)
        case .switcher, .editor:
            break
        }
    }

    func confirmCurrent() {
        switch mode {
        case .switcher:
            guard let store else { return }
            if focusedIndex < store.profiles.count {
                let target = store.profiles[focusedIndex]
                let changed = target.slot != store.activeSlot
                if store.setActiveSlot(target.slot), changed {
                    SoundFX.play(.info)
                    Haptics.play(.tick)
                    onActiveProfileChanged?(store.activeProfile)
                    onProfileAvatarToast?("Switched to \(target.name)", store.activeProfile)
                    closeSilently()
                } else {
                    onClose?()
                }
            } else if store.canAddProfile {
                enterEditorMode(slot: nil)
            }
        case .editor:
            editorView.confirm()
        case .namePicker, .avatarPicker:
            pickerView.confirm()
        }
    }

    func triggerSecondaryAction() {
        switch mode {
        case .switcher:
            triggerEditSelected()
        case .editor:
            editorView.randomize()
        case .namePicker, .avatarPicker:
            pickerView.shuffleInTab()
        }
    }

    func triggerEditSelected() {
        guard case .switcher = mode, let store, focusedIndex < store.profiles.count else { return }
        enterEditorMode(slot: store.profiles[focusedIndex].slot)
    }

    func triggerShuffle() {
        switch mode {
        case .editor:
            editorView.randomize()
        case .namePicker, .avatarPicker:
            pickerView.shuffleInTab()
        case .switcher:
            break
        }
    }

    func triggerQuickSave() {
        guard case .editor = mode else { return }
        editorView.quickSave()
    }

    func triggerDelete() {
        guard case .editor = mode else { return }
        editorView.requestDelete()
    }

    /// Returns `true` if back stepped up a level or cancelled delete confirmation.
    func handleBack() -> Bool {
        switch mode {
        case let .namePicker(slot), let .avatarPicker(slot):
            pickerView.releaseCachedImages()
            returnToEditor(slot: slot, playBackFeedback: true)
            return true
        case .editor:
            if editorView.cancelDeleteConfirmation() {
                return true
            }
            if isCreatingFromStartup || isEditingFromOnboarding {
                return false
            }
            SoundFX.play(.back)
            Haptics.play(.tick)
            enterSwitcherMode()
            return true
        case .switcher:
            return false
        }
    }

    private func enterSwitcherMode(animated: Bool = true) {
        mode = .switcher
        titleLabel.stringValue = "Player Profiles"
        pickerView.releaseCachedImages()
        rebuildSwitcherCards()
        transitionContent(showing: cardsRow, hiding: [editorView, pickerView], direction: .back, animated: animated)
        rebuildHints()
    }

    private func enterEditorMode(slot: Int?) {
        guard let store else { return }
        let draft: PlayerProfile
        let canDelete: Bool
        if let slot, let existing = store.profile(for: slot) {
            draft = existing
            canDelete = store.profiles.count > 1
            titleLabel.stringValue = "Edit Profile"
        } else {
            draft = store.suggestedNewProfile()
            canDelete = false
            titleLabel.stringValue = "New Profile"
        }
        mode = .editor(slot: slot)
        let occupiedSlots = Set(store.profiles.map(\.slot)).subtracting(slot.map { [$0] } ?? [])
        editorView.configure(
            profile: draft,
            canDelete: canDelete,
            occupiedSlots: occupiedSlots,
            originalSlot: slot
        )
        slotDiscoveryTask?.cancel()
        if let games = gamesProvider?(), !games.isEmpty {
            slotDiscoveryTask = Task { [weak self] in
                let discovered = await GameOptionsLoader.discoverAccountSlots(for: games)
                guard !Task.isCancelled, let self else { return }
                await MainActor.run {
                    self.editorView.updateDiscoveredSlots(discovered)
                }
            }
        }
        transitionContent(showing: editorView, hiding: [cardsRow, pickerView], direction: .forward, animated: true)
        SoundFX.play(.open)
        Haptics.play(.tick)
        rebuildHints()
    }

    private func returnToEditor(slot: Int?, playBackFeedback: Bool) {
        mode = .editor(slot: slot)
        titleLabel.stringValue = slot == nil ? "New Profile" : "Edit Profile"
        transitionContent(showing: editorView, hiding: [cardsRow, pickerView], direction: .back, animated: true)
        if playBackFeedback {
            SoundFX.play(.back)
            Haptics.play(.tick)
        }
        rebuildHints()
    }

    private func enterNamePickerMode(selectedName: String, accent: NSColor) {
        guard case let .editor(slot) = mode else { return }
        mode = .namePicker(slot: slot)
        titleLabel.stringValue = "Choose Name"
        pickerView.configureNamePicker(selectedName: selectedName, accent: accent)
        transitionContent(showing: pickerView, hiding: [cardsRow, editorView], direction: .forward, animated: true)
        SoundFX.play(.open)
        Haptics.play(.tick)
        rebuildHints()
    }

    private func enterAvatarPickerMode(selectedAvatarId: String, accent: NSColor) {
        guard case let .editor(slot) = mode else { return }
        mode = .avatarPicker(slot: slot)
        titleLabel.stringValue = "Choose Avatar"
        pickerView.configureAvatarPicker(selectedAvatarId: selectedAvatarId, accent: accent)
        transitionContent(showing: pickerView, hiding: [cardsRow, editorView], direction: .forward, animated: true)
        SoundFX.play(.open)
        Haptics.play(.tick)
        rebuildHints()
    }

    private func handlePickerSelectName(_ name: String) {
        guard case let .namePicker(slot) = mode else { return }
        SoundFX.play(.check)
        Haptics.play(.tick)
        editorView.setDraftName(name)
        returnToEditor(slot: slot, playBackFeedback: false)
    }

    private func handlePickerSelectAvatar(_ avatarId: String) {
        guard case let .avatarPicker(slot) = mode else { return }
        SoundFX.play(.check)
        Haptics.play(.tick)
        pickerView.releaseCachedImages()
        editorView.setDraftAvatar(avatarId)
        returnToEditor(slot: slot, playBackFeedback: false)
    }

    private func transitionContent(
        showing: NSView,
        hiding: [NSView],
        direction: ModalTransitionDirection,
        animated: Bool
    ) {
        let shouldAnimate = animated && window != nil && !isHidden
        if shouldAnimate {
            contentContainer.layer?.animateContentTransition(direction: direction)
        }
        for view in hiding {
            view.isHidden = true
            view.alphaValue = 1
        }
        showing.isHidden = false
        showing.alphaValue = 1
    }

    private func handleEditorSave(
        name: String,
        avatarId: String,
        colorToken: String,
        maxAge: Int?,
        selectedSlot: Int
    ) {
        guard let store else { return }
        if case let .editor(slot) = mode, let slot {
            guard store.updateProfile(
                slot: slot,
                newSlot: selectedSlot,
                name: name,
                avatarId: avatarId,
                colorToken: colorToken,
                maxAge: maxAge
            ) else {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
                return
            }
            pendingFocusedSlot = selectedSlot
            if store.activeSlot == selectedSlot {
                onActiveProfileChanged?(store.activeProfile)
            }
            if let updated = store.profile(for: selectedSlot) {
                onProfileAvatarToast?("Saved \(name)", updated)
            } else {
                onProfileToast?("Saved \(name)", "person.crop.circle.fill")
            }
        } else if let created = store.addProfile(
            name: name,
            avatarId: avatarId,
            colorToken: colorToken,
            maxAge: maxAge,
            slot: selectedSlot
        ) {
            store.setActiveSlot(created.slot)
            pendingFocusedSlot = created.slot
            if isCreatingFromStartup {
                SoundFX.play(.reward)
                Haptics.play(.tick)
                onCreatedFromStartup?(created)
                closeSilently()
                return
            }
            onActiveProfileChanged?(created)
            onProfileAvatarToast?("Created \(created.name)", created)
        }
        SoundFX.play(.reward)
        Haptics.play(.tick)
        if isEditingFromOnboarding {
            closeSilently()
            return
        }
        enterSwitcherMode()
    }

    private func handleEditorDelete() {
        guard case let .editor(slot) = mode, let slot, let store else { return }
        let deletedName = store.profile(for: slot)?.name ?? "Profile"
        let wasActive = slot == store.activeSlot
        if store.deleteProfile(slot: slot) {
            SoundFX.play(.info)
            Haptics.play(.bump)
            if wasActive, store.profiles.count > 1 {
                closeSilently()
                onDeletedActiveProfile?(deletedName)
                return
            }
            pendingFocusedSlot = store.activeSlot
            onActiveProfileChanged?(store.activeProfile)
            onProfileToast?("Deleted \(deletedName)", "trash")
            enterSwitcherMode()
        }
    }

    private func closeSilently() {
        if let onCloseSilently {
            onCloseSilently()
        } else {
            onClose?()
        }
    }

    private func rebuildSwitcherCards() {
        cardsRow.removeAllArrangedSubviews()
        cardTiles.removeAll()
        guard let store else { return }

        for (idx, profile) in store.profiles.enumerated() {
            let tile = ProfileCardTileView()
            tile.updateScale(currentScale)
            tile.configure(
                profile: profile,
                isActive: profile.slot == store.activeSlot,
                isGameRunning: isGameRunning
            )
            tile.onClick = { [weak self] in
                guard let self else { return }
                focusedIndex = idx
                confirmCurrent()
            }
            cardTiles.append(tile)
            cardsRow.addArrangedSubview(tile)
        }

        if store.canAddProfile {
            let addIdx = cardTiles.count
            let addTile = ProfileCardTileView()
            addTile.updateScale(currentScale)
            addTile.configureAsAdd()
            addTile.onClick = { [weak self] in
                guard let self else { return }
                focusedIndex = addIdx
                enterEditorMode(slot: nil)
            }
            cardTiles.append(addTile)
            cardsRow.addArrangedSubview(addTile)
        }

        let focusSlot = pendingFocusedSlot ?? store.activeSlot
        pendingFocusedSlot = nil
        focusedIndex = store.profiles.firstIndex { $0.slot == focusSlot } ?? 0
        updateSwitcherFocus()
    }

    private func updateSwitcherFocus() {
        for (idx, tile) in cardTiles.enumerated() {
            tile.setFocused(idx == focusedIndex)
        }
        rebuildHints()
    }

    private func rebuildHints() {
        let glyphs = controllerStatus.glyphs
        let isController = controllerStatus.connected

        let hints: [(symbol: String, controllerText: String, keyboardText: String, action: (() -> Void)?)]
        switch mode {
        case .switcher:
            var items = [
                HintStackBuilder.item(symbol: glyphs.a, label: "Select", key: "Return") { [weak self] in
                    self?.confirmCurrent()
                },
            ]
            if let store, focusedIndex < store.profiles.count {
                items.append(HintStackBuilder.item(symbol: glyphs.x, label: "Edit", key: "E") { [weak self] in
                    self?.triggerEditSelected()
                })
            }
            items.append(HintStackBuilder.item(symbol: glyphs.b, label: "Close", key: "Esc") { [weak self] in
                self?.onClose?()
            })
            hints = items
        case .editor:
            var items: [(symbol: String, controllerText: String, keyboardText: String, action: (() -> Void)?)] = []
            if editorView.isConfirmingDelete {
                items.append(HintStackBuilder.item(symbol: glyphs.a, label: "Delete", key: "Return") { [weak self] in
                    self?.editorView.requestDelete()
                })
                items.append(HintStackBuilder.item(symbol: glyphs.b, label: "Keep", key: "Esc") { [weak self] in
                    _ = self?.handleBack()
                })
            } else {
                items.append(HintStackBuilder.item(
                    symbol: glyphs.a,
                    label: "Select",
                    key: "Return"
                ) { [weak self] in
                    self?.editorView.confirm()
                })
                items.append(HintStackBuilder.item(
                    symbol: glyphs.y,
                    label: "Save",
                    key: "S"
                ) { [weak self] in
                    self?.editorView.quickSave()
                })
                items.append(HintStackBuilder.item(
                    symbol: glyphs.x,
                    label: "Shuffle",
                    key: "R"
                ) { [weak self] in
                    self?.editorView.randomize()
                })
                if editorView.canDeleteProfile {
                    items.append(HintStackBuilder.item(
                        symbol: "trash",
                        label: "Delete",
                        key: "⌫"
                    ) { [weak self] in
                        self?.editorView.requestDelete()
                    })
                }
                items.append(HintStackBuilder.item(symbol: glyphs.b, label: "Cancel", key: "Esc") { [weak self] in
                    if self?.handleBack() == false {
                        self?.onClose?()
                    }
                })
            }
            hints = items
        case .namePicker, .avatarPicker:
            pickerView.updateControllerStatus(controllerStatus)
            hints = [
                HintStackBuilder.item(symbol: glyphs.a, label: "Select", key: "Return") { [weak self] in
                    self?.pickerView.confirm()
                },
                HintStackBuilder.item(symbol: glyphs.x, label: "Shuffle", key: "R") { [weak self] in
                    self?.pickerView.shuffleInTab()
                },
                HintStackBuilder.item(symbol: glyphs.b, label: "Back", key: "Esc") { [weak self] in
                    _ = self?.handleBack()
                },
            ]
        }
        HintStackBuilder.populateHintStack(
            hintBar,
            hints: hints,
            isControllerConnected: isController,
            fontSize: HintStackBuilder.defaultFontSize(scale: currentScale),
            glyphSize: HintStackBuilder.defaultGlyphSize(scale: currentScale)
        )
    }
}
