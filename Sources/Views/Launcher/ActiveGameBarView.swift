import AppKit
import QuartzCore

/// Console-style top-bar card shown when returning to nxLaunch while a game is running in the background.
final class ActiveGameBarView: NSView {
    enum FocusTarget {
        case none
        case resume
        case quit
    }

    var onResume: (() -> Void)?
    var onQuit: (() -> Void)?

    private(set) var focusedTarget: FocusTarget = .none

    private let iconView = NSImageView()
    private let dotView = NSView()
    private let statusLabel = NSTextField(labelWithString: "RUNNING")
    private let statusRow = NSStackView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let textStack = NSStackView()
    private let resumeButton = ActiveBarPillButton(title: "Resume", symbol: "play.fill")
    private let quitButton = ActiveBarPillButton(title: "Quit", symbol: "xmark")
    private let buttonStack = NSStackView()
    private let rootStack = NSStackView()
    private var iconLoadTask: Task<Void, Never>?
    private var transitionToken = UUID()
    private var currentScale: CGFloat = 1.0
    private var iconWidthConstraint: NSLayoutConstraint?
    private var iconHeightConstraint: NSLayoutConstraint?
    private var dotWidthConstraint: NSLayoutConstraint?
    private var dotHeightConstraint: NSLayoutConstraint?
    private var rootLeadingConstraint: NSLayoutConstraint?
    private var rootTrailingConstraint: NSLayoutConstraint?
    private var rootTopConstraint: NSLayoutConstraint?
    private var rootBottomConstraint: NSLayoutConstraint?
    private var titleMaxWidthConstraint: NSLayoutConstraint?

