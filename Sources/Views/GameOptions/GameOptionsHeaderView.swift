import AppKit

final class GameOptionsHeaderView: NSView {
    private let iconContainer = NSView()
    private let iconView = NSImageView()
    private let eyebrowLabel = NSTextField(labelWithString: "GAME OPTIONS")
    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let closeButton = ModalCloseButton(accessibilityDescription: "Close Game Options")
    private let divider = NSView()
    private var iconWidthConstraint: NSLayoutConstraint?
    private var iconHeightConstraint: NSLayoutConstraint?
    private var dividerHeightConstraint: NSLayoutConstraint?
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
        iconContainer.layer?.cornerCurve = .circular
        iconContainer.layer?.borderWidth = 2
        iconContainer.layer?.borderColor = Theme.subtleBorder.cgColor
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
        addSubview(closeButton)
        addSubview(divider)

        let iconW = iconContainer.widthAnchor.constraint(equalToConstant: 72)
        let iconH = iconContainer.heightAnchor.constraint(equalToConstant: 72)
        let divH = divider.heightAnchor.constraint(equalToConstant: 1)
        iconWidthConstraint = iconW
        iconHeightConstraint = iconH
        dividerHeightConstraint = divH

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
            eyebrowLabel.trailingAnchor.constraint(lessThanOrEqualTo: closeButton.leadingAnchor, constant: -14),

            titleLabel.topAnchor.constraint(equalTo: eyebrowLabel.bottomAnchor, constant: 3),
            titleLabel.leadingAnchor.constraint(equalTo: eyebrowLabel.leadingAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: closeButton.leadingAnchor, constant: -14),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: closeButton.leadingAnchor, constant: -14),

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
        iconView.layer?.cornerRadius = round(16 * scale)
        eyebrowLabel.font = .systemFont(ofSize: round(12 * scale), weight: .semibold)
        titleLabel.font = .systemFont(ofSize: round(23 * scale), weight: .bold)
        subtitleLabel.font = .systemFont(ofSize: round(14 * scale), weight: .medium)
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

    func configure(title: String, icon: NSImage?, subtitle: String, profileName: String? = nil) {
        if let profileName, !profileName.isEmpty {
            eyebrowLabel.stringValue = "GAME OPTIONS  ·  \(profileName.uppercased())"
        } else {
            eyebrowLabel.stringValue = "GAME OPTIONS"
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
        if !store.game.titleID.isEmpty {
            parts.append(store.game.titleID)
        } else if !store.game.bundleID.isEmpty {
            parts.append(store.game.bundleID)
        }
        let modCount = store.modifiedCount()
        if modCount > 0 {
            parts.append("\(modCount) modified")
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
