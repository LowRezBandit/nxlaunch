import AppKit

/// Console-style row for Save Data menus supporting an optional game icon or player avatar.
final class SaveDataRowView: NSView, HoverResettable {
    enum Artwork {
        case none
        case game(appURL: URL, iconURL: URL?)
        case profile(PlayerProfile)
        case symbol(String, tint: NSColor)
    }

    var onSelect: (() -> Void)?
    var onActivate: (() -> Void)?

    private let iconContainer = NSView()
    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let badgeLabel = NSTextField(labelWithString: "")
    private let chevronView = NSImageView()
    private var iconLoadTask: Task<Void, Never>?
    private var isHovered = false
    private var isRowSelected = false
    private var isDestructive = false
    private var isAccent = false
    private var trackingAreaRef: NSTrackingArea?

    init(
        title: String,
        subtitle: String? = nil,
        badge: String? = nil,
        artwork: Artwork = .none,
        showChevron: Bool = false,
        accent: Bool = false,
        destructive: Bool = false
    ) {
        isAccent = accent
        isDestructive = destructive
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.cornerCurve = .circular
        layer?.borderWidth = 2
        translatesAutoresizingMaskIntoConstraints = false

        titleLabel.stringValue = title
        titleLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1

        subtitleLabel.stringValue = subtitle ?? ""
        subtitleLabel.font = .systemFont(ofSize: 13, weight: .regular)
        subtitleLabel.textColor = Theme.mutedText
        subtitleLabel.lineBreakMode = .byTruncatingTail
        subtitleLabel.maximumNumberOfLines = 1
        subtitleLabel.isHidden = (subtitle == nil || subtitle?.isEmpty == true)

        let textStack = NSStackView(views: [titleLabel, subtitleLabel])
        textStack.orientation = .vertical
        textStack.alignment = .leading
        textStack.spacing = 2
        textStack.translatesAutoresizingMaskIntoConstraints = false

        badgeLabel.stringValue = badge ?? ""
        badgeLabel.font = .systemFont(ofSize: 14, weight: .medium)
        badgeLabel.alignment = .right
        badgeLabel.isHidden = (badge == nil || badge?.isEmpty == true)
        badgeLabel.setContentHuggingPriority(.required, for: .horizontal)
        badgeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        badgeLabel.translatesAutoresizingMaskIntoConstraints = false

        chevronView.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil)
        chevronView.symbolConfiguration = .init(pointSize: 12, weight: .semibold)
        chevronView.contentTintColor = NSColor(white: 1.0, alpha: 0.45)
        chevronView.isHidden = !showChevron
        chevronView.translatesAutoresizingMaskIntoConstraints = false

        let hasSubtitle = !(subtitle?.isEmpty ?? true)
        let rowHeight: CGFloat = hasSubtitle ? 60 : 50

        var constraints: [NSLayoutConstraint] = [
            heightAnchor.constraint(equalToConstant: rowHeight),
            textStack.centerYAnchor.constraint(equalTo: centerYAnchor),
            chevronView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            chevronView.centerYAnchor.constraint(equalTo: centerYAnchor),
            badgeLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            badgeLabel.trailingAnchor.constraint(
                equalTo: showChevron ? chevronView.leadingAnchor : trailingAnchor,
                constant: showChevron ? -8 : -18
            ),
            textStack.trailingAnchor.constraint(lessThanOrEqualTo: badgeLabel.leadingAnchor, constant: -14),
        ]

        addSubview(textStack)
        addSubview(badgeLabel)
        addSubview(chevronView)

