import AppKit
import QuartzCore

/// Controller-navigable modal overlay for configuring launcher preferences.
final class SettingsView: NSView {
    enum Row: Int, CaseIterable {
        case gamesDir
        case chooseFolder
        case onlyNxnative
        case soundsEnabled
        case hapticsEnabled
        case keepScreenAwake
        case showBatteryPercentage
        case backgroundStyle
    }

    var onConfigChanged: ((LauncherConfig, Bool) -> Void)?
    var onChooseCustomFolder: (() -> Void)?
    var onClose: (() -> Void)?

    private let card = NSView()
    private let titleLabel = NSTextField(labelWithString: "Settings")
    private let closeButton = NSButton()
    private let rowsStack = NSStackView()
    private let hintsStack = NSStackView()

    private var rowViews: [SettingsRowView] = []
    private var selectedRow = 0
    private var config = LauncherConfig.defaultConfig

    private let presetDirs = [
        "~/Applications/nxnative",
        "/Applications",
        "~/Applications"
    ]

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = NSColor(white: 0, alpha: 0.70).cgColor
        isHidden = true

        card.wantsLayer = true
        card.layer?.backgroundColor = NSColor(srgbRed: 0.105, green: 0.105, blue: 0.118, alpha: 1.0).cgColor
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

        closeButton.bezelStyle = .regularSquare
        closeButton.isBordered = false
        closeButton.title = ""
        closeButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Close Settings")
        closeButton.contentTintColor = NSColor(white: 1.0, alpha: 0.45)
        closeButton.symbolConfiguration = .init(pointSize: 20, weight: .medium)
        closeButton.target = self
        closeButton.action = #selector(handleCloseButton)
        closeButton.translatesAutoresizingMaskIntoConstraints = false

        rowsStack.orientation = .vertical
        rowsStack.spacing = 10
        rowsStack.alignment = .leading
        rowsStack.translatesAutoresizingMaskIntoConstraints = false

        hintsStack.orientation = .horizontal
        hintsStack.spacing = 24
        hintsStack.alignment = .centerY
        hintsStack.translatesAutoresizingMaskIntoConstraints = false

        card.addSubview(titleLabel)
        card.addSubview(closeButton)
        card.addSubview(rowsStack)
        card.addSubview(hintsStack)

        let sections: [(header: String, items: [String])] = [
            ("LIBRARY", [
                "Games Folder",
                "Custom Folder…",
                "Only nxnative Games",
            ]),
            ("PREFERENCES", [
                "UI Sounds",
                "Controller Haptics",
                "Keep Screen Awake",
                "Show Battery %",
            ]),
            ("APPEARANCE", [
                "Background",
            ]),
        ]

        for (sectionIndex, section) in sections.enumerated() {
            let header = makeSectionHeader(section.header)
            rowsStack.addArrangedSubview(header)
            if sectionIndex > 0, let prev = rowViews.last {
                rowsStack.setCustomSpacing(18, after: prev)
            }
            rowsStack.setCustomSpacing(8, after: header)

            for title in section.items {
                let rowIndex = rowViews.count
                let row = SettingsRowView(title: title)
                row.onSelect = { [weak self] in
                    guard let self, self.selectedRow != rowIndex else { return }
                    self.selectedRow = rowIndex
                    SoundFX.play(.focus)
                    self.refreshRows()
                }
                row.onActivate = { [weak self] in
                    guard let self else { return }
                    self.selectedRow = rowIndex
                    self.confirmCurrentRow()
                }
                rowsStack.addArrangedSubview(row)
                row.widthAnchor.constraint(equalTo: rowsStack.widthAnchor).isActive = true
                rowViews.append(row)
            }
        }

        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.centerYAnchor.constraint(equalTo: centerYAnchor),
            card.widthAnchor.constraint(equalToConstant: 720),

            titleLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 26),
            titleLabel.centerXAnchor.constraint(equalTo: card.centerXAnchor),

            closeButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -24),
            closeButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            closeButton.widthAnchor.constraint(equalToConstant: 28),
            closeButton.heightAnchor.constraint(equalToConstant: 28),

            rowsStack.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 20),
            rowsStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 32),
            rowsStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -32),

            hintsStack.topAnchor.constraint(equalTo: rowsStack.bottomAnchor, constant: 22),
            hintsStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            hintsStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -24)
        ])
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

    @objc private func handleCloseButton() {
        onClose?()
    }

    override func mouseDown(with event: NSEvent) {
        let pointInSelf = convert(event.locationInWindow, from: nil)
        if !card.frame.contains(pointInSelf) {
            onClose?()
        }
    }

    func present(with config: LauncherConfig, controllerStatus: ControllerStatus) {
        self.config = config
        selectedRow = 0
        refreshRows(animated: false)
        updateHints(controllerStatus: controllerStatus)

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
        guard !isHidden else { return }
        NSAnimationContext.runAnimationGroup(
            { ctx in
                ctx.duration = 0.15
                ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
                animator().alphaValue = 0
            },
            completionHandler: { [weak self] in
                guard let self, self.alphaValue == 0 else { return }
                self.isHidden = true
            }
        )
    }

    func moveSelection(_ delta: Int) {
        let next = selectedRow + delta
        guard next >= 0, next < rowViews.count else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        selectedRow = next
        SoundFX.play(.focus)
        Haptics.play(.tick)
        refreshRows()
    }

    private func availablePresets() -> [String] {
        var presets = presetDirs
        if LauncherConfig.nxnativeBuilderGamesDir() != nil {
            presets.append(LauncherConfig.builderSentinel)
        }
        return presets
    }

    func cycleCurrentRow(step: Int, isRepeat: Bool = false) {
        guard let row = Row(rawValue: selectedRow) else { return }
        switch row {
        case .gamesDir:
            guard !isRepeat else { return }
            let presets = availablePresets()
            let current = config.gamesDir.first ?? presets[0]
            if let idx = presets.firstIndex(of: current) {
                let nextIdx = (idx + step + presets.count) % presets.count
                config.gamesDir = [presets[nextIdx]]
            } else {
                config.gamesDir = [presets[0]]
            }
            SoundFX.play(.check)
            Haptics.play(.tick)
            refreshRows()
            onConfigChanged?(config, true)
        case .chooseFolder:
            break
        case .onlyNxnative, .soundsEnabled, .hapticsEnabled, .keepScreenAwake, .showBatteryPercentage:
            toggleRow(row)
        case .backgroundStyle:
            let options = LauncherBackgroundStyle.allCases
            if let idx = options.firstIndex(of: config.backgroundStyle) {
                let nextIdx = (idx + step + options.count) % options.count
                config.backgroundStyle = options[nextIdx]
            } else {
                config.backgroundStyle = .dynamic
            }
            SoundFX.play(.check)
            Haptics.play(.tick)
            refreshRows()
            onConfigChanged?(config, false)
        }
    }

    func confirmCurrentRow() {
        guard let row = Row(rawValue: selectedRow) else { return }
        switch row {
        case .gamesDir, .backgroundStyle:
            // Horizontal pickers are changed with Left/Right; A confirms without advancing
            SoundFX.play(.check)
            Haptics.play(.tick)
        case .chooseFolder:
            SoundFX.play(.check)
            Haptics.play(.tick)
            onChooseCustomFolder?()
        case .onlyNxnative, .soundsEnabled, .hapticsEnabled, .keepScreenAwake, .showBatteryPercentage:
            toggleRow(row)
        }
    }

    private func toggleRow(_ row: Row) {
        switch row {
        case .onlyNxnative:
            config.onlyNxnative.toggle()
            SoundFX.play(config.onlyNxnative ? .toggleOn : .toggleOff)
            Haptics.play(.tick)
            refreshRows()
            onConfigChanged?(config, true)
        case .soundsEnabled:
            config.soundsEnabled.toggle()
            SoundFX.isEnabled = config.soundsEnabled
            SoundFX.play(config.soundsEnabled ? .toggleOn : .toggleOff)
            Haptics.play(.tick)
            refreshRows()
            onConfigChanged?(config, false)
        case .hapticsEnabled:
            config.hapticsEnabled.toggle()
            Haptics.isEnabled = config.hapticsEnabled
            SoundFX.play(config.hapticsEnabled ? .toggleOn : .toggleOff)
            Haptics.play(.tick)
            refreshRows()
            onConfigChanged?(config, false)
        case .keepScreenAwake:
            config.keepScreenAwake.toggle()
            SoundFX.play(config.keepScreenAwake ? .toggleOn : .toggleOff)
            Haptics.play(.tick)
            refreshRows()
            onConfigChanged?(config, false)
        case .showBatteryPercentage:
            config.showBatteryPercentage.toggle()
            SoundFX.play(config.showBatteryPercentage ? .toggleOn : .toggleOff)
            Haptics.play(.tick)
            refreshRows()
            onConfigChanged?(config, false)
        case .gamesDir, .chooseFolder, .backgroundStyle:
            break
        }
    }

    func updateHints(controllerStatus: ControllerStatus) {
        let hints: [(symbol: String, controllerText: String, keyboardText: String)] = [
            ("dpad", "Navigate / Cycle", "Arrows: Navigate / Cycle"),
            (controllerStatus.glyphs.a, "Select / Toggle", "Return: Select / Toggle"),
            (controllerStatus.glyphs.b, "Close", "Esc: Close"),
        ]
        LauncherView.populateHintStack(hintsStack, hints: hints, isControllerConnected: controllerStatus.connected)
    }

    func updateGamesDir(_ path: String) {
        config.gamesDir = [path]
        refreshRows()
        onConfigChanged?(config, true)
    }

    private func refreshRows(animated: Bool = true) {
        let rawDir = config.gamesDir.first ?? "~/Applications/nxnative"
        let dirLabel: String
        if rawDir == LauncherConfig.builderSentinel {
            let resolved = LauncherConfig.nxnativeBuilderGamesDir() ?? "/Applications"
            dirLabel = "nxCompile (\(resolved))"
        } else {
            dirLabel = rawDir
        }

        rowViews[0].configure(
            text: dirLabel,
            steppable: true,
            selected: selectedRow == 0,
            onStep: { [weak self] step in
                guard let self else { return }
                self.selectedRow = Row.gamesDir.rawValue
                self.cycleCurrentRow(step: step)
            }
        )
        rowViews[1].configure(text: "Open Picker…", steppable: false, selected: selectedRow == 1)
        rowViews[2].configure(isOn: config.onlyNxnative, selected: selectedRow == 2, animated: animated)
        rowViews[3].configure(isOn: config.soundsEnabled, selected: selectedRow == 3, animated: animated)
        rowViews[4].configure(isOn: config.hapticsEnabled, selected: selectedRow == 4, animated: animated)
        rowViews[5].configure(isOn: config.keepScreenAwake, selected: selectedRow == 5, animated: animated)
        rowViews[6].configure(isOn: config.showBatteryPercentage, selected: selectedRow == 6, animated: animated)
        rowViews[7].configure(
            backgroundStyle: config.backgroundStyle,
            selected: selectedRow == 7,
            onSelect: { [weak self] style in
                guard let self else { return }
                self.selectedRow = Row.backgroundStyle.rawValue
                self.config.backgroundStyle = style
                SoundFX.play(.check)
                Haptics.play(.tick)
                self.refreshRows()
                self.onConfigChanged?(self.config, false)
            }
        )
    }
}

