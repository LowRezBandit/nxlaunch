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
    var onActiveProfileChanged: ((PlayerProfile) -> Void)?
    var onProfileToast: ((_ message: String, _ symbol: String) -> Void)?
    var onProfileAvatarToast: ((_ message: String, _ profile: PlayerProfile) -> Void)?
    var onCreatedFromStartup: ((PlayerProfile) -> Void)?
    var onDeletedActiveProfile: ((_ deletedName: String) -> Void)?
    var onOpenSaves: ((PlayerProfile) -> Void)?

    private let scrimView = NSView()
    private let cardView = NSView()
    private let titleLabel = NSTextField(labelWithString: "Player Profiles")
    private let closeButton = NSButton()
    private let cardsRow = NSStackView()
    private let editorView = ProfileEditorView()
    private let pickerView = ProfilePickerView()
    private let hintBar = NSStackView()

    private weak var store: ProfileStore?
    private var controllerStatus = ControllerStatus(connected: false, glyphs: ControllerGlyphs())
    private var mode: Mode = .switcher
    private var cardTiles: [ProfileCardTileView] = []
    private var focusedIndex = 0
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

        scrimView.wantsLayer = true
        scrimView.layer?.backgroundColor = NSColor(white: 0, alpha: 0.70).cgColor
        scrimView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scrimView)

        cardView.wantsLayer = true
        cardView.layer?.backgroundColor = Theme.surface.cgColor
        cardView.layer?.cornerRadius = 24
        cardView.layer?.cornerCurve = .continuous
        cardView.layer?.borderWidth = 1
        cardView.layer?.borderColor = NSColor(white: 1.0, alpha: 0.12).cgColor
        cardView.layer?.shadowColor = NSColor.black.cgColor
        cardView.layer?.shadowOpacity = 0.65
        cardView.layer?.shadowRadius = 28
        cardView.layer?.shadowOffset = CGSize(width: 0, height: -6)
        cardView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(cardView)

        titleLabel.font = .systemFont(ofSize: 28, weight: .semibold)
        titleLabel.textColor = Theme.nxWhite
        titleLabel.alignment = .center
        titleLabel.setContentCompressionResistancePriority(.required, for: .vertical)
        titleLabel.setContentHuggingPriority(.required, for: .vertical)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(titleLabel)

        closeButton.isBordered = false
        closeButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Close")
        closeButton.symbolConfiguration = .init(pointSize: 22, weight: .medium)
        closeButton.contentTintColor = NSColor(white: 1.0, alpha: 0.45)
        closeButton.target = self
        closeButton.action = #selector(handleCloseButton)
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(closeButton)

        cardsRow.orientation = .horizontal
        cardsRow.spacing = 16
        cardsRow.alignment = .centerY
        cardsRow.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(cardsRow)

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
        cardView.addSubview(editorView)

        pickerView.isHidden = true
        pickerView.onSelectName = { [weak self] name in
            self?.handlePickerSelectName(name)
        }
        pickerView.onSelectAvatar = { [weak self] avatarId in
            self?.handlePickerSelectAvatar(avatarId)
        }
        cardView.addSubview(pickerView)

        hintBar.orientation = .horizontal
        hintBar.spacing = 20
        hintBar.alignment = .centerY
        hintBar.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(hintBar)

        let contentGuide = NSLayoutGuide()
        cardView.addLayoutGuide(contentGuide)

        NSLayoutConstraint.activate([
            scrimView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrimView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrimView.topAnchor.constraint(equalTo: topAnchor),
            scrimView.bottomAnchor.constraint(equalTo: bottomAnchor),

            cardView.centerXAnchor.constraint(equalTo: centerXAnchor),
            cardView.centerYAnchor.constraint(equalTo: centerYAnchor),
            cardView.widthAnchor.constraint(equalToConstant: 760),
            cardView.heightAnchor.constraint(equalToConstant: 600),

            titleLabel.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 28),
            titleLabel.centerXAnchor.constraint(equalTo: cardView.centerXAnchor),

            closeButton.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 22),
            closeButton.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -22),
            closeButton.widthAnchor.constraint(equalToConstant: 32),
            closeButton.heightAnchor.constraint(equalToConstant: 32),

            contentGuide.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 16),
            contentGuide.bottomAnchor.constraint(equalTo: hintBar.topAnchor, constant: -16),
            contentGuide.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 32),
            contentGuide.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -32),

            cardsRow.centerXAnchor.constraint(equalTo: contentGuide.centerXAnchor),
            cardsRow.centerYAnchor.constraint(equalTo: contentGuide.centerYAnchor),
            cardsRow.leadingAnchor.constraint(greaterThanOrEqualTo: contentGuide.leadingAnchor),
            cardsRow.trailingAnchor.constraint(lessThanOrEqualTo: contentGuide.trailingAnchor),

            editorView.centerXAnchor.constraint(equalTo: contentGuide.centerXAnchor),
            editorView.topAnchor.constraint(equalTo: contentGuide.topAnchor, constant: 12),
            editorView.bottomAnchor.constraint(lessThanOrEqualTo: contentGuide.bottomAnchor),
            editorView.leadingAnchor.constraint(greaterThanOrEqualTo: contentGuide.leadingAnchor),
            editorView.trailingAnchor.constraint(lessThanOrEqualTo: contentGuide.trailingAnchor),

            pickerView.topAnchor.constraint(equalTo: contentGuide.topAnchor),
            pickerView.bottomAnchor.constraint(equalTo: contentGuide.bottomAnchor),
            pickerView.leadingAnchor.constraint(equalTo: contentGuide.leadingAnchor),
            pickerView.trailingAnchor.constraint(equalTo: contentGuide.trailingAnchor),

            hintBar.bottomAnchor.constraint(equalTo: cardView.bottomAnchor, constant: -24),
            hintBar.centerXAnchor.constraint(equalTo: cardView.centerXAnchor),
            hintBar.leadingAnchor.constraint(greaterThanOrEqualTo: cardView.leadingAnchor, constant: 24),
            hintBar.trailingAnchor.constraint(lessThanOrEqualTo: cardView.trailingAnchor, constant: -24),
        ])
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

        isHidden = false
        alphaValue = 0
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().alphaValue = 1
        }
    }

    func presentNewProfile(store: ProfileStore, controllerStatus: ControllerStatus) {
        self.store = store
        self.controllerStatus = controllerStatus
        isGameRunning = false
        isCreatingFromStartup = true
        isEditingFromOnboarding = false
        isOpen = true
        enterEditorMode(slot: nil)

        isHidden = false
        alphaValue = 0
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().alphaValue = 1
        }
    }

    func presentEditProfile(slot: Int, store: ProfileStore, controllerStatus: ControllerStatus) {
        self.store = store
        self.controllerStatus = controllerStatus
        isGameRunning = false
        isCreatingFromStartup = false
        isEditingFromOnboarding = true
        isOpen = true
        enterEditorMode(slot: slot)

        isHidden = false
        alphaValue = 0
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().alphaValue = 1
        }
    }

    func dismiss() {
        slotDiscoveryTask?.cancel()
        slotDiscoveryTask = nil
        isOpen = false
        isCreatingFromStartup = false
        isEditingFromOnboarding = false
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            animator().alphaValue = 0
        } completionHandler: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, !isOpen else { return }
                isHidden = true
                releaseCachedImages()
            }
        }
    }

    func releaseCachedImages() {
        editorView.releaseCachedImages()
        pickerView.releaseCachedImages()
    }

    func updateControllerStatus(_ status: ControllerStatus) {
        controllerStatus = status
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
                if store.setActiveSlot(target.slot) {
                    SoundFX.play(.check)
                    Haptics.play(.tick)
                    onActiveProfileChanged?(store.activeProfile)
                    if changed {
                        onProfileAvatarToast?("Switched to \(target.name)", store.activeProfile)
                    }
                }
                onClose?()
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
        transitionContent(showing: cardsRow, hiding: [editorView, pickerView], animated: animated)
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
        editorView.configure(profile: draft, canDelete: canDelete, occupiedSlots: occupiedSlots)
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
        transitionContent(showing: editorView, hiding: [cardsRow, pickerView], animated: true)
        SoundFX.play(.open)
        Haptics.play(.tick)
        rebuildHints()
    }

    private func returnToEditor(slot: Int?, playBackFeedback: Bool) {
        mode = .editor(slot: slot)
        titleLabel.stringValue = slot == nil ? "New Profile" : "Edit Profile"
        transitionContent(showing: editorView, hiding: [cardsRow, pickerView], animated: true)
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
        transitionContent(showing: pickerView, hiding: [cardsRow, editorView], animated: true)
        SoundFX.play(.open)
        Haptics.play(.tick)
        rebuildHints()
    }

    private func enterAvatarPickerMode(selectedAvatarId: String, accent: NSColor) {
        guard case let .editor(slot) = mode else { return }
        mode = .avatarPicker(slot: slot)
        titleLabel.stringValue = "Choose Avatar"
        pickerView.configureAvatarPicker(selectedAvatarId: selectedAvatarId, accent: accent)
        transitionContent(showing: pickerView, hiding: [cardsRow, editorView], animated: true)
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

    private func transitionContent(showing: NSView, hiding: [NSView], animated: Bool) {
        for view in hiding {
            view.isHidden = true
            view.alphaValue = 1
        }
        showing.isHidden = false
        guard animated else {
            showing.alphaValue = 1
            return
        }
        showing.alphaValue = 0
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            showing.animator().alphaValue = 1
        }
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
                onClose?()
                return
            }
            onActiveProfileChanged?(created)
            onProfileAvatarToast?("Created \(created.name)", created)
        }
        SoundFX.play(.reward)
        Haptics.play(.tick)
        if isEditingFromOnboarding {
            onClose?()
            return
        }
        enterSwitcherMode()
    }

    private func handleEditorDelete() {
        guard case let .editor(slot) = mode, let slot, let store else { return }
        let deletedName = store.profile(for: slot)?.name ?? "Profile"
        let wasActive = slot == store.activeSlot
        if store.deleteProfile(slot: slot) {
            SoundFX.play(.stop)
            Haptics.play(.bump)
            if wasActive, store.profiles.count > 1 {
                onClose?()
                onDeletedActiveProfile?(deletedName)
                return
            }
            pendingFocusedSlot = store.activeSlot
            onActiveProfileChanged?(store.activeProfile)
            onProfileToast?("Deleted \(deletedName)", "trash")
            enterSwitcherMode()
        }
    }

    private func rebuildSwitcherCards() {
        for view in cardsRow.arrangedSubviews {
            cardsRow.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        cardTiles.removeAll()
        guard let store else { return }

        for (idx, profile) in store.profiles.enumerated() {
            let tile = ProfileCardTileView()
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
                items.append(HintStackBuilder.item(symbol: glyphs.a, label: "Confirm Delete", key: "Return") { [weak self] in
                    self?.editorView.requestDelete()
                })
                items.append(HintStackBuilder.item(symbol: glyphs.b, label: "Keep", key: "Esc") { [weak self] in
                    _ = self?.handleBack()
                })
            } else {
                items.append(HintStackBuilder.item(
                    symbol: glyphs.a,
                    label: editorView.primaryActionHint,
                    key: "Return"
                ) { [weak self] in
                    self?.editorView.confirm()
                })
                items.append(HintStackBuilder.item(symbol: glyphs.y, label: "Save", key: "⌘S") { [weak self] in
                    self?.editorView.quickSave()
                })
                items.append(HintStackBuilder.item(symbol: glyphs.x, label: "Shuffle", key: "R") { [weak self] in
                    self?.editorView.randomize()
                })
                if editorView.canDeleteProfile {
                    items.append(HintStackBuilder.item(symbol: glyphs.l3, label: "Delete", key: "⌫") { [weak self] in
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
            hints = [
                HintStackBuilder.item(symbol: glyphs.a, label: "Select", key: "Return") { [weak self] in
                    self?.pickerView.confirm()
                },
                HintStackBuilder.item(symbol: glyphs.lb, label: "Switch Tab", key: "Tab") { [weak self] in
                    self?.pickerView.switchTab(1)
                },
                HintStackBuilder.item(symbol: glyphs.x, label: "Shuffle", key: "R") { [weak self] in
                    self?.pickerView.shuffleInTab()
                },
                HintStackBuilder.item(symbol: glyphs.b, label: "Cancel", key: "Esc") { [weak self] in
                    _ = self?.handleBack()
                },
            ]
        }
        HintStackBuilder.populateHintStack(hintBar, hints: hints, isControllerConnected: isController)
    }

    override func mouseDown(with event: NSEvent) {
        let loc = convert(event.locationInWindow, from: nil)
        if !cardView.frame.contains(loc) {
            onClose?()
        }
    }
}
