import AppKit
import QuartzCore

/// Reusable tabbed drill-in picker for choosing a profile name or avatar without mutating the editor draft on browse.
final class ProfilePickerView: NSView {
    enum Mode {
        case name
        case avatar
    }

    var onSelectName: ((String) -> Void)?
    var onSelectAvatar: ((String) -> Void)?

    private let tabBar = NSStackView()
    private let tabLeftGlyph = HintStackBuilder.makeTabShoulderGlyph(accessibilityDescription: "Previous Tab")
    private let tabRightGlyph = HintStackBuilder.makeTabShoulderGlyph(accessibilityDescription: "Next Tab")
    private let gridStack = NSStackView()
    private var lastControllerStatus: ControllerStatus?

    private var mode: Mode = .name
    private var accentColor: NSColor = ProfileAccentColor.cyan.nsColor

    private var tabButtons: [TabButtonView] = []
    private var nameTiles: [NameOptionTile] = []
    private var avatarTiles: [AvatarOptionTile] = []

    private var activeTabIndex = 0
    private var focusedItemIndex = 0
    private var committedName = ProfileNameCatalog.defaultName
    private var committedAvatarId = ProfileAvatar.defaultAvatar.id
    private var currentScale: CGFloat = 1.0
    private var minWidthConstraint: NSLayoutConstraint?
    private var tabBarHeightConstraint: NSLayoutConstraint?

    private var columns: Int {
        mode == .avatar ? 4 : 3
    }

    private var currentItemCount: Int {
        switch mode {
        case .name:
            ProfileNameCategory.allCases[activeTabIndex].names.count
        case .avatar:
            ProfileAvatar.avatars(in: ProfileAvatarCategory.allCases[activeTabIndex]).count
        }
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

        tabBar.orientation = .horizontal
        tabBar.spacing = 8
        tabBar.alignment = .centerY
        tabBar.translatesAutoresizingMaskIntoConstraints = false

        gridStack.orientation = .vertical
        gridStack.spacing = 10
        gridStack.alignment = .centerX
        gridStack.translatesAutoresizingMaskIntoConstraints = false

        addSubview(tabBar)
        addSubview(gridStack)

        let gridGuide = NSLayoutGuide()
        addLayoutGuide(gridGuide)

        let minW = widthAnchor.constraint(greaterThanOrEqualToConstant: 560)
        let tabH = tabBar.heightAnchor.constraint(equalToConstant: 36)
        minWidthConstraint = minW
        tabBarHeightConstraint = tabH

        NSLayoutConstraint.activate([
            minW,

            tabBar.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            tabBar.centerXAnchor.constraint(equalTo: centerXAnchor),
            tabH,

            gridGuide.topAnchor.constraint(equalTo: tabBar.bottomAnchor, constant: 18),
            gridGuide.bottomAnchor.constraint(equalTo: bottomAnchor),
            gridGuide.leadingAnchor.constraint(equalTo: leadingAnchor),
            gridGuide.trailingAnchor.constraint(equalTo: trailingAnchor),

            gridStack.centerXAnchor.constraint(equalTo: centerXAnchor),
            gridStack.topAnchor.constraint(equalTo: gridGuide.topAnchor),
            gridStack.bottomAnchor.constraint(lessThanOrEqualTo: gridGuide.bottomAnchor),
        ])
    }

    func updateScale(_ scale: CGFloat) {
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale
        minWidthConstraint?.constant = round(560 * scale)
        tabBarHeightConstraint?.constant = round(36 * scale)
        tabBar.spacing = round(8 * scale)
        let gridGap = round((mode == .avatar ? 12 : 10) * scale)
        gridStack.spacing = gridGap
        for rowView in gridStack.arrangedSubviews {
            if let rowStack = rowView as? NSStackView {
                rowStack.spacing = gridGap
            }
        }
        for button in tabButtons {
            button.updateScale(scale)
        }
        if let status = lastControllerStatus {
            HintStackBuilder.updateTabShoulderGlyph(
                tabLeftGlyph, symbol: status.glyphs.lb, isVisible: status.connected, scale: scale
            )
            HintStackBuilder.updateTabShoulderGlyph(
                tabRightGlyph, symbol: status.glyphs.rb, isVisible: status.connected, scale: scale
            )
        }
        for tile in nameTiles {
            tile.updateScale(scale)
        }
        for tile in avatarTiles {
            tile.updateScale(scale)
        }
    }

