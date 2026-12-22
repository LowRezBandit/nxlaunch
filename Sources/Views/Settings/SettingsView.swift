import AppKit
import QuartzCore

/// Controller-navigable modal overlay for configuring launcher preferences.
final class SettingsView: NSView {
    enum Tab: Int, CaseIterable {
        case library
        case appearance
        case video
        case controllers
    }

    enum Row: Int, CaseIterable {
        case gamesDir
        case onlyNxnative
        case onlineMetadata
        case rescanLibrary
        case saveBackupDir
        case manageSaveData
        case showStartupProfilePicker
        case fullscreen
        case backgroundStyle
        case heroBackdrop
        case screensaverTimeout
        case screensaverStyle
        case keepScreenAwake
        case returnChordMode
        case pauseGameInBackground
        case soundsEnabled
        case hapticsEnabled
        case showBatteryPercentage

        var tab: Tab {
            switch self {
            case .gamesDir, .onlyNxnative, .onlineMetadata, .rescanLibrary, .saveBackupDir, .manageSaveData,
                 .showStartupProfilePicker:
                .library
            case .fullscreen, .backgroundStyle, .heroBackdrop, .screensaverTimeout, .screensaverStyle, .keepScreenAwake:
                .appearance
            case .returnChordMode, .pauseGameInBackground, .soundsEnabled, .hapticsEnabled, .showBatteryPercentage:
                .controllers
            }
        }
    }

    var onConfigChanged: ((LauncherConfig, Bool) -> Void)?
    var onChooseCustomFolder: (() -> Void)?
    var onChooseBackupFolder: (() -> Void)?
    var onManageSaveData: (() -> Void)?
    var onRescanLibrary: (() -> Void)?
    var onPreviewScreensaver: (() -> Void)?
    var onClose: (() -> Void)?

    private let card = NSView()
    private let titleLabel = NSTextField(labelWithString: "nxLaunch Settings")
    private let closeButton = ModalCloseButton(accessibilityDescription: "Close Settings")
    private let scrollView = NSScrollView()
    private let scrollContent = FlippedView()
    private let libraryStack = SettingsView.makeTabStack()
    private let appearanceStack = SettingsView.makeTabStack()
    private let controllersStack = SettingsView.makeTabStack()
    private let hintsStack = NSStackView()
    private let tabBar = NSStackView()
    private let libraryTabButton = TabButtonView(title: "Library", minWidth: 140)
    private let appearanceTabButton = TabButtonView(title: "Appearance", minWidth: 140)
    private let videoTabButton = TabButtonView(title: "Video & Sound", minWidth: 140)
    private let controllersTabButton = TabButtonView(title: "Controllers", minWidth: 140)
    private let confirmView = DisplayConfirmView()
    let videoOptionsView = VideoOptionsView()
    private(set) var activeTab: Tab = .library

    private var rowViews: [SettingsRowView] = []
    private var maxCardWidthConstraint: NSLayoutConstraint?
    private var maxCardHeightConstraint: NSLayoutConstraint?
    private var selectedRow = 0
    private var lastMouseLocation: NSPoint?
    var isBackupFolderRowSelected: Bool {
        selectedRow == Row.saveBackupDir.rawValue
    }

    private var lastCustomGamesDir: String?
    private var lastCustomBackupDir: String?
    private var config = LauncherConfig.defaultConfig
    private var lastControllerStatus: ControllerStatus?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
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

        titleLabel.font = .systemFont(ofSize: 28, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.alignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        closeButton.onClose = { [weak self] in
            self?.handleCloseButton()
        }

        hintsStack.orientation = .horizontal
        hintsStack.spacing = 20
        hintsStack.alignment = .centerY
        hintsStack.translatesAutoresizingMaskIntoConstraints = false

        let clipView = FlippedClipView()
        clipView.drawsBackground = false
        scrollView.contentView = clipView
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        scrollContent.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = scrollContent

        card.addSubview(titleLabel)
        card.addSubview(closeButton)
        card.addSubview(scrollView)
        card.addSubview(hintsStack)

        scrollContent.addSubview(libraryStack)
        scrollContent.addSubview(appearanceStack)
        scrollContent.addSubview(controllersStack)

        setupTabBar()
        setupVideoOptions()
        buildSectionRows()
        activateLayoutConstraints()

        confirmView.frame = bounds
        confirmView.autoresizingMask = [.width, .height]
        addSubview(confirmView)
        applyTab(.library)
    }

