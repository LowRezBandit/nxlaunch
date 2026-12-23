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
    private let titleLabel = NSTextField(labelWithString: "Customize Experience")
    private let subtitleLabel = NSTextField(
        wrappingLabelWithString:
        "Pick how nxLaunch looks and feels right out of the box. You can tweak everything anytime in Settings."
    )
    private let fullscreenRow = SettingsRowView(title: "Full-Screen Mode")
    private let backgroundRow = SettingsRowView(title: "Background Color Theme")
    private let onlineMetadataRow = SettingsRowView(title: "Online Artwork & Details")
    private let heroBackdropRow = SettingsRowView(title: "Hero Art Backdrop")
    private let soundsRow = SettingsRowView(title: "UI Sounds")
    private let hapticsRow = SettingsRowView(title: "Haptic Feedback")
    private var currentScale: CGFloat = 1.0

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

        titleLabel.font = .systemFont(ofSize: 28, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.alignment = .center

        subtitleLabel.font = .systemFont(ofSize: 16, weight: .regular)
        subtitleLabel.textColor = NSColor(white: 1.0, alpha: 0.65)
        subtitleLabel.isSelectable = false
        subtitleLabel.alignment = .center
        subtitleLabel.preferredMaxLayoutWidth = 560

        stack.addArrangedSubview(titleLabel)
        stack.setCustomSpacing(6, after: titleLabel)
        stack.addArrangedSubview(subtitleLabel)
        stack.setCustomSpacing(18, after: subtitleLabel)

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

    func updateScale(_ scale: CGFloat) {
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale
        stack.spacing = round(10 * scale)
        titleLabel.font = .systemFont(ofSize: round(28 * scale), weight: .semibold)
        subtitleLabel.font = .systemFont(ofSize: round(16 * scale), weight: .regular)
        subtitleLabel.preferredMaxLayoutWidth = round(560 * scale)
        stack.setCustomSpacing(round(6 * scale), after: titleLabel)
        stack.setCustomSpacing(round(18 * scale), after: subtitleLabel)
        for row in rows {
            row.updateScale(scale)
        }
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
