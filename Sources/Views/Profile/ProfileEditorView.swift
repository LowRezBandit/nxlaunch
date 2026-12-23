import AppKit
import QuartzCore

/// Streamlined, `SettingsView`-aligned profile editor (pure console pattern: all actions live in the footer hint bar).
final class ProfileEditorView: NSView {
    enum Section: Int, CaseIterable {
        case name = 0
        case avatar = 1
        case color = 2
        case slot = 3
        case ageLimit = 4
    }

    var onSave: ((_ name: String, _ avatarId: String, _ colorToken: String, _ maxAge: Int?, _ slot: Int) -> Void)?
    var onDelete: (() -> Void)?
    var onOpenNamePicker: ((_ currentName: String, _ accent: NSColor) -> Void)?
    var onOpenAvatarPicker: ((_ currentAvatarId: String, _ accent: NSColor) -> Void)?
    var onStateChanged: (() -> Void)?

    var isConfirmingDelete: Bool {
        confirmingDelete
    }

    var canDeleteProfile: Bool {
        canDelete
    }

    var primaryActionHint: String {
        if confirmingDelete {
            return "Confirm Delete"
        }
        switch focusedSection {
        case .name, .avatar:
            return "Choose"
        case .color, .slot, .ageLimit:
            return "Next"
        }
    }

    private let previewCircle = NSView()
    private let previewImage = NSImageView()
    private let previewName = NSTextField(labelWithString: "")
    private let previewSlot = NSTextField(labelWithString: "")
    private let previewRow = NSStackView()
    private let nameRow = EditorSummaryRow(title: "Name")
    private let avatarRow = EditorSummaryRow(title: "Avatar")
    private let colorRow = EditorColorRow(title: "Color", colors: ProfileAccentColor.allCases)
    private let slotRow = EditorStepperRow(title: "Player Slot")
    private let ageLimitRow = EditorStepperRow(title: "Age Limit")
    private var previewRowWidthConstraint: NSLayoutConstraint?
    private var previewCircleWidthConstraint: NSLayoutConstraint?
    private var previewCircleHeightConstraint: NSLayoutConstraint?
    private var previewImageInsets: [NSLayoutConstraint] = []
    private var currentScale: CGFloat = 1.0

    private var focusedSection: Section = .name
    private var selectedName = ProfileNameCatalog.defaultName
    private var selectedAvatarId = ProfileAvatar.defaultAvatar.id
    private var selectedColorIndex = 0
    private var selectedSlot = 1
    private var originalSlot: Int?
    private var availableSlots: [Int] = Array(ProfileStore.accountSlotRange)
    private var discoveredSlots: [Int: GameOptionsLoader.DiscoveredAccountSlot] = [:]
    private var selectedAgeLimitIndex = 0
    private var canDelete = false
    private var confirmingDelete = false

