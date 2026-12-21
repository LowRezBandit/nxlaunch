import AppKit
import QuartzCore

/// Console-style modal for switching, creating, editing, and deleting up to 4 player profiles.
final class ProfileModalView: NSView {
    private enum Mode {
        case switcher
        case editor(slot: Int?)
    }

    var onClose: (() -> Void)?
    var onActiveProfileChanged: ((PlayerProfile) -> Void)?

    private let scrimView = NSView()
    private let cardView = NSView()
    private let titleLabel = NSTextField(labelWithString: "Player Profiles")
    private let closeButton = NSButton()
    private let cardsRow = NSStackView()
    private let editorView = ProfileEditorView()
    private let hintBar = NSStackView()

    private weak var store: ProfileStore?
    private var controllerStatus = ControllerStatus(connected: false, glyphs: ControllerGlyphs())
    private var mode: Mode = .switcher
    private var cardTiles: [ProfileCardTileView] = []
    private var focusedIndex = 0
    private var isOpen = false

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
        editorView.onSave = { [weak self] name, avatarId, colorToken in
            self?.handleEditorSave(name: name, avatarId: avatarId, colorToken: colorToken)
        }
        editorView.onCancel = { [weak self] in
            self?.enterSwitcherMode()
        }
        editorView.onDelete = { [weak self] in
            self?.handleEditorDelete()
        }
        cardView.addSubview(editorView)

        hintBar.orientation = .horizontal
        hintBar.spacing = 24
        hintBar.alignment = .centerY
        hintBar.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(hintBar)

