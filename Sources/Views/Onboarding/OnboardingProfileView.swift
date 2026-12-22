import AppKit

/// Step 3 ("Your Player Profile") onboarding view with a large centerpiece avatar.
final class OnboardingProfileView: NSView {
    private let avatarContainer = NSView()
    private let avatarImageView = NSImageView()
    private let nameLabel = NSTextField(labelWithString: "")

    private static let avatarSize: CGFloat = 96

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        avatarContainer.layer?.updateRoundedShadowPath()
    }

    func updateProfile(_ profile: PlayerProfile) {
        let accent = profile.accentColor.nsColor
        nameLabel.stringValue = profile.name
        avatarContainer.layer?.borderColor = accent.cgColor
        avatarContainer.layer?.shadowColor = accent.cgColor
        avatarImageView.image = NSImage(named: profile.avatar.assetName)
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        let title = NSTextField(labelWithString: "Your Player Profile")
        title.font = .systemFont(ofSize: 28, weight: .semibold)
        title.textColor = .white
        title.alignment = .center
        stack.addArrangedSubview(title)
        stack.setCustomSpacing(6, after: title)

        let subtitleText =
            "Profiles keep your play time, save slots, appearance, and age limits separate. You can add up to 4 profiles anytime."
        let subtitle = NSTextField(wrappingLabelWithString: subtitleText)
        subtitle.font = .systemFont(ofSize: 16, weight: .regular)
        subtitle.textColor = NSColor(white: 1.0, alpha: 0.65)
        subtitle.isSelectable = false
        subtitle.alignment = .center
        subtitle.maximumNumberOfLines = 2
        subtitle.preferredMaxLayoutWidth = 540
        stack.addArrangedSubview(subtitle)
        stack.setCustomSpacing(24, after: subtitle)

        avatarContainer.wantsLayer = true
        avatarContainer.layer?.cornerRadius = Self.avatarSize / 2
        avatarContainer.layer?.cornerCurve = .continuous
        avatarContainer.layer?.borderWidth = 3.5
        avatarContainer.layer?.backgroundColor = Theme.background.cgColor
        avatarContainer.layer?.shadowOpacity = 0.35
        avatarContainer.layer?.shadowRadius = 18
        avatarContainer.layer?.shadowOffset = .zero
        avatarContainer.translatesAutoresizingMaskIntoConstraints = false

        avatarImageView.imageAlignment = .alignCenter
        avatarImageView.imageScaling = .scaleProportionallyUpOrDown
        avatarImageView.translatesAutoresizingMaskIntoConstraints = false
        avatarContainer.addSubview(avatarImageView)

        NSLayoutConstraint.activate([
            avatarContainer.widthAnchor.constraint(equalToConstant: Self.avatarSize),
            avatarContainer.heightAnchor.constraint(equalToConstant: Self.avatarSize),
            avatarImageView.topAnchor.constraint(equalTo: avatarContainer.topAnchor, constant: 12),
            avatarImageView.bottomAnchor.constraint(equalTo: avatarContainer.bottomAnchor, constant: -12),
            avatarImageView.leadingAnchor.constraint(equalTo: avatarContainer.leadingAnchor, constant: 12),
            avatarImageView.trailingAnchor.constraint(equalTo: avatarContainer.trailingAnchor, constant: -12),
        ])
        stack.addArrangedSubview(avatarContainer)
        stack.setCustomSpacing(14, after: avatarContainer)

        nameLabel.font = .systemFont(ofSize: 26, weight: .bold)
        nameLabel.textColor = .white
        nameLabel.alignment = .center
        stack.addArrangedSubview(nameLabel)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }
}