    private var currentAvatar: ProfileAvatar {
        ProfileAvatar.avatar(for: selectedAvatarId) ?? .defaultAvatar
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
        previewCircle.layer?.cornerRadius = 36
        previewCircle.layer?.cornerCurve = .continuous
        previewCircle.layer?.borderWidth = 3
        previewCircle.layer?.backgroundColor = Theme.background.cgColor
        previewCircle.translatesAutoresizingMaskIntoConstraints = false

        previewImage.imageAlignment = .alignCenter
        previewImage.imageScaling = .scaleProportionallyUpOrDown
        previewImage.translatesAutoresizingMaskIntoConstraints = false
        previewCircle.addSubview(previewImage)

        previewName.font = .systemFont(ofSize: 26, weight: .bold)
        previewName.textColor = Theme.nxWhite
        previewSlot.font = .systemFont(ofSize: 14, weight: .medium)
        previewSlot.textColor = Theme.mutedText

        let previewText = NSStackView(views: [previewName, previewSlot])
        previewText.orientation = .vertical
        previewText.alignment = .leading
        previewText.spacing = 2

        previewRow.addArrangedSubview(previewCircle)
        previewRow.addArrangedSubview(previewText)
        previewRow.orientation = .horizontal
        previewRow.alignment = .centerY
        previewRow.spacing = 16
        previewRow.translatesAutoresizingMaskIntoConstraints = false

        nameRow.onClick = { [weak self] in
            guard let self else { return }
            confirmingDelete = false
            focusedSection = .name
            refresh()
            onOpenNamePicker?(selectedName, currentColor.nsColor)
        }

        avatarRow.onClick = { [weak self] in
            guard let self else { return }
            confirmingDelete = false
            focusedSection = .avatar
            refresh()
            onOpenAvatarPicker?(selectedAvatarId, currentColor.nsColor)
        }

        colorRow.onSelectColor = { [weak self] idx in
            self?.confirmingDelete = false
            self?.focusedSection = .color
            self?.selectedColorIndex = idx
            self?.refresh()
        }

        slotRow.onStep = { [weak self] delta in
            self?.confirmingDelete = false
            self?.focusedSection = .slot
            self?.stepSlot(delta)
        }

        ageLimitRow.onStep = { [weak self] delta in
            self?.confirmingDelete = false
            self?.focusedSection = .ageLimit
            self?.stepAgeLimit(delta)
        }

        let rowsStack = NSStackView(views: [nameRow, avatarRow, colorRow, slotRow, ageLimitRow])
        rowsStack.orientation = .vertical
        rowsStack.alignment = .centerX
        rowsStack.spacing = 10
        rowsStack.translatesAutoresizingMaskIntoConstraints = false

        let root = NSStackView(views: [previewRow, rowsStack])
        root.orientation = .vertical
        root.alignment = .centerX
        root.spacing = 22
        root.translatesAutoresizingMaskIntoConstraints = false
        addSubview(root)

        let pRowW = previewRow.widthAnchor.constraint(equalToConstant: 520)
        let pCircW = previewCircle.widthAnchor.constraint(equalToConstant: 72)
        let pCircH = previewCircle.heightAnchor.constraint(equalToConstant: 72)
        let pImgL = previewImage.leadingAnchor.constraint(equalTo: previewCircle.leadingAnchor, constant: 9)
        let pImgR = previewImage.trailingAnchor.constraint(equalTo: previewCircle.trailingAnchor, constant: -9)
        let pImgT = previewImage.topAnchor.constraint(equalTo: previewCircle.topAnchor, constant: 9)
        let pImgB = previewImage.bottomAnchor.constraint(equalTo: previewCircle.bottomAnchor, constant: -9)
        previewRowWidthConstraint = pRowW
        previewCircleWidthConstraint = pCircW
        previewCircleHeightConstraint = pCircH
        previewImageInsets = [pImgL, pImgR, pImgT, pImgB]

        NSLayoutConstraint.activate([
            pRowW,
            pCircW,
            pCircH,
            pImgL,
            pImgR,
            pImgT,
            pImgB,
            root.topAnchor.constraint(equalTo: topAnchor),
            root.bottomAnchor.constraint(equalTo: bottomAnchor),
            root.leadingAnchor.constraint(equalTo: leadingAnchor),
            root.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }

    func updateScale(_ scale: CGFloat) {
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale
        let circleSize = round(72 * scale)
        previewRowWidthConstraint?.constant = round(520 * scale)
        previewCircleWidthConstraint?.constant = circleSize
        previewCircleHeightConstraint?.constant = circleSize
        previewCircle.layer?.cornerRadius = circleSize / 2
        previewCircle.layer?.borderWidth = max(2, round(3 * scale))
        previewRow.spacing = round(16 * scale)
        let pad = round(9 * scale)
        if previewImageInsets.count == 4 {
            previewImageInsets[0].constant = pad
            previewImageInsets[1].constant = -pad
            previewImageInsets[2].constant = pad
            previewImageInsets[3].constant = -pad
        }
        previewName.font = .systemFont(ofSize: round(26 * scale), weight: .bold)
        previewSlot.font = .systemFont(ofSize: round(14 * scale), weight: .medium)
        nameRow.updateScale(scale)
        avatarRow.updateScale(scale)
        colorRow.updateScale(scale)
        slotRow.updateScale(scale)
        ageLimitRow.updateScale(scale)
    }

    func configure(
        profile: PlayerProfile,
        canDelete: Bool,
        occupiedSlots: Set<Int> = [],
        discoveredSlots: [Int: GameOptionsLoader.DiscoveredAccountSlot] = [:],
        originalSlot: Int? = nil
    ) {
        self.canDelete = canDelete
        confirmingDelete = false
        focusedSection = .name
        selectedName = profile.name
        selectedAvatarId = profile.avatarId
        selectedColorIndex = ProfileAccentColor.allCases.firstIndex { $0.rawValue == profile.colorToken } ?? 0
        selectedSlot = profile.slot
        self.originalSlot = originalSlot
        let allowed = ProfileStore.accountSlotRange.filter { !occupiedSlots.contains($0) || $0 == profile.slot }
        availableSlots = allowed.isEmpty ? [profile.slot] : allowed
        self.discoveredSlots = discoveredSlots
        selectedAgeLimitIndex = ProfileAgeLimit.allCases.firstIndex(of: profile.ageLimit) ?? 0
        refresh()
    }

    func updateDiscoveredSlots(_ discovered: [Int: GameOptionsLoader.DiscoveredAccountSlot]) {
        discoveredSlots = discovered
        refresh()
    }

    func setDraftName(_ name: String) {
        selectedName = name
        focusedSection = .name
        refresh()
    }

    func setDraftAvatar(_ avatarId: String) {
        selectedAvatarId = avatarId
        focusedSection = .avatar
        refresh()
    }

    func releaseCachedImages() {
        previewImage.image = nil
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
        confirmingDelete = false
        let all = Section.allCases
        let next = (focusedSection.rawValue + delta + all.count) % all.count
        focusedSection = all[next]
        SoundFX.play(.hover)
        Haptics.play(.tick)
        refresh()
    }

    private func stepHorizontal(_ delta: Int) {
        confirmingDelete = false
        switch focusedSection {
        case .name, .avatar:
            SoundFX.play(.blocked)
            Haptics.play(.bump)
        case .color:
            let count = ProfileAccentColor.allCases.count
            selectedColorIndex = (selectedColorIndex + delta + count) % count
            SoundFX.play(.hover)
            Haptics.play(.tick)
            refresh()
        case .slot:
            stepSlot(delta)
        case .ageLimit:
            stepAgeLimit(delta)
        }
    }

    func randomize() {
        confirmingDelete = false
        let allNames = ProfileNameCatalog.allNames
        let avatars = ProfileAvatar.catalog
        let colors = ProfileAccentColor.allCases

        let prevState = (selectedName, selectedAvatarId, selectedColorIndex)
        let nextName = allNames.randomElement() ?? ProfileNameCatalog.defaultName
        let nextAvatar = avatars.randomElement()?.id ?? ProfileAvatar.defaultAvatar.id
        var nextColor = Int.random(in: 0 ..< colors.count)
        if (nextName, nextAvatar, nextColor) == prevState {
            nextColor = (nextColor + 1) % colors.count
        }

        selectedName = nextName
        selectedAvatarId = nextAvatar
        selectedColorIndex = nextColor
        SoundFX.play(.hover)
        Haptics.play(.tick)
        refresh()
    }

    func confirm() {
        if confirmingDelete {
            onDelete?()
            return
        }
        switch focusedSection {
        case .name:
            onOpenNamePicker?(selectedName, currentColor.nsColor)
        case .avatar:
            onOpenAvatarPicker?(selectedAvatarId, currentColor.nsColor)
        case .color, .slot, .ageLimit:
            advanceToNextSection()
        }
    }

    func quickSave() {
        confirmingDelete = false
        let limit = ProfileAgeLimit.allCases[selectedAgeLimitIndex].maxAge
        onSave?(selectedName, selectedAvatarId, currentColor.rawValue, limit, selectedSlot)
    }

    func requestDelete() {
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

    func cancelDeleteConfirmation() -> Bool {
        guard confirmingDelete else { return false }
        confirmingDelete = false
        SoundFX.play(.back)
        Haptics.play(.tick)
        refresh()
        return true
    }

    private func advanceToNextSection() {
        let all = Section.allCases
        if let idx = all.firstIndex(of: focusedSection), idx + 1 < all.count {
            focusedSection = all[idx + 1]
        } else {
            focusedSection = .name
        }
        SoundFX.play(.hover)
        Haptics.play(.tick)
        refresh()
    }

    private func stepSlot(_ delta: Int) {
        guard availableSlots.count > 1 else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        let currentIdx = availableSlots.firstIndex(of: selectedSlot) ?? 0
        let nextIdx = (currentIdx + delta + availableSlots.count) % availableSlots.count
        selectedSlot = availableSlots[nextIdx]
        SoundFX.play(.hover)
        Haptics.play(.tick)
        refresh()
    }

    private func slotDisplayLabel(for slot: Int) -> String {
        guard let info = discoveredSlots[slot], info.gameCount > 0 else {
            return "Slot \(slot) · Empty"
        }
        let noun = info.gameCount == 1 ? "game" : "games"
        if slot == originalSlot {
            return "Slot \(slot) · \(info.gameCount) \(noun)"
        }
        return "Slot \(slot) · Unlinked (\(info.gameCount) \(noun))"
    }

    private func stepAgeLimit(_ delta: Int) {
        let count = ProfileAgeLimit.allCases.count
        selectedAgeLimitIndex = (selectedAgeLimitIndex + delta + count) % count
        SoundFX.play(.hover)
        Haptics.play(.tick)
        refresh()
    }

    private func refresh() {
        let accent = currentColor.nsColor
        let avatar = currentAvatar

        previewCircle.layer?.borderColor = accent.withAlphaComponent(0.95).cgColor
        previewImage.image = NSImage(named: avatar.assetName)
        previewName.stringValue = selectedName
        previewSlot.stringValue = "nxnative Player \(selectedSlot)"

        nameRow.setValue(selectedName)
        nameRow.setRowState(focused: focusedSection == .name, accent: accent)

        avatarRow.setValue(avatar.displayName)
        avatarRow.setRowState(focused: focusedSection == .avatar, accent: accent)

        colorRow.updateSelection(
            selectedIndex: selectedColorIndex,
            focused: focusedSection == .color,
            accent: accent
        )

        slotRow.setValue(slotDisplayLabel(for: selectedSlot))
        slotRow.setRowState(focused: focusedSection == .slot, accent: accent)

        ageLimitRow.setValue(ProfileAgeLimit.allCases[selectedAgeLimitIndex].displayLabel)
        ageLimitRow.setRowState(focused: focusedSection == .ageLimit, accent: accent)

        onStateChanged?()
    }
}
