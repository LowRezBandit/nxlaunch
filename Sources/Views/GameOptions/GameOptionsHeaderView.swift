import AppKit

final class GameOptionsHeaderView: NSView {
    private let iconContainer = NSView()
    private let iconView = NSImageView()
    private let eyebrowLabel = NSTextField(labelWithString: "GAME OPTIONS")
    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let profilePill = NSView()
    private let profileAvatarContainer = NSView()
    private let profileAvatarView = NSImageView()
    private let profileLabel = NSTextField(labelWithString: "")
    private let closeButton = ModalCloseButton(accessibilityDescription: "Close Game Options")
    private let divider = NSView()

    private var iconWidthConstraint: NSLayoutConstraint?
    private var iconHeightConstraint: NSLayoutConstraint?
    private var dividerHeightConstraint: NSLayoutConstraint?
    private var avatarSizeConstraints: [NSLayoutConstraint] = []
    private var pillHeightConstraint: NSLayoutConstraint?
    private var currentScale: CGFloat = 1.0

    var onClose: (() -> Void)?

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

        iconContainer.wantsLayer = true
        iconContainer.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.06).cgColor
        iconContainer.layer?.cornerRadius = 18
        iconContainer.layer?.cornerCurve = .continuous
        iconContainer.layer?.borderWidth = 2
        iconContainer.layer?.borderColor = Theme.subtleBorder.cgColor
        iconContainer.layer?.shadowColor = NSColor.black.cgColor
        iconContainer.layer?.shadowOpacity = 0.45
        iconContainer.layer?.shadowRadius = 10
        iconContainer.layer?.shadowOffset = CGSize(width: 0, height: -3)
        iconContainer.translatesAutoresizingMaskIntoConstraints = false

        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.wantsLayer = true
        iconView.layer?.cornerRadius = 16
        iconView.layer?.cornerCurve = .continuous
        iconView.layer?.masksToBounds = true
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconContainer.addSubview(iconView)

        eyebrowLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        eyebrowLabel.textColor = Theme.mutedText
        eyebrowLabel.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = .systemFont(ofSize: 23, weight: .bold)
        titleLabel.textColor = Theme.nxWhite
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        subtitleLabel.font = .systemFont(ofSize: 14, weight: .medium)
        subtitleLabel.textColor = Theme.mutedText
        subtitleLabel.lineBreakMode = .byTruncatingMiddle
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false

        profilePill.wantsLayer = true
        profilePill.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.08).cgColor
        profilePill.layer?.borderWidth = 1.5
        profilePill.layer?.borderColor = Theme.subtleBorder.cgColor
        profilePill.layer?.cornerRadius = 18
        profilePill.layer?.cornerCurve = .continuous
        profilePill.isHidden = true
        profilePill.translatesAutoresizingMaskIntoConstraints = false

        profileAvatarContainer.wantsLayer = true
        profileAvatarContainer.layer?.backgroundColor = Theme.background.cgColor
        profileAvatarContainer.layer?.borderWidth = 1.5
        profileAvatarContainer.layer?.borderColor = Theme.subtleBorder.cgColor
        profileAvatarContainer.layer?.cornerRadius = 13
        profileAvatarContainer.layer?.cornerCurve = .continuous
        profileAvatarContainer.translatesAutoresizingMaskIntoConstraints = false

        profileAvatarView.imageAlignment = .alignCenter
        profileAvatarView.imageScaling = .scaleProportionallyUpOrDown
        profileAvatarView.translatesAutoresizingMaskIntoConstraints = false
        profileAvatarContainer.addSubview(profileAvatarView)

        profileLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        profileLabel.textColor = Theme.nxWhite.withAlphaComponent(0.94)
        profileLabel.lineBreakMode = .byTruncatingTail
        profileLabel.translatesAutoresizingMaskIntoConstraints = false

        profilePill.addSubview(profileAvatarContainer)
        profilePill.addSubview(profileLabel)

        closeButton.onClose = { [weak self] in
            self?.handleClose()
        }

        divider.wantsLayer = true
        divider.layer?.backgroundColor = Theme.subtleBorder.cgColor
        divider.translatesAutoresizingMaskIntoConstraints = false

        addSubview(iconContainer)
        addSubview(eyebrowLabel)
        addSubview(titleLabel)
        addSubview(subtitleLabel)
        addSubview(profilePill)
        addSubview(closeButton)
        addSubview(divider)

        let iconW = iconContainer.widthAnchor.constraint(equalToConstant: 72)
        let iconH = iconContainer.heightAnchor.constraint(equalToConstant: 72)
        let divH = divider.heightAnchor.constraint(equalToConstant: 1)
        let dotW = profileAvatarContainer.widthAnchor.constraint(equalToConstant: 26)
        let dotH = profileAvatarContainer.heightAnchor.constraint(equalToConstant: 26)
        let pillH = profilePill.heightAnchor.constraint(equalToConstant: 36)
        iconWidthConstraint = iconW
        iconHeightConstraint = iconH
        dividerHeightConstraint = divH
        avatarSizeConstraints = [dotW, dotH]
        pillHeightConstraint = pillH

        NSLayoutConstraint.activate([
            iconContainer.topAnchor.constraint(equalTo: topAnchor, constant: 28),
            iconContainer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 36),
            iconW,
            iconH,

            iconView.topAnchor.constraint(equalTo: iconContainer.topAnchor, constant: 2),
            iconView.bottomAnchor.constraint(equalTo: iconContainer.bottomAnchor, constant: -2),
            iconView.leadingAnchor.constraint(equalTo: iconContainer.leadingAnchor, constant: 2),
            iconView.trailingAnchor.constraint(equalTo: iconContainer.trailingAnchor, constant: -2),

            eyebrowLabel.topAnchor.constraint(equalTo: iconContainer.topAnchor, constant: 1),
            eyebrowLabel.leadingAnchor.constraint(equalTo: iconContainer.trailingAnchor, constant: 18),
            eyebrowLabel.trailingAnchor.constraint(lessThanOrEqualTo: profilePill.leadingAnchor, constant: -12),

            titleLabel.topAnchor.constraint(equalTo: eyebrowLabel.bottomAnchor, constant: 3),
            titleLabel.leadingAnchor.constraint(equalTo: eyebrowLabel.leadingAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: profilePill.leadingAnchor, constant: -12),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: closeButton.leadingAnchor, constant: -14),

            profilePill.trailingAnchor.constraint(equalTo: closeButton.leadingAnchor, constant: -14),
            profilePill.centerYAnchor.constraint(equalTo: closeButton.centerYAnchor),
            pillH,

            profileAvatarContainer.leadingAnchor.constraint(equalTo: profilePill.leadingAnchor, constant: 5),
            profileAvatarContainer.centerYAnchor.constraint(equalTo: profilePill.centerYAnchor),
            dotW,
            dotH,

            profileAvatarView.leadingAnchor.constraint(equalTo: profileAvatarContainer.leadingAnchor, constant: 3),
            profileAvatarView.trailingAnchor.constraint(equalTo: profileAvatarContainer.trailingAnchor, constant: -3),
            profileAvatarView.topAnchor.constraint(equalTo: profileAvatarContainer.topAnchor, constant: 3),
            profileAvatarView.bottomAnchor.constraint(equalTo: profileAvatarContainer.bottomAnchor, constant: -3),

            profileLabel.leadingAnchor.constraint(equalTo: profileAvatarContainer.trailingAnchor, constant: 8),
            profileLabel.trailingAnchor.constraint(equalTo: profilePill.trailingAnchor, constant: -14),
            profileLabel.centerYAnchor.constraint(equalTo: profilePill.centerYAnchor),

            closeButton.topAnchor.constraint(equalTo: topAnchor, constant: 20),
            closeButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),

            divider.topAnchor.constraint(equalTo: iconContainer.bottomAnchor, constant: 22),
            divider.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 36),
            divider.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -36),
            divH,
            divider.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    func updateScale(_ scale: CGFloat) {
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale
        iconWidthConstraint?.constant = round(72 * scale)
        iconHeightConstraint?.constant = round(72 * scale)
        iconContainer.layer?.cornerRadius = round(18 * scale)
        iconContainer.layer?.borderWidth = max(1.5, round(2 * scale))
        iconContainer.layer?.shadowRadius = round(10 * scale)
        iconContainer.layer?.shadowOffset = CGSize(width: 0, height: -round(3 * scale))
        iconView.layer?.cornerRadius = round(16 * scale)
        eyebrowLabel.font = .systemFont(ofSize: round(12 * scale), weight: .semibold)
        titleLabel.font = .systemFont(ofSize: round(23 * scale), weight: .bold)
        subtitleLabel.font = .systemFont(ofSize: round(14 * scale), weight: .medium)
        profileLabel.font = .systemFont(ofSize: round(15 * scale), weight: .semibold)
        pillHeightConstraint?.constant = round(36 * scale)
        profilePill.layer?.cornerRadius = round(18 * scale)
        profilePill.layer?.borderWidth = max(1, round(1.5 * scale * 2) / 2)
        let avatarSize = round(26 * scale)
        for constraint in avatarSizeConstraints {
            constraint.constant = avatarSize
        }
        profileAvatarContainer.layer?.cornerRadius = avatarSize / 2
        profileAvatarContainer.layer?.borderWidth = max(1, round(1.5 * scale * 2) / 2)
        dividerHeightConstraint?.constant = max(1, round(scale))
        closeButton.updateScale(scale)
        for constraint in constraints {
            if constraint.firstItem === iconContainer, constraint.firstAttribute == .top {
                constraint.constant = round(28 * scale)
            } else if constraint.firstItem === iconContainer, constraint.firstAttribute == .leading {
                constraint.constant = round(36 * scale)
            } else if constraint.firstItem === eyebrowLabel, constraint.firstAttribute == .leading {
                constraint.constant = round(18 * scale)
            } else if constraint.firstItem === titleLabel, constraint.firstAttribute == .top {
                constraint.constant = round(3 * scale)
            } else if constraint.firstItem === subtitleLabel, constraint.firstAttribute == .top {
                constraint.constant = round(4 * scale)
            } else if constraint.firstItem === profilePill, constraint.firstAttribute == .trailing {
                constraint.constant = -round(12 * scale)
            } else if constraint.firstItem === closeButton, constraint.firstAttribute == .top {
                constraint.constant = round(20 * scale)
            } else if constraint.firstItem === closeButton, constraint.firstAttribute == .trailing {
                constraint.constant = -round(20 * scale)
            } else if constraint.firstItem === divider, constraint.firstAttribute == .top {
                constraint.constant = round(22 * scale)
            } else if constraint.firstItem === divider, constraint.firstAttribute == .leading {
                constraint.constant = round(36 * scale)
            } else if constraint.firstItem === divider, constraint.firstAttribute == .trailing {
                constraint.constant = -round(36 * scale)
            }
        }
    }

    func configure(
        title: String,
        icon: NSImage?,
        subtitle: String,
        profileName: String? = nil,
        profile: PlayerProfile? = nil
    ) {
        eyebrowLabel.stringValue = "GAME OPTIONS"
        let displayName = profile?.name ?? profileName
        if let displayName, !displayName.isEmpty {
            profileLabel.stringValue = displayName
            if let profile {
                profileAvatarView.image = NSImage(named: profile.avatar.assetName)
                profileAvatarContainer.layer?.borderColor = profile.accentColor.nsColor.withAlphaComponent(0.90).cgColor
                profileAvatarContainer.isHidden = false
            } else {
                profileAvatarView.image = NSImage(systemSymbolName: "person.fill", accessibilityDescription: nil)
                profileAvatarContainer.layer?.borderColor = Theme.subtleBorder.cgColor
                profileAvatarContainer.isHidden = false
            }
            profilePill.isHidden = false
        } else {
            profilePill.isHidden = true
        }
        titleLabel.stringValue = title
        subtitleLabel.stringValue = subtitle
        setIcon(icon)
    }

    func updateSubtitle(with store: GameOptionsStore) {
        var parts: [String] = []
        if let ver = store.version, !ver.isEmpty {
            parts.append("Ver. \(ver)")
        }
        let modCount = store.modifiedCount()
        if modCount > 0 {
            let noun = modCount == 1 ? "custom setting" : "custom settings"
            parts.append("\(modCount) \(noun)")
        } else if parts.isEmpty {
            parts.append("Default settings")
        }
        subtitleLabel.stringValue = parts.joined(separator: "  ·  ")
    }

    private func setIcon(_ icon: NSImage?) {
        if let icon {
            iconView.image = icon
            iconView.contentTintColor = nil
            iconContainer.layer?.borderColor = NSColor(white: 1.0, alpha: 0.24).cgColor
        } else {
            iconView.image = NSImage(systemSymbolName: "gamecontroller.fill", accessibilityDescription: nil)
            iconView.contentTintColor = Theme.mutedText
            iconContainer.layer?.borderColor = Theme.subtleBorder.cgColor
        }
    }

    @objc private func handleClose() {
        onClose?()
    }
}