private final class ToggleSwitchView: NSView {
    private let thumb = NSView()
    private var isOn = false
    var onToggle: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 13
        layer?.cornerCurve = .continuous
        translatesAutoresizingMaskIntoConstraints = false

        thumb.wantsLayer = true
        thumb.layer?.cornerRadius = 10
        thumb.layer?.backgroundColor = NSColor.white.cgColor
        thumb.layer?.shadowColor = NSColor.black.cgColor
        thumb.layer?.shadowOpacity = 0.25
        thumb.layer?.shadowRadius = 2
        thumb.layer?.shadowOffset = CGSize(width: 0, height: -1)
        addSubview(thumb)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 46),
            heightAnchor.constraint(equalToConstant: 26),
        ])
        applyState(animated: false)
    }

    required init?(coder: NSCoder) { fatalError() }

    func setOn(_ on: Bool, animated: Bool) {
        isOn = on
        applyState(animated: animated)
    }

    private func applyState(animated: Bool) {
        let trackColor = isOn
            ? NSColor(white: 1.0, alpha: 0.42).cgColor
            : NSColor(white: 1.0, alpha: 0.16).cgColor
        let thumbFrame = NSRect(x: isOn ? 23 : 3, y: 3, width: 20, height: 20)

        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.16
                ctx.allowsImplicitAnimation = true
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                layer?.backgroundColor = trackColor
                thumb.animator().frame = thumbFrame
            }
        } else {
            layer?.backgroundColor = trackColor
            thumb.frame = thumbFrame
        }
    }

    override func mouseDown(with event: NSEvent) {
        onToggle?()
    }
}

