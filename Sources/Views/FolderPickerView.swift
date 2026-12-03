import AppKit
import QuartzCore

/// Controller-, keyboard-, and mouse-navigable folder browser for selecting a games directory.
final class FolderPickerView: NSView {
    private enum EntryKind {
        case selectCurrent
        case parent(URL)
        case shortcut(title: String, url: URL, symbol: String)
        case folder(title: String, url: URL)
    }

    private struct Entry {
        let kind: EntryKind
        let title: String
        let subtitle: String?
        let symbol: String
        let isPrimary: Bool
    }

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
    private var entries: [Entry] = []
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
        fatalError()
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
        guard !rowViews.isEmpty else { return }
        let next = selectedIndex + delta
        guard next >= 0, next < rowViews.count else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        selectedIndex = next
        SoundFX.play(.focus)
        Haptics.play(.tick)
        refreshRowSelection(scrollToVisible: true)
    }

    func pageSelection(_ deltaPages: Int) {
        moveSelection(deltaPages * 5)
    }

    func confirmCurrentRow() {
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
        let homePath = FileManager.default.homeDirectoryForCurrentUser.path
        if currentURL.path == homePath {
            pathLabel.stringValue = "~"
        } else if currentURL.path.hasPrefix(homePath + "/") {
            pathLabel.stringValue = "~" + String(currentURL.path.dropFirst(homePath.count))
        } else {
            pathLabel.stringValue = currentURL.path
        }

        var initialEntries: [Entry] = [
            Entry(
                kind: .selectCurrent,
                title: "Use This Folder",
                subtitle: currentURL.lastPathComponent.isEmpty ? "/" : currentURL.lastPathComponent,
                symbol: "checkmark.circle.fill",
                isPrimary: true
            ),
        ]
        let parent = currentURL.deletingLastPathComponent()
        if parent.path != currentURL.path {
            initialEntries.append(
                Entry(
                    kind: .parent(parent),
                    title: ".. (Parent Folder)",
                    subtitle: nil,
                    symbol: "arrow.up.left.square",
                    isPrimary: false
                )
            )
        }
        if currentURL.path != "/Volumes", !currentURL.path.hasPrefix("/Volumes/") {
            initialEntries.append(
                Entry(
                    kind: .shortcut(
                        title: "Drives",
                        url: URL(fileURLWithPath: "/Volumes", isDirectory: true),
                        symbol: "externaldrive.fill"
                    ),
                    title: "External Drives",
                    subtitle: "/Volumes",
                    symbol: "externaldrive.fill",
                    isPrimary: false
                )
            )
        }

        entries = initialEntries
        selectedIndex = 0
        scrollView.contentView.setBoundsOrigin(.zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
        statusLabel.stringValue = "Loading folders…"
        statusLabel.isHidden = false
        rebuildRows()

        let targetURL = currentURL
        loadTask = Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<[URL], Error> in
                do {
                    let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey, .isHiddenKey]
                    let items = try FileManager.default.contentsOfDirectory(
                        at: targetURL,
                        includingPropertiesForKeys: keys,
                        options: [.skipsHiddenFiles]
                    )
                    var dirs = items.filter { item in
                        let values = try? item.resourceValues(forKeys: Set(keys))
                        let isDir = values?.isDirectory == true
                        let isPackage = values?.isPackage == true || item.pathExtension.lowercased() == "app"
                        return isDir && !isPackage
                    }.sorted {
                        $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending
                    }
                    if targetURL.path == "/" {
                        let volumesURL = URL(fileURLWithPath: "/Volumes", isDirectory: true)
                        if !dirs.contains(where: { $0.path == "/Volumes" }) {
                            dirs.append(volumesURL)
                            dirs.sort {
                                $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending
                            }
                        }
                    }
                    return .success(dirs)
                } catch {
                    return .failure(error)
                }
            }.value

            guard !Task.isCancelled else { return }
            switch result {
            case let .success(dirs):
                for dir in dirs {
                    self.entries.append(
                        Entry(
                            kind: .folder(title: dir.lastPathComponent, url: dir),
                            title: dir.lastPathComponent,
                            subtitle: nil,
                            symbol: "folder.fill",
                            isPrimary: false
                        )
                    )
                }
                if dirs.isEmpty {
                    self.statusLabel.stringValue = "No subfolders"
                    self.statusLabel.isHidden = false
                } else {
                    self.statusLabel.isHidden = true
                }
            case .failure:
                self.statusLabel.stringValue = "Cannot read folder"
                self.statusLabel.isHidden = false
            }
            self.rebuildRows()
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
                SoundFX.play(.focus)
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
        for (idx, row) in rowViews.enumerated() {
            row.setSelected(idx == selectedIndex)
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
        let hints: [(symbol: String, controllerText: String, keyboardText: String)] = [
            ("dpad", "Navigate", "Arrows: Navigate"),
            (controllerStatus.glyphs.a, "Open / Select", "Return: Open / Select"),
            (controllerStatus.glyphs.x, "Up", "Backspace: Up"),
            (controllerStatus.glyphs.y, "Use Folder", "Tab: Use Folder"),
            (controllerStatus.glyphs.b, "Cancel", "Esc: Cancel"),
        ]
        LauncherView.populateHintStack(
            hintsStack,
            hints: hints,
            isControllerConnected: controllerStatus.connected,
            fontSize: 15,
            glyphSize: 19
        )
    }
}

