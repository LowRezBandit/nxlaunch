import AppKit

/// Console-style row for Save Data menus supporting an optional game icon or player avatar.
final class SaveDataRowView: ModalRowView {
    enum Artwork {
        case none
        case game(appURL: URL, iconURL: URL?)
        case profile(PlayerProfile)
        case symbol(String, tint: NSColor)
    }

    var onSelect: (() -> Void)? {
        didSet {
            onHoverGate = onSelect.map { handler in
                {
                    handler()
                    return true
                }
            }
        }
    }

    private let iconContainer = NSView()
    private let iconView = NSImageView()
    private let textStack = NSStackView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let badgeLabel = NSTextField(labelWithString: "")
    private let chevronView = NSImageView()
    private var iconLoadTask: Task<Void, Never>?
    private var isDestructive = false
    private var isAccent = false
    private var isSymbolArtwork = false
    private var baseRowHeight: CGFloat = 50
    private var baseArtworkSize: CGFloat?
    private var baseArtworkRadius: CGFloat?
    private var baseArtworkInset: CGFloat = 0
    private var showChevronFlag = false
    private var heightConstraint: NSLayoutConstraint?
    private var artworkWidthConstraint: NSLayoutConstraint?
    private var artworkHeightConstraint: NSLayoutConstraint?
    private var artworkLeadingConstraint: NSLayoutConstraint?
    private var textLeadingConstraint: NSLayoutConstraint?
    private var textTrailingConstraint: NSLayoutConstraint?
    private var badgeTrailingConstraint: NSLayoutConstraint?
    private var chevronTrailingConstraint: NSLayoutConstraint?
    private var artworkInsetConstraints: [NSLayoutConstraint] = []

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
        super.init(cornerRadius: 12)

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

