import AppKit
import QuartzCore

/// Bottom launcher bar containing input status, compact sort/view icons, pagination, and action hints.
final class LauncherFooterView: NSView {
    struct HintContext: Equatable {
        let sortMode: SortMode
        let gridLayout: GridLayout
        let isHeroExpanded: Bool
        let focusZone: HeroFocusZone?
        let isPaginated: Bool
        let hasGames: Bool
        let isSettingsFocused: Bool
        var isActiveGameSelected: Bool = false
        var hasActiveGame: Bool = false
        var isAllGamesOpen: Bool = false
        var canOpenAllGames: Bool = false
        var isAllGamesTileSelected: Bool = false
        let glyphs: ControllerGlyphs
        let isControllerConnected: Bool
    }

    var onToggleSort: (() -> Void)?
    var onToggleView: (() -> Void)?
    var onPrimaryConfirm: (() -> Void)?
    var onSecondaryBack: (() -> Void)?
    var onCardActivated: (() -> Void)?
    var onGameOptions: (() -> Void)?
    var onQuitActiveGame: (() -> Void)?
    var onPageForward: (() -> Void)?
    var onSelectPage: ((Int) -> Void)?
    var onQuit: (() -> Void)?

    private let inputStatusStrip = InputStatusStripView()
    private let dividerView = NSView()
    private let bottomLeftStack = NSStackView()
    private let modeIconsStack = NSStackView()
    private let sortButton = FooterIconButton()
    private let footerStack = NSStackView()
    private let centerSlot = NSStackView()
    private let pageDotsView = PageIndicatorView()
    private let pageStatusLabel = NSTextField(labelWithString: "")
    private var pageStatusLeadingConstraint: NSLayoutConstraint?
    private var pageStatusTrailingConstraint: NSLayoutConstraint?

    private enum CompactionTier: Equatable {
        case full
        case compact
        case narrow
    }

    private var compactionTier: CompactionTier = .full
    private var prefersDots = false
    private var cachedTotalPages: Int?
    private var hasGames = true
    private var showModeIcons = false
    private var fullModeWidth: CGFloat = 0
    private var fullFooterWidth: CGFloat = 0
    private var lastHintContext: HintContext?
    private var currentScale: CGFloat = 1.0
    private var dividerWidthConstraint: NSLayoutConstraint?
    private var dividerHeightConstraint: NSLayoutConstraint?
    private var bottomLeftLeadingConstraint: NSLayoutConstraint?
    private var bottomLeftTrailingConstraint: NSLayoutConstraint?
    private var footerTrailingConstraint: NSLayoutConstraint?
    private var footerBottomConstraint: NSLayoutConstraint?
    private var lastCurrentPage = 0

    /// Expose frames for layout verification tests.
    var bottomLeftFrame: NSRect {
        bottomLeftStack.frame
    }

    var pageStatusFrame: NSRect {
        centerSlot.frame
    }

    var isPageStatusHidden: Bool {
        centerSlot.isHidden
    }

    var footerStackFrame: NSRect {
        footerStack.frame
    }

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

        dividerView.wantsLayer = true
        dividerView.layer?.backgroundColor = Theme.subtleBorder.cgColor
        dividerView.translatesAutoresizingMaskIntoConstraints = false
        let divW = dividerView.widthAnchor.constraint(equalToConstant: 1)
        let divH = dividerView.heightAnchor.constraint(equalToConstant: 18)
        dividerWidthConstraint = divW
        dividerHeightConstraint = divH
        NSLayoutConstraint.activate([
            divW,
            divH,
        ])

        sortButton.onActivate = { [weak self] in self?.onToggleSort?() }

        modeIconsStack.orientation = .horizontal
        modeIconsStack.spacing = 6
        modeIconsStack.alignment = .centerY
        modeIconsStack.setHuggingPriority(.required, for: .horizontal)
        modeIconsStack.setContentHuggingPriority(.required, for: .horizontal)
        modeIconsStack.setContentCompressionResistancePriority(.required, for: .horizontal)
        modeIconsStack.addArrangedSubview(sortButton)

