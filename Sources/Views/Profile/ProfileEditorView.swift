import AppKit
import QuartzCore

/// Controller-first editor for creating or editing a player profile (prebaked name, 24 Fluent emojis, accent color).
final class ProfileEditorView: NSView {
    enum Section: Int, CaseIterable {
        case category = 0
        case name = 1
        case avatar = 2
        case color = 3
        case actions = 4
    }

    var onSave: ((_ name: String, _ avatarId: String, _ colorToken: String) -> Void)?
    var onCancel: (() -> Void)?
    var onDelete: (() -> Void)?

    private let previewCircle = NSView()
    private let previewImage = NSImageView()
    private let previewName = NSTextField(labelWithString: "")
    private let previewSlot = NSTextField(labelWithString: "")
    private let categoryLabel = NSTextField(labelWithString: "")
    private let nameValueLabel = NSTextField(labelWithString: "")
    private let avatarGrid = NSStackView()
    private var avatarCells: [AvatarPickerCell] = []
    private let colorRow = NSStackView()
    private var colorSwatches: [ColorSwatchCell] = []
    private let categoryRowBox = NSView()
    private let nameRowBox = NSView()
    private let saveButton = EditorPillButton(title: "Save")
    private let cancelButton = EditorPillButton(title: "Cancel")
    private let deleteButton = EditorPillButton(title: "Delete")

    private var focusedSection: Section = .name
    private var selectedCategoryIndex = 0
    private var selectedNameIndex = 0
    private var selectedAvatarIndex = 0
    private var selectedColorIndex = 0
    private var selectedActionIndex = 0
    private var canDelete = false
    private var confirmingDelete = false

    private var currentCategory: ProfileNameCategory {
        ProfileNameCategory.allCases[selectedCategoryIndex]
    }

    private var currentName: String {
        let names = currentCategory.names
        return names.indices.contains(selectedNameIndex) ? names[selectedNameIndex] : ProfileNameCatalog.defaultName
    }

    private var currentAvatar: ProfileAvatar {
        ProfileAvatar.catalog[selectedAvatarIndex]
    }

