import AppKit

/// Step 3 ("Your Player Profile") onboarding view with a large centerpiece avatar.
final class OnboardingProfileView: NSView {
    private let stack = NSStackView()
    private let titleLabel = NSTextField(labelWithString: "Your Player Profile")
    private let subtitleLabel = NSTextField(
        wrappingLabelWithString:
        "Profiles keep your play time, save files, appearance, and age limits separate. You can add up to 4 profiles anytime."
    )
    private let avatarContainer = NSView()
    private let avatarImageView = NSImageView()
    private let nameLabel = NSTextField(labelWithString: "")
    private var avatarWidthConstraint: NSLayoutConstraint?
    private var avatarHeightConstraint: NSLayoutConstraint?
    private var avatarInsets: [NSLayoutConstraint] = []
    private var currentScale: CGFloat = 1.0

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

        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        titleLabel.font = .systemFont(ofSize: 28, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.alignment = .center
        stack.addArrangedSubview(titleLabel)
        stack.setCustomSpacing(6, after: titleLabel)

        subtitleLabel.font = .systemFont(ofSize: 16, weight: .regular)
        subtitleLabel.textColor = NSColor(white: 1.0, alpha: 0.65)
        subtitleLabel.isSelectable = false
        subtitleLabel.alignment = .center
        subtitleLabel.maximumNumberOfLines = 2
        subtitleLabel.preferredMaxLayoutWidth = 540
        stack.addArrangedSubview(subtitleLabel)
        stack.setCustomSpacing(24, after: subtitleLabel)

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

        let avW = avatarContainer.widthAnchor.constraint(equalToConstant: Self.avatarSize)
        let avH = avatarContainer.heightAnchor.constraint(equalToConstant: Self.avatarSize)
        let imgT = avatarImageView.topAnchor.constraint(equalTo: avatarContainer.topAnchor, constant: 12)
        let imgB = avatarImageView.bottomAnchor.constraint(equalTo: avatarContainer.bottomAnchor, constant: -12)
        let imgL = avatarImageView.leadingAnchor.constraint(equalTo: avatarContainer.leadingAnchor, constant: 12)
        let imgR = avatarImageView.trailingAnchor.constraint(equalTo: avatarContainer.trailingAnchor, constant: -12)
        avatarWidthConstraint = avW
        avatarHeightConstraint = avH
        avatarInsets = [imgT, imgB, imgL, imgR]

        NSLayoutConstraint.activate([avW, avH, imgT, imgB, imgL, imgR])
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

    func updateScale(_ scale: CGFloat) {
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale
        let size = round(Self.avatarSize * scale)
        titleLabel.font = .systemFont(ofSize: round(28 * scale), weight: .semibold)
        subtitleLabel.font = .systemFont(ofSize: round(16 * scale), weight: .regular)
        subtitleLabel.preferredMaxLayoutWidth = round(540 * scale)
        nameLabel.font = .systemFont(ofSize: round(26 * scale), weight: .bold)
        stack.setCustomSpacing(round(6 * scale), after: titleLabel)
        stack.setCustomSpacing(round(24 * scale), after: subtitleLabel)
        stack.setCustomSpacing(round(14 * scale), after: avatarContainer)
        avatarWidthConstraint?.constant = size
        avatarHeightConstraint?.constant = size
        avatarContainer.layer?.cornerRadius = size / 2
        avatarContainer.layer?.borderWidth = max(2, round(3.5 * scale * 2) / 2)
        avatarContainer.layer?.shadowRadius = round(18 * scale)
        let pad = round(12 * scale)
        if avatarInsets.count == 4 {
            avatarInsets[0].constant = pad
            avatarInsets[1].constant = -pad
            avatarInsets[2].constant = pad
            avatarInsets[3].constant = -pad
        }
    }
}