        bottomLeftStack.orientation = .horizontal
        bottomLeftStack.spacing = 14
        bottomLeftStack.alignment = .centerY
        bottomLeftStack.setHuggingPriority(.required, for: .horizontal)
        bottomLeftStack.setContentHuggingPriority(.required, for: .horizontal)
        bottomLeftStack.setContentCompressionResistancePriority(.required, for: .horizontal)
        bottomLeftStack.translatesAutoresizingMaskIntoConstraints = false
        bottomLeftStack.addArrangedSubview(inputStatusStrip)
        bottomLeftStack.addArrangedSubview(dividerView)
        bottomLeftStack.addArrangedSubview(modeIconsStack)
        addSubview(bottomLeftStack)

        pageDotsView.translatesAutoresizingMaskIntoConstraints = false
        pageDotsView.onSelectPage = { [weak self] page in self?.onSelectPage?(page) }
        pageDotsView.isHidden = true

        pageStatusLabel.font = .monospacedDigitSystemFont(ofSize: 18, weight: .medium)
        pageStatusLabel.textColor = Theme.nxWhite.withAlphaComponent(0.90)
        pageStatusLabel.alignment = .center
        pageStatusLabel.translatesAutoresizingMaskIntoConstraints = false
        pageStatusLabel.isHidden = true

        centerSlot.orientation = .horizontal
        centerSlot.alignment = .centerY
        centerSlot.spacing = 0
        centerSlot.translatesAutoresizingMaskIntoConstraints = false
        centerSlot.addArrangedSubview(pageDotsView)
        centerSlot.addArrangedSubview(pageStatusLabel)
        centerSlot.isHidden = true
        addSubview(centerSlot)

        footerStack.orientation = .horizontal
        footerStack.spacing = 20
        footerStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(footerStack)

        let pageCenterX = centerSlot.centerXAnchor.constraint(equalTo: centerXAnchor)
        pageCenterX.priority = .defaultHigh

        let pageLeading = centerSlot.leadingAnchor.constraint(
            greaterThanOrEqualTo: bottomLeftStack.trailingAnchor, constant: 18
        )
        let pageTrailing = footerStack.leadingAnchor.constraint(
            greaterThanOrEqualTo: centerSlot.trailingAnchor, constant: 18
        )
        pageStatusLeadingConstraint = pageLeading
        pageStatusTrailingConstraint = pageTrailing