    func configureNamePicker(selectedName: String, accent: NSColor) {
        releaseCachedImages()
        mode = .name
        committedName = selectedName
        accentColor = accent

        let categories = ProfileNameCategory.allCases
        activeTabIndex = categories.firstIndex { $0.names.contains(selectedName) } ?? 0
        focusedItemIndex = categories[activeTabIndex].names.firstIndex(of: selectedName) ?? 0
        rebuildTabs()
        rebuildGrid()
    }

    func configureAvatarPicker(selectedAvatarId: String, accent: NSColor) {
        mode = .avatar
        committedAvatarId = selectedAvatarId
        accentColor = accent

        let categories = ProfileAvatarCategory.allCases
        let avatar = ProfileAvatar.avatar(for: selectedAvatarId) ?? .defaultAvatar
        activeTabIndex = categories.firstIndex(of: avatar.category) ?? 0
        focusedItemIndex = ProfileAvatar.avatars(in: categories[activeTabIndex]).firstIndex { $0.id == avatar.id } ?? 0
        rebuildTabs()
        rebuildGrid()
    }

    func releaseCachedImages() {
        for tile in avatarTiles {
            tile.releaseCachedImage()
        }
    }

    func switchTab(_ delta: Int) {
        let tabCount = mode == .name ? ProfileNameCategory.allCases.count : ProfileAvatarCategory.allCases.count
        guard tabCount > 0 else { return }
        activeTabIndex = (activeTabIndex + delta + tabCount) % tabCount
        focusedItemIndex = defaultFocusIndexForActiveTab()
        SoundFX.play(.hover)
        Haptics.play(.tick)
        refreshTabStyles()
        rebuildGrid()
    }

    func navigate(_ dir: NavDirection) {
        let count = currentItemCount
        guard count > 0 else { return }
        let cols = columns
        var next = focusedItemIndex

        switch dir {
        case .left:
            if focusedItemIndex % cols > 0 {
                next = focusedItemIndex - 1
            } else {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
                return
            }
        case .right:
            if focusedItemIndex % cols < cols - 1, focusedItemIndex + 1 < count {
                next = focusedItemIndex + 1
            } else {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
                return
            }
        case .up:
            if focusedItemIndex - cols >= 0 {
                next = focusedItemIndex - cols
            } else {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
                return
            }
        case .down:
            if focusedItemIndex + cols < count {
                next = focusedItemIndex + cols
            } else {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
                return
            }
        }

        focusedItemIndex = next
        SoundFX.play(.hover)
        Haptics.play(.tick)
        refreshGridFocus()
    }

    func shuffleInTab() {
        let count = currentItemCount
        guard count > 1 else { return }
        var next = Int.random(in: 0 ..< count)
        if next == focusedItemIndex {
            next = (next + 1) % count
        }
        focusedItemIndex = next
        SoundFX.play(.hover)
        Haptics.play(.tick)
        refreshGridFocus()
    }

    func confirm() {
        switch mode {
        case .name:
            let names = ProfileNameCategory.allCases[activeTabIndex].names
            guard names.indices.contains(focusedItemIndex) else { return }
            onSelectName?(names[focusedItemIndex])
        case .avatar:
            let avatars = ProfileAvatar.avatars(in: ProfileAvatarCategory.allCases[activeTabIndex])
            guard avatars.indices.contains(focusedItemIndex) else { return }
            onSelectAvatar?(avatars[focusedItemIndex].id)
        }
    }

    private func defaultFocusIndexForActiveTab() -> Int {
        switch mode {
        case .name:
            ProfileNameCategory.allCases[activeTabIndex].names.firstIndex(of: committedName) ?? 0
        case .avatar:
            ProfileAvatar.avatars(in: ProfileAvatarCategory.allCases[activeTabIndex])
                .firstIndex { $0.id == committedAvatarId } ?? 0
        }
    }

    func updateControllerStatus(_ status: ControllerStatus) {
        lastControllerStatus = status
        HintStackBuilder.updateTabShoulderGlyph(
            tabLeftGlyph, symbol: status.glyphs.lb, isVisible: status.connected, scale: currentScale
        )
        HintStackBuilder.updateTabShoulderGlyph(
            tabRightGlyph, symbol: status.glyphs.rb, isVisible: status.connected, scale: currentScale
        )
    }