private final class BackgroundPickerView: NSView {
    private var optionViews: [(style: LauncherBackgroundStyle, view: NSView)] = []
    private var dynamicLabel = NSTextField(labelWithString: "Dynamic")
    var onSelect: ((LauncherBackgroundStyle) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.spacing = 6
        stack.alignment = .centerY
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])

        for style in LauncherBackgroundStyle.allCases {
            let item = SwatchOptionView(style: style) { [weak self] chosen in
                self?.onSelect?(chosen)
            }
            if style == .dynamic {
                dynamicLabel.font = .systemFont(ofSize: 13, weight: .semibold)
                dynamicLabel.alignment = .center
                dynamicLabel.translatesAutoresizingMaskIntoConstraints = false
                item.addSubview(dynamicLabel)
                NSLayoutConstraint.activate([
                    item.heightAnchor.constraint(equalToConstant: 24),
                    item.widthAnchor.constraint(equalToConstant: 68),
                    dynamicLabel.centerXAnchor.constraint(equalTo: item.centerXAnchor),
                    dynamicLabel.centerYAnchor.constraint(equalTo: item.centerYAnchor)
                ])
                item.layer?.cornerRadius = 12
                item.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.12).cgColor
            } else {
                NSLayoutConstraint.activate([
                    item.widthAnchor.constraint(equalToConstant: 18),
                    item.heightAnchor.constraint(equalToConstant: 18)
                ])
                item.layer?.cornerRadius = 9
                item.layer?.backgroundColor = style.swatchColor?.cgColor
            }
            item.layer?.cornerCurve = .continuous
            stack.addArrangedSubview(item)
            optionViews.append((style, item))
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    func setSelected(_ selectedStyle: LauncherBackgroundStyle, rowSelected: Bool) {
        let accent = NSColor(srgbRed: 0xF8 / 255.0, green: 0xF9 / 255.0, blue: 0xFA / 255.0, alpha: 1.0)
        for (style, view) in optionViews {
            let isCurrent = style == selectedStyle
            if style == .dynamic {
                dynamicLabel.textColor = isCurrent
                    ? .white
                    : NSColor(white: 1.0, alpha: 0.60)
                view.layer?.borderWidth = isCurrent ? 2 : 1
                view.layer?.borderColor = isCurrent
                    ? (rowSelected ? accent.cgColor : NSColor(white: 1.0, alpha: 0.75).cgColor)
                    : NSColor(white: 1.0, alpha: 0.18).cgColor
            } else {
                view.layer?.borderWidth = isCurrent ? 2.5 : 1
                view.layer?.borderColor = isCurrent
                    ? (rowSelected ? accent.cgColor : NSColor(white: 1.0, alpha: 0.75).cgColor)
                    : NSColor(white: 1.0, alpha: 0.25).cgColor
            }
        }
    }
}

private final class SwatchOptionView: NSView {
    private let style: LauncherBackgroundStyle
    private let onTap: (LauncherBackgroundStyle) -> Void

    init(style: LauncherBackgroundStyle, onTap: @escaping (LauncherBackgroundStyle) -> Void) {
        self.style = style
        self.onTap = onTap
        super.init(frame: .zero)
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false
    }

    required init?(coder: NSCoder) { fatalError() }

    override func mouseDown(with event: NSEvent) {
        onTap(style)
    }
}

private final class SettingsRowView: NSView {
    private let titleLabel = NSTextField(labelWithString: "")
    private let valueStack = NSStackView()
    private let prevButton = NSButton()
    private let valueLabel = NSTextField(labelWithString: "")
    private let nextButton = NSButton()
    private let toggleSwitch = ToggleSwitchView()
    private let backgroundPicker = BackgroundPickerView()
    private var isHovered = false
    private var isRowSelected = false
    private var trackingAreaRef: NSTrackingArea?

