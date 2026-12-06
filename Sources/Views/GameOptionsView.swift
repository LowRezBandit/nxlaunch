import AppKit
import QuartzCore

private final class FlippedDocumentView: NSView {
    override var isFlipped: Bool {
        true
    }
}

/// Controller-navigable modal overlay for per-game launch settings (`launcher.json` + `env.txt`).
final class GameOptionsView: NSView {
    private enum NavItem {
        case setting(GameSetting)
        case advancedToggle
        case envEntry(EnvOverrideEntry)
        case revealURL(URL)
    }

    var onPlay: ((GameEntry) -> Void)?
    var onClose: (() -> Void)?
    var onRevealInFinder: ((URL) -> Void)?

    private let card = NSView()
    private let iconContainer = NSView()
    private let iconView = NSImageView()
    private let eyebrowLabel = NSTextField(labelWithString: "GAME OPTIONS")
    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let playButton = OptionActionPill(title: "Play", symbolName: "play.fill")
    private let closeButton = NSButton()
    private let headerDivider = NSView()

    private let scrollView = NSScrollView()
    private let documentView = FlippedDocumentView()
    private let rowsStack = NSStackView()

    private let noteDivider = NSView()
    private let noteLabel = NSTextField(wrappingLabelWithString: "")
    private let hintsStack = NSStackView()

    private var store: GameOptionsStore?
    private var navItems: [NavItem] = []
    private var rowViewsByNavIndex: [Int: OptionRowView] = [:]
    private var selectedIndex = 0
    private var isAdvancedExpanded = false
    private var isControllerConnected = false
    private var currentGlyphs = ControllerGlyphs()
    private var lastMouseLocation: NSPoint?
    private var loadToken = UUID()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = NSColor(white: 0, alpha: 0.70).cgColor
        isHidden = true