    private func rebuildTabs() {
        tabBar.removeAllArrangedSubviews()
        tabButtons.removeAll()
        tabBar.addArrangedSubview(tabLeftGlyph)

        let titles: [String] = switch mode {
        case .name:
            ProfileNameCategory.allCases.map(\.rawValue)
        case .avatar:
            ProfileAvatarCategory.allCases.map(\.rawValue)
        }

        for (idx, title) in titles.enumerated() {
            let button = TabButtonView(title: title, accentColor: accentColor)
            button.updateScale(currentScale)
            button.onClick = { [weak self] in
                guard let self, activeTabIndex != idx else { return }
                activeTabIndex = idx
                focusedItemIndex = defaultFocusIndexForActiveTab()
                SoundFX.play(.hover)
                Haptics.play(.tick)
                refreshTabStyles()
                rebuildGrid()
            }
            tabButtons.append(button)
            tabBar.addArrangedSubview(button)
        }
        tabBar.addArrangedSubview(tabRightGlyph)
        refreshTabStyles()
    }

    private func refreshTabStyles() {
        for (idx, button) in tabButtons.enumerated() {
            button.setSelected(idx == activeTabIndex, accent: accentColor)
        }
    }

    private func rebuildGrid() {
        gridStack.removeAllArrangedSubviews()
        nameTiles.removeAll()
        avatarTiles.removeAll()

        switch mode {
        case .name:
            buildNameGrid()
        case .avatar:
            buildAvatarGrid()
        }
        refreshGridFocus()
    }

    private func buildNameGrid() {
        let gap = round(10 * currentScale)
        gridStack.spacing = gap
        let names = ProfileNameCategory.allCases[activeTabIndex].names
        let rows = (names.count + columns - 1) / columns
        for rowIdx in 0 ..< rows {
            let row = NSStackView()
            row.orientation = .horizontal
            row.spacing = gap
            for colIdx in 0 ..< columns {
                let idx = rowIdx * columns + colIdx
                guard names.indices.contains(idx) else { continue }
                let tile = NameOptionTile(name: names[idx])
                tile.updateScale(currentScale)
                tile.onClick = { [weak self] in
                    self?.focusedItemIndex = idx
                    self?.confirm()
                }
                nameTiles.append(tile)
                row.addArrangedSubview(tile)
            }
            gridStack.addArrangedSubview(row)
        }
    }

    private func buildAvatarGrid() {
        let gap = round(12 * currentScale)
        gridStack.spacing = gap
        let avatars = ProfileAvatar.avatars(in: ProfileAvatarCategory.allCases[activeTabIndex])
        let rows = (avatars.count + columns - 1) / columns
        for rowIdx in 0 ..< rows {
            let row = NSStackView()
            row.orientation = .horizontal
            row.spacing = gap
            for colIdx in 0 ..< columns {
                let idx = rowIdx * columns + colIdx
                guard avatars.indices.contains(idx) else { continue }
                let tile = AvatarOptionTile(avatar: avatars[idx])
                tile.updateScale(currentScale)
                tile.reloadImage()
                tile.onClick = { [weak self] in
                    self?.focusedItemIndex = idx
                    self?.confirm()
                }
                avatarTiles.append(tile)
                row.addArrangedSubview(tile)
            }
            gridStack.addArrangedSubview(row)
        }
    }

    private func refreshGridFocus() {
        switch mode {
        case .name:
            let names = ProfileNameCategory.allCases[activeTabIndex].names
            for (idx, tile) in nameTiles.enumerated() {
                tile.setState(
                    focused: idx == focusedItemIndex,
                    selected: names.indices.contains(idx) && names[idx] == committedName,
                    accent: accentColor
                )
            }
        case .avatar:
            let avatars = ProfileAvatar.avatars(in: ProfileAvatarCategory.allCases[activeTabIndex])
            for (idx, tile) in avatarTiles.enumerated() {
                tile.setState(
                    focused: idx == focusedItemIndex,
                    selected: avatars.indices.contains(idx) && avatars[idx].id == committedAvatarId,
                    accent: accentColor
                )
            }
        }
    }
}
