import AppKit

/// Step 5 ("Setup Complete") summary checklist showing library, profile, and experience choices.
final class OnboardingCompleteView: NSView {
    private let libraryValueLabel = NSTextField(labelWithString: "")
    private let profileValueLabel = NSTextField(labelWithString: "")
    private let profileAvatarView = NSImageView()
    private let experienceValueLabel = NSTextField(labelWithString: "")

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

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        if let checkSym = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil) {
            let iconView = NSImageView(image: checkSym)
            iconView.contentTintColor = NSColor.systemGreen
            iconView.symbolConfiguration = .init(pointSize: 52, weight: .medium)
            iconView.translatesAutoresizingMaskIntoConstraints = false
            stack.addArrangedSubview(iconView)
            stack.setCustomSpacing(14, after: iconView)
        }

        let title = NSTextField(labelWithString: "You're All Set!")
        title.font = .systemFont(ofSize: 28, weight: .semibold)
        title.textColor = .white
        title.alignment = .center
        stack.addArrangedSubview(title)
        stack.setCustomSpacing(18, after: title)

        let card = NSView()
        card.wantsLayer = true
        card.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.04).cgColor
        card.layer?.borderColor = NSColor(white: 1.0, alpha: 0.10).cgColor
        card.layer?.borderWidth = 1
        card.layer?.cornerRadius = 14
        card.layer?.cornerCurve = .continuous
        card.translatesAutoresizingMaskIntoConstraints = false

        let rowsStack = NSStackView()
        rowsStack.orientation = .vertical
        rowsStack.spacing = 12
        rowsStack.alignment = .leading
        rowsStack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(rowsStack)

        rowsStack.addArrangedSubview(makeSummaryRow(label: "Library", valueLabel: libraryValueLabel, avatar: nil))
        rowsStack.addArrangedSubview(makeSummaryRow(label: "Profile", valueLabel: profileValueLabel, avatar: profileAvatarView))
        rowsStack.addArrangedSubview(makeSummaryRow(label: "Experience", valueLabel: experienceValueLabel, avatar: nil))

        NSLayoutConstraint.activate([
            rowsStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
            rowsStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16),
            rowsStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 18),
            rowsStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -18),
        ])

        stack.addArrangedSubview(card)
        card.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        stack.setCustomSpacing(16, after: card)

        let footnoteText =
            "Change your profile anytime from the top-left pill, or press Menu (+) / comma (,) to open Settings."
        let footnote = NSTextField(wrappingLabelWithString: footnoteText)
        footnote.font = .systemFont(ofSize: 14, weight: .regular)
        footnote.textColor = NSColor(white: 1.0, alpha: 0.55)
        footnote.isSelectable = false
        footnote.alignment = .center
        footnote.preferredMaxLayoutWidth = 540
        stack.addArrangedSubview(footnote)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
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

        let key = NSTextField(labelWithString: label)
        key.font = .systemFont(ofSize: 15, weight: .semibold)
        key.textColor = NSColor(white: 1.0, alpha: 0.65)
        key.translatesAutoresizingMaskIntoConstraints = false
        key.widthAnchor.constraint(equalToConstant: 86).isActive = true

        row.addArrangedSubview(check)
        row.addArrangedSubview(key)

        if let avatar {
            avatar.imageScaling = .scaleProportionallyUpOrDown
            avatar.translatesAutoresizingMaskIntoConstraints = false
            avatar.widthAnchor.constraint(equalToConstant: 22).isActive = true
            avatar.heightAnchor.constraint(equalToConstant: 22).isActive = true
            row.addArrangedSubview(avatar)
        }

        valueLabel.font = .systemFont(ofSize: 15, weight: .medium)
        valueLabel.textColor = .white
        valueLabel.lineBreakMode = .byTruncatingMiddle
        row.addArrangedSubview(valueLabel)
        return row
    }
}