        card.wantsLayer = true
        card.layer?.backgroundColor = Theme.surface.cgColor
        card.layer?.cornerRadius = 24
        card.layer?.cornerCurve = .continuous
        card.layer?.borderWidth = 1
        card.layer?.borderColor = NSColor(white: 1.0, alpha: 0.12).cgColor
        card.translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)

        iconContainer.wantsLayer = true
        iconContainer.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.06).cgColor
        iconContainer.layer?.cornerRadius = 18
        iconContainer.layer?.cornerCurve = .continuous
        iconContainer.layer?.borderWidth = 1.5
        iconContainer.layer?.borderColor = Theme.subtleBorder.cgColor
        iconContainer.translatesAutoresizingMaskIntoConstraints = false

        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.wantsLayer = true
        iconView.layer?.cornerRadius = 16
        iconView.layer?.cornerCurve = .continuous
        iconView.layer?.masksToBounds = true
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconContainer.addSubview(iconView)

        eyebrowLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        eyebrowLabel.textColor = Theme.mutedText
        eyebrowLabel.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = .systemFont(ofSize: 23, weight: .bold)
        titleLabel.textColor = Theme.nxWhite
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        subtitleLabel.font = .systemFont(ofSize: 14, weight: .medium)
        subtitleLabel.textColor = Theme.mutedText
        subtitleLabel.lineBreakMode = .byTruncatingMiddle
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false

        playButton.onActivate = { [weak self] in
            self?.triggerPlay()
        }

        closeButton.bezelStyle = .regularSquare
        closeButton.isBordered = false
        closeButton.title = ""
        closeButton.image = NSImage(
            systemSymbolName: "xmark.circle.fill",
            accessibilityDescription: "Close Game Options"
        )
        closeButton.contentTintColor = NSColor(white: 1.0, alpha: 0.45)
        closeButton.symbolConfiguration = .init(pointSize: 20, weight: .medium)
        closeButton.target = self
        closeButton.action = #selector(handleCloseButton)
        closeButton.translatesAutoresizingMaskIntoConstraints = false

        headerDivider.wantsLayer = true
        headerDivider.layer?.backgroundColor = Theme.subtleBorder.cgColor
        headerDivider.translatesAutoresizingMaskIntoConstraints = false

        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = false
        scrollView.borderType = .noBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        documentView.translatesAutoresizingMaskIntoConstraints = false
        rowsStack.orientation = .vertical
        rowsStack.spacing = 8
        rowsStack.alignment = .leading
        rowsStack.translatesAutoresizingMaskIntoConstraints = false
        documentView.addSubview(rowsStack)
        scrollView.documentView = documentView

        noteDivider.wantsLayer = true
        noteDivider.layer?.backgroundColor = Theme.subtleBorder.cgColor
        noteDivider.translatesAutoresizingMaskIntoConstraints = false

        noteLabel.font = .systemFont(ofSize: 15, weight: .regular)
        noteLabel.textColor = Theme.mutedText
        noteLabel.maximumNumberOfLines = 0
        noteLabel.lineBreakMode = .byWordWrapping
        noteLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        noteLabel.translatesAutoresizingMaskIntoConstraints = false

        hintsStack.orientation = .horizontal
        hintsStack.spacing = 24
        hintsStack.alignment = .centerY
        hintsStack.translatesAutoresizingMaskIntoConstraints = false

        card.addSubview(iconContainer)
        card.addSubview(eyebrowLabel)
        card.addSubview(titleLabel)
        card.addSubview(subtitleLabel)
        card.addSubview(playButton)
        card.addSubview(closeButton)
        card.addSubview(headerDivider)
        card.addSubview(scrollView)
        card.addSubview(noteDivider)
        card.addSubview(noteLabel)
        card.addSubview(hintsStack)

        let maxCardWidth = card.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -64)
        let preferredWidth = card.widthAnchor.constraint(equalToConstant: 820)
        preferredWidth.priority = .defaultHigh
        let maxCardHeight = card.heightAnchor.constraint(lessThanOrEqualTo: heightAnchor, constant: -64)
        let preferredHeight = card.heightAnchor.constraint(equalToConstant: 760)
        preferredHeight.priority = .defaultHigh

        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.centerYAnchor.constraint(equalTo: centerYAnchor),
            maxCardWidth,
            preferredWidth,
            maxCardHeight,
            preferredHeight,

            iconContainer.topAnchor.constraint(equalTo: card.topAnchor, constant: 28),
            iconContainer.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 36),
            iconContainer.widthAnchor.constraint(equalToConstant: 72),
            iconContainer.heightAnchor.constraint(equalToConstant: 72),

            iconView.topAnchor.constraint(equalTo: iconContainer.topAnchor, constant: 2),
            iconView.bottomAnchor.constraint(equalTo: iconContainer.bottomAnchor, constant: -2),
            iconView.leadingAnchor.constraint(equalTo: iconContainer.leadingAnchor, constant: 2),
            iconView.trailingAnchor.constraint(equalTo: iconContainer.trailingAnchor, constant: -2),

            eyebrowLabel.topAnchor.constraint(equalTo: iconContainer.topAnchor, constant: 1),
            eyebrowLabel.leadingAnchor.constraint(equalTo: iconContainer.trailingAnchor, constant: 18),
            eyebrowLabel.trailingAnchor.constraint(lessThanOrEqualTo: playButton.leadingAnchor, constant: -16),

            titleLabel.topAnchor.constraint(equalTo: eyebrowLabel.bottomAnchor, constant: 3),
            titleLabel.leadingAnchor.constraint(equalTo: eyebrowLabel.leadingAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: playButton.leadingAnchor, constant: -16),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: playButton.leadingAnchor, constant: -16),

            closeButton.topAnchor.constraint(equalTo: card.topAnchor, constant: 20),
            closeButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20),
            closeButton.widthAnchor.constraint(equalToConstant: 28),
            closeButton.heightAnchor.constraint(equalToConstant: 28),

            playButton.centerYAnchor.constraint(equalTo: iconContainer.centerYAnchor),
            playButton.trailingAnchor.constraint(equalTo: closeButton.leadingAnchor, constant: -14),

            headerDivider.topAnchor.constraint(equalTo: iconContainer.bottomAnchor, constant: 22),
            headerDivider.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 36),
            headerDivider.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -36),
            headerDivider.heightAnchor.constraint(equalToConstant: 1),

            scrollView.topAnchor.constraint(equalTo: headerDivider.bottomAnchor, constant: 16),
            scrollView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 36),
            scrollView.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -36),
            scrollView.bottomAnchor.constraint(equalTo: noteDivider.topAnchor, constant: -16),

            documentView.leadingAnchor.constraint(equalTo: scrollView.contentView.leadingAnchor),
            documentView.trailingAnchor.constraint(equalTo: scrollView.contentView.trailingAnchor),
            documentView.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),

            rowsStack.topAnchor.constraint(equalTo: documentView.topAnchor),
            rowsStack.bottomAnchor.constraint(equalTo: documentView.bottomAnchor),
            rowsStack.leadingAnchor.constraint(equalTo: documentView.leadingAnchor),
            rowsStack.trailingAnchor.constraint(equalTo: documentView.trailingAnchor),

            noteDivider.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 36),
            noteDivider.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -36),
            noteDivider.bottomAnchor.constraint(equalTo: noteLabel.topAnchor, constant: -12),
            noteDivider.heightAnchor.constraint(equalToConstant: 1),

            noteLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 36),
            noteLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -36),
            noteLabel.bottomAnchor.constraint(equalTo: hintsStack.topAnchor, constant: -16),
            noteLabel.heightAnchor.constraint(greaterThanOrEqualToConstant: 54),

            hintsStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            hintsStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -24),
        ])
    }

    func present(for game: GameEntry, icon: NSImage?, controllerStatus: ControllerStatus) {
        let token = UUID()
        loadToken = token
        isAdvancedExpanded = false
        isControllerConnected = controllerStatus.connected
        currentGlyphs = controllerStatus.glyphs
        lastMouseLocation = NSEvent.mouseLocation
        store = nil
        navItems = []
        selectedIndex = 0

        titleLabel.stringValue = game.title
        subtitleLabel.stringValue = game.titleID.isEmpty ? game.bundleID : game.titleID
        setIcon(icon)
        showLoadingState()
        updateHints()

        isHidden = false
        alphaValue = 0
        card.wantsLayer = true
        card.layer?.setAffineTransform(CGAffineTransform(scaleX: 0.96, y: 0.96))

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.20
            ctx.allowsImplicitAnimation = true
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().alphaValue = 1
            card.layer?.setAffineTransform(.identity)
        }

        Task { [weak self] in
            let loaded = await Task.detached(priority: .userInitiated) {
                GameOptionsLoader.load(for: game)
            }.value
            guard let self, loadToken == token, !self.isHidden else { return }
            let optionsStore = GameOptionsStore(loaded: loaded)
            store = optionsStore
            updateSubtitle(with: optionsStore)
            rebuildRows(preserveSelectionEnv: nil)
            selectedIndex = 0
            updateHints()
            refreshSelectionStates()
            scrollSelectedRowIntoView()
        }
    }

    func dismiss() {
        guard !isHidden else { return }
        loadToken = UUID()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            animator().alphaValue = 0
        } completionHandler: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                isHidden = true
                alphaValue = 1
                store = nil
            }
        }
    }

    func updateControllerStatus(_ status: ControllerStatus) {
        isControllerConnected = status.connected
        currentGlyphs = status.glyphs
        updateHints()
    }

    func moveSelection(_ delta: Int) {
        guard !navItems.isEmpty else { return }
        let next = (selectedIndex + delta + navItems.count) % navItems.count
        guard next != selectedIndex else { return }
        selectedIndex = next
        lastMouseLocation = NSEvent.mouseLocation
        clearAllHover()
        SoundFX.play(.focus)
        refreshSelectionStates()
        scrollSelectedRowIntoView()
    }

    func cycleCurrentRow(step: Int, isRepeat: Bool) {
        guard let store, selectedIndex < navItems.count, case let .setting(setting) = navItems[selectedIndex] else { return }
        guard !store.isLockedByEnv(setting) else {
            if !isRepeat {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
            }
            return
        }
        if store.step(setting, direction: step) {
            SoundFX.play(.check)
            if !isRepeat {
                Haptics.play(.tick)
            }
            refreshRowValues(animated: true)
        } else if !isRepeat {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
        }
    }

    func confirmCurrentRow() {
        guard selectedIndex < navItems.count else { return }
        switch navItems[selectedIndex] {
        case let .setting(setting):
            guard let store else { return }
            if store.isLockedByEnv(setting) {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
                return
            }
            if setting.kind == "toggle" || setting.kind == "choice", store.step(setting, direction: 0) {
                SoundFX.play(.check)
                Haptics.play(.tick)
                refreshRowValues(animated: true)
            }
        case .advancedToggle:
            isAdvancedExpanded.toggle()
            SoundFX.play(isAdvancedExpanded ? .expand : .back)
            Haptics.play(.tick)
            rebuildRows(preserveSelectionEnv: "__advanced__")
            if isAdvancedExpanded {
                scrollExpandedAdvancedIntoView()
            }
        case .envEntry:
            break
        case let .revealURL(url):
            SoundFX.play(.open)
            Haptics.play(.tick)
            onRevealInFinder?(url)
        }
    }

    func resetFocusedOrAll() {
        guard let store else { return }
        if selectedIndex < navItems.count, case let .setting(setting) = navItems[selectedIndex], store.reset(setting) {
            SoundFX.play(.check)
            Haptics.play(.tick)
            refreshRowValues(animated: true)
            return
        }
        if store.resetAllToDefaults() {
            SoundFX.play(.check)
            Haptics.play(.tick)
            refreshRowValues(animated: true)
        } else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
        }
    }

    func triggerPlay() {
        guard let game = store?.game else { return }
        SoundFX.play(.open)
        Haptics.play(.tick)
        onPlay?(game)
    }

    @objc private func handleCloseButton() {
        onClose?()
    }

    private func setIcon(_ icon: NSImage?) {
        if let icon {
            iconView.image = icon
            iconView.contentTintColor = nil
            iconContainer.layer?.borderColor = NSColor(white: 1.0, alpha: 0.24).cgColor
        } else {
            iconView.image = NSImage(systemSymbolName: "gamecontroller.fill", accessibilityDescription: nil)
            iconView.contentTintColor = Theme.mutedText
            iconContainer.layer?.borderColor = Theme.subtleBorder.cgColor
        }
    }

    private func updateSubtitle(with store: GameOptionsStore) {
        var parts: [String] = []
        if let ver = store.version, !ver.isEmpty {
            parts.append("Ver. \(ver)")
        }
        if !store.game.titleID.isEmpty {
            parts.append(store.game.titleID)
        } else if !store.game.bundleID.isEmpty {
            parts.append(store.game.bundleID)
        }
        let modCount = store.modifiedCount()
        if modCount > 0 {
            parts.append("\(modCount) modified")
        }
        subtitleLabel.stringValue = parts.joined(separator: "  ·  ")
    }

    private func showLoadingState() {
        clearRows()
        let label = NSTextField(labelWithString: "Loading game settings…")
        label.font = .systemFont(ofSize: 16, weight: .medium)
        label.textColor = Theme.mutedText
        rowsStack.addArrangedSubview(label)
        noteLabel.stringValue = "Reading launcher.json and env.txt…"
    }

    private func clearRows() {
        rowViewsByNavIndex.removeAll()
        for view in rowsStack.arrangedSubviews {
            rowsStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
    }

    private func rebuildRows(preserveSelectionEnv: String?) {
        guard let store else { return }
        clearRows()
        navItems = []
        updateSubtitle(with: store)

        if !store.hasManifest {
            let infoLabel = NSTextField(wrappingLabelWithString: "No per-game settings manifest (launcher.json) is bundled with this app. You can launch it directly or reveal it in Finder.")
            infoLabel.font = .systemFont(ofSize: 16, weight: .regular)
            infoLabel.textColor = Theme.mutedText
            infoLabel.translatesAutoresizingMaskIntoConstraints = false
            rowsStack.addArrangedSubview(infoLabel)
            infoLabel.widthAnchor.constraint(equalTo: rowsStack.widthAnchor).isActive = true

            addActionRow(
                title: "Reveal App in Finder",
                valueText: store.game.appURL.lastPathComponent,
                item: .revealURL(store.game.appURL)
            )
            restoreSelection(preserveSelectionEnv: preserveSelectionEnv)
            refreshSelectionStates()
            return
        }

        let basicSections = store.sections(basic: true)
        for (idx, section) in basicSections.enumerated() {
            addSectionHeader(section, topSpacing: idx > 0)
            for setting in store.rows(in: section, basic: true) {
                addSettingRow(setting, store: store)
            }
        }

        let hasAdvanced = store.hasAdvancedSettings() || !store.envData.entries.isEmpty
        if hasAdvanced {
            let advModified = store.modifiedCount(basic: false)
            let badgeText = advModified > 0
                ? "\(advModified) modified  ·  \(isAdvancedExpanded ? "Hide" : "Show")"
                : (isAdvancedExpanded ? "Hide" : "Show")
            addSectionHeader("ADVANCED", topSpacing: !basicSections.isEmpty)
            addActionRow(
                title: "Advanced Settings",
                valueText: badgeText,
                accentValue: advModified > 0,
                item: .advancedToggle
            )
        }

        if isAdvancedExpanded {
            let advSections = store.sections(basic: false)
            for section in advSections {
                addSectionHeader(section, topSpacing: true)
                for setting in store.rows(in: section, basic: false) {
                    addSettingRow(setting, store: store)
                }
            }

            if !store.envData.entries.isEmpty {
                addSectionHeader("ENV FILE OVERRIDES", topSpacing: true)
                for entry in store.envData.entries {
                    addEnvEntryRow(entry)
                }
                if let envURL = store.envData.playerEnvURL ?? store.envData.bundleEnvURL {
                    addActionRow(
                        title: "Reveal env.txt in Finder",
                        valueText: envURL.lastPathComponent,
                        item: .revealURL(envURL)
                    )
                }
            }
        }

        lastMouseLocation = NSEvent.mouseLocation
        clearAllHover()
        restoreSelection(preserveSelectionEnv: preserveSelectionEnv)
        refreshSelectionStates()
        scrollSelectedRowIntoView()
    }

    private func refreshRowValues(animated: Bool) {
        guard let store else { return }
        updateSubtitle(with: store)
        for (navIndex, item) in navItems.enumerated() {
            guard let row = rowViewsByNavIndex[navIndex] else { continue }
            switch item {
            case let .setting(setting):
                configureSettingRow(row, setting: setting, navIndex: navIndex, store: store, animated: animated)
            case .advancedToggle:
                let advModified = store.modifiedCount(basic: false)
                let badgeText = advModified > 0
                    ? "\(advModified) modified  ·  \(isAdvancedExpanded ? "Hide" : "Show")"
                    : (isAdvancedExpanded ? "Hide" : "Show")
                row.configureAction(valueText: badgeText, accentValue: advModified > 0)
            case .envEntry, .revealURL:
                break
            }
        }
        refreshSelectionStates()
    }

    private func restoreSelection(preserveSelectionEnv: String?) {
        if preserveSelectionEnv == "__advanced__",
           let advIdx = navItems.firstIndex(where: {
               if case .advancedToggle = $0 {
                   return true
               }; return false
           })
        {
            selectedIndex = advIdx
            return
        }
        if let env = preserveSelectionEnv,
           let idx = navItems.firstIndex(where: {
               if case let .setting(s) = $0 {
                   return s.env == env
               }
               return false
           })
        {
            selectedIndex = idx
            return
        }
        selectedIndex = min(selectedIndex, max(0, navItems.count - 1))
    }

    private func addSectionHeader(_ title: String, topSpacing: Bool) {
        if topSpacing, let last = rowsStack.arrangedSubviews.last {
            rowsStack.setCustomSpacing(20, after: last)
        }
        let header = NSTextField(labelWithString: title.uppercased())
        header.font = .systemFont(ofSize: 13, weight: .semibold)
        header.textColor = NSColor(white: 1.0, alpha: 0.48)
        rowsStack.addArrangedSubview(header)
        rowsStack.setCustomSpacing(6, after: header)
    }

    private func addSettingRow(_ setting: GameSetting, store: GameOptionsStore) {
        let navIndex = navItems.count
        navItems.append(.setting(setting))

        let row = OptionRowView(title: setting.label)
        configureSettingRow(row, setting: setting, navIndex: navIndex, store: store, animated: false)
        wireRowCallbacks(row, navIndex: navIndex)
        rowsStack.addArrangedSubview(row)
        row.widthAnchor.constraint(equalTo: rowsStack.widthAnchor).isActive = true
        rowViewsByNavIndex[navIndex] = row
    }

    private func configureSettingRow(
        _ row: OptionRowView,
        setting: GameSetting,
        navIndex: Int,
        store: GameOptionsStore,
        animated: Bool
    ) {
        let currentValue = store.value(for: setting)
        let isLocked = store.isLockedByEnv(setting)
        let isModified = store.isModified(setting)
        let displayText = setting.displayLabel(for: currentValue, handheld: store.isHandheldMode)

        if isLocked {
            row.configureLocked(valueText: displayText)
        } else if setting.kind == "toggle" {
            row.configureToggle(isOn: currentValue == setting.onValue, modified: isModified, animated: animated)
        } else if setting.kind == "range" {
            let fraction: CGFloat = if let lo = setting.min, let hi = setting.max, hi > lo,
                                       let cur = Double(currentValue)
            {
                CGFloat((cur - lo) / (hi - lo))
            } else {
                0
            }
            row.configureRange(text: displayText, fraction: fraction, modified: isModified) { [weak self] dir in
                self?.selectNavIndex(navIndex, playSound: false)
                self?.cycleCurrentRow(step: dir, isRepeat: false)
            }
        } else {
            row.configureChoice(text: displayText, modified: isModified) { [weak self] dir in
                self?.selectNavIndex(navIndex, playSound: false)
                self?.cycleCurrentRow(step: dir, isRepeat: false)
            }
        }
    }

    private func addActionRow(
        title: String,
        valueText: String,
        accentValue: Bool = false,
        item: NavItem
    ) {
        let navIndex = navItems.count
        navItems.append(item)
        let row = OptionRowView(title: title)
        row.configureAction(valueText: valueText, accentValue: accentValue)
        wireRowCallbacks(row, navIndex: navIndex)
        rowsStack.addArrangedSubview(row)
        row.widthAnchor.constraint(equalTo: rowsStack.widthAnchor).isActive = true
        rowViewsByNavIndex[navIndex] = row
    }

    private func addEnvEntryRow(_ entry: EnvOverrideEntry) {
        let navIndex = navItems.count
        navItems.append(.envEntry(entry))
        let row = OptionRowView(title: entry.key)
        row.configureLocked(valueText: "\(entry.value)  (\(entry.source.rawValue))")
        wireRowCallbacks(row, navIndex: navIndex)
        rowsStack.addArrangedSubview(row)
        row.widthAnchor.constraint(equalTo: rowsStack.widthAnchor).isActive = true
        rowViewsByNavIndex[navIndex] = row
    }

    private func wireRowCallbacks(_ row: OptionRowView, navIndex: Int) {
        row.onHover = { [weak self] in
            guard let self else { return false }
            let currentMouse = NSEvent.mouseLocation
            if let last = lastMouseLocation,
               hypot(currentMouse.x - last.x, currentMouse.y - last.y) <= 1.0
            {
                return false
            }
            lastMouseLocation = currentMouse
            selectNavIndex(navIndex, playSound: true)
            return true
        }
        row.onActivate = { [weak self] in
            guard let self else { return }
            selectedIndex = navIndex
            refreshSelectionStates()
            confirmCurrentRow()
        }
    }

    private func clearAllHover() {
        for row in rowViewsByNavIndex.values {
            row.clearHover()
        }
    }

    private func selectNavIndex(_ index: Int, playSound: Bool) {
        guard index >= 0, index < navItems.count, selectedIndex != index else { return }
        selectedIndex = index
        if playSound {
            SoundFX.play(.focus)
        }
        refreshSelectionStates()
    }

    private func refreshSelectionStates() {
        for (idx, row) in rowViewsByNavIndex {
            row.setSelected(idx == selectedIndex)
        }
        updateNoteFooter()
    }

    private func updateNoteFooter() {
        guard selectedIndex < navItems.count else {
            noteLabel.stringValue = ""
            return
        }
        switch navItems[selectedIndex] {
        case let .setting(setting):
            if store?.isLockedByEnv(setting) == true {
                noteLabel.stringValue = "Locked by env.txt override. Edit or remove it in env.txt to change here."
            } else if !setting.note.isEmpty {
                noteLabel.stringValue = setting.note
            } else {
                noteLabel.stringValue = "Default: \(setting.displayLabel(for: setting.def, handheld: store?.isHandheldMode ?? false))"
            }
        case .advancedToggle:
            noteLabel.stringValue = "Show or hide advanced graphics, performance, and env.txt overrides."
        case let .envEntry(entry):
            noteLabel.stringValue = "Set by \(entry.source.rawValue) env.txt (\(entry.key)=\(entry.value))."
        case let .revealURL(url):
            noteLabel.stringValue = url.path
        }
    }

    private func scrollSelectedRowIntoView() {
        layoutSubtreeIfNeeded()
        guard let row = rowViewsByNavIndex[selectedIndex] else {
            return
        }
        let rowFrame = row.convert(row.bounds, to: documentView)
        let viewH = scrollView.contentView.bounds.height
        let totalH = documentView.frame.height
        let maxScrollY = max(0, totalH - viewH)
        let curY = scrollView.contentView.bounds.origin.y
        var nextY = curY
        if rowFrame.minY - 8 < curY {
            nextY = max(0, rowFrame.minY - 8)
        } else if rowFrame.maxY + 8 > curY + viewH {
            nextY = min(maxScrollY, rowFrame.maxY + 8 - viewH)
        }
        nextY = min(maxScrollY, max(0, nextY))
        if abs(nextY - curY) > 0.5 {
            lastMouseLocation = NSEvent.mouseLocation
            clearAllHover()
            scrollView.contentView.setBoundsOrigin(NSPoint(x: 0, y: nextY))
            scrollView.reflectScrolledClipView(scrollView.contentView)
        }
    }

    private func scrollExpandedAdvancedIntoView() {
        layoutSubtreeIfNeeded()
        guard let toggleRow = rowViewsByNavIndex[selectedIndex],
              let lastView = rowsStack.arrangedSubviews.last
        else {
            return
        }
        let toggleFrame = toggleRow.convert(toggleRow.bounds, to: documentView)
        let lastFrame = lastView.convert(lastView.bounds, to: documentView)
        let viewH = scrollView.contentView.bounds.height
        let totalH = documentView.frame.height
        let maxScrollY = max(0, totalH - viewH)
        let curY = scrollView.contentView.bounds.origin.y

        let desiredBottomY = lastFrame.maxY + 8 - viewH
        let maxKeepingToggleVisible = max(0, toggleFrame.minY - 8)
        let targetY = min(maxScrollY, min(desiredBottomY, maxKeepingToggleVisible))

        guard targetY > curY + 0.5 else { return }

        lastMouseLocation = NSEvent.mouseLocation
        clearAllHover()

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.22
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            scrollView.contentView.animator().setBoundsOrigin(NSPoint(x: 0, y: targetY))
        } completionHandler: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                lastMouseLocation = NSEvent.mouseLocation
                scrollView.reflectScrolledClipView(scrollView.contentView)
            }
        }
    }

    private func updateHints() {
        var hints: [(symbol: String, controllerText: String, keyboardText: String, action: (() -> Void)?)] = [
            (currentGlyphs.x, "Play", "Play (P)", { [weak self] in self?.triggerPlay() }),
            (currentGlyphs.a, "Toggle", "Toggle (Return)", { [weak self] in self?.confirmCurrentRow() }),
            ("arrow.left.arrow.right", "Adjust", "Adjust (←/→)", nil),
        ]
        if store?.hasManifest == true {
            hints.append((currentGlyphs.y, "Reset", "Reset (R)", { [weak self] in self?.resetFocusedOrAll() }))
        }
        hints.append((currentGlyphs.b, "Back", "Back (Esc)", { [weak self] in self?.onClose?() }))
        LauncherView.populateHintStack(
            hintsStack,
            hints: hints,
            isControllerConnected: isControllerConnected,
            fontSize: 18,
            glyphSize: 22
        )
    }
}

