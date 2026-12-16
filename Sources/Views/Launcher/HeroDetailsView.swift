import AppKit
import QuartzCore

final class HeroDetailsView: NSView {
    private let mainStack = NSStackView()
    private let titleLabel = NSTextField(wrappingLabelWithString: "")
    private let chipsStack = NSStackView()
    private let actionsStack = NSStackView()
    private let playButton = HeroActionButton(title: "Play", symbol: "play.fill")
    private let optionsButton = HeroActionButton(title: nil, symbol: "slider.horizontal.3")
    private let quitButton = HeroActionButton(title: nil, symbol: "stop.fill")
    private let statsStack = NSStackView()
    private let descriptionContainer = NSView()
    private let descriptionLabel = NSTextField(wrappingLabelWithString: "")
    private let moreButton = HeroTextLinkButton()
    private let screenshotsStack = NSStackView()
    private var screenshotTiles: [HeroScreenshotTileView] = []
    private var currentScreenshotCount = 0
    private var lastChipTexts: [String] = []
    private var lastStatItems: [(symbol: String, text: String)] = []
    private(set) var hasReadMore = false
    var statsStackFrame: NSRect {
        statsStack.frame
    }

    var onPlay: (() -> Void)?
    var onOptions: (() -> Void)?
    var onQuit: (() -> Void)?
    var onOpenDescription: (() -> Void)?
    var onOpenScreenshot: ((Int) -> Void)?

    var isQuitButtonVisible: Bool {
        !quitButton.isHidden
    }

    func setIsActiveGame(_ active: Bool) {
        playButton.setTitle(active ? "Resume" : "Play")
        let hidden = actionsStack.isHidden
        optionsButton.isHidden = hidden
        quitButton.isHidden = hidden || !active
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private static func makeTextShadow() -> NSShadow {
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.78)
        shadow.shadowOffset = NSSize(width: 0, height: -1.5)
        shadow.shadowBlurRadius = 6
        return shadow
    }