        NSLayoutConstraint.activate([
            scrimView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrimView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrimView.topAnchor.constraint(equalTo: topAnchor),
            scrimView.bottomAnchor.constraint(equalTo: bottomAnchor),

            cardView.centerXAnchor.constraint(equalTo: centerXAnchor),
            cardView.centerYAnchor.constraint(equalTo: centerYAnchor),
            cardView.widthAnchor.constraint(greaterThanOrEqualToConstant: 560),
            cardView.widthAnchor.constraint(lessThanOrEqualToConstant: 780),

            titleLabel.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 28),
            titleLabel.centerXAnchor.constraint(equalTo: cardView.centerXAnchor),

            closeButton.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 22),
            closeButton.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -22),
            closeButton.widthAnchor.constraint(equalToConstant: 32),
            closeButton.heightAnchor.constraint(equalToConstant: 32),

            cardsRow.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 28),
            cardsRow.centerXAnchor.constraint(equalTo: cardView.centerXAnchor),
            cardsRow.leadingAnchor.constraint(greaterThanOrEqualTo: cardView.leadingAnchor, constant: 32),
            cardsRow.trailingAnchor.constraint(lessThanOrEqualTo: cardView.trailingAnchor, constant: -32),
            cardsRow.bottomAnchor.constraint(lessThanOrEqualTo: hintBar.topAnchor, constant: -26),

            editorView.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 18),
            editorView.centerXAnchor.constraint(equalTo: cardView.centerXAnchor),
            editorView.leadingAnchor.constraint(greaterThanOrEqualTo: cardView.leadingAnchor, constant: 32),
            editorView.trailingAnchor.constraint(lessThanOrEqualTo: cardView.trailingAnchor, constant: -32),
            editorView.bottomAnchor.constraint(equalTo: hintBar.topAnchor, constant: -22),

            hintBar.bottomAnchor.constraint(equalTo: cardView.bottomAnchor, constant: -24),
            hintBar.centerXAnchor.constraint(equalTo: cardView.centerXAnchor),
        ])
    }

    @objc private func handleCloseButton() {
        onClose?()
    }

    func present(store: ProfileStore, controllerStatus: ControllerStatus) {
        self.store = store
        self.controllerStatus = controllerStatus
        isOpen = true
        enterSwitcherMode()

        isHidden = false
        alphaValue = 0
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().alphaValue = 1
        }
    }

    func dismiss() {
        isOpen = false
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            animator().alphaValue = 0
        } completionHandler: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, !self.isOpen else { return }
                self.isHidden = true
            }
        }
    }

    func updateControllerStatus(_ status: ControllerStatus) {
        controllerStatus = status
        rebuildHints()
    }

    func moveSelection(_ dir: NavDirection) {
        switch mode {
        case .switcher:
            guard dir == .left || dir == .right, !cardTiles.isEmpty else { return }
            let delta = dir == .right ? 1 : -1
            focusedIndex = (focusedIndex + delta + cardTiles.count) % cardTiles.count
            SoundFX.play(.hover)
            Haptics.play(.tick)
            updateSwitcherFocus()
        case .editor:
            editorView.navigate(dir)
        }
    }

    func confirmCurrent() {
        switch mode {
        case .switcher:
            guard let store else { return }
            if focusedIndex < store.profiles.count {
                let target = store.profiles[focusedIndex]
                if store.setActiveSlot(target.slot) {
                    SoundFX.play(.check)
                    Haptics.play(.tick)
                    onActiveProfileChanged?(store.activeProfile)
                }
                onClose?()
            } else if store.canAddProfile {
                enterEditorMode(slot: nil)
            }
        case .editor:
            editorView.confirm()
        }
    }

    func triggerEditSelected() {
        guard case .switcher = mode, let store, focusedIndex < store.profiles.count else { return }
        enterEditorMode(slot: store.profiles[focusedIndex].slot)
    }

    /// Returns `true` if the back action navigated out of the editor into the switcher.
    func handleBack() -> Bool {
        if case .editor = mode {
            SoundFX.play(.back)
            Haptics.play(.tick)
            enterSwitcherMode()
            return true
        }
        return false
    }

    private func enterSwitcherMode() {
        mode = .switcher
        titleLabel.stringValue = "Player Profiles"
        editorView.isHidden = true
        cardsRow.isHidden = false
        rebuildSwitcherCards()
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
        cardsRow.isHidden = true
        editorView.isHidden = false
        editorView.configure(profile: draft, canDelete: canDelete)
        SoundFX.play(.open)
        Haptics.play(.tick)
        rebuildHints()
    }

    private func handleEditorSave(name: String, avatarId: String, colorToken: String) {
        guard let store else { return }
        if case let .editor(slot) = mode, let slot {
            store.updateProfile(slot: slot, name: name, avatarId: avatarId, colorToken: colorToken)
            if store.activeSlot == slot {
                onActiveProfileChanged?(store.activeProfile)
            }
        } else if let created = store.addProfile(name: name, avatarId: avatarId, colorToken: colorToken) {
            store.setActiveSlot(created.slot)
            onActiveProfileChanged?(created)
        }
        SoundFX.play(.reward)
        Haptics.play(.tick)
        enterSwitcherMode()
    }

    private func handleEditorDelete() {
        guard case let .editor(slot) = mode, let slot, let store else { return }
        if store.deleteProfile(slot: slot) {
            SoundFX.play(.stop)
            Haptics.play(.bump)
            onActiveProfileChanged?(store.activeProfile)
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
            tile.configure(profile: profile, isActive: profile.slot == store.activeSlot)
            tile.onClick = { [weak self] in
                guard let self else { return }
                self.focusedIndex = idx
                self.confirmCurrent()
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
                self.focusedIndex = addIdx
                self.enterEditorMode(slot: nil)
            }
            cardTiles.append(addTile)
            cardsRow.addArrangedSubview(addTile)
        }

        focusedIndex = store.profiles.firstIndex { $0.slot == store.activeSlot } ?? 0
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
                HintStackBuilder.item(symbol: glyphs.a, label: "Select", key: "Enter") { [weak self] in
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
            hints = [
                HintStackBuilder.item(symbol: glyphs.a, label: "Save", key: "Enter") { [weak self] in
                    self?.editorView.confirm()
                },
                HintStackBuilder.item(symbol: glyphs.b, label: "Back", key: "Esc") { [weak self] in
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