    private var currentColor: ProfileAccentColor {
        ProfileAccentColor.allCases[selectedColorIndex]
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
        translatesAutoresizingMaskIntoConstraints = false

        previewCircle.wantsLayer = true
        previewCircle.layer?.cornerRadius = 32
        previewCircle.layer?.cornerCurve = .continuous
        previewCircle.layer?.borderWidth = 3
        previewCircle.layer?.backgroundColor = Theme.background.cgColor
        previewCircle.translatesAutoresizingMaskIntoConstraints = false

        previewImage.imageAlignment = .alignCenter
        previewImage.imageScaling = .scaleProportionallyUpOrDown
        previewImage.translatesAutoresizingMaskIntoConstraints = false
        previewCircle.addSubview(previewImage)

        previewName.font = .systemFont(ofSize: 22, weight: .bold)
        previewName.textColor = Theme.nxWhite
        previewSlot.font = .systemFont(ofSize: 12, weight: .semibold)
        previewSlot.textColor = Theme.mutedText

        let previewText = NSStackView(views: [previewName, previewSlot])
        previewText.orientation = .vertical
        previewText.alignment = .leading
        previewText.spacing = 2
        let previewRow = NSStackView(views: [previewCircle, previewText])
        previewRow.orientation = .horizontal
        previewRow.alignment = .centerY
        previewRow.spacing = 14

        setupSelectorRow(box: categoryRowBox, title: "NAME GROUP", valueLabel: categoryLabel, stepAction: { [weak self] dir in
            self?.focusedSection = .category
            self?.stepCategory(dir)
        })
        setupSelectorRow(box: nameRowBox, title: "NAME", valueLabel: nameValueLabel, stepAction: { [weak self] dir in
            self?.focusedSection = .name
            self?.stepName(dir)
        })

        // 6x4 Fluent UI Emoji avatar grid
        avatarGrid.orientation = .vertical
        avatarGrid.spacing = 8
        avatarGrid.alignment = .centerX
        let columns = 6
        for rowIdx in 0 ..< 4 {
            let row = NSStackView()
            row.orientation = .horizontal
            row.spacing = 8
            for colIdx in 0 ..< columns {
                let idx = rowIdx * columns + colIdx
                guard ProfileAvatar.catalog.indices.contains(idx) else { continue }
                let cell = AvatarPickerCell(avatar: ProfileAvatar.catalog[idx])
                cell.onClick = { [weak self] in
                    self?.focusedSection = .avatar
                    self?.selectedAvatarIndex = idx
                    self?.refresh()
                }
                avatarCells.append(cell)
                row.addArrangedSubview(cell)
            }
            avatarGrid.addArrangedSubview(row)
        }

        // Accent color swatches
        colorRow.orientation = .horizontal
        colorRow.spacing = 10
        colorRow.alignment = .centerY
        for (idx, color) in ProfileAccentColor.allCases.enumerated() {
            let swatch = ColorSwatchCell(color: color)
            swatch.onClick = { [weak self] in
                self?.focusedSection = .color
                self?.selectedColorIndex = idx
                self?.refresh()
            }
            colorSwatches.append(swatch)
            colorRow.addArrangedSubview(swatch)
        }

        saveButton.onClick = { [weak self] in self?.triggerSave() }
        cancelButton.onClick = { [weak self] in self?.onCancel?() }
        deleteButton.onClick = { [weak self] in self?.triggerDelete() }

        let actionRow = NSStackView(views: [saveButton, cancelButton, deleteButton])
        actionRow.orientation = .horizontal
        actionRow.spacing = 12
        actionRow.alignment = .centerY

        let root = NSStackView(views: [
            previewRow,
            categoryRowBox,
            nameRowBox,
            makeSectionLabel("AVATAR"),
            avatarGrid,
            makeSectionLabel("COLOR"),
            colorRow,
            actionRow,
        ])
        root.orientation = .vertical
        root.alignment = .centerX
        root.spacing = 10
        root.setCustomSpacing(14, after: previewRow)
        root.setCustomSpacing(6, after: avatarGrid)
        root.setCustomSpacing(16, after: colorRow)
        root.translatesAutoresizingMaskIntoConstraints = false
        addSubview(root)

        NSLayoutConstraint.activate([
            previewCircle.widthAnchor.constraint(equalToConstant: 64),
            previewCircle.heightAnchor.constraint(equalToConstant: 64),
            previewImage.leadingAnchor.constraint(equalTo: previewCircle.leadingAnchor, constant: 8),
            previewImage.trailingAnchor.constraint(equalTo: previewCircle.trailingAnchor, constant: -8),
            previewImage.topAnchor.constraint(equalTo: previewCircle.topAnchor, constant: 8),
            previewImage.bottomAnchor.constraint(equalTo: previewCircle.bottomAnchor, constant: -8),
            categoryRowBox.widthAnchor.constraint(equalToConstant: 440),
            categoryRowBox.heightAnchor.constraint(equalToConstant: 42),
            nameRowBox.widthAnchor.constraint(equalToConstant: 440),
            nameRowBox.heightAnchor.constraint(equalToConstant: 42),
            root.topAnchor.constraint(equalTo: topAnchor),
            root.bottomAnchor.constraint(equalTo: bottomAnchor),
            root.leadingAnchor.constraint(equalTo: leadingAnchor),
            root.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }

    private func makeSectionLabel(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 11, weight: .bold)
        label.textColor = Theme.mutedText
        return label
    }

    private func setupSelectorRow(
        box: NSView,
        title: String,
        valueLabel: NSTextField,
        stepAction: @escaping (Int) -> Void
    ) {
        box.wantsLayer = true
        box.layer?.cornerRadius = 12
        box.layer?.cornerCurve = .continuous
        box.layer?.borderWidth = 1.5
        box.translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 12, weight: .bold)
        titleLabel.textColor = Theme.mutedText

        valueLabel.font = .systemFont(ofSize: 16, weight: .semibold)
        valueLabel.textColor = Theme.nxWhite

        let prev = StepArrowButton(direction: -1) { stepAction(-1) }
        let next = StepArrowButton(direction: 1) { stepAction(1) }

        let controls = NSStackView(views: [prev, valueLabel, next])
        controls.orientation = .horizontal
        controls.spacing = 10
        controls.alignment = .centerY

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        controls.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(titleLabel)
        box.addSubview(controls)

        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 14),
            titleLabel.centerYAnchor.constraint(equalTo: box.centerYAnchor),
            controls.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -10),
            controls.centerYAnchor.constraint(equalTo: box.centerYAnchor),
        ])
    }

    func configure(profile: PlayerProfile, canDelete: Bool) {
        self.canDelete = canDelete
        confirmingDelete = false
        focusedSection = .name
        selectedActionIndex = 0

        selectedCategoryIndex = ProfileNameCategory.allCases.firstIndex { $0.names.contains(profile.name) } ?? 0
        selectedNameIndex = currentCategory.names.firstIndex(of: profile.name) ?? 0
        selectedAvatarIndex = ProfileAvatar.catalog.firstIndex { $0.id == profile.avatarId } ?? 0
        selectedColorIndex = ProfileAccentColor.allCases.firstIndex { $0.rawValue == profile.colorToken } ?? 0
        previewSlot.stringValue = "PLAYER SLOT \(profile.slot)"
        deleteButton.isHidden = !canDelete
        refresh()
    }

    func navigate(_ dir: NavDirection) {
        switch dir {
        case .up: moveSection(-1)
        case .down: moveSection(1)
        case .left: stepHorizontal(-1)
        case .right: stepHorizontal(1)
        }
    }

    private func moveSection(_ delta: Int) {
        if focusedSection == .avatar {
            let nextIdx = selectedAvatarIndex + delta * 6
            if ProfileAvatar.catalog.indices.contains(nextIdx) {
                selectedAvatarIndex = nextIdx
                SoundFX.play(.hover)
                Haptics.play(.tick)
                refresh()
                return
            }
        }
        let all = Section.allCases
        let next = (focusedSection.rawValue + delta + all.count) % all.count
        focusedSection = all[next]
        SoundFX.play(.hover)
        Haptics.play(.tick)
        refresh()
    }

    private func stepHorizontal(_ delta: Int) {
        switch focusedSection {
        case .category: stepCategory(delta)
        case .name: stepName(delta)
        case .avatar:
            let count = ProfileAvatar.catalog.count
            selectedAvatarIndex = (selectedAvatarIndex + delta + count) % count
            SoundFX.play(.hover)
            Haptics.play(.tick)
            refresh()
        case .color:
            let count = ProfileAccentColor.allCases.count
            selectedColorIndex = (selectedColorIndex + delta + count) % count
            SoundFX.play(.hover)
            Haptics.play(.tick)
            refresh()
        case .actions:
            let maxIdx = canDelete ? 2 : 1
            selectedActionIndex = (selectedActionIndex + delta + (maxIdx + 1)) % (maxIdx + 1)
            confirmingDelete = false
            SoundFX.play(.hover)
            Haptics.play(.tick)
            refresh()
        }
    }

    private func stepCategory(_ delta: Int) {
        let count = ProfileNameCategory.allCases.count
        selectedCategoryIndex = (selectedCategoryIndex + delta + count) % count
        selectedNameIndex = 0
        SoundFX.play(.hover)
        Haptics.play(.tick)
        refresh()
    }

    private func stepName(_ delta: Int) {
        let names = currentCategory.names
        selectedNameIndex = (selectedNameIndex + delta + names.count) % names.count
        SoundFX.play(.hover)
        Haptics.play(.tick)
        refresh()
    }

    func confirm() {
        switch focusedSection {
        case .actions:
            if selectedActionIndex == 0 {
                triggerSave()
            } else if selectedActionIndex == 1 {
                onCancel?()
            } else if canDelete {
                triggerDelete()
            }
        default:
            triggerSave()
        }
    }

    private func triggerSave() {
        onSave?(currentName, currentAvatar.id, currentColor.rawValue)
    }

    private func triggerDelete() {
        guard canDelete else { return }
        if !confirmingDelete {
            confirmingDelete = true
            SoundFX.play(.checkpoint)
            Haptics.play(.bump)
            refresh()
            return
        }
        onDelete?()
    }

    private func refresh() {
        let accent = currentColor.nsColor
        previewCircle.layer?.borderColor = accent.withAlphaComponent(0.95).cgColor
        previewImage.image = NSImage(named: currentAvatar.assetName)
        previewName.stringValue = currentName
        categoryLabel.stringValue = currentCategory.rawValue
        nameValueLabel.stringValue = currentName

        categoryRowBox.layer?.backgroundColor = NSColor(white: 1.0, alpha: focusedSection == .category ? 0.12 : 0.04).cgColor
        categoryRowBox.layer?.borderColor = focusedSection == .category ? accent.cgColor : Theme.subtleBorder.cgColor
        nameRowBox.layer?.backgroundColor = NSColor(white: 1.0, alpha: focusedSection == .name ? 0.12 : 0.04).cgColor
        nameRowBox.layer?.borderColor = focusedSection == .name ? accent.cgColor : Theme.subtleBorder.cgColor

        for (idx, cell) in avatarCells.enumerated() {
            cell.setState(selected: idx == selectedAvatarIndex, focused: focusedSection == .avatar && idx == selectedAvatarIndex, accent: accent)
        }
        for (idx, swatch) in colorSwatches.enumerated() {
            swatch.setState(selected: idx == selectedColorIndex, focused: focusedSection == .color && idx == selectedColorIndex)
        }

        deleteButton.setTitle(confirmingDelete ? "Confirm?" : "Delete")
        saveButton.setState(focused: focusedSection == .actions && selectedActionIndex == 0, tint: accent, primary: true)
        cancelButton.setState(focused: focusedSection == .actions && selectedActionIndex == 1, tint: Theme.nxWhite, primary: false)
        deleteButton.setState(focused: focusedSection == .actions && selectedActionIndex == 2, tint: ProfileAccentColor.coral.nsColor, primary: confirmingDelete)
    }
}

