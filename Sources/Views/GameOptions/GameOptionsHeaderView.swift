import AppKit

final class GameOptionsHeaderView: NSView {
    private let iconContainer = NSView()
    private let iconView = NSImageView()
    private let eyebrowLabel = NSTextField(labelWithString: "GAME OPTIONS")
    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let playButton = OptionActionPill(title: "Play", symbolName: "play.fill")
    private let closeButton = NSButton()
    private let divider = NSView()

    var onPlay: (() -> Void)?
    var onClose: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false

        iconContainer.wantsLayer = true
        iconContainer.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.06).cgColor
        iconContainer.layer?.cornerRadius = 18
        iconContainer.layer?.cornerCurve = .continuous
        iconContainer.layer?.borderWidth = 1.5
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

        playButton.onActivate = { [weak self] in
            self?.onPlay?()
        }

        closeButton.bezelStyle = .regularSquare
        closeButton.isBordered = false
        closeButton.title = ""
        closeButton.image = NSImage(
            systemSymbolName: "xmark.circle.fill",
            accessibilityDescription: "Close Game Options"
        )
        closeButton.contentTintColor = NSColor(white: 1.0, alpha: 0.45)
        closeButton.symbolConfiguration = .init(pointSize: 20, weight: .medium)
        closeButton.target = self
        closeButton.action = #selector(handleClose)
        closeButton.translatesAutoresizingMaskIntoConstraints = false

        divider.wantsLayer = true
        divider.layer?.backgroundColor = Theme.subtleBorder.cgColor
        divider.translatesAutoresizingMaskIntoConstraints = false

        addSubview(iconContainer)
        addSubview(eyebrowLabel)
        addSubview(titleLabel)
        addSubview(subtitleLabel)
        addSubview(playButton)
        addSubview(closeButton)
        addSubview(divider)

        NSLayoutConstraint.activate([
            iconContainer.topAnchor.constraint(equalTo: topAnchor, constant: 28),
            iconContainer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 36),
            iconContainer.widthAnchor.constraint(equalToConstant: 72),
            iconContainer.heightAnchor.constraint(equalToConstant: 72),

            iconView.topAnchor.constraint(equalTo: iconContainer.topAnchor, constant: 2),
            iconView.bottomAnchor.constraint(equalTo: iconContainer.bottomAnchor, constant: -2),
            iconView.leadingAnchor.constraint(equalTo: iconContainer.leadingAnchor, constant: 2),
            iconView.trailingAnchor.constraint(equalTo: iconContainer.trailingAnchor, constant: -2),

            eyebrowLabel.topAnchor.constraint(equalTo: iconContainer.topAnchor, constant: 1),
            eyebrowLabel.leadingAnchor.constraint(equalTo: iconContainer.trailingAnchor, constant: 18),
            eyebrowLabel.trailingAnchor.constraint(lessThanOrEqualTo: playButton.leadingAnchor, constant: -16),

            titleLabel.topAnchor.constraint(equalTo: eyebrowLabel.bottomAnchor, constant: 3),
            titleLabel.leadingAnchor.constraint(equalTo: eyebrowLabel.leadingAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: playButton.leadingAnchor, constant: -16),

            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: playButton.leadingAnchor, constant: -16),

            closeButton.topAnchor.constraint(equalTo: topAnchor, constant: 20),
            closeButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            closeButton.widthAnchor.constraint(equalToConstant: 28),
            closeButton.heightAnchor.constraint(equalToConstant: 28),

            playButton.centerYAnchor.constraint(equalTo: iconContainer.centerYAnchor),
            playButton.trailingAnchor.constraint(equalTo: closeButton.leadingAnchor, constant: -14),

            divider.topAnchor.constraint(equalTo: iconContainer.bottomAnchor, constant: 22),
            divider.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 36),
            divider.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -36),
            divider.heightAnchor.constraint(equalToConstant: 1),
            divider.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    func configure(title: String, icon: NSImage?, subtitle: String) {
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