    private func setup() {
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = .systemFont(ofSize: 42, weight: .bold)
        titleLabel.textColor = Theme.nxWhite
        titleLabel.isSelectable = false
        titleLabel.maximumNumberOfLines = 1
        titleLabel.usesSingleLineMode = true
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.shadow = Self.makeTextShadow()
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        chipsStack.orientation = .horizontal
        chipsStack.alignment = .centerY
        chipsStack.spacing = 10
        chipsStack.setHuggingPriority(.required, for: .horizontal)
        chipsStack.translatesAutoresizingMaskIntoConstraints = false

        playButton.onActivate = { [weak self] in self?.onPlay?() }
        optionsButton.onActivate = { [weak self] in self?.onOptions?() }
        quitButton.onActivate = { [weak self] in self?.onQuit?() }
        quitButton.toolTip = "Quit Game"
        quitButton.isHidden = true
        moreButton.onActivate = { [weak self] in self?.onOpenDescription?() }
        moreButton.isHidden = true

        statsStack.orientation = .horizontal
        statsStack.alignment = .centerY
        statsStack.spacing = 10
        statsStack.setHuggingPriority(.required, for: .horizontal)
        statsStack.setContentHuggingPriority(.required, for: .vertical)
        statsStack.setContentHuggingPriority(.required, for: .horizontal)
        statsStack.setContentCompressionResistancePriority(.required, for: .vertical)
        statsStack.setContentCompressionResistancePriority(.required, for: .horizontal)
        statsStack.translatesAutoresizingMaskIntoConstraints = false
        statsStack.isHidden = true

        actionsStack.orientation = .horizontal
        actionsStack.alignment = .centerY
        actionsStack.spacing = 12
        actionsStack.setHuggingPriority(.required, for: .horizontal)
        actionsStack.setContentHuggingPriority(.required, for: .vertical)
        actionsStack.setContentHuggingPriority(.required, for: .horizontal)
        actionsStack.setContentCompressionResistancePriority(.required, for: .vertical)
        actionsStack.setContentCompressionResistancePriority(.required, for: .horizontal)
        actionsStack.translatesAutoresizingMaskIntoConstraints = false
        actionsStack.addArrangedSubview(playButton)
        actionsStack.addArrangedSubview(optionsButton)
        actionsStack.addArrangedSubview(quitButton)
        actionsStack.addArrangedSubview(statsStack)
        actionsStack.setCustomSpacing(22, after: quitButton)

        descriptionContainer.translatesAutoresizingMaskIntoConstraints = false

        descriptionLabel.font = .systemFont(ofSize: 22, weight: .regular)
        descriptionLabel.textColor = Theme.nxWhite.withAlphaComponent(0.92)
        descriptionLabel.isSelectable = false
        descriptionLabel.maximumNumberOfLines = 4
        descriptionLabel.lineBreakMode = .byWordWrapping
        descriptionLabel.usesSingleLineMode = false
        descriptionLabel.cell?.wraps = true
        descriptionLabel.cell?.truncatesLastVisibleLine = true
        descriptionLabel.shadow = Self.makeTextShadow()
        descriptionLabel.translatesAutoresizingMaskIntoConstraints = false

        descriptionContainer.addSubview(descriptionLabel)
        descriptionContainer.addSubview(moreButton)

        let descHeight = descriptionContainer.heightAnchor.constraint(equalToConstant: 184)
        descHeight.priority = NSLayoutConstraint.Priority(740)

        NSLayoutConstraint.activate([
            descriptionContainer.widthAnchor.constraint(lessThanOrEqualToConstant: 1080),
            descriptionContainer.heightAnchor.constraint(greaterThanOrEqualToConstant: 88),
            descriptionContainer.heightAnchor.constraint(lessThanOrEqualToConstant: 184),
            descHeight,

            descriptionLabel.leadingAnchor.constraint(equalTo: descriptionContainer.leadingAnchor),
            descriptionLabel.trailingAnchor.constraint(equalTo: descriptionContainer.trailingAnchor),
            descriptionLabel.topAnchor.constraint(equalTo: descriptionContainer.topAnchor),
            descriptionLabel.bottomAnchor.constraint(lessThanOrEqualTo: descriptionContainer.bottomAnchor, constant: -36),

            moreButton.leadingAnchor.constraint(equalTo: descriptionContainer.leadingAnchor),
            moreButton.bottomAnchor.constraint(equalTo: descriptionContainer.bottomAnchor),
        ])

        screenshotsStack.orientation = .horizontal
        screenshotsStack.alignment = .centerY
        screenshotsStack.spacing = 12
        screenshotsStack.translatesAutoresizingMaskIntoConstraints = false

        for idx in 0 ..< 5 {
            let tile = HeroScreenshotTileView()
            tile.isHidden = true
            tile.onActivate = { [weak self] in
                self?.onOpenScreenshot?(idx)
            }
            screenshotTiles.append(tile)
            screenshotsStack.addArrangedSubview(tile)
        }

        mainStack.orientation = .vertical
        mainStack.alignment = .leading
        mainStack.spacing = 12
        mainStack.setHuggingPriority(.required, for: .vertical)
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        mainStack.addArrangedSubview(titleLabel)
        mainStack.addArrangedSubview(chipsStack)
        mainStack.addArrangedSubview(actionsStack)
        mainStack.addArrangedSubview(descriptionContainer)
        mainStack.addArrangedSubview(screenshotsStack)
        mainStack.setCustomSpacing(14, after: chipsStack)
        mainStack.setCustomSpacing(16, after: actionsStack)
        mainStack.setCustomSpacing(18, after: descriptionContainer)

        addSubview(mainStack)

        let descPrefWidth = descriptionContainer.widthAnchor.constraint(equalToConstant: 1080)
        descPrefWidth.priority = .defaultHigh

        let mainBottom = mainStack.bottomAnchor.constraint(equalTo: bottomAnchor)
        mainBottom.priority = NSLayoutConstraint.Priority(745)

        NSLayoutConstraint.activate([
            mainStack.leadingAnchor.constraint(equalTo: leadingAnchor),
            mainStack.topAnchor.constraint(equalTo: topAnchor),
            mainStack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            mainBottom,

            titleLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 1120),
            descPrefWidth,
        ])
    }

    func configure(
        title: String,
        metadata: GameMetadata?,
        fallbackSubtitle: String?,
        lastPlayedText: String?,
        playTimeText: String? = nil,
        showActions: Bool = true,
        transitionDirection: CGFloat = 0
    ) {
        let titleChanged = titleLabel.stringValue != title
        titleLabel.stringValue = title
        titleLabel.isHidden = false
        actionsStack.isHidden = !showActions
        optionsButton.isHidden = !showActions
        if !showActions {
            quitButton.isHidden = true
        }

        let chips = metadata?.metadataChips ?? (fallbackSubtitle.map { [$0] } ?? [])
        let filteredChips = chips.filter { !$0.isEmpty }
        if filteredChips != lastChipTexts {
            lastChipTexts = filteredChips
            for view in chipsStack.arrangedSubviews {
                chipsStack.removeArrangedSubview(view)
                view.removeFromSuperview()
            }
            for text in filteredChips {
                chipsStack.addArrangedSubview(makeChip(text))
            }
            chipsStack.isHidden = filteredChips.isEmpty
        }

        var statItems: [(symbol: String, text: String)] = []
        if let lastPlayedText, !lastPlayedText.isEmpty {
            statItems.append(("clock.arrow.circlepath", lastPlayedText))
        }
        if let playTimeText, !playTimeText.isEmpty {
            statItems.append(("hourglass", playTimeText))
        }
        let statsChanged = statItems.count != lastStatItems.count ||
            zip(statItems, lastStatItems).contains { $0.symbol != $1.symbol || $0.text != $1.text }
        if statsChanged {
            lastStatItems = statItems
            for view in statsStack.arrangedSubviews {
                statsStack.removeArrangedSubview(view)
                view.removeFromSuperview()
            }
            for item in statItems {
                statsStack.addArrangedSubview(makeStatChip(symbol: item.symbol, text: item.text))
            }
            statsStack.isHidden = statItems.isEmpty
        }

        let desc = metadata?.cleanDescription ?? ""
        if desc.isEmpty {
            descriptionLabel.stringValue = ""
            descriptionLabel.isHidden = true
            hasReadMore = false
            moreButton.isHidden = true
        } else {
            let style = NSMutableParagraphStyle()
            style.lineSpacing = 5
            style.paragraphSpacing = 10
            style.lineBreakMode = .byWordWrapping
            let font = NSFont.systemFont(ofSize: 22, weight: .regular)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: Theme.nxWhite.withAlphaComponent(0.92),
                .paragraphStyle: style,
                .shadow: Self.makeTextShadow(),
            ]
            let attrStr = NSAttributedString(string: desc, attributes: attrs)
            descriptionLabel.attributedStringValue = attrStr
            descriptionLabel.isHidden = false

            let maxWidth = max(480, min(1080, bounds.width > 0 ? bounds.width : 1040))
            let measuredHeight = attrStr.boundingRect(
                with: NSSize(width: maxWidth, height: 2000),
                options: [.usesLineFragmentOrigin, .usesFontLeading]
            ).height
            hasReadMore = measuredHeight > 136
            moreButton.isHidden = !hasReadMore
        }

        if titleChanged, transitionDirection != 0 {
            animateTextTransition(direction: transitionDirection)
        }
    }

    private func animateTextTransition(direction: CGFloat) {
        let offset = direction * 12
        let layers = [titleLabel.layer, chipsStack.layer, statsStack.layer, descriptionContainer.layer].compactMap { $0 }
        let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
        for layer in layers {
            let slide = CABasicAnimation(keyPath: "transform.translation.x")
            slide.fromValue = offset
            slide.toValue = 0
            slide.duration = 0.22
            slide.timingFunction = timing
            layer.add(slide, forKey: "heroSlide")

            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0.35
            fade.toValue = 1.0
            fade.duration = 0.22
            fade.timingFunction = timing
            layer.add(fade, forKey: "heroFade")
        }
    }

    private func makeChip(_ text: String) -> NSView {
        let pill = NSView()
        pill.wantsLayer = true
        pill.layer?.backgroundColor = Theme.surface.withAlphaComponent(0.82).cgColor
        pill.layer?.cornerRadius = 9
        pill.layer?.cornerCurve = .continuous
        pill.layer?.borderWidth = 1
        pill.layer?.borderColor = Theme.subtleBorder.cgColor
        pill.setContentHuggingPriority(.required, for: .horizontal)
        pill.setContentCompressionResistancePriority(.required, for: .horizontal)
        pill.translatesAutoresizingMaskIntoConstraints = false

        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 15, weight: .semibold)
        label.textColor = Theme.nxWhite.withAlphaComponent(0.94)
        label.translatesAutoresizingMaskIntoConstraints = false
        pill.addSubview(label)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 13),
            label.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -13),
            label.topAnchor.constraint(equalTo: pill.topAnchor, constant: 6),
            label.bottomAnchor.constraint(equalTo: pill.bottomAnchor, constant: -6),
        ])
        return pill
    }

    private func makeStatChip(symbol: String, text: String) -> NSView {
        let pill = NSView()
        pill.wantsLayer = true
        pill.layer?.backgroundColor = Theme.surface.withAlphaComponent(0.76).cgColor
        pill.layer?.cornerRadius = 10
        pill.layer?.cornerCurve = .continuous
        pill.layer?.borderWidth = 1
        pill.layer?.borderColor = Theme.subtleBorder.cgColor
        pill.setContentHuggingPriority(.required, for: .horizontal)
        pill.setContentCompressionResistancePriority(.required, for: .horizontal)
        pill.translatesAutoresizingMaskIntoConstraints = false

        let iconView = NSImageView()
        iconView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 13.5, weight: .semibold))
        iconView.contentTintColor = Theme.nxWhite.withAlphaComponent(0.78)
        iconView.setContentHuggingPriority(.required, for: .horizontal)
        iconView.setContentCompressionResistancePriority(.required, for: .horizontal)
        iconView.translatesAutoresizingMaskIntoConstraints = false

        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 15, weight: .semibold)
        label.textColor = Theme.nxWhite.withAlphaComponent(0.94)
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        label.translatesAutoresizingMaskIntoConstraints = false

        let row = NSStackView(views: [iconView, label])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 7
        row.setHuggingPriority(.required, for: .horizontal)
        row.setContentHuggingPriority(.required, for: .horizontal)
        row.setContentCompressionResistancePriority(.required, for: .horizontal)
        row.translatesAutoresizingMaskIntoConstraints = false
        pill.addSubview(row)

        NSLayoutConstraint.activate([
            pill.heightAnchor.constraint(equalToConstant: 34),
            row.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 13),
            row.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -14),
            row.centerYAnchor.constraint(equalTo: pill.centerYAnchor),
        ])
        return pill
    }

    func setFocusedAction(_ index: Int?) {
        playButton.setFocused(index == 0)
        optionsButton.setFocused(index == 1)
        quitButton.setFocused(index == 2 && !quitButton.isHidden)
    }

    func setFocusedReadMore(_ focused: Bool) {
        moreButton.setFocused(focused && hasReadMore)
    }

    func setFocusedScreenshot(_ index: Int?) {
        for (i, tile) in screenshotTiles.enumerated() {
            tile.setFocused(index == i && i < currentScreenshotCount)
        }
    }

    func setScreenshots(_ images: [NSImage], totalCount: Int) {
        currentScreenshotCount = min(images.count, screenshotTiles.count)
        var newlyRevealedTiles: [HeroScreenshotTileView] = []
        for (i, tile) in screenshotTiles.enumerated() {
            if i < currentScreenshotCount {
                let wasHidden = tile.isHidden
                tile.setImage(images[i])
                tile.setExtraCount(i == screenshotTiles.count - 1 ? max(0, totalCount - screenshotTiles.count) : 0)
                if wasHidden {
                    tile.alphaValue = 0
                    tile.isHidden = false
                    newlyRevealedTiles.append(tile)
                } else {
                    tile.alphaValue = 1
                }
            } else {
                tile.alphaValue = 0
                tile.setImage(nil)
                tile.setExtraCount(0)
                tile.setFocused(false)
                tile.isHidden = true
            }
        }
        screenshotsStack.isHidden = currentScreenshotCount == 0
        if !newlyRevealedTiles.isEmpty {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.18
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                for tile in newlyRevealedTiles {
                    tile.animator().alphaValue = 1
                }
            }
        }
    }

    func clearImages() {
        currentScreenshotCount = 0
        for tile in screenshotTiles {
            tile.alphaValue = 0
            tile.setImage(nil)
            tile.setExtraCount(0)
            tile.setFocused(false)
            tile.isHidden = true
        }
        screenshotsStack.isHidden = true
    }
}