        let blLead = bottomLeftStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 48)
        let blTrail = bottomLeftStack.trailingAnchor.constraint(
            lessThanOrEqualTo: footerStack.leadingAnchor, constant: -18
        )
        let footTrail = footerStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -48)
        let footBot = footerStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -22)
        bottomLeftLeadingConstraint = blLead
        bottomLeftTrailingConstraint = blTrail
        footerTrailingConstraint = footTrail
        footerBottomConstraint = footBot

        NSLayoutConstraint.activate([
            blLead,
            bottomLeftStack.centerYAnchor.constraint(equalTo: footerStack.centerYAnchor),
            blTrail,

            pageCenterX,
            centerSlot.centerYAnchor.constraint(equalTo: footerStack.centerYAnchor),

            footerStack.topAnchor.constraint(equalTo: topAnchor),
            footTrail,
            footBot,
        ])
    }

    func updateLayout(for viewportSize: CGSize) {
        let scale = UIScale.factor(for: viewportSize)
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale

        dividerWidthConstraint?.constant = max(1, round(scale))
        dividerHeightConstraint?.constant = round(18 * scale)
        modeIconsStack.spacing = round(6 * scale)
        bottomLeftStack.spacing = round(14 * scale)
        bottomLeftLeadingConstraint?.constant = round(48 * scale)
        bottomLeftTrailingConstraint?.constant = -round(18 * scale)
        pageStatusLeadingConstraint?.constant = round(18 * scale)
        pageStatusTrailingConstraint?.constant = round(18 * scale)
        footerStack.spacing = round(20 * scale)
        footerTrailingConstraint?.constant = -round(48 * scale)
        footerBottomConstraint?.constant = -round(22 * scale)

        inputStatusStrip.updateScale(scale)
        sortButton.updateScale(scale)
        pageDotsView.updateScale(scale)
        if let totalPages = cachedTotalPages, totalPages > 1 {
            setPageStatus(currentPage: lastCurrentPage, totalPages: totalPages, showDots: prefersDots)
        }
        if let lastHintContext {
            self.lastHintContext = nil
            rebuildHints(lastHintContext)
        }
    }

    override func layout() {
        applyCompactionIfNeeded()
        super.layout()
    }

    func setBatteryDisplayMode(_ mode: BatteryDisplayMode, status: ControllerStatus?) {
        inputStatusStrip.setBatteryDisplayMode(mode, status: status)
        needsLayout = true
    }

    func refreshInputStatus(status: ControllerStatus?) {
        inputStatusStrip.refresh(status: status)
        needsLayout = true
    }

    func setPageStatus(currentPage: Int, totalPages: Int?, showDots: Bool = false) {
        lastCurrentPage = currentPage
        cachedTotalPages = totalPages
        prefersDots = showDots
        guard let totalPages, totalPages > 1 else {
            pageStatusLabel.stringValue = ""
            pageStatusLabel.isHidden = true
            pageDotsView.isHidden = true
            centerSlot.isHidden = true
            pageStatusLeadingConstraint?.isActive = false
            pageStatusTrailingConstraint?.isActive = false
            needsLayout = true
            return
        }
        let font = NSFont.monospacedDigitSystemFont(ofSize: round(18 * currentScale), weight: .semibold)
        let mutedFont = NSFont.monospacedDigitSystemFont(ofSize: round(18 * currentScale), weight: .medium)
        let attr = NSMutableAttributedString(
            string: "\(currentPage)",
            attributes: [.font: font, .foregroundColor: Theme.nxWhite]
        )
        attr.append(
            NSAttributedString(
                string: " / \(totalPages)",
                attributes: [.font: mutedFont, .foregroundColor: Theme.nxWhite.withAlphaComponent(0.55)]
            )
        )
        pageStatusLabel.attributedStringValue = attr

        if showDots, totalPages <= 8 {
            pageDotsView.update(
                currentPage: max(0, currentPage - 1), totalPages: totalPages, axis: .horizontal
            )
        } else {
            pageDotsView.isHidden = true
        }

        centerSlot.isHidden = false
        pageStatusLeadingConstraint?.isActive = true
        pageStatusTrailingConstraint?.isActive = true
        applyCenterPaginationMode(forceCompactText: false)
        needsLayout = true
    }

    private func applyCenterPaginationMode(forceCompactText: Bool) {
        guard let totalPages = cachedTotalPages, totalPages > 1 else { return }
        let useDots = prefersDots && totalPages <= 8 && !forceCompactText
        pageDotsView.isHidden = !useDots
        pageStatusLabel.isHidden = useDots
    }

    func pulseStatusBadge() {
        guard let layer = bottomLeftStack.layer else { return }
        let anim = CAKeyframeAnimation(keyPath: "transform.scale")
        anim.values = [1.0, 1.08, 1.0]
        anim.keyTimes = [0, 0.4, 1]
        anim.duration = 0.22
        anim.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(anim, forKey: "statusPulse")
    }

    func rebuildHints(_ context: HintContext) {
        guard lastHintContext != context else { return }
        lastHintContext = context
        hasGames = context.hasGames
        let sortImage = HintStackBuilder.sortModeIcon(for: context.sortMode, scale: currentScale)
        sortButton.setImage(sortImage, tooltip: "Sort: \(context.sortMode.label) (Tab)")

        let shouldShowModeIcons = context.hasGames && context.isAllGamesOpen
        showModeIcons = shouldShowModeIcons
        dividerView.isHidden = !shouldShowModeIcons
        modeIconsStack.isHidden = !shouldShowModeIcons
        fullModeWidth = shouldShowModeIcons ? modeIconsStack.fittingSize.width : 0

        footerStack.spacing = round(20 * currentScale)
        populateFooterHints(context)
        fullFooterWidth = footerStack.fittingSize.width

        compactionTier = .full
        bottomLeftStack.spacing = round(14 * currentScale)
        applyCenterPaginationMode(forceCompactText: false)
        applyCompactionIfNeeded()
    }

    private func populateFooterHints(_ context: HintContext) {
        let glyphs = context.glyphs
        var footerHints:
            [(symbol: String, controllerText: String, keyboardText: String, action: (() -> Void)?)]
        if context.isSettingsFocused {
            footerHints = [
                (glyphs.a, "Settings", "Settings (Return)", { [weak self] in self?.onPrimaryConfirm?() }),
                (glyphs.b, "Back", "Back (Esc)", { [weak self] in self?.onSecondaryBack?() }),
            ]
        } else if context.gridLayout.isHero, context.isHeroExpanded {
            let playTitle = context.isActiveGameSelected ? "Resume" : "Play"
            let primaryLabel =
                switch context.focusZone {
                case .actions(1): "Game Options"
                case .readMore: "Read"
                case .screenshots: "View"
                default: playTitle
                }
            footerHints = [
                (
                    glyphs.a, primaryLabel, "\(primaryLabel) (Return)",
                    { [weak self] in self?.onPrimaryConfirm?() }
                ),
            ]
            let secondaryHint: (symbol: String, controllerText: String, keyboardText: String, action: (() -> Void)?) =
                if context.isActiveGameSelected {
                    (glyphs.x, "Quit Game", "Quit Game (Q)", { [weak self] in self?.onQuitActiveGame?() })
                } else {
                    (glyphs.x, "Game Options", "Game Options (O)", { [weak self] in self?.onGameOptions?() })
                }
            if case .actions(1) = context.focusZone {
                // Primary action already opens Game Options; avoid repeating it on X/O.
            } else {
                footerHints.append(secondaryHint)
            }
            footerHints.append(
                (glyphs.b, "Back", "Back (Esc)", { [weak self] in self?.onSecondaryBack?() })
            )
        } else if context.isAllGamesOpen {
            footerHints = []
            if context.hasGames {
                let playTitle = context.isActiveGameSelected ? "Resume" : "Play"
                footerHints.append(
                    (glyphs.a, playTitle, "\(playTitle) (Return)", { [weak self] in self?.onCardActivated?() })
                )
                if context.isActiveGameSelected {
                    footerHints.append(
                        (glyphs.x, "Quit Game", "Quit Game (Q)", { [weak self] in self?.onQuitActiveGame?() })
                    )
                } else {
                    footerHints.append(
                        (glyphs.x, "Game Options", "Game Options (O)", { [weak self] in self?.onGameOptions?() })
                    )
                }
            }
            footerHints.append((glyphs.grid, "Home", "Home (G)", { [weak self] in self?.onToggleView?() }))
            footerHints.append((glyphs.b, "Back", "Back (Esc)", { [weak self] in self?.onSecondaryBack?() }))
        } else {
            footerHints = []
            if context.hasGames {
                if context.isAllGamesTileSelected {
                    footerHints.append(
                        (glyphs.a, "All Games", "All Games (Return)", { [weak self] in self?.onPrimaryConfirm?() })
                    )
                    if context.hasActiveGame {
                        footerHints.append(
                            (glyphs.x, "Quit Game", "Quit Game (Q)", { [weak self] in self?.onQuitActiveGame?() })
                        )
                    }
                } else {
                    let playTitle = context.isActiveGameSelected ? "Resume" : "Play"
                    footerHints.append(
                        (glyphs.a, playTitle, "\(playTitle) (Return)", { [weak self] in self?.onCardActivated?() })
                    )
                    if context.isActiveGameSelected {
                        footerHints.append(
                            (glyphs.x, "Quit Game", "Quit Game (Q)", { [weak self] in self?.onQuitActiveGame?() })
                        )
                    } else {
                        footerHints.append(
                            (glyphs.x, "Game Options", "Game Options (O)", { [weak self] in self?.onGameOptions?() })
                        )
                    }
                    if context.canOpenAllGames {
                        footerHints.append(
                            (glyphs.grid, "All Games", "All Games (G)", { [weak self] in self?.onToggleView?() })
                        )
                    }
                }
            }
            footerHints.append((glyphs.b, "Quit", "Quit (Esc)", { [weak self] in self?.onQuit?() }))
        }
        HintStackBuilder.populateHintStack(
            footerStack, hints: footerHints, isControllerConnected: context.isControllerConnected,
            fontSize: round(18 * currentScale), glyphSize: round(22 * currentScale)
        )
    }

    private func applyCompactionIfNeeded() {
        let width = bounds.width
        guard width > 0 else { return }

        let scale = currentScale
        let horizontalMargins = round(96 * scale)
        let hasDots = prefersDots && (cachedTotalPages ?? 0) <= 8 && !centerSlot.isHidden
        let reservePad = round(36 * scale)
        let dotsReserve: CGFloat =
            centerSlot.isHidden
                ? round(18 * scale)
                : ((hasDots ? pageDotsView.fittingSize.width : pageStatusLabel.intrinsicContentSize.width)
                    + reservePad)
        let textReserve: CGFloat =
            centerSlot.isHidden
                ? round(18 * scale)
                : (pageStatusLabel.intrinsicContentSize.width + reservePad)

        let inputWidth = inputStatusStrip.fittingSize.width
        let leftWidth = inputWidth + (showModeIcons ? (round(29 * scale) + fullModeWidth) : 0)
        let fullRequired = horizontalMargins + leftWidth + dotsReserve + fullFooterWidth

        let compactFooterWidth = max(0, fullFooterWidth - round(16 * scale))
        let compactRequired = horizontalMargins + leftWidth + dotsReserve + compactFooterWidth

        let targetTier: CompactionTier =
            if width >= fullRequired {
                .full
            } else if width >= compactRequired {
                .compact
            } else {
                .narrow
            }

        let shouldHideModeIcons =
            !showModeIcons
                || (targetTier == .narrow
                    && (horizontalMargins + leftWidth + textReserve + compactFooterWidth) > width)
        let shouldForceCompactText = targetTier == .narrow && hasDots

        let isStateUnchanged =
            targetTier == compactionTier
                && modeIconsStack.isHidden == shouldHideModeIcons
                && pageStatusLabel.isHidden != shouldForceCompactText
        guard !isStateUnchanged else { return }

        compactionTier = targetTier
        switch targetTier {
        case .full:
            dividerView.isHidden = !showModeIcons
            modeIconsStack.isHidden = !showModeIcons
            bottomLeftStack.spacing = round(14 * scale)
            footerStack.spacing = round(20 * scale)
            applyCenterPaginationMode(forceCompactText: false)
        case .compact:
            dividerView.isHidden = !showModeIcons
            modeIconsStack.isHidden = !showModeIcons
            bottomLeftStack.spacing = round(10 * scale)
            footerStack.spacing = round(12 * scale)
            applyCenterPaginationMode(forceCompactText: false)
        case .narrow:
            dividerView.isHidden = shouldHideModeIcons
            modeIconsStack.isHidden = shouldHideModeIcons
            bottomLeftStack.spacing = round(10 * scale)
            footerStack.spacing = round(12 * scale)
            applyCenterPaginationMode(forceCompactText: true)
        }
    }
}
