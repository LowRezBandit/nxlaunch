import AppKit

/// Empty-library placeholder displaying the configured search paths and quick action hints.
final class LauncherEmptyStateView: NSStackView {
    var onChooseFolder: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    var onRescan: (() -> Void)?

    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let pathPill = EmptyPathPillView()
    private let hintsStack = NSStackView()
    private var currentScale: CGFloat = 1.0
    private var lastGlyphs: ControllerGlyphs?
    private var lastControllerConnected = false

    var hintsStackFrame: NSRect {
        hintsStack.frame
    }

    var pathPillFrame: NSRect {
        pathPill.frame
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
        orientation = .vertical
        spacing = 14
        alignment = .centerX
        translatesAutoresizingMaskIntoConstraints = false
        isHidden = true

        iconView.image = NSImage(systemSymbolName: "folder.badge.questionmark", accessibilityDescription: nil)
        iconView.contentTintColor = Theme.nxWhite.withAlphaComponent(0.75)
        iconView.symbolConfiguration = .init(pointSize: 44, weight: .regular)
        iconView.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = .systemFont(ofSize: 28, weight: .semibold)
        titleLabel.textColor = Theme.nxWhite
        titleLabel.alignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        pathPill.onActivate = { [weak self] in self?.onChooseFolder?() }

        hintsStack.orientation = .horizontal
        hintsStack.spacing = 28
        hintsStack.alignment = .centerY
        hintsStack.setHuggingPriority(.required, for: .horizontal)
        hintsStack.setContentHuggingPriority(.required, for: .horizontal)
        hintsStack.setContentCompressionResistancePriority(.required, for: .horizontal)
        hintsStack.translatesAutoresizingMaskIntoConstraints = false

        addArrangedSubview(iconView)
        addArrangedSubview(titleLabel)
        addArrangedSubview(pathPill)
        addArrangedSubview(hintsStack)
        setCustomSpacing(24, after: pathPill)
    }

    func configure(config: LauncherConfig, glyphs: ControllerGlyphs, isControllerConnected: Bool) {
        let mappedDirs = config.gamesDir.map { raw -> String in
            if raw == LauncherConfig.compileSentinel {
                return "nxCompile (\(LauncherConfig.nxCompileGamesDir() ?? "/Applications"))"
            }
            return raw
        }
        let dirs = mappedDirs.joined(separator: ", ")
        titleLabel.stringValue = config.onlyNxnative ? "No nxnative Games Found" : "No Games Found"
        pathPill.setPath(dirs)
        updateHints(glyphs: glyphs, isControllerConnected: isControllerConnected)
    }

    func updateHints(glyphs: ControllerGlyphs, isControllerConnected: Bool) {
        lastGlyphs = glyphs
        lastControllerConnected = isControllerConnected
        let hints: [(symbol: String, controllerText: String, keyboardText: String, action: (() -> Void)?)] = [
            (glyphs.a, "Choose Folder", "Choose Folder (Return)", { [weak self] in self?.onChooseFolder?() }),
            (glyphs.menu, "Settings", "Settings (,)", { [weak self] in self?.onOpenSettings?() }),
            (glyphs.l3, "Rescan", "Rescan (R)", { [weak self] in self?.onRescan?() }),
        ]
        HintStackBuilder.populateHintStack(
            hintsStack,
            hints: hints,
            isControllerConnected: isControllerConnected,
            fontSize: round(17 * currentScale),
            glyphSize: round(22 * currentScale)
        )
    }

    func updateLayout(for viewportSize: CGSize) {
        let scale = UIScale.factor(for: viewportSize)
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale

        spacing = round(14 * scale)
        iconView.symbolConfiguration = .init(pointSize: round(44 * scale), weight: .regular)
        titleLabel.font = .systemFont(ofSize: round(28 * scale), weight: .semibold)
        pathPill.updateScale(scale)
        hintsStack.spacing = round(28 * scale)
        setCustomSpacing(round(24 * scale), after: pathPill)
        if let lastGlyphs {
            updateHints(glyphs: lastGlyphs, isControllerConnected: lastControllerConnected)
        }
    }
}