        switch artwork {
        case .none:
            constraints.append(textStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18))
        case let .game(appURL, iconURL):
            configureArtworkSlot(size: 38, radius: 9, borderColor: NSColor(white: 1.0, alpha: 0.14), borderWidth: 1)
            iconView.imageScaling = .scaleProportionallyUpOrDown
            constraints.append(contentsOf: artworkConstraints(size: 38, inset: 0, textStack: textStack))
            iconLoadTask = Task { [weak self] in
                let assets = await GameAssetStore.shared.assets(for: appURL, iconURL: iconURL)
                guard !Task.isCancelled, let self else { return }
                await MainActor.run {
                    self.iconView.image = assets?.image
                }
            }
        case let .profile(profile):
            let accentColor = profile.accentColor.nsColor
            configureArtworkSlot(size: 34, radius: 17, borderColor: accentColor, borderWidth: 2)
            iconView.imageScaling = .scaleProportionallyUpOrDown
            iconView.image = NSImage(named: profile.avatar.assetName)
            constraints.append(contentsOf: artworkConstraints(size: 34, inset: 4, textStack: textStack))
        case let .symbol(name, tint):
            configureArtworkSlot(size: 32, radius: 9, borderColor: NSColor(white: 1.0, alpha: 0.08), borderWidth: 1)
            iconView.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
            iconView.symbolConfiguration = .init(pointSize: 15, weight: .semibold)
            iconView.contentTintColor = tint
            constraints.append(contentsOf: artworkConstraints(size: 32, inset: 6, textStack: textStack))
        }

        NSLayoutConstraint.activate(constraints)
        applyStyle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        iconLoadTask?.cancel()
    }

    func setSelected(_ selected: Bool) {
        guard isRowSelected != selected else { return }
        isRowSelected = selected
        applyStyle()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        isHovered = true
        applyStyle()
        onSelect?()
    }

    override func mouseExited(with event: NSEvent) {
        clearHoverState()
    }

    func clearHoverState() {
        guard isHovered else { return }
        isHovered = false
        applyStyle()
    }

    override func mouseDown(with event: NSEvent) {
        onActivate?()
    }

    private func configureArtworkSlot(size: CGFloat, radius: CGFloat, borderColor: NSColor, borderWidth: CGFloat) {
        iconContainer.wantsLayer = true
        iconContainer.layer?.cornerRadius = radius
        iconContainer.layer?.cornerCurve = .continuous
        iconContainer.layer?.masksToBounds = true
        iconContainer.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.06).cgColor
        iconContainer.layer?.borderColor = borderColor.cgColor
        iconContainer.layer?.borderWidth = borderWidth
        iconContainer.translatesAutoresizingMaskIntoConstraints = false

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconContainer.addSubview(iconView)
        addSubview(iconContainer)
    }

    private func artworkConstraints(size: CGFloat, inset: CGFloat, textStack: NSStackView) -> [NSLayoutConstraint] {
        [
            iconContainer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            iconContainer.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconContainer.widthAnchor.constraint(equalToConstant: size),
            iconContainer.heightAnchor.constraint(equalToConstant: size),
            iconView.topAnchor.constraint(equalTo: iconContainer.topAnchor, constant: inset),
            iconView.bottomAnchor.constraint(equalTo: iconContainer.bottomAnchor, constant: -inset),
            iconView.leadingAnchor.constraint(equalTo: iconContainer.leadingAnchor, constant: inset),
            iconView.trailingAnchor.constraint(equalTo: iconContainer.trailingAnchor, constant: -inset),
            textStack.leadingAnchor.constraint(equalTo: iconContainer.trailingAnchor, constant: 12),
        ]
    }

    private func applyStyle() {
        if isRowSelected {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.10).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.65).cgColor
            titleLabel.textColor = isDestructive ? NSColor.systemRed : .white
            badgeLabel.textColor = isAccent ? Theme.nxWhite : NSColor(white: 1.0, alpha: 0.85)
        } else {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: isHovered ? 0.06 : 0.03).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.07).cgColor
            titleLabel.textColor = isDestructive ? NSColor.systemRed.withAlphaComponent(0.9) : NSColor(white: 1.0, alpha: 0.86)
            badgeLabel.textColor = isAccent ? NSColor(white: 1.0, alpha: 0.82) : NSColor(white: 1.0, alpha: 0.50)
        }
    }
}