private final class OptionActionPill: NSView {
    private let iconView = NSImageView()
    private let label = NSTextField(labelWithString: "")
    private var isHovered = false
    private var trackingAreaRef: NSTrackingArea?

    var onHover: (() -> Bool)?
    var onActivate: (() -> Void)?

    init(title: String, symbolName: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1.5
        translatesAutoresizingMaskIntoConstraints = false

        iconView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: title)
        iconView.symbolConfiguration = .init(pointSize: 14, weight: .bold)
        iconView.translatesAutoresizingMaskIntoConstraints = false

        label.stringValue = title
        label.font = .systemFont(ofSize: 16, weight: .semibold)
        label.translatesAutoresizingMaskIntoConstraints = false

        addSubview(iconView)
        addSubview(label)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 40),
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        setSelected(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        setSelected(true)
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        setSelected(false)
    }

    override func mouseDown(with event: NSEvent) {
        onActivate?()
    }

    func setSelected(_ selected: Bool) {
        if selected {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.22).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.65).cgColor
            iconView.contentTintColor = Theme.nxWhite
            label.textColor = Theme.nxWhite
        } else {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: isHovered ? 0.16 : 0.10).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: isHovered ? 0.35 : 0.18).cgColor
            iconView.contentTintColor = Theme.nxWhite
            label.textColor = Theme.nxWhite
        }
    }
}

