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
    }

    var onConfigChanged: ((LauncherConfig, Bool) -> Void)?
    var onChooseCustomFolder: (() -> Void)?
    var onClose: (() -> Void)?

    private let card = NSView()
    private let titleLabel = NSTextField(labelWithString: "Settings")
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

        titleLabel.font = .systemFont(ofSize: 30, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.alignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        rowsStack.orientation = .vertical
        rowsStack.spacing = 10
        rowsStack.alignment = .leading
        rowsStack.translatesAutoresizingMaskIntoConstraints = false

        hintsStack.orientation = .horizontal
        hintsStack.spacing = 24
        hintsStack.translatesAutoresizingMaskIntoConstraints = false

        card.addSubview(titleLabel)
        card.addSubview(rowsStack)
        card.addSubview(hintsStack)

        let titles = [
            "Games Folder",
            "Custom Folder…",
            "Only nxnative Games",
            "UI Sounds",
            "Controller Haptics",
            "Keep Screen Awake"
        ]
        for title in titles {
            let row = SettingsRowView(title: title)
            rowsStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: rowsStack.widthAnchor).isActive = true
            rowViews.append(row)
        }

        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.centerYAnchor.constraint(equalTo: centerYAnchor),
            card.widthAnchor.constraint(equalToConstant: 680),

            titleLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 28),
            titleLabel.centerXAnchor.constraint(equalTo: card.centerXAnchor),

            rowsStack.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 22),
            rowsStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 28),
            rowsStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -28),

            hintsStack.topAnchor.constraint(equalTo: rowsStack.bottomAnchor, constant: 22),
            hintsStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            hintsStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -24)
        ])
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

    func activateCurrentRow(step: Int = 1) {
        guard let row = Row(rawValue: selectedRow) else { return }
        switch row {
        case .gamesDir:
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
            SoundFX.play(.check)
            Haptics.play(.tick)
            onChooseCustomFolder?()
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
        }
    }

    func updateHints(controllerStatus: ControllerStatus) {
        let hints: [(symbol: String, controllerText: String, keyboardText: String)] = [
            ("dpad", "Navigate", "Navigate (Arrows)"),
            (controllerStatus.glyphs.a, "Change", "Change (Return)"),
            (controllerStatus.glyphs.b, "Close", "Close (Esc)"),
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

        rowViews[0].configure(text: dirLabel, selected: selectedRow == 0)
        rowViews[1].configure(text: "Open Picker…", selected: selectedRow == 1)
        rowViews[2].configure(isOn: config.onlyNxnative, selected: selectedRow == 2, animated: animated)
        rowViews[3].configure(isOn: config.soundsEnabled, selected: selectedRow == 3, animated: animated)
        rowViews[4].configure(isOn: config.hapticsEnabled, selected: selectedRow == 4, animated: animated)
        rowViews[5].configure(isOn: config.keepScreenAwake, selected: selectedRow == 5, animated: animated)
    }
}

private final class ToggleSwitchView: NSView {
    private let thumb = NSView()
    private var isOn = false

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
            ? NSColor(srgbRed: 0x48 / 255.0, green: 0xBF / 255.0, blue: 0xE3 / 255.0, alpha: 1.0).cgColor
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
}

private final class SettingsRowView: NSView {
    private let titleLabel = NSTextField(labelWithString: "")
    private let valueLabel = NSTextField(labelWithString: "")
    private let toggleSwitch = ToggleSwitchView()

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

        valueLabel.font = .monospacedSystemFont(ofSize: 17, weight: .semibold)
        valueLabel.alignment = .right
        valueLabel.lineBreakMode = .byTruncatingMiddle
        valueLabel.translatesAutoresizingMaskIntoConstraints = false

        toggleSwitch.isHidden = true

        addSubview(titleLabel)
        addSubview(valueLabel)
        addSubview(toggleSwitch)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 50),

            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),

            valueLabel.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 16),
            valueLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            valueLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            valueLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 340),

            toggleSwitch.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            toggleSwitch.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(text: String, selected: Bool) {
        toggleSwitch.isHidden = true
        valueLabel.isHidden = false
        valueLabel.stringValue = text
        applySelectionStyle(selected)
    }

    func configure(isOn: Bool, selected: Bool, animated: Bool) {
        valueLabel.isHidden = true
        toggleSwitch.isHidden = false
        toggleSwitch.setOn(isOn, animated: animated)
        applySelectionStyle(selected)
    }

    private func applySelectionStyle(_ selected: Bool) {
        if selected {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.10).cgColor
            layer?.borderColor = NSColor(srgbRed: 0x48 / 255.0, green: 0xBF / 255.0, blue: 0xE3 / 255.0, alpha: 0.85).cgColor
            titleLabel.textColor = .white
            valueLabel.textColor = NSColor(srgbRed: 0x48 / 255.0, green: 0xBF / 255.0, blue: 0xE3 / 255.0, alpha: 1.0)
        } else {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.03).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.07).cgColor
            titleLabel.textColor = NSColor(white: 1.0, alpha: 0.72)
            valueLabel.textColor = NSColor(white: 1.0, alpha: 0.55)
        }
    }
}