/// Interactive path pill in the empty state that opens the folder picker on click.
private final class EmptyPathPillView: NSView, HoverResettable {
    var onActivate: (() -> Void)?

    private let pathLabel = NSTextField(labelWithString: "")
    private let chevronView = NSImageView()
    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false
    private var labelTopConstraint: NSLayoutConstraint?
    private var labelBottomConstraint: NSLayoutConstraint?
    private var labelLeadingConstraint: NSLayoutConstraint?
    private var labelMaxWidthConstraint: NSLayoutConstraint?
    private var chevronLeadingConstraint: NSLayoutConstraint?
    private var chevronTrailingConstraint: NSLayoutConstraint?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.cornerCurve = .circular
        layer?.borderWidth = 2
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        translatesAutoresizingMaskIntoConstraints = false

        pathLabel.font = .monospacedSystemFont(ofSize: 15, weight: .medium)
        pathLabel.textColor = Theme.nxWhite.withAlphaComponent(0.92)
        pathLabel.alignment = .center
        pathLabel.lineBreakMode = .byTruncatingMiddle
        pathLabel.translatesAutoresizingMaskIntoConstraints = false

        chevronView.image = NSImage(systemSymbolName: "folder.badge.gearshape", accessibilityDescription: nil)
        chevronView.symbolConfiguration = .init(pointSize: 14, weight: .medium)
        chevronView.contentTintColor = Theme.nxWhite.withAlphaComponent(0.85)
        chevronView.translatesAutoresizingMaskIntoConstraints = false

        addSubview(pathLabel)
        addSubview(chevronView)
        let topC = pathLabel.topAnchor.constraint(equalTo: topAnchor, constant: 8)
        let botC = pathLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8)
        let leadC = pathLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14)
        let maxWC = pathLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 690)
        let chevLeadC = chevronView.leadingAnchor.constraint(equalTo: pathLabel.trailingAnchor, constant: 10)
        let chevTrailC = chevronView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14)
        labelTopConstraint = topC
        labelBottomConstraint = botC
        labelLeadingConstraint = leadC
        labelMaxWidthConstraint = maxWC
        chevronLeadingConstraint = chevLeadC
        chevronTrailingConstraint = chevTrailC
        NSLayoutConstraint.activate([
            topC,
            botC,
            leadC,
            maxWC,

            chevLeadC,
            chevTrailC,
            chevronView.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        applyVisualState()
    }

    func updateScale(_ scale: CGFloat) {
        layer?.cornerRadius = round(10 * scale)
        layer?.borderWidth = max(1.5, round(2 * scale))
        pathLabel.font = .monospacedSystemFont(ofSize: round(15 * scale), weight: .medium)
        chevronView.symbolConfiguration = .init(pointSize: round(14 * scale), weight: .medium)
        let vPad = round(8 * scale)
        let hPad = round(14 * scale)
        labelTopConstraint?.constant = vPad
        labelBottomConstraint?.constant = -vPad
        labelLeadingConstraint?.constant = hPad
        labelMaxWidthConstraint?.constant = round(690 * scale)
        chevronLeadingConstraint?.constant = round(10 * scale)
        chevronTrailingConstraint?.constant = -hPad
    }

    func setPath(_ path: String) {
        pathLabel.stringValue = path
    }

    private func applyVisualState() {
        layer?.backgroundColor = NSColor(white: 1.0, alpha: isHovered ? 0.12 : 0.08).cgColor
        layer?.borderColor = Theme.nxWhite.withAlphaComponent(isHovered ? 0.55 : 0.25).cgColor
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .cursorUpdate, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        isHovered = true
        applyVisualState()
    }

    override func mouseExited(with event: NSEvent) {
        clearHoverState()
    }

    func clearHoverState() {
        guard isHovered else { return }
        isHovered = false
        applyVisualState()
    }

    override func cursorUpdate(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        NSCursor.pointingHand.set()
    }

    override func mouseDown(with event: NSEvent) {
        onActivate?()
    }
}