private final class OptionRowView: NSView {
    private let titleLabel = NSTextField(labelWithString: "")
    private let modifiedDot = NSView()
    private let valueStack = NSStackView()
    private let prevButton = NSButton()
    private let valueLabel = NSTextField(labelWithString: "")
    private let nextButton = NSButton()
    private let lockPill = NSView()
    private let lockBadge = NSTextField(labelWithString: "env.txt")
    private let toggleSwitch = ToggleSwitchView()
    private let rangeBarTrack = NSView()
    private let rangeBarFill = NSView()
    private var rangeFillWidthConstraint: NSLayoutConstraint?

    private var isHovered = false
    private var isRowSelected = false
    private var trackingAreaRef: NSTrackingArea?

    var onHover: (() -> Bool)?
    var onActivate: (() -> Void)?
    private var onStep: ((Int) -> Void)?

    init(title: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1.5
        translatesAutoresizingMaskIntoConstraints = false

        titleLabel.stringValue = title
        titleLabel.font = .systemFont(ofSize: 19, weight: .medium)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        modifiedDot.wantsLayer = true
        modifiedDot.layer?.cornerRadius = 3.5
        modifiedDot.layer?.backgroundColor = Theme.cream.cgColor
        modifiedDot.isHidden = true
        modifiedDot.translatesAutoresizingMaskIntoConstraints = false

        prevButton.bezelStyle = .regularSquare
        prevButton.isBordered = false
        prevButton.title = ""
        prevButton.image = NSImage(systemSymbolName: "chevron.left", accessibilityDescription: "Previous")
        prevButton.symbolConfiguration = .init(pointSize: 13, weight: .semibold)
        prevButton.target = self
        prevButton.action = #selector(handlePrev)

        nextButton.bezelStyle = .regularSquare
        nextButton.isBordered = false
        nextButton.title = ""
        nextButton.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: "Next")
        nextButton.symbolConfiguration = .init(pointSize: 13, weight: .semibold)
        nextButton.target = self
        nextButton.action = #selector(handleNext)