        textStack.addArrangedSubview(titleLabel)
        textStack.addArrangedSubview(subtitleLabel)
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
        baseRowHeight = rowHeight
        showChevronFlag = showChevron
        let hC = heightAnchor.constraint(equalToConstant: rowHeight)
        let chevTrail = chevronView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16)
        let badgeTrail = badgeLabel.trailingAnchor.constraint(
            equalTo: showChevron ? chevronView.leadingAnchor : trailingAnchor,
            constant: showChevron ? -8 : -18
        )
        let textTrail = textStack.trailingAnchor.constraint(lessThanOrEqualTo: badgeLabel.leadingAnchor, constant: -14)
        heightConstraint = hC
        chevronTrailingConstraint = chevTrail
        badgeTrailingConstraint = badgeTrail
        textTrailingConstraint = textTrail

        var constraints: [NSLayoutConstraint] = [
            hC,
            textStack.centerYAnchor.constraint(equalTo: centerYAnchor),
            chevTrail,
            chevronView.centerYAnchor.constraint(equalTo: centerYAnchor),
            badgeLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            badgeTrail,
            textTrail,
        ]

        addSubview(textStack)
        addSubview(badgeLabel)
        addSubview(chevronView)

        switch artwork {
        case .none:
            isSymbolArtwork = false
            baseArtworkSize = nil
            baseArtworkRadius = nil
            baseArtworkInset = 0
            let lead = textStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18)
            textLeadingConstraint = lead
            constraints.append(lead)
        case let .game(appURL, iconURL):
            isSymbolArtwork = false
            baseArtworkSize = 38
            baseArtworkRadius = 9
            baseArtworkInset = 0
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
            isSymbolArtwork = false
            baseArtworkSize = 34
            baseArtworkRadius = 17
            baseArtworkInset = 4
            let accentColor = profile.accentColor.nsColor
            configureArtworkSlot(size: 34, radius: 17, borderColor: accentColor, borderWidth: 2)
            iconView.imageScaling = .scaleProportionallyUpOrDown
            iconView.image = NSImage(named: profile.avatar.assetName)
            constraints.append(contentsOf: artworkConstraints(size: 34, inset: 4, textStack: textStack))
        case let .symbol(name, tint):
            isSymbolArtwork = true
            baseArtworkSize = 32
            baseArtworkRadius = 9
            baseArtworkInset = 6
            configureArtworkSlot(size: 32, radius: 9, borderColor: NSColor(white: 1.0, alpha: 0.08), borderWidth: 1)
            iconView.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
            iconView.symbolConfiguration = .init(pointSize: 15, weight: .semibold)
            iconView.contentTintColor = tint
            constraints.append(contentsOf: artworkConstraints(size: 32, inset: 6, textStack: textStack))
        }

        NSLayoutConstraint.activate(constraints)
        applyRowChrome()
    }

    override func updateScale(_ scale: CGFloat) {
        super.updateScale(scale)
        heightConstraint?.constant = round(baseRowHeight * scale)
        textStack.spacing = round(2 * scale)
        chevronTrailingConstraint?.constant = -round(16 * scale)
        badgeTrailingConstraint?.constant = -round((showChevronFlag ? 8 : 18) * scale)
        textTrailingConstraint?.constant = -round(14 * scale)
        titleLabel.font = .systemFont(ofSize: round(17 * scale), weight: .semibold)
        subtitleLabel.font = .systemFont(ofSize: round(13 * scale), weight: .regular)
        badgeLabel.font = .systemFont(ofSize: round(14 * scale), weight: .medium)
        chevronView.symbolConfiguration = .init(pointSize: round(12 * scale), weight: .semibold)
        if let size = baseArtworkSize, let radius = baseArtworkRadius {
            artworkLeadingConstraint?.constant = round(14 * scale)
            textLeadingConstraint?.constant = round(12 * scale)
            artworkWidthConstraint?.constant = round(size * scale)
            artworkHeightConstraint?.constant = round(size * scale)
            iconContainer.layer?.cornerRadius = round(radius * scale)
            let pad = round(baseArtworkInset * scale)
            if artworkInsetConstraints.count == 4 {
                artworkInsetConstraints[0].constant = pad
                artworkInsetConstraints[1].constant = -pad
                artworkInsetConstraints[2].constant = pad
                artworkInsetConstraints[3].constant = -pad
            }
            if isSymbolArtwork {
                iconView.symbolConfiguration = .init(pointSize: round(15 * scale), weight: .semibold)
            }
        } else {
            textLeadingConstraint?.constant = round(18 * scale)
        }
    }

    deinit {
        iconLoadTask?.cancel()
    }

    func setSelected(_ selected: Bool) {
        guard isRowSelected != selected else { return }
        setRowSelected(selected)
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
        let artLead = iconContainer.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14)
        let wC = iconContainer.widthAnchor.constraint(equalToConstant: size)
        let hC = iconContainer.heightAnchor.constraint(equalToConstant: size)
        let imgT = iconView.topAnchor.constraint(equalTo: iconContainer.topAnchor, constant: inset)
        let imgB = iconView.bottomAnchor.constraint(equalTo: iconContainer.bottomAnchor, constant: -inset)
        let imgL = iconView.leadingAnchor.constraint(equalTo: iconContainer.leadingAnchor, constant: inset)
        let imgR = iconView.trailingAnchor.constraint(equalTo: iconContainer.trailingAnchor, constant: -inset)
        let textLead = textStack.leadingAnchor.constraint(equalTo: iconContainer.trailingAnchor, constant: 12)
        artworkLeadingConstraint = artLead
        artworkWidthConstraint = wC
        artworkHeightConstraint = hC
        artworkInsetConstraints = [imgT, imgB, imgL, imgR]
        textLeadingConstraint = textLead
        return [
            artLead,
            iconContainer.centerYAnchor.constraint(equalTo: centerYAnchor),
            wC,
            hC,
            imgT,
            imgB,
            imgL,
            imgR,
            textLead,
        ]
    }

    override func updateContentStyle() {
        if isRowSelected {
            titleLabel.textColor = isDestructive ? NSColor.systemRed : .white
            badgeLabel.textColor = isAccent ? Theme.nxWhite : NSColor(white: 1.0, alpha: 0.85)
        } else {
            titleLabel.textColor = isDestructive ? NSColor.systemRed.withAlphaComponent(0.9) : NSColor(white: 1.0, alpha: 0.86)
            badgeLabel.textColor = isAccent ? NSColor(white: 1.0, alpha: 0.82) : NSColor(white: 1.0, alpha: 0.50)
        }
    }
}
