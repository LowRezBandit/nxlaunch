import AppKit

/// Step 5 ("Setup Complete") summary checklist showing library, profile, and experience choices.
final class OnboardingCompleteView: NSView {
    private let stack = NSStackView()
    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "You're All Set!")
    private let summaryCard = NSView()
    private let rowsStack = NSStackView()
    private let footnoteLabel = NSTextField(
        wrappingLabelWithString:
        "Change your profile anytime from the top-left Profile badge."
    )
    private let libraryValueLabel = NSTextField(labelWithString: "")
    private let profileValueLabel = NSTextField(labelWithString: "")
    private let profileAvatarView = NSImageView()
    private let experienceValueLabel = NSTextField(labelWithString: "")
    private var summaryCheckIcons: [NSImageView] = []
    private var summaryKeyLabels: [NSTextField] = []
    private var summaryKeyWidthConstraints: [NSLayoutConstraint] = []
    private var avatarWidthConstraint: NSLayoutConstraint?
    private var avatarHeightConstraint: NSLayoutConstraint?
    private var currentScale: CGFloat = 1.0

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateSummary(
        folderLabel: String?,
        gameCount: Int,
        profile: PlayerProfile,
        config: LauncherConfig
    ) {
        if let folderLabel, gameCount > 0 {
            let noun = gameCount == 1 ? "game" : "games"
            libraryValueLabel.stringValue = "\(gameCount) \(noun) in \(folderLabel)"
        } else {
            libraryValueLabel.stringValue = "No games found yet — set up anytime in Settings"
        }

        profileValueLabel.stringValue = profile.name
        profileAvatarView.image = NSImage(named: profile.avatar.assetName)

        var traits: [String] = []
        traits.append(config.fullscreen ? "Full-Screen" : "Windowed")
        traits.append(config.backgroundStyle.rawValue.capitalized)
        if config.onlineMetadataEnabled {
            traits.append("Online Artwork")
        }
        experienceValueLabel.stringValue = traits.joined(separator: " · ")
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false

        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        if let checkSym = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil) {
            iconView.image = checkSym
            iconView.contentTintColor = NSColor.systemGreen
            iconView.symbolConfiguration = .init(pointSize: 52, weight: .medium)
            iconView.translatesAutoresizingMaskIntoConstraints = false
            stack.addArrangedSubview(iconView)
            stack.setCustomSpacing(14, after: iconView)
        }

        titleLabel.font = .systemFont(ofSize: 28, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.alignment = .center
        stack.addArrangedSubview(titleLabel)
        stack.setCustomSpacing(18, after: titleLabel)

        summaryCard.wantsLayer = true
        summaryCard.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.04).cgColor
        summaryCard.layer?.borderColor = NSColor(white: 1.0, alpha: 0.10).cgColor
        summaryCard.layer?.borderWidth = 1
        summaryCard.layer?.cornerRadius = 14
        summaryCard.layer?.cornerCurve = .continuous
        summaryCard.translatesAutoresizingMaskIntoConstraints = false

        rowsStack.orientation = .vertical
        rowsStack.spacing = 12
        rowsStack.alignment = .leading
        rowsStack.translatesAutoresizingMaskIntoConstraints = false
        summaryCard.addSubview(rowsStack)

        rowsStack.addArrangedSubview(makeSummaryRow(label: "Library", valueLabel: libraryValueLabel, avatar: nil))
        rowsStack.addArrangedSubview(makeSummaryRow(label: "Profile", valueLabel: profileValueLabel, avatar: profileAvatarView))
        rowsStack.addArrangedSubview(makeSummaryRow(label: "Experience", valueLabel: experienceValueLabel, avatar: nil))

        NSLayoutConstraint.activate([
            rowsStack.topAnchor.constraint(equalTo: summaryCard.topAnchor, constant: 16),
            rowsStack.bottomAnchor.constraint(equalTo: summaryCard.bottomAnchor, constant: -16),
            rowsStack.leadingAnchor.constraint(equalTo: summaryCard.leadingAnchor, constant: 18),
            rowsStack.trailingAnchor.constraint(equalTo: summaryCard.trailingAnchor, constant: -18),
        ])

        stack.addArrangedSubview(summaryCard)
        summaryCard.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        stack.setCustomSpacing(16, after: summaryCard)

        footnoteLabel.font = .systemFont(ofSize: 14, weight: .regular)
        footnoteLabel.textColor = NSColor(white: 1.0, alpha: 0.55)
        footnoteLabel.isSelectable = false
        footnoteLabel.alignment = .center
        footnoteLabel.preferredMaxLayoutWidth = 540
        stack.addArrangedSubview(footnoteLabel)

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
        if iconView.superview != nil {
            iconView.symbolConfiguration = .init(pointSize: round(52 * scale), weight: .medium)
            stack.setCustomSpacing(round(14 * scale), after: iconView)
        }
        titleLabel.font = .systemFont(ofSize: round(28 * scale), weight: .semibold)
        stack.setCustomSpacing(round(18 * scale), after: titleLabel)
        summaryCard.layer?.cornerRadius = round(14 * scale)
        rowsStack.spacing = round(12 * scale)
        stack.setCustomSpacing(round(16 * scale), after: summaryCard)
        footnoteLabel.font = .systemFont(ofSize: round(14 * scale), weight: .regular)
        footnoteLabel.preferredMaxLayoutWidth = round(540 * scale)
        for icon in summaryCheckIcons {
            icon.symbolConfiguration = .init(pointSize: round(16 * scale), weight: .semibold)
        }
        for key in summaryKeyLabels {
            key.font = .systemFont(ofSize: round(15 * scale), weight: .semibold)
        }
        for wC in summaryKeyWidthConstraints {
            wC.constant = round(86 * scale)
        }
        avatarWidthConstraint?.constant = round(22 * scale)
        avatarHeightConstraint?.constant = round(22 * scale)
        libraryValueLabel.font = .systemFont(ofSize: round(15 * scale), weight: .medium)
        profileValueLabel.font = .systemFont(ofSize: round(15 * scale), weight: .medium)
        experienceValueLabel.font = .systemFont(ofSize: round(15 * scale), weight: .medium)
    }

    private func makeSummaryRow(label: String, valueLabel: NSTextField, avatar: NSImageView?) -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 10
        row.alignment = .centerY
        row.translatesAutoresizingMaskIntoConstraints = false

        let check = NSImageView()
        check.image = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil)
        check.symbolConfiguration = .init(pointSize: 16, weight: .semibold)
        check.contentTintColor = NSColor.systemGreen
        summaryCheckIcons.append(check)

        let key = NSTextField(labelWithString: label)
        key.font = .systemFont(ofSize: 15, weight: .semibold)
        key.textColor = NSColor(white: 1.0, alpha: 0.65)
        key.translatesAutoresizingMaskIntoConstraints = false
        let keyW = key.widthAnchor.constraint(equalToConstant: 86)
        keyW.isActive = true
        summaryKeyLabels.append(key)
        summaryKeyWidthConstraints.append(keyW)

        row.addArrangedSubview(check)
        row.addArrangedSubview(key)

        if let avatar {
            avatar.imageScaling = .scaleProportionallyUpOrDown
            avatar.translatesAutoresizingMaskIntoConstraints = false
            let avW = avatar.widthAnchor.constraint(equalToConstant: 22)
            let avH = avatar.heightAnchor.constraint(equalToConstant: 22)
            avW.isActive = true
            avH.isActive = true
            avatarWidthConstraint = avW
            avatarHeightConstraint = avH
            row.addArrangedSubview(avatar)
        }

        valueLabel.font = .systemFont(ofSize: 15, weight: .medium)
        valueLabel.textColor = .white
        valueLabel.lineBreakMode = .byTruncatingMiddle
        row.addArrangedSubview(valueLabel)
        return row
    }
}