        valueLabel.font = .monospacedDigitSystemFont(ofSize: 17, weight: .medium)
        valueLabel.alignment = .right
        valueLabel.lineBreakMode = .byTruncatingMiddle
        valueLabel.translatesAutoresizingMaskIntoConstraints = false

        lockPill.wantsLayer = true
        lockPill.layer?.backgroundColor = Theme.cream.withAlphaComponent(0.14).cgColor
        lockPill.layer?.cornerRadius = 6
        lockPill.layer?.cornerCurve = .continuous
        lockPill.isHidden = true
        lockPill.translatesAutoresizingMaskIntoConstraints = false

        lockBadge.font = .systemFont(ofSize: 11, weight: .semibold)
        lockBadge.textColor = Theme.cream
        lockBadge.translatesAutoresizingMaskIntoConstraints = false
        lockPill.addSubview(lockBadge)
        NSLayoutConstraint.activate([
            lockBadge.topAnchor.constraint(equalTo: lockPill.topAnchor, constant: 2),
            lockBadge.bottomAnchor.constraint(equalTo: lockPill.bottomAnchor, constant: -2),
            lockBadge.leadingAnchor.constraint(equalTo: lockPill.leadingAnchor, constant: 7),
            lockBadge.trailingAnchor.constraint(equalTo: lockPill.trailingAnchor, constant: -7),
        ])