private final class AvatarPickerCell: NSView {
    var onClick: (() -> Void)?
    private let imageView = NSImageView()

    init(avatar: ProfileAvatar) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 2
        translatesAutoresizingMaskIntoConstraints = false
        toolTip = avatar.displayName
        imageView.image = NSImage(named: avatar.assetName)
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(imageView)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 48),
            heightAnchor.constraint(equalToConstant: 48),
            imageView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            imageView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            imageView.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            imageView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setState(selected: Bool, focused: Bool, accent: NSColor) {
        layer?.backgroundColor = NSColor(white: 1.0, alpha: focused ? 0.16 : (selected ? 0.10 : 0.03)).cgColor
        layer?.borderColor = focused ? accent.cgColor : (selected ? Theme.nxWhite.withAlphaComponent(0.55).cgColor : NSColor.clear.cgColor)
    }

    override func mouseDown(with event: NSEvent) {
        onClick?()
    }
}

private final class ColorSwatchCell: NSView {
    var onClick: (() -> Void)?
    private let dot = NSView()

    init(color: ProfileAccentColor) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 16
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 2
        translatesAutoresizingMaskIntoConstraints = false
        toolTip = color.displayName
        dot.wantsLayer = true
        dot.layer?.cornerRadius = 11
        dot.layer?.backgroundColor = color.nsColor.cgColor
        dot.translatesAutoresizingMaskIntoConstraints = false
        addSubview(dot)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 32),
            heightAnchor.constraint(equalToConstant: 32),
            dot.widthAnchor.constraint(equalToConstant: 22),
            dot.heightAnchor.constraint(equalToConstant: 22),
            dot.centerXAnchor.constraint(equalTo: centerXAnchor),
            dot.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setState(selected: Bool, focused: Bool) {
        layer?.borderColor = focused ? NSColor.white.cgColor : (selected ? Theme.nxWhite.withAlphaComponent(0.55).cgColor : NSColor.clear.cgColor)
    }

    override func mouseDown(with event: NSEvent) {
        onClick?()
    }
}