    var isActiveVisible: Bool {
        !isHidden && alphaValue > 0.01
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        iconLoadTask?.cancel()
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false
        isHidden = true
        alphaValue = 0
        wantsLayer = true
        layer?.backgroundColor = Theme.surface.withAlphaComponent(0.95).cgColor
        layer?.cornerRadius = 22
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1.5
        layer?.borderColor = Theme.subtleBorder.cgColor
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.55
        layer?.shadowRadius = 14
        layer?.shadowOffset = CGSize(width: 0, height: -3)

        iconView.wantsLayer = true
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.layer?.cornerRadius = 12
        iconView.layer?.cornerCurve = .continuous
        iconView.layer?.borderWidth = 1
        iconView.layer?.borderColor = Theme.subtleBorder.cgColor
        iconView.layer?.masksToBounds = true
        iconView.translatesAutoresizingMaskIntoConstraints = false

        dotView.wantsLayer = true
        dotView.layer?.backgroundColor = Theme.chargingBattery.cgColor
        dotView.layer?.cornerRadius = 4.5
        dotView.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.font = .systemFont(ofSize: 12, weight: .bold)
        statusLabel.textColor = Theme.mutedText

        statusRow.orientation = .horizontal
        statusRow.spacing = 6
        statusRow.alignment = .centerY
        statusRow.addArrangedSubview(dotView)
        statusRow.addArrangedSubview(statusLabel)

        titleLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        titleLabel.textColor = Theme.nxWhite
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        textStack.orientation = .vertical
        textStack.spacing = 2
        textStack.alignment = .leading
        textStack.addArrangedSubview(statusRow)
        textStack.addArrangedSubview(titleLabel)

        resumeButton.onClick = { [weak self] in
            self?.onResume?()
        }
        quitButton.onClick = { [weak self] in
            self?.onQuit?()
        }

        buttonStack.orientation = .horizontal
        buttonStack.spacing = 8
        buttonStack.alignment = .centerY
        buttonStack.addArrangedSubview(resumeButton)
        buttonStack.addArrangedSubview(quitButton)

        rootStack.orientation = .horizontal
        rootStack.spacing = 12
        rootStack.alignment = .centerY
        rootStack.translatesAutoresizingMaskIntoConstraints = false
        rootStack.addArrangedSubview(iconView)
        rootStack.addArrangedSubview(textStack)
        rootStack.addArrangedSubview(buttonStack)
        rootStack.setCustomSpacing(16, after: textStack)
        addSubview(rootStack)

        let iconW = iconView.widthAnchor.constraint(equalToConstant: 50)
        let iconH = iconView.heightAnchor.constraint(equalToConstant: 50)
        let dotW = dotView.widthAnchor.constraint(equalToConstant: 9)
        let dotH = dotView.heightAnchor.constraint(equalToConstant: 9)
        let rootLeading = rootStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12)
        let rootTrailing = rootStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14)
        let rootTop = rootStack.topAnchor.constraint(equalTo: topAnchor, constant: 10)
        let rootBottom = rootStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10)
        let titleMaxW = titleLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 280)

        iconWidthConstraint = iconW
        iconHeightConstraint = iconH
        dotWidthConstraint = dotW
        dotHeightConstraint = dotH
        rootLeadingConstraint = rootLeading
        rootTrailingConstraint = rootTrailing
        rootTopConstraint = rootTop
        rootBottomConstraint = rootBottom
        titleMaxWidthConstraint = titleMaxW

        NSLayoutConstraint.activate([
            iconW,
            iconH,
            dotW,
            dotH,
            rootLeading,
            rootTrailing,
            rootTop,
            rootBottom,
            titleMaxW,
        ])
    }

    func updateLayout(for viewportSize: CGSize) {
        guard viewportSize.width > 0, viewportSize.height > 0 else { return }
        let scale = min(max(viewportSize.height / 1080.0, 0.88), 1.5)
        titleMaxWidthConstraint?.constant = floor(min(viewportSize.width * 0.24, 280 * scale))
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale

        layer?.cornerRadius = 22 * scale
        let iconSize = round(50 * scale)
        iconWidthConstraint?.constant = iconSize
        iconHeightConstraint?.constant = iconSize
        iconView.layer?.cornerRadius = round(12 * scale)

        let dotSize = round(9 * scale)
        dotWidthConstraint?.constant = dotSize
        dotHeightConstraint?.constant = dotSize
        dotView.layer?.cornerRadius = dotSize / 2

        statusLabel.font = .systemFont(ofSize: round(12 * scale), weight: .bold)
        titleLabel.font = .systemFont(ofSize: round(17 * scale), weight: .semibold)
        statusRow.spacing = round(6 * scale)
        buttonStack.spacing = round(8 * scale)
        rootStack.spacing = round(12 * scale)
        rootStack.setCustomSpacing(round(16 * scale), after: textStack)

        rootLeadingConstraint?.constant = round(12 * scale)
        rootTrailingConstraint?.constant = -round(14 * scale)
        rootTopConstraint?.constant = round(10 * scale)
        rootBottomConstraint?.constant = -round(10 * scale)

        resumeButton.updateScale(scale)
        quitButton.updateScale(scale)
    }

    func updateHints(glyphs: ControllerGlyphs, isControllerConnected: Bool) {
        if isControllerConnected {
            quitButton.configure(title: "Quit", symbol: glyphs.x)
        } else {
            quitButton.configure(title: "Quit (Q)", symbol: "xmark")
        }
    }

    func setFocusedTarget(_ target: FocusTarget) {
        focusedTarget = target
        resumeButton.setHighlighted(target == .resume)
        quitButton.setHighlighted(target == .quit)
        layer?.borderColor = target == .none
            ? Theme.subtleBorder.cgColor
            : NSColor(white: 1.0, alpha: 0.30).cgColor
    }

    @discardableResult
    func confirmFocused() -> Bool {
        switch focusedTarget {
        case .resume:
            onResume?()
            return true
        case .quit:
            onQuit?()
            return true
        case .none:
            return false
        }
    }

    func setActiveGame(_ game: GameEntry?, icon: NSImage? = nil, isPaused: Bool = false) {
        iconLoadTask?.cancel()
        iconLoadTask = nil

        guard let game else {
            dotView.layer?.setPulseAnimation(false)
            setFocusedTarget(.none)
            guard !isHidden else {
                titleLabel.stringValue = ""
                iconView.image = nil
                return
            }
            let token = UUID()
            transitionToken = token
            let timing = CAMediaTimingFunction(name: .easeIn)
            let targetTransform = CATransform3DMakeTranslation(0, 10 * currentScale, 0)
            layer?.removeAnimation(forKey: "transform")
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer?.transform = targetTransform
            CATransaction.commit()
            layer?.animateKeyPath(
                "transform",
                from: NSValue(caTransform3D: CATransform3DIdentity),
                to: NSValue(caTransform3D: targetTransform),
                duration: 0.22,
                timing: timing
            )
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.22
                ctx.timingFunction = timing
                animator().alphaValue = 0
            } completionHandler: { [weak self] in
                Task { @MainActor in
                    guard let self, self.transitionToken == token else { return }
                    self.alphaValue = 0
                    self.isHidden = true
                    self.titleLabel.stringValue = ""
                    self.iconView.image = nil
                    CATransaction.begin()
                    CATransaction.setDisableActions(true)
                    self.layer?.transform = CATransform3DIdentity
                    CATransaction.commit()
                }
            }
            return
        }

        transitionToken = UUID()
        layer?.removeAnimation(forKey: "transform")
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.transform = CATransform3DIdentity
        CATransaction.commit()

        statusLabel.stringValue = isPaused ? "PAUSED" : "RUNNING"
        dotView.layer?.backgroundColor = (isPaused ? Theme.lowBattery : Theme.chargingBattery).cgColor
        dotView.layer?.setPulseAnimation(!isPaused)
        titleLabel.stringValue = game.title

        if let icon {
            iconView.contentTintColor = nil
            iconView.image = icon
        } else {
            iconView.image = NSImage(systemSymbolName: "gamecontroller.fill", accessibilityDescription: nil)
            iconView.contentTintColor = Theme.mutedText
            if let iconURL = game.iconURL {
                iconLoadTask = Task { [weak self] in
                    let loaded = await Task.detached(priority: .userInitiated) {
                        NSImage(contentsOf: iconURL)
                    }.value
                    guard let self, !Task.isCancelled, let loaded else { return }
                    iconView.contentTintColor = nil
                    iconView.image = loaded
                }
            }
        }

        if isHidden || alphaValue < 0.05 {
            alphaValue = 0
            isHidden = false
            layoutSubtreeIfNeeded()
            let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            layer?.animateKeyPath(
                "transform",
                from: NSValue(caTransform3D: CATransform3DMakeTranslation(0, 8 * currentScale, 0)),
                to: NSValue(caTransform3D: CATransform3DIdentity),
                duration: 0.20,
                timing: timing
            )
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.20
                ctx.timingFunction = timing
                animator().alphaValue = 1
            }
        } else {
            alphaValue = 1
        }
    }
}