        rangeBarTrack.wantsLayer = true
        rangeBarTrack.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.14).cgColor
        rangeBarTrack.layer?.cornerRadius = 3
        rangeBarTrack.isHidden = true
        rangeBarTrack.translatesAutoresizingMaskIntoConstraints = false

        rangeBarFill.wantsLayer = true
        rangeBarFill.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.80).cgColor
        rangeBarFill.layer?.cornerRadius = 3
        rangeBarFill.translatesAutoresizingMaskIntoConstraints = false
        rangeBarTrack.addSubview(rangeBarFill)

        let fillWidth = rangeBarFill.widthAnchor.constraint(equalToConstant: 0)
        rangeFillWidthConstraint = fillWidth
        NSLayoutConstraint.activate([
            rangeBarTrack.widthAnchor.constraint(equalToConstant: 84),
            rangeBarTrack.heightAnchor.constraint(equalToConstant: 6),
            rangeBarFill.leadingAnchor.constraint(equalTo: rangeBarTrack.leadingAnchor),
            rangeBarFill.topAnchor.constraint(equalTo: rangeBarTrack.topAnchor),
            rangeBarFill.bottomAnchor.constraint(equalTo: rangeBarTrack.bottomAnchor),
            fillWidth,
        ])

        valueStack.orientation = .horizontal
        valueStack.spacing = 8
        valueStack.alignment = .centerY
        valueStack.translatesAutoresizingMaskIntoConstraints = false
        valueStack.addArrangedSubview(rangeBarTrack)
        valueStack.addArrangedSubview(prevButton)
        valueStack.addArrangedSubview(valueLabel)
        valueStack.addArrangedSubview(nextButton)
        valueStack.addArrangedSubview(lockPill)

        toggleSwitch.isHidden = true
        toggleSwitch.onToggle = { [weak self] in
            self?.onActivate?()
        }

        addSubview(modifiedDot)
        addSubview(titleLabel)
        addSubview(valueStack)
        addSubview(toggleSwitch)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 52),

            modifiedDot.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            modifiedDot.centerYAnchor.constraint(equalTo: centerYAnchor),
            modifiedDot.widthAnchor.constraint(equalToConstant: 7),
            modifiedDot.heightAnchor.constraint(equalToConstant: 7),

            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: valueStack.leadingAnchor, constant: -12),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: toggleSwitch.leadingAnchor, constant: -12),

            valueStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            valueStack.centerYAnchor.constraint(equalTo: centerYAnchor),

            toggleSwitch.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            toggleSwitch.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        guard onHover?() == true else { return }
        isHovered = true
        setSelected(isRowSelected)
    }

    override func mouseMoved(with event: NSEvent) {
        guard onHover?() == true else { return }
        if !isHovered {
            isHovered = true
            setSelected(isRowSelected)
        }
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        setSelected(isRowSelected)
    }

    func clearHover() {
        guard isHovered else { return }
        isHovered = false
        setSelected(isRowSelected)
    }

    override func mouseDown(with event: NSEvent) {
        onActivate?()
    }

    @objc private func handlePrev() {
        onStep?(-1)
    }

    @objc private func handleNext() {
        onStep?(1)
    }

    func configureToggle(isOn: Bool, modified: Bool, animated: Bool = false) {
        modifiedDot.isHidden = !modified
        valueStack.isHidden = true
        toggleSwitch.isHidden = false
        toggleSwitch.setOn(isOn, animated: animated)
    }

    func configureChoice(text: String, modified: Bool, onStep: @escaping (Int) -> Void) {
        modifiedDot.isHidden = !modified
        toggleSwitch.isHidden = true
        valueStack.isHidden = false
        rangeBarTrack.isHidden = true
        lockPill.isHidden = true
        prevButton.isHidden = false
        nextButton.isHidden = false
        valueLabel.font = .monospacedDigitSystemFont(ofSize: 17, weight: modified ? .semibold : .medium)
        valueLabel.stringValue = text
        self.onStep = onStep
    }

    func configureRange(text: String, fraction: CGFloat, modified: Bool, onStep: @escaping (Int) -> Void) {
        modifiedDot.isHidden = !modified
        toggleSwitch.isHidden = true
        valueStack.isHidden = false
        rangeBarTrack.isHidden = false
        lockPill.isHidden = true
        prevButton.isHidden = false
        nextButton.isHidden = false
        valueLabel.font = .monospacedDigitSystemFont(ofSize: 17, weight: modified ? .semibold : .medium)
        valueLabel.stringValue = text
        rangeFillWidthConstraint?.constant = max(0, min(84, 84 * fraction))
        self.onStep = onStep
    }

    func configureLocked(valueText: String) {
        modifiedDot.isHidden = true
        toggleSwitch.isHidden = true
        valueStack.isHidden = false
        rangeBarTrack.isHidden = true
        prevButton.isHidden = true
        nextButton.isHidden = true
        lockPill.isHidden = false
        valueLabel.font = .monospacedDigitSystemFont(ofSize: 17, weight: .medium)
        valueLabel.stringValue = valueText
        onStep = nil
    }

    func configureAction(valueText: String, accentValue: Bool = false) {
        modifiedDot.isHidden = !accentValue
        toggleSwitch.isHidden = true
        valueStack.isHidden = false
        rangeBarTrack.isHidden = true
        prevButton.isHidden = true
        nextButton.isHidden = true
        lockPill.isHidden = true
        valueLabel.font = .monospacedDigitSystemFont(ofSize: 17, weight: accentValue ? .semibold : .medium)
        valueLabel.stringValue = valueText
        onStep = nil
    }

    func setSelected(_ selected: Bool) {
        isRowSelected = selected
        if selected {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.10).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.65).cgColor
            titleLabel.textColor = .white
            valueLabel.textColor = Theme.nxWhite
            prevButton.contentTintColor = NSColor(white: 1.0, alpha: 0.80)
            nextButton.contentTintColor = NSColor(white: 1.0, alpha: 0.80)
        } else {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: isHovered ? 0.06 : 0.03).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.07).cgColor
            titleLabel.textColor = NSColor(white: 1.0, alpha: 0.82)
            valueLabel.textColor = NSColor(white: 1.0, alpha: 0.60)
            prevButton.contentTintColor = NSColor(white: 1.0, alpha: 0.45)
            nextButton.contentTintColor = NSColor(white: 1.0, alpha: 0.45)
        }
    }
}