private final class StepArrowButton: NSView {
    private let onTap: () -> Void
    private let icon = NSImageView()

    init(direction: Int, onTap: @escaping () -> Void) {
        self.onTap = onTap
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        icon.image = NSImage(systemSymbolName: direction < 0 ? "chevron.left" : "chevron.right", accessibilityDescription: nil)
        icon.symbolConfiguration = .init(pointSize: 13, weight: .semibold)
        icon.contentTintColor = Theme.mutedText
        icon.translatesAutoresizingMaskIntoConstraints = false
        addSubview(icon)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 24),
            heightAnchor.constraint(equalToConstant: 24),
            icon.centerXAnchor.constraint(equalTo: centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func mouseDown(with event: NSEvent) {
        onTap()
    }
}

private final class EditorPillButton: NSView {
    var onClick: (() -> Void)?
    private let label = NSTextField(labelWithString: "")

    init(title: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1.5
        translatesAutoresizingMaskIntoConstraints = false
        label.stringValue = title
        label.font = .systemFont(ofSize: 15, weight: .semibold)
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 36),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setTitle(_ title: String) {
        label.stringValue = title
    }

    func setState(focused: Bool, tint: NSColor, primary: Bool) {
        if primary {
            layer?.backgroundColor = tint.withAlphaComponent(focused ? 0.35 : 0.22).cgColor
            layer?.borderColor = tint.withAlphaComponent(focused ? 1.0 : 0.65).cgColor
            label.textColor = .white
        } else {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: focused ? 0.14 : 0.05).cgColor
            layer?.borderColor = focused ? tint.withAlphaComponent(0.90).cgColor : Theme.subtleBorder.cgColor
            label.textColor = focused ? .white : Theme.nxWhite.withAlphaComponent(0.85)
        }
    }

    override func mouseDown(with event: NSEvent) {
        onClick?()
    }
}
