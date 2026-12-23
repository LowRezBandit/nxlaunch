import AppKit
import QuartzCore

/// Controller-, keyboard-, and mouse-navigable folder browser for selecting a games directory.
final class FolderPickerView: NSView {
    var onSelectFolder: ((URL) -> Void)?
    var onCancel: (() -> Void)?

    private let modalShell = ModalCardOverlayView(scrimAlpha: 0.78, dismissOnBackdropClick: true)

    private var card: NSView {
        modalShell.card
    }

    private let titleLabel = NSTextField(labelWithString: "Choose Games Folder")
    private let closeButton = ModalCloseButton(accessibilityDescription: "Cancel")
    private let pathPill = NSView()
    private let pathLabel = NSTextField(labelWithString: "")
    private let shortcutsStack = NSStackView()
    private let scrollView = NSScrollView()
    private let listContainer = FlippedView()
    private let listStack = NSStackView()
    private let statusLabel = NSTextField(labelWithString: "")
    private let hintsStack = NSStackView()

    private var currentURL: URL = FileManager.default.homeDirectoryForCurrentUser
    private var entries: [FolderPickerEntry] = []
    private var shortcutButtons: [ShortcutChipButton] = []
    private var shortcutURLs: [URL] = []
    private var isShortcutRowFocused = false
    private var focusedShortcutIndex = 0
    private var rowViews: [FolderPickerRowView] = []
    private var selectedIndex = 0
    private var currentScale: CGFloat = 1.0
    private var cardWidthConstraint: NSLayoutConstraint?
    private var scrollHeightConstraint: NSLayoutConstraint?
    private var titleTopConstraint: NSLayoutConstraint?
    private var closeTrailingConstraint: NSLayoutConstraint?
    private var hintsTopConstraint: NSLayoutConstraint?
    private var hintsBottomConstraint: NSLayoutConstraint?
    private var controllerStatus = ControllerStatus(connected: false, batteryText: nil, glyphs: ControllerGlyphs())
    private var loadTask: Task<Void, Never>?
    private var mouseGuard = MouseJitterGuard()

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
    }

    override func layout() {
        super.layout()
        mouseGuard.reset()
        let scale = UIScale.factor(for: bounds.size)
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale

        let targetW = round(720 * scale)
        cardWidthConstraint?.constant = bounds.width > 0 ? min(targetW, bounds.width - 64) : targetW
        titleLabel.font = .systemFont(ofSize: round(24 * scale), weight: .semibold)
        titleTopConstraint?.constant = round(22 * scale)
        closeButton.updateScale(scale)
        closeTrailingConstraint?.constant = -round(24 * scale)
        pathPill.layer?.cornerRadius = round(10 * scale)
        pathLabel.font = .monospacedSystemFont(ofSize: round(13 * scale), weight: .medium)
        shortcutsStack.spacing = round(8 * scale)
        for constraint in pathPill.constraints where constraint.firstItem === pathLabel {
            switch constraint.firstAttribute {
            case .top: constraint.constant = round(8 * scale)
            case .bottom: constraint.constant = -round(8 * scale)
            case .leading: constraint.constant = round(12 * scale)
            case .trailing: constraint.constant = -round(12 * scale)
            default: break
            }
        }
        for constraint in card.constraints {
            if constraint.firstItem === pathPill, constraint.firstAttribute == .top {
                constraint.constant = round(14 * scale)
            } else if constraint.firstItem === shortcutsStack, constraint.firstAttribute == .top {
                constraint.constant = round(10 * scale)
            } else if constraint.firstItem === scrollView, constraint.firstAttribute == .top {
                constraint.constant = round(12 * scale)
            } else if constraint.firstItem === pathPill || constraint.firstItem === shortcutsStack || constraint.firstItem === scrollView {
                if constraint.firstAttribute == .leading {
                    constraint.constant = round(28 * scale)
                } else if constraint.firstAttribute == .trailing {
                    constraint.constant = -round(28 * scale)
                }
            }
        }
        for btn in shortcutButtons {
            btn.updateScale(scale)
        }
        listStack.spacing = round(6 * scale)
        scrollHeightConstraint?.constant = round(320 * scale)
        statusLabel.font = .systemFont(ofSize: round(14 * scale), weight: .medium)
        hintsStack.spacing = round(18 * scale)
        hintsTopConstraint?.constant = round(18 * scale)
        hintsBottomConstraint?.constant = -round(22 * scale)
        for row in rowViews {
            row.updateScale(scale)
        }
        updateHints()
    }

    private func setup() {
        isHidden = true

        modalShell.onBackdropClick = { [weak self] in
            self?.handleCancel()
        }
        modalShell.install(in: self)

        titleLabel.font = .systemFont(ofSize: 24, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.alignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        closeButton.onClose = { [weak self] in
            self?.handleCancel()
        }

        pathPill.wantsLayer = true
        pathPill.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.06).cgColor
        pathPill.layer?.borderColor = NSColor(white: 1.0, alpha: 0.10).cgColor
        pathPill.layer?.borderWidth = 1
        pathPill.layer?.cornerRadius = 10
        pathPill.layer?.cornerCurve = .continuous
        pathPill.translatesAutoresizingMaskIntoConstraints = false

        pathLabel.font = .monospacedSystemFont(ofSize: 13, weight: .medium)
        pathLabel.textColor = NSColor(white: 1.0, alpha: 0.78)
        pathLabel.lineBreakMode = .byTruncatingMiddle
        pathLabel.translatesAutoresizingMaskIntoConstraints = false
        pathPill.addSubview(pathLabel)

        shortcutsStack.orientation = .horizontal
        shortcutsStack.spacing = 8
        shortcutsStack.alignment = .centerY
        shortcutsStack.translatesAutoresizingMaskIntoConstraints = false

        let homeURL = FileManager.default.homeDirectoryForCurrentUser
        let shortcuts: [(String, URL, String)] = [
            ("Home", homeURL, "house.fill"),
            ("User Apps", homeURL.appendingPathComponent("Applications", isDirectory: true), "folder.fill"),
            ("Applications", URL(fileURLWithPath: "/Applications", isDirectory: true), "square.grid.2x2.fill"),
            ("Drives", URL(fileURLWithPath: "/Volumes", isDirectory: true), "externaldrive.fill"),
        ]
        for (title, url, symbol) in shortcuts {
            let btn = ShortcutChipButton(title: title, symbol: symbol) { [weak self] in
                self?.navigateTo(url)
            }
            shortcutsStack.addArrangedSubview(btn)
            shortcutButtons.append(btn)
            shortcutURLs.append(url)
        }

        scrollView.wantsLayer = true
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        listContainer.translatesAutoresizingMaskIntoConstraints = false
        listStack.wantsLayer = true
        listStack.orientation = .vertical
        listStack.spacing = 6
        listStack.alignment = .leading
        listStack.translatesAutoresizingMaskIntoConstraints = false
        listContainer.addSubview(listStack)
        scrollView.documentView = listContainer

        statusLabel.font = .systemFont(ofSize: 14, weight: .medium)
        statusLabel.textColor = NSColor(white: 1.0, alpha: 0.55)
        statusLabel.alignment = .center
        statusLabel.isHidden = true
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        hintsStack.orientation = .horizontal
        hintsStack.spacing = 18
        hintsStack.alignment = .centerY
        hintsStack.translatesAutoresizingMaskIntoConstraints = false

        card.addSubview(titleLabel)
        card.addSubview(closeButton)
        card.addSubview(pathPill)
        card.addSubview(shortcutsStack)
        card.addSubview(scrollView)
        card.addSubview(statusLabel)
        card.addSubview(hintsStack)

        let cardW = card.widthAnchor.constraint(equalToConstant: 720)
        let titleTop = titleLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 22)
        let closeTrail = closeButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -24)
        let scrollH = scrollView.heightAnchor.constraint(equalToConstant: 320)
        let hintsTop = hintsStack.topAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: 18)
        let hintsBot = hintsStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -22)
        cardWidthConstraint = cardW
        titleTopConstraint = titleTop
        closeTrailingConstraint = closeTrail
        scrollHeightConstraint = scrollH
        hintsTopConstraint = hintsTop
        hintsBottomConstraint = hintsBot

        NSLayoutConstraint.activate([
            cardW,

            titleTop,
            titleLabel.centerXAnchor.constraint(equalTo: card.centerXAnchor),

            closeTrail,
            closeButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),

            pathPill.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 14),
            pathPill.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 28),
            pathPill.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -28),

            pathLabel.topAnchor.constraint(equalTo: pathPill.topAnchor, constant: 8),
            pathLabel.bottomAnchor.constraint(equalTo: pathPill.bottomAnchor, constant: -8),
            pathLabel.leadingAnchor.constraint(equalTo: pathPill.leadingAnchor, constant: 12),
            pathLabel.trailingAnchor.constraint(equalTo: pathPill.trailingAnchor, constant: -12),

            shortcutsStack.topAnchor.constraint(equalTo: pathPill.bottomAnchor, constant: 10),
            shortcutsStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 28),

            scrollView.topAnchor.constraint(equalTo: shortcutsStack.bottomAnchor, constant: 12),
            scrollView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 28),
            scrollView.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -28),
            scrollH,

            listContainer.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),
            listStack.topAnchor.constraint(equalTo: listContainer.topAnchor),
            listStack.leadingAnchor.constraint(equalTo: listContainer.leadingAnchor),
            listStack.trailingAnchor.constraint(equalTo: listContainer.trailingAnchor),
            listStack.bottomAnchor.constraint(equalTo: listContainer.bottomAnchor),

            statusLabel.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            statusLabel.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor, constant: 24),

            hintsTop,
            hintsStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            hintsBot,
        ])
    }

    func present(initialURL: URL?, controllerStatus: ControllerStatus) {
        self.controllerStatus = controllerStatus
        mouseGuard.reset()
        let fm = FileManager.default
        var start = initialURL ?? fm.homeDirectoryForCurrentUser
        var isDir: ObjCBool = false
        if !fm.fileExists(atPath: start.path, isDirectory: &isDir) || !isDir.boolValue {
            start = fm.homeDirectoryForCurrentUser
        }

        updateHints()
        navigateTo(start)
        modalShell.present(in: self)
    }

    func setScrimVisible(_ visible: Bool) {
        modalShell.setScrimVisible(visible)
    }

    func dismiss() {
        loadTask?.cancel()
        modalShell.dismiss(from: self)
    }

    func updateControllerStatus(_ status: ControllerStatus) {
        controllerStatus = status
        updateHints()
    }

    func moveSelection(_ delta: Int) {
        if isShortcutRowFocused {
            if delta > 0 {
                isShortcutRowFocused = false
                SoundFX.play(.hover)
                Haptics.play(.tick)
                refreshRowSelection(scrollToVisible: true)
            } else {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
            }
            return
        }
        guard !rowViews.isEmpty else { return }
        let next = selectedIndex + delta
        if next < 0 {
            if !shortcutButtons.isEmpty {
                isShortcutRowFocused = true
                SoundFX.play(.hover)
                Haptics.play(.tick)
                refreshRowSelection(scrollToVisible: false)
            } else {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
            }
            return
        }
        guard next < rowViews.count else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        selectedIndex = next
        SoundFX.play(.hover)
        Haptics.play(.tick)
        refreshRowSelection(scrollToVisible: true)
    }

    func moveHorizontal(_ delta: Int) {
        if isShortcutRowFocused {
            let next = focusedShortcutIndex + delta
            guard shortcutButtons.indices.contains(next) else {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
                return
            }
            focusedShortcutIndex = next
            SoundFX.play(.hover)
            Haptics.play(.tick)
            refreshRowSelection(scrollToVisible: false)
            return
        }
        if delta < 0 {
            goUp()
        } else {
            confirmCurrentRow()
        }
    }

    func pageSelection(_ deltaPages: Int) {
        moveSelection(deltaPages * 5)
    }

    func confirmCurrentRow() {
        if isShortcutRowFocused {
            guard shortcutURLs.indices.contains(focusedShortcutIndex) else { return }
            SoundFX.play(.select)
            Haptics.play(.tick)
            navigateTo(shortcutURLs[focusedShortcutIndex])
            return
        }
        guard entries.indices.contains(selectedIndex) else { return }
        switch entries[selectedIndex].kind {
        case .selectCurrent:
            selectCurrentFolder()
        case let .parent(url), let .shortcut(_, url, _), let .folder(_, url):
            SoundFX.play(.select)
            Haptics.play(.tick)
            navigateTo(url)
        }
    }

    func goUp() {
        let parent = currentURL.deletingLastPathComponent()
        guard parent.path != currentURL.path else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        SoundFX.play(.back)
        Haptics.play(.tick)
        navigateTo(parent)
    }

    func selectCurrentFolder() {
        SoundFX.play(.select)
        Haptics.play(.tick)
        onSelectFolder?(currentURL)
    }

    @objc func handleCancel() {
        SoundFX.play(.cancel)
        Haptics.play(.tick)
        onCancel?()
    }

    private func navigateTo(_ url: URL, transition: ModalTransitionDirection? = nil) {
        loadTask?.cancel()
        let previousURL = currentURL
        currentURL = url.standardizedFileURL
        let resolvedTransition: ModalTransitionDirection = if let transition {
            transition
        } else if currentURL.path == previousURL.path {
            .crossfade
        } else if currentURL.path.hasPrefix(previousURL.path) {
            .forward
        } else if previousURL.path.hasPrefix(currentURL.path) {
            .back
        } else {
            .crossfade
        }
        pathLabel.stringValue = FolderBrowserLoader.displayPath(for: currentURL)
        entries = FolderBrowserLoader.initialEntries(for: currentURL)
        isShortcutRowFocused = false
        selectedIndex = 0
        scrollView.contentView.setBoundsOrigin(.zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
        statusLabel.stringValue = "Loading folders…"
        statusLabel.isHidden = false

        let targetURL = currentURL
        loadTask = Task { [weak self] in
            let result = await FolderBrowserLoader.loadSubdirectories(at: targetURL)
            guard !Task.isCancelled, let self else { return }
            switch result {
            case let .success(dirs):
                for dir in dirs {
                    entries.append(
                        FolderPickerEntry(
                            kind: .folder(title: dir.lastPathComponent, url: dir),
                            title: dir.lastPathComponent,
                            subtitle: nil,
                            symbol: "folder.fill",
                            isPrimary: false
                        )
                    )
                }
                if dirs.isEmpty {
                    statusLabel.stringValue = "No subfolders"
                    statusLabel.isHidden = false
                } else {
                    statusLabel.isHidden = true
                }
            case .failure:
                statusLabel.stringValue = "Cannot read folder"
                statusLabel.isHidden = false
            }
            if window != nil, !isHidden {
                listStack.layer?.animateContentTransition(direction: resolvedTransition, duration: 0.16)
            }
            rebuildRows()
        }
    }

    private func rebuildRows() {
        for arrangedSubview in listStack.arrangedSubviews {
            listStack.removeArrangedSubview(arrangedSubview)
            arrangedSubview.removeFromSuperview()
        }
        rowViews.removeAll()

        for (idx, entry) in entries.enumerated() {
            let row = FolderPickerRowView(
                title: entry.title,
                subtitle: entry.subtitle,
                symbol: entry.symbol,
                isPrimary: entry.isPrimary
            )
            row.updateScale(currentScale)
            row.onSelect = { [weak self] in
                guard let self, mouseGuard.shouldAcceptHover(), selectedIndex != idx else { return }
                selectedIndex = idx
                SoundFX.play(.hover)
                refreshRowSelection(scrollToVisible: false)
            }
            row.onActivate = { [weak self] in
                guard let self else { return }
                selectedIndex = idx
                confirmCurrentRow()
            }
            listStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: listStack.widthAnchor).isActive = true
            rowViews.append(row)
        }

        refreshRowSelection(scrollToVisible: true)
    }

    private func refreshRowSelection(scrollToVisible: Bool) {
        for (idx, btn) in shortcutButtons.enumerated() {
            btn.setFocused(isShortcutRowFocused && idx == focusedShortcutIndex)
        }
        for (idx, row) in rowViews.enumerated() {
            row.setSelected(!isShortcutRowFocused && idx == selectedIndex)
        }
        if scrollToVisible, rowViews.indices.contains(selectedIndex) {
            layoutSubtreeIfNeeded()
            scrollView.scrollSubviewIntoView(rowViews[selectedIndex], in: listContainer, padding: 6)
        }
    }

    private func updateHints() {
        let hints = [
            HintStackBuilder.item(symbol: "dpad", label: "Navigate", key: "Arrows"),
            HintStackBuilder.item(
                symbol: controllerStatus.glyphs.a, label: "Open / Select", key: "Return",
                action: { [weak self] in self?.confirmCurrentRow() }
            ),
            HintStackBuilder.item(
                symbol: controllerStatus.glyphs.x, label: "Up", key: "Backspace",
                action: { [weak self] in self?.goUp() }
            ),
            HintStackBuilder.item(
                symbol: controllerStatus.glyphs.y, label: "Use Folder", key: "Space",
                action: { [weak self] in self?.selectCurrentFolder() }
            ),
            HintStackBuilder.item(
                symbol: controllerStatus.glyphs.b, label: "Cancel", key: "Esc",
                action: { [weak self] in self?.handleCancel() }
            ),
        ]
        HintStackBuilder.populateHintStack(
            hintsStack,
            hints: hints,
            isControllerConnected: controllerStatus.connected,
            fontSize: round(15 * currentScale),
            glyphSize: round(19 * currentScale)
        )
    }
}
