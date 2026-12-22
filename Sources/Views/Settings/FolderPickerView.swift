import AppKit
import QuartzCore

/// Controller-, keyboard-, and mouse-navigable folder browser for selecting a games directory.
final class FolderPickerView: NSView {
    var onSelectFolder: ((URL) -> Void)?
    var onCancel: (() -> Void)?

    private let card = NSView()
    private let titleLabel = NSTextField(labelWithString: "Choose Games Folder")
    private let closeButton = NSButton()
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
    private var controllerStatus = ControllerStatus(connected: false, batteryText: nil, glyphs: ControllerGlyphs())
    private var loadTask: Task<Void, Never>?
    private var lastMouseLocation: NSPoint?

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
        lastMouseLocation = NSEvent.mouseLocation
    }

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = NSColor(white: 0, alpha: 0.78).cgColor
        isHidden = true

        card.wantsLayer = true
        card.layer?.backgroundColor = NSColor(srgbRed: 0.105, green: 0.105, blue: 0.118, alpha: 1.0).cgColor
        card.layer?.cornerRadius = 24
        card.layer?.cornerCurve = .continuous
        card.layer?.borderWidth = 1
        card.layer?.borderColor = NSColor(white: 1.0, alpha: 0.12).cgColor
        card.translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)

        titleLabel.font = .systemFont(ofSize: 24, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.alignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        closeButton.bezelStyle = .regularSquare
        closeButton.isBordered = false
        closeButton.title = ""
        closeButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Cancel")
        closeButton.contentTintColor = NSColor(white: 1.0, alpha: 0.45)
        closeButton.symbolConfiguration = .init(pointSize: 20, weight: .medium)
        closeButton.target = self
        closeButton.action = #selector(handleCancel)
        closeButton.translatesAutoresizingMaskIntoConstraints = false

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

        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        listContainer.translatesAutoresizingMaskIntoConstraints = false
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

        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.centerYAnchor.constraint(equalTo: centerYAnchor),
            card.widthAnchor.constraint(equalToConstant: 720),

            titleLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 22),
            titleLabel.centerXAnchor.constraint(equalTo: card.centerXAnchor),

            closeButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -24),
            closeButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            closeButton.widthAnchor.constraint(equalToConstant: 28),
            closeButton.heightAnchor.constraint(equalToConstant: 28),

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
            scrollView.heightAnchor.constraint(equalToConstant: 320),

            listContainer.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),
            listStack.topAnchor.constraint(equalTo: listContainer.topAnchor),
            listStack.leadingAnchor.constraint(equalTo: listContainer.leadingAnchor),
            listStack.trailingAnchor.constraint(equalTo: listContainer.trailingAnchor),
            listStack.bottomAnchor.constraint(equalTo: listContainer.bottomAnchor),

            statusLabel.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            statusLabel.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor, constant: 24),

            hintsStack.topAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: 18),
            hintsStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            hintsStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -22),
        ])
    }

    func present(initialURL: URL?, controllerStatus: ControllerStatus) {
        self.controllerStatus = controllerStatus
        lastMouseLocation = NSEvent.mouseLocation
        let fm = FileManager.default
        var start = initialURL ?? fm.homeDirectoryForCurrentUser
        var isDir: ObjCBool = false
        if !fm.fileExists(atPath: start.path, isDirectory: &isDir) || !isDir.boolValue {
            start = fm.homeDirectoryForCurrentUser
        }

        updateHints()
        navigateTo(start)

        alphaValue = 0
        isHidden = false
        layoutSubtreeIfNeeded()

        let size = card.bounds.size
        let startScale: CGFloat = 0.94
        let startTransform = CGAffineTransform(
            translationX: size.width * (1 - startScale) / 2,
            y: size.height * (1 - startScale) / 2
        ).scaledBy(x: startScale, y: startScale)
        if let cardLayer = card.layer {
            cardLayer.setAffineTransform(.identity)
            let anim = CABasicAnimation(keyPath: "transform")
            anim.fromValue = NSValue(caTransform3D: CATransform3DMakeAffineTransform(startTransform))
            anim.toValue = NSValue(caTransform3D: CATransform3DIdentity)
            anim.duration = 0.20
            anim.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            anim.fillMode = .backwards
            cardLayer.add(anim, forKey: "transform")
        }

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().alphaValue = 1
        }
    }

    func dismiss() {
        loadTask?.cancel()
        guard !isHidden else { return }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.15
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            animator().alphaValue = 0
        } completionHandler: { [weak self] in
            guard let self, alphaValue == 0 else { return }
            isHidden = true
        }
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

    private func navigateTo(_ url: URL) {
        loadTask?.cancel()
        currentURL = url.standardizedFileURL
        pathLabel.stringValue = FolderBrowserLoader.displayPath(for: currentURL)
        entries = FolderBrowserLoader.initialEntries(for: currentURL)
        isShortcutRowFocused = false
        selectedIndex = 0
        scrollView.contentView.setBoundsOrigin(.zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
        statusLabel.stringValue = "Loading folders…"
        statusLabel.isHidden = false
        rebuildRows()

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
            row.onSelect = { [weak self] in
                guard let self else { return }
                let currentMouse = NSEvent.mouseLocation
                if let last = lastMouseLocation,
                   hypot(currentMouse.x - last.x, currentMouse.y - last.y) <= 1.0
                {
                    return
                }
                lastMouseLocation = currentMouse
                guard selectedIndex != idx else { return }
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
            let row = rowViews[selectedIndex]
            let rowFrame = row.convert(row.bounds, to: listContainer)
            let viewH = scrollView.contentView.bounds.height
            let totalH = listContainer.frame.height
            let maxScrollY = max(0, totalH - viewH)
            let curY = scrollView.contentView.bounds.origin.y
            var nextY = curY
            if rowFrame.minY - 6 < curY {
                nextY = max(0, rowFrame.minY - 6)
            } else if rowFrame.maxY + 6 > curY + viewH {
                nextY = min(maxScrollY, rowFrame.maxY + 6 - viewH)
            }
            if abs(nextY - curY) > 0.5 {
                scrollView.contentView.setBoundsOrigin(NSPoint(x: 0, y: nextY))
                scrollView.reflectScrolledClipView(scrollView.contentView)
            }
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
            fontSize: 15,
            glyphSize: 19
        )
    }
}