    private func setupTabBar() {
        tabBar.orientation = .horizontal
        tabBar.spacing = 10
        tabBar.alignment = .centerY
        tabBar.translatesAutoresizingMaskIntoConstraints = false
        tabBar.addArrangedSubview(libraryTabButton)
        tabBar.addArrangedSubview(appearanceTabButton)
        tabBar.addArrangedSubview(videoTabButton)
        tabBar.addArrangedSubview(controllersTabButton)
        libraryTabButton.onClick = { [weak self] in self?.selectTab(.library) }
        appearanceTabButton.onClick = { [weak self] in self?.selectTab(.appearance) }
        videoTabButton.onClick = { [weak self] in self?.selectTab(.video) }
        controllersTabButton.onClick = { [weak self] in self?.selectTab(.controllers) }
        card.addSubview(tabBar)
    }

    private func setupVideoOptions() {
        videoOptionsView.isHidden = true
        videoOptionsView.onHintsChanged = { [weak self] in
            self?.updateHintsIfPossible()
        }
        videoOptionsView.onToggleRestoreOnQuit = { [weak self] in
            self?.toggleRestoreDisplayOnQuit()
        }
        videoOptionsView.onRequestConfirmation = { [weak self] title, detail, completion in
            guard let self else {
                completion(false)
                return
            }
            confirmView.present(title: title, detail: detail) { [weak self] keep in
                completion(keep)
                self?.updateHintsIfPossible()
            }
            updateHintsIfPossible()
        }
        scrollContent.addSubview(videoOptionsView)
    }

    private func buildSectionRows() {
        for section in SettingsConfigController.sections {
            let targetStack = stack(for: section.tab)
            let header = makeSectionHeader(section.header)
            if !targetStack.arrangedSubviews.isEmpty, let prev = targetStack.arrangedSubviews.last {
                targetStack.setCustomSpacing(18, after: prev)
            }
            targetStack.addArrangedSubview(header)
            targetStack.setCustomSpacing(8, after: header)

            for title in section.items {
                let rowIndex = rowViews.count
                let row = SettingsRowView(title: title)
                row.onSelect = { [weak self] in
                    guard let self else { return false }
                    let currentMouse = NSEvent.mouseLocation
                    if let last = lastMouseLocation,
                       hypot(currentMouse.x - last.x, currentMouse.y - last.y) <= 1.0
                    {
                        return false
                    }
                    lastMouseLocation = currentMouse
                    if selectedRow != rowIndex {
                        selectedRow = rowIndex
                        SoundFX.play(.hover)
                        refreshRows()
                        updateHintsIfPossible()
                    }
                    return true
                }
                row.onActivate = { [weak self] in
                    guard let self else { return }
                    selectedRow = rowIndex
                    confirmCurrentRow()
                }
                targetStack.addArrangedSubview(row)
                row.widthAnchor.constraint(equalTo: targetStack.widthAnchor).isActive = true
                rowViews.append(row)
            }
        }
    }

    private func activateLayoutConstraints() {
        let maxCardWidth = card.widthAnchor.constraint(lessThanOrEqualToConstant: max(320, bounds.width - 64))
        let preferredWidth = card.widthAnchor.constraint(equalToConstant: 820)
        preferredWidth.priority = .defaultHigh
        let maxCardHeight = card.heightAnchor.constraint(lessThanOrEqualToConstant: max(200, bounds.height - 48))
        maxCardWidthConstraint = maxCardWidth
        maxCardHeightConstraint = maxCardHeight
        let preferredScrollHeight = scrollView.heightAnchor.constraint(equalTo: scrollContent.heightAnchor)
        preferredScrollHeight.priority = .defaultHigh
        let minScrollContentHeight = scrollContent.heightAnchor.constraint(equalToConstant: 0)
        minScrollContentHeight.priority = .defaultLow

        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.centerYAnchor.constraint(equalTo: centerYAnchor),
            maxCardWidth,
            preferredWidth,
            maxCardHeight,

            titleLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 28),
            titleLabel.centerXAnchor.constraint(equalTo: card.centerXAnchor),

            closeButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -28),
            closeButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),

            tabBar.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 18),
            tabBar.centerXAnchor.constraint(equalTo: card.centerXAnchor),

            scrollView.topAnchor.constraint(equalTo: tabBar.bottomAnchor, constant: 20),
            scrollView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 36),
            scrollView.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -36),
            preferredScrollHeight,

            scrollContent.topAnchor.constraint(equalTo: scrollView.contentView.topAnchor),
            scrollContent.leadingAnchor.constraint(equalTo: scrollView.contentView.leadingAnchor),
            scrollContent.trailingAnchor.constraint(equalTo: scrollView.contentView.trailingAnchor),
            scrollContent.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),
            minScrollContentHeight,

            hintsStack.topAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: 24),
            hintsStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            hintsStack.widthAnchor.constraint(lessThanOrEqualTo: card.widthAnchor, constant: -48),
            hintsStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -26),
        ])

        for contentView in [libraryStack, appearanceStack, controllersStack, videoOptionsView] as [NSView] {
            NSLayoutConstraint.activate([
                contentView.topAnchor.constraint(equalTo: scrollContent.topAnchor),
                contentView.leadingAnchor.constraint(equalTo: scrollContent.leadingAnchor),
                contentView.trailingAnchor.constraint(equalTo: scrollContent.trailingAnchor),
                contentView.bottomAnchor.constraint(lessThanOrEqualTo: scrollContent.bottomAnchor),
            ])
        }
    }

    private static func makeTabStack() -> NSStackView {
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.spacing = 12
        stack.alignment = .leading
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }

    private func stack(for tab: Tab) -> NSStackView {
        switch tab {
        case .library, .video: libraryStack
        case .appearance: appearanceStack
        case .controllers: controllersStack
        }
    }

    private func rows(for tab: Tab) -> [Row] {
        Row.allCases.filter { $0.tab == tab }
    }

    // MARK: - Tabs & Presentation

    var isConfirmationActive: Bool {
        confirmView.isActive
    }

    /// Cycles tabs (LB/RB, Tab, [ / ]). Ignored while the display confirmation is showing.
    func switchTab(_ delta: Int) {
        guard !confirmView.isActive else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        let tabs = Tab.allCases
        let index = tabs.firstIndex(of: activeTab) ?? 0
        selectTab(tabs[(index + delta + tabs.count) % tabs.count])
    }

    private func selectTab(_ tab: Tab) {
        guard tab != activeTab, !confirmView.isActive else { return }
        SoundFX.play(.hover)
        Haptics.play(.tick)
        applyTab(tab)
        updateHintsIfPossible()
    }

    private func applyTab(_ tab: Tab) {
        activeTab = tab
        lastMouseLocation = NSEvent.mouseLocation
        rowViews.forEach { $0.clearHover() }

        libraryStack.isHidden = tab != .library
        appearanceStack.isHidden = tab != .appearance
        videoOptionsView.isHidden = tab != .video
        controllersStack.isHidden = tab != .controllers

        libraryTabButton.setSelected(tab == .library)
        appearanceTabButton.setSelected(tab == .appearance)
        videoTabButton.setSelected(tab == .video)
        controllersTabButton.setSelected(tab == .controllers)

        if tab == .video {
            videoOptionsView.activate()
        } else {
            videoOptionsView.deactivate()
            let tabRows = rows(for: tab)
            if let currentRow = Row(rawValue: selectedRow), currentRow.tab != tab, let first = tabRows.first {
                selectedRow = first.rawValue
                refreshRows(animated: false)
            }
        }
        scrollView.contentView.scroll(to: .zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    /// Handles B / Esc. Returns `true` when consumed (reverting a pending display change).
    func handleBack() -> Bool {
        guard confirmView.isActive else { return false }
        confirmView.cancel()
        return true
    }

    /// Called when macOS reports a display reconfiguration while Settings is visible.
    func displayConfigurationDidChange() {
        guard !isHidden, activeTab == .video else { return }
        videoOptionsView.reload()
    }

    func audioConfigurationDidChange() {
        guard !isHidden, activeTab == .video else { return }
        videoOptionsView.reloadAudio()
    }

    private func toggleRestoreDisplayOnQuit() {
        config.restoreDisplayOnQuit.toggle()
        SoundFX.play(config.restoreDisplayOnQuit ? .toggleOn : .toggleOff)
        Haptics.play(.tick)
        videoOptionsView.restoreOnQuit = config.restoreDisplayOnQuit
        onConfigChanged?(config, false)
    }

    private func makeSectionHeader(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: "")
        label.attributedStringValue = NSAttributedString(
            string: text,
            attributes: [
                .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
                .foregroundColor: NSColor(white: 1.0, alpha: 0.62),
                .kern: 1.2,
            ]
        )
        return label
    }

    private func handleCloseButton() {
        onClose?()
    }

    override func mouseDown(with event: NSEvent) {
        guard !confirmView.isActive else { return }
        let pointInSelf = convert(event.locationInWindow, from: nil)
        if !card.frame.contains(pointInSelf) {
            onClose?()
        }
    }

    override func layout() {
        maxCardWidthConstraint?.constant = max(320, bounds.width - 64)
        maxCardHeightConstraint?.constant = max(200, bounds.height - 48)
        super.layout()
        lastMouseLocation = NSEvent.mouseLocation
    }

    func present(
        with config: LauncherConfig,
        controllerStatus: ControllerStatus,
        initialRow: Row = .gamesDir,
        tab: Tab? = nil
    ) {
        self.config = config
        selectedRow = initialRow.rawValue
        lastMouseLocation = NSEvent.mouseLocation
        rowViews.forEach { $0.clearHover() }
        refreshRows(animated: false)
        videoOptionsView.restoreOnQuit = config.restoreDisplayOnQuit
        videoOptionsView.resetSelection()
        applyTab(tab ?? initialRow.tab)
        updateHints(controllerStatus: controllerStatus)

        alphaValue = 0
        isHidden = false
        layoutSubtreeIfNeeded()
        if activeTab != .video, rowViews.indices.contains(selectedRow) {
            rowViews[selectedRow].scrollToVisible(rowViews[selectedRow].bounds.insetBy(dx: 0, dy: -8))
        }

        let size = card.bounds.size
        let startScale: CGFloat = 0.94
        let startTransform = CGAffineTransform(
            translationX: size.width * (1 - startScale) / 2,
            y: size.height * (1 - startScale) / 2
        ).scaledBy(x: startScale, y: startScale)
        if let cardLayer = card.layer {
            cardLayer.setAffineTransform(.identity)
            cardLayer.animateKeyPath(
                "transform",
                from: NSValue(caTransform3D: CATransform3DMakeAffineTransform(startTransform)),
                to: NSValue(caTransform3D: CATransform3DIdentity),
                duration: 0.20,
                timing: CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            )
        }

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().alphaValue = 1
        }
    }

    func dismiss() {
        guard !isHidden else { return }
        // Closing Settings mid-countdown is treated as "Revert" (the safe choice).
        if confirmView.isActive {
            confirmView.cancel()
        }
        videoOptionsView.deactivate()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.15
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            animator().alphaValue = 0
        } completionHandler: { [weak self] in
            guard let self, alphaValue == 0 else { return }
            isHidden = true
        }
    }

    func moveSelection(_ delta: Int) {
        if confirmView.isActive {
            confirmView.moveFocus()
            return
        }
        if activeTab == .video {
            videoOptionsView.moveSelection(delta)
            return
        }
        let tabRows = rows(for: activeTab)
        guard let currentRow = Row(rawValue: selectedRow),
              let currentIdx = tabRows.firstIndex(of: currentRow),
              case let nextIdx = currentIdx + delta,
              tabRows.indices.contains(nextIdx)
        else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        selectedRow = tabRows[nextIdx].rawValue
        lastMouseLocation = NSEvent.mouseLocation
        rowViews.forEach { $0.clearHover() }
        SoundFX.play(.hover)
        Haptics.play(.tick)
        refreshRows()
        rowViews[selectedRow].scrollToVisible(rowViews[selectedRow].bounds.insetBy(dx: 0, dy: -8))
        updateHintsIfPossible()
    }

    func cycleCurrentRow(step: Int, isRepeat: Bool = false) {
        if confirmView.isActive {
            if !isRepeat {
                confirmView.moveFocus()
            }
            return
        }
        if activeTab == .video {
            videoOptionsView.cycleCurrentRow(step: step, isRepeat: isRepeat)
            updateHintsIfPossible()
            return
        }
        guard let row = Row(rawValue: selectedRow) else { return }
        if row == .saveBackupDir {
            if config.saveBackupDir != nil {
                lastCustomBackupDir = config.saveBackupDir
                config.saveBackupDir = nil
            } else if let prev = lastCustomBackupDir {
                config.saveBackupDir = prev
            } else {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
                return
            }
            SoundFX.play(.check)
            Haptics.play(.tick)
            refreshRows()
            onConfigChanged?(config, false)
            return
        }
        guard let result = SettingsConfigController.cycle(
            row: row,
            step: step,
            isRepeat: isRepeat,
            config: &config,
            lastCustomGamesDir: &lastCustomGamesDir
        ) else { return }
        SoundFX.play(result.sound)
        Haptics.play(result.sound == .blocked ? .bump : .tick)
        guard result.sound != .blocked else { return }
        refreshRows()
        onConfigChanged?(config, result.needsRescan)
    }

    func confirmCurrentRow() {
        if confirmView.isActive {
            confirmView.confirm()
            return
        }
        if activeTab == .video {
            videoOptionsView.confirmCurrentRow()
            return
        }
        guard let row = Row(rawValue: selectedRow) else { return }
        switch row {
        case .gamesDir:
            SoundFX.play(.check)
            Haptics.play(.tick)
            onChooseCustomFolder?()
        case .saveBackupDir:
            SoundFX.play(.check)
            Haptics.play(.tick)
            onChooseBackupFolder?()
        case .manageSaveData:
            SoundFX.play(.open)
            Haptics.play(.tick)
            onManageSaveData?()
        case .rescanLibrary:
            SoundFX.play(.check)
            Haptics.play(.tick)
            onRescanLibrary?()
        case .backgroundStyle:
            SoundFX.play(.check)
            Haptics.play(.tick)
        case .onlyNxnative, .onlineMetadata, .showStartupProfilePicker, .pauseGameInBackground, .fullscreen, .heroBackdrop,
             .keepScreenAwake, .soundsEnabled, .hapticsEnabled:
            guard let result = SettingsConfigController.toggle(row: row, config: &config) else { return }
            SoundFX.play(result.sound)
            Haptics.play(result.sound == .blocked ? .bump : .tick)
            guard result.sound != .blocked else { return }
            refreshRows()
            onConfigChanged?(config, result.needsRescan)
        case .showBatteryPercentage, .screensaverTimeout, .returnChordMode:
            cycleCurrentRow(step: 1)
        case .screensaverStyle:
            SoundFX.play(.check)
            Haptics.play(.tick)
            onPreviewScreensaver?()
        }
    }

    private func updateHintsIfPossible() {
        guard let lastControllerStatus else { return }
        updateHints(controllerStatus: lastControllerStatus)
    }

    func updateHints(controllerStatus: ControllerStatus) {
        lastControllerStatus = controllerStatus
        let glyphs = controllerStatus.glyphs
        let tabHint = HintStackBuilder.item(
            symbol: glyphs.lb, label: "Switch Tab", key: "Tab", action: { [weak self] in self?.switchTab(1) }
        )
        let hints: [(symbol: String, controllerText: String, keyboardText: String, action: (() -> Void)?)]

        if confirmView.isActive {
            hints = [
                HintStackBuilder.item(symbol: "dpad", label: "Choose", key: "Arrows"),
                HintStackBuilder.item(
                    symbol: glyphs.a, label: "Confirm", key: "Return", action: { [weak self] in self?.confirmView.confirm() }
                ),
                HintStackBuilder.item(
                    symbol: glyphs.b, label: "Revert", key: "Esc", action: { [weak self] in self?.confirmView.cancel() }
                ),
            ]
        } else {
            let confirmLabel = if activeTab == .video {
                videoOptionsView.confirmHintLabel
            } else {
                confirmLabel(for: Row(rawValue: selectedRow))
            }
            hints = [
                tabHint,
                HintStackBuilder.item(symbol: "dpad", label: "Navigate / Adjust", key: "Arrows"),
                HintStackBuilder.item(
                    symbol: glyphs.a, label: confirmLabel, key: "Return",
                    action: { [weak self] in self?.confirmCurrentRow() }
                ),
                HintStackBuilder.item(
                    symbol: glyphs.b, label: "Close", key: "Esc", action: { [weak self] in self?.onClose?() }
                ),
            ]
        }

        HintStackBuilder.populateHintStack(
            hintsStack, hints: hints, isControllerConnected: controllerStatus.connected
        )
    }

    private func confirmLabel(for row: Row?) -> String {
        switch row {
        case .onlyNxnative, .fullscreen, .onlineMetadata, .showStartupProfilePicker, .pauseGameInBackground, .heroBackdrop,
             .keepScreenAwake, .soundsEnabled, .hapticsEnabled:
            "Toggle"
        case .rescanLibrary:
            "Rescan"
        case .manageSaveData:
            "Open"
        case .screensaverStyle:
            "Preview"
        case .gamesDir, .saveBackupDir, .backgroundStyle, .screensaverTimeout, .showBatteryPercentage, .returnChordMode,
             nil:
            "Cycle"
        }
    }

    func updateGamesDir(_ path: String) {
        lastCustomGamesDir = path
        config.gamesDir = [path]
        refreshRows()
        onConfigChanged?(config, true)
    }

    func updateSaveBackupDir(_ path: String?) {
        if let path, !path.isEmpty {
            lastCustomBackupDir = path
            config.saveBackupDir = path
        } else {
            config.saveBackupDir = nil
        }
        refreshRows()
        onConfigChanged?(config, false)
    }

    private func refreshRows(animated: Bool = true) {
        let rawDir = config.gamesDir.first ?? "~/Applications/nxnative"
        rowViews[0].configure(
            text: SettingsConfigController.displayLabel(for: rawDir),
            steppable: true,
            selected: selectedRow == 0,
            onStep: { [weak self] step in
                self?.selectedRow = Row.gamesDir.rawValue
                self?.cycleCurrentRow(step: step)
            },
            onBrowse: { [weak self] in
                self?.selectedRow = Row.gamesDir.rawValue
                self?.confirmCurrentRow()
            }
        )
        rowViews[Row.onlyNxnative.rawValue].configure(
            isOn: config.onlyNxnative, selected: selectedRow == Row.onlyNxnative.rawValue, animated: animated
        )
        rowViews[Row.onlineMetadata.rawValue].configure(
            isOn: config.onlineMetadataEnabled, selected: selectedRow == Row.onlineMetadata.rawValue, animated: animated
        )
        rowViews[Row.rescanLibrary.rawValue].configure(
            text: "Refresh Now", steppable: false, selected: selectedRow == Row.rescanLibrary.rawValue
        )
        rowViews[Row.saveBackupDir.rawValue].configure(
            text: SettingsConfigController.backupLocationLabel(for: config.saveBackupDir),
            steppable: config.saveBackupDir != nil || lastCustomBackupDir != nil,
            selected: selectedRow == Row.saveBackupDir.rawValue,
            onStep: { [weak self] step in
                self?.selectedRow = Row.saveBackupDir.rawValue
                self?.cycleCurrentRow(step: step)
            },
            onBrowse: { [weak self] in
                self?.selectedRow = Row.saveBackupDir.rawValue
                self?.confirmCurrentRow()
            }
        )
        rowViews[Row.manageSaveData.rawValue].configure(
            text: "Inspect & Back Up", steppable: false, selected: selectedRow == Row.manageSaveData.rawValue
        )
        rowViews[Row.showStartupProfilePicker.rawValue].configure(
            isOn: config.showStartupProfilePicker,
            selected: selectedRow == Row.showStartupProfilePicker.rawValue,
            animated: animated
        )
        rowViews[Row.returnChordMode.rawValue].configure(
            text: config.returnChordMode.displayName,
            steppable: true,
            selected: selectedRow == Row.returnChordMode.rawValue,
            onStep: { [weak self] step in
                self?.selectedRow = Row.returnChordMode.rawValue
                self?.cycleCurrentRow(step: step)
            }
        )
        let pauseAvailable = config.returnChordMode != .off
        rowViews[Row.pauseGameInBackground.rawValue].configure(
            isOn: pauseAvailable && config.pauseGameInBackground,
            selected: selectedRow == Row.pauseGameInBackground.rawValue,
            animated: animated
        )
        rowViews[Row.pauseGameInBackground.rawValue].setEnabled(pauseAvailable)
        rowViews[Row.fullscreen.rawValue].configure(
            isOn: config.fullscreen, selected: selectedRow == Row.fullscreen.rawValue, animated: animated
        )
        rowViews[Row.backgroundStyle.rawValue].configure(
            backgroundStyle: config.backgroundStyle,
            selected: selectedRow == Row.backgroundStyle.rawValue,
            onSelect: { [weak self] style in
                guard let self else { return }
                selectedRow = Row.backgroundStyle.rawValue
                config.backgroundStyle = style
                SoundFX.play(.check)
                Haptics.play(.tick)
                refreshRows()
                onConfigChanged?(config, false)
            }
        )
        rowViews[Row.heroBackdrop.rawValue].configure(
            isOn: config.heroBackdropEnabled, selected: selectedRow == Row.heroBackdrop.rawValue, animated: animated
        )
        rowViews[Row.screensaverTimeout.rawValue].configure(
            text: config.screensaverTimeout.displayName,
            steppable: true,
            selected: selectedRow == Row.screensaverTimeout.rawValue,
            onStep: { [weak self] step in
                self?.selectedRow = Row.screensaverTimeout.rawValue
                self?.cycleCurrentRow(step: step)
            }
        )
        rowViews[Row.screensaverStyle.rawValue].configure(
            text: config.screensaverStyle.displayName,
            steppable: true,
            selected: selectedRow == Row.screensaverStyle.rawValue,
            onStep: { [weak self] step in
                self?.selectedRow = Row.screensaverStyle.rawValue
                self?.cycleCurrentRow(step: step)
            }
        )
        rowViews[Row.keepScreenAwake.rawValue].configure(
            isOn: config.keepScreenAwake, selected: selectedRow == Row.keepScreenAwake.rawValue, animated: animated
        )
        rowViews[Row.soundsEnabled.rawValue].configure(
            isOn: config.soundsEnabled, selected: selectedRow == Row.soundsEnabled.rawValue, animated: animated
        )
        rowViews[Row.hapticsEnabled.rawValue].configure(
            isOn: config.hapticsEnabled, selected: selectedRow == Row.hapticsEnabled.rawValue, animated: animated
        )
        rowViews[Row.showBatteryPercentage.rawValue].configure(
            text: config.batteryDisplayMode.displayName,
            steppable: true,
            selected: selectedRow == Row.showBatteryPercentage.rawValue,
            onStep: { [weak self] step in
                self?.selectedRow = Row.showBatteryPercentage.rawValue
                self?.cycleCurrentRow(step: step)
            }
        )
    }
}

private final class FlippedClipView: NSClipView {
    override var isFlipped: Bool {
        true
    }
}