    var onSelect: (() -> Void)?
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
        titleLabel.font = .systemFont(ofSize: 20, weight: .medium)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        prevButton.bezelStyle = .regularSquare
        prevButton.isBordered = false
        prevButton.title = ""
        prevButton.image = NSImage(systemSymbolName: "chevron.left", accessibilityDescription: "Previous")
        prevButton.symbolConfiguration = .init(pointSize: 14, weight: .semibold)
        prevButton.target = self
        prevButton.action = #selector(handlePrev)

        nextButton.bezelStyle = .regularSquare
        nextButton.isBordered = false
        nextButton.title = ""
        nextButton.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: "Next")
        nextButton.symbolConfiguration = .init(pointSize: 14, weight: .semibold)
        nextButton.target = self
        nextButton.action = #selector(handleNext)

        valueLabel.font = .systemFont(ofSize: 18, weight: .medium)
        valueLabel.alignment = .right
        valueLabel.lineBreakMode = .byTruncatingMiddle
        valueLabel.translatesAutoresizingMaskIntoConstraints = false

        valueStack.orientation = .horizontal
        valueStack.spacing = 6
        valueStack.alignment = .centerY
        valueStack.translatesAutoresizingMaskIntoConstraints = false
        valueStack.addArrangedSubview(prevButton)
        valueStack.addArrangedSubview(valueLabel)
        valueStack.addArrangedSubview(nextButton)

        toggleSwitch.isHidden = true
        toggleSwitch.onToggle = { [weak self] in
            self?.onActivate?()
        }
        backgroundPicker.isHidden = true

        addSubview(titleLabel)
        addSubview(valueStack)
        addSubview(toggleSwitch)
        addSubview(backgroundPicker)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 50),

            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),

            valueStack.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 16),
            valueStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            valueStack.centerYAnchor.constraint(equalTo: centerYAnchor),
            valueLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 330),

            toggleSwitch.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            toggleSwitch.centerYAnchor.constraint(equalTo: centerYAnchor),

            backgroundPicker.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            backgroundPicker.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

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
        applySelectionStyle(isRowSelected)
        onSelect?()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        applySelectionStyle(isRowSelected)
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

    func configure(
        text: String,
        steppable: Bool = false,
        selected: Bool,
        onStep: ((Int) -> Void)? = nil
    ) {
        toggleSwitch.isHidden = true
        backgroundPicker.isHidden = true
        valueStack.isHidden = false
        prevButton.isHidden = !steppable
        nextButton.isHidden = !steppable
        self.onStep = onStep
        valueLabel.stringValue = text
        applySelectionStyle(selected)
    }

    func configure(isOn: Bool, selected: Bool, animated: Bool) {
        valueStack.isHidden = true
        backgroundPicker.isHidden = true
        toggleSwitch.isHidden = false
        toggleSwitch.setOn(isOn, animated: animated)
        applySelectionStyle(selected)
    }

    func configure(
        backgroundStyle: LauncherBackgroundStyle,
        selected: Bool,
        onSelect: @escaping (LauncherBackgroundStyle) -> Void
    ) {
        valueStack.isHidden = true
        toggleSwitch.isHidden = true
        backgroundPicker.isHidden = false
        backgroundPicker.onSelect = onSelect
        backgroundPicker.setSelected(backgroundStyle, rowSelected: selected)
        applySelectionStyle(selected)
    }

    private func applySelectionStyle(_ selected: Bool) {
        isRowSelected = selected
        if selected {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.10).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.65).cgColor
            titleLabel.textColor = .white
            valueLabel.textColor = NSColor(srgbRed: 0xF8 / 255.0, green: 0xF9 / 255.0, blue: 0xFA / 255.0, alpha: 0.95)
            prevButton.contentTintColor = NSColor(white: 1.0, alpha: 0.75)
            nextButton.contentTintColor = NSColor(white: 1.0, alpha: 0.75)
        } else {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: isHovered ? 0.06 : 0.03).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.07).cgColor
            titleLabel.textColor = NSColor(white: 1.0, alpha: 0.78)
            valueLabel.textColor = NSColor(white: 1.0, alpha: 0.60)
            prevButton.contentTintColor = NSColor(white: 1.0, alpha: 0.45)
            nextButton.contentTintColor = NSColor(white: 1.0, alpha: 0.45)
        }
    }
}
