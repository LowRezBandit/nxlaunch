import AppKit

/// Step 4 ("Customize Experience") onboarding panel reusing `SettingsRowView` for full UI parity.
final class OnboardingExperienceView: NSView {
    enum Row: Int, CaseIterable {
        case fullscreen
        case backgroundStyle
        case onlineMetadata
        case heroBackdrop
        case soundsEnabled
        case hapticsEnabled
    }

    var onSelectRow: ((Int) -> Bool)?
    var onActivateRow: ((Row) -> Void)?
    var onSelectBackgroundStyle: ((LauncherBackgroundStyle) -> Void)?

    private let stack = NSStackView()
    private let fullscreenRow = SettingsRowView(title: "Full-Screen Mode")
    private let backgroundRow = SettingsRowView(title: "Background Theme")
    private let onlineMetadataRow = SettingsRowView(title: "Online Artwork & Details")
    private let heroBackdropRow = SettingsRowView(title: "Hero Backdrop")
    private let soundsRow = SettingsRowView(title: "UI Sounds")
    private let hapticsRow = SettingsRowView(title: "Haptic Feedback")

    private var rows: [SettingsRowView] {
        [fullscreenRow, backgroundRow, onlineMetadataRow, heroBackdropRow, soundsRow, hapticsRow]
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

        stack.orientation = .vertical
        stack.spacing = 10
        stack.alignment = .centerX
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        let title = NSTextField(labelWithString: "Customize Experience")
        title.font = .systemFont(ofSize: 28, weight: .semibold)
        title.textColor = .white
        title.alignment = .center

        let subtitle = NSTextField(
            wrappingLabelWithString: "Pick how nxLaunch looks and feels right out of the box. You can tweak everything anytime in Settings."
        )
        subtitle.font = .systemFont(ofSize: 16, weight: .regular)
        subtitle.textColor = NSColor(white: 1.0, alpha: 0.65)
        subtitle.isSelectable = false
        subtitle.alignment = .center
        subtitle.preferredMaxLayoutWidth = 560

        stack.addArrangedSubview(title)
        stack.setCustomSpacing(6, after: title)
        stack.addArrangedSubview(subtitle)
        stack.setCustomSpacing(18, after: subtitle)

        for (index, row) in rows.enumerated() {
            let typedRow = Row(rawValue: index)
            row.onSelect = { [weak self] in
                self?.onSelectRow?(index) ?? false
            }
            row.onActivate = { [weak self] in
                guard let typedRow else { return }
                self?.onActivateRow?(typedRow)
            }
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }

    func update(config: LauncherConfig, selectedIndex: Int, animated: Bool = false) {
        fullscreenRow.configure(isOn: config.fullscreen, selected: selectedIndex == Row.fullscreen.rawValue, animated: animated)
        backgroundRow.configure(
            backgroundStyle: config.backgroundStyle,
            selected: selectedIndex == Row.backgroundStyle.rawValue,
            onSelect: { [weak self] style in
                self?.onSelectBackgroundStyle?(style)
            }
        )
        onlineMetadataRow.configure(
            isOn: config.onlineMetadataEnabled,
            selected: selectedIndex == Row.onlineMetadata.rawValue,
            animated: animated
        )
        heroBackdropRow.configure(
            isOn: config.heroBackdropEnabled,
            selected: selectedIndex == Row.heroBackdrop.rawValue,
            animated: animated
        )
        soundsRow.configure(isOn: config.soundsEnabled, selected: selectedIndex == Row.soundsEnabled.rawValue, animated: animated)
        hapticsRow.configure(isOn: config.hapticsEnabled, selected: selectedIndex == Row.hapticsEnabled.rawValue, animated: animated)
    }
}