private final class ShortcutChipButton: NSView {
    private let label = NSTextField(labelWithString: "")
    private let iconView = NSImageView()
    private let onTap: () -> Void
    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false

    init(title: String, symbol: String, onTap: @escaping () -> Void) {
        self.onTap = onTap
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        translatesAutoresizingMaskIntoConstraints = false

        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 6
        row.alignment = .centerY
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        iconView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        iconView.symbolConfiguration = .init(pointSize: 12, weight: .medium)
        label.stringValue = title
        label.font = .systemFont(ofSize: 13, weight: .medium)

        row.addArrangedSubview(iconView)
        row.addArrangedSubview(label)

        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 5),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5),
        ])
        applyStyle()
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
        applyStyle()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        applyStyle()
    }

    override func mouseDown(with event: NSEvent) {
        SoundFX.play(.select)
        Haptics.play(.tick)
        onTap()
    }

    private func applyStyle() {
        layer?.backgroundColor = NSColor(white: 1.0, alpha: isHovered ? 0.14 : 0.06).cgColor
        layer?.borderColor = NSColor(white: 1.0, alpha: isHovered ? 0.30 : 0.12).cgColor
        iconView.contentTintColor = isHovered ? .white : NSColor(white: 1.0, alpha: 0.72)
        label.textColor = isHovered ? .white : NSColor(white: 1.0, alpha: 0.80)
    }
}

private final class FolderPickerRowView: NSView {
    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let isPrimary: Bool
    private var isHovered = false
    private var isRowSelected = false
    private var trackingAreaRef: NSTrackingArea?

    var onSelect: (() -> Void)?
    var onActivate: (() -> Void)?

    init(title: String, subtitle: String?, symbol: String, isPrimary: Bool) {
        self.isPrimary = isPrimary
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1.5
        translatesAutoresizingMaskIntoConstraints = false

        iconView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        iconView.symbolConfiguration = .init(pointSize: 15, weight: .medium)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconView)

        titleLabel.stringValue = title
        titleLabel.font = .systemFont(ofSize: 16, weight: isPrimary ? .semibold : .medium)
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)

        subtitleLabel.stringValue = subtitle ?? ""
        subtitleLabel.font = .systemFont(ofSize: 13, weight: .medium)
        subtitleLabel.alignment = .right
        subtitleLabel.lineBreakMode = .byTruncatingMiddle
        subtitleLabel.isHidden = (subtitle == nil)
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(subtitleLabel)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 42),
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 20),

            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: subtitleLabel.leadingAnchor, constant: -10),

            subtitleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            subtitleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            subtitleLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 220),
        ])
        applyStyle()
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
        applyStyle()
        onSelect?()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        applyStyle()
    }

    override func mouseDown(with event: NSEvent) {
        onActivate?()
    }

    func setSelected(_ selected: Bool) {
        isRowSelected = selected
        applyStyle()
    }

    private func applyStyle() {
        if isPrimary {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: isRowSelected ? 0.22 : (isHovered ? 0.14 : 0.09)).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: isRowSelected ? 0.85 : 0.25).cgColor
            iconView.contentTintColor = .white
            titleLabel.textColor = .white
            subtitleLabel.textColor = NSColor(white: 1.0, alpha: 0.75)
            return
        }
        if isRowSelected {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.11).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.65).cgColor
            iconView.contentTintColor = .white
            titleLabel.textColor = .white
            subtitleLabel.textColor = NSColor(white: 1.0, alpha: 0.72)
        } else {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: isHovered ? 0.06 : 0.03).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.07).cgColor
            iconView.contentTintColor = NSColor(white: 1.0, alpha: 0.68)
            titleLabel.textColor = NSColor(white: 1.0, alpha: 0.82)
            subtitleLabel.textColor = NSColor(white: 1.0, alpha: 0.50)
        }
    }
}