private final class ActiveBarPillButton: NSView, HoverResettable {
    var onClick: (() -> Void)?

    private let iconView = NSImageView()
    private let label = NSTextField(labelWithString: "")
    private let stack = NSStackView()
    private var isHighlighted = false
    private var isHovered = false
    private var trackingAreaRef: NSTrackingArea?
    private var heightConstraint: NSLayoutConstraint?
    private var leadingConstraint: NSLayoutConstraint?
    private var trailingConstraint: NSLayoutConstraint?

    init(title: String, symbol: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 17
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1.5
        translatesAutoresizingMaskIntoConstraints = false

        iconView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        iconView.symbolConfiguration = .init(pointSize: 13, weight: .bold)
        iconView.translatesAutoresizingMaskIntoConstraints = false

        label.stringValue = title
        label.font = .systemFont(ofSize: 15, weight: .semibold)
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false

        stack.orientation = .horizontal
        stack.spacing = 6
        stack.alignment = .centerY
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(iconView)
        stack.addArrangedSubview(label)
        addSubview(stack)

        let hConstraint = heightAnchor.constraint(equalToConstant: 36)
        let lConstraint = stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14)
        let tConstraint = stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14)
        heightConstraint = hConstraint
        leadingConstraint = lConstraint
        trailingConstraint = tConstraint

        NSLayoutConstraint.activate([
            hConstraint,
            lConstraint,
            tConstraint,
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        applyStyle()
    }

    func configure(title: String, symbol: String) {
        iconView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        label.stringValue = title
    }

    func updateScale(_ scale: CGFloat) {
        let height = round(36 * scale)
        heightConstraint?.constant = height
        layer?.cornerRadius = height * 0.47
        iconView.symbolConfiguration = .init(pointSize: round(13 * scale), weight: .bold)
        label.font = .systemFont(ofSize: round(15 * scale), weight: .semibold)
        stack.spacing = round(6 * scale)
        let hPad = round(14 * scale)
        leadingConstraint?.constant = hPad
        trailingConstraint?.constant = -hPad
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setHighlighted(_ highlighted: Bool) {
        guard isHighlighted != highlighted else { return }
        isHighlighted = highlighted
        layer?.setCenteredScale(highlighted ? 1.04 : 1.0, in: bounds.size)
        applyStyle()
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
        applyStyle()
    }

    override func mouseExited(with event: NSEvent) {
        clearHoverState()
    }

    func clearHoverState() {
        guard isHovered else { return }
        isHovered = false
        applyStyle()
    }

    override func cursorUpdate(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        NSCursor.pointingHand.set()
    }

    override func mouseDown(with event: NSEvent) {
        onClick?()
    }

    private func applyStyle() {
        if isHighlighted {
            layer?.backgroundColor = Theme.nxWhite.cgColor
            layer?.borderColor = Theme.nxWhite.cgColor
            iconView.contentTintColor = Theme.background
            label.textColor = Theme.background
        } else {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: isHovered ? 0.14 : 0.07).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.18).cgColor
            let fg = NSColor(white: 1.0, alpha: 0.88)
            iconView.contentTintColor = fg
            label.textColor = fg
        }
    }
}
