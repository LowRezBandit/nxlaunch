import AppKit

/// Rounded pill used for the Settings tab bar and the display confirmation buttons.
/// Supports mouse hover/click; controller and keyboard focus are driven by the owner.
final class PillButtonView: NSView, HoverResettable {
    enum Style {
        case tab
        case action
    }

    var onHover: (() -> Void)?
    var onClick: (() -> Void)?

    private let label = NSTextField(labelWithString: "")
    private let style: Style
    private var isHighlighted = false
    private var isHovered = false
    private var trackingAreaRef: NSTrackingArea?

    init(title: String, style: Style) {
        self.style = style
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 18
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1.5
        translatesAutoresizingMaskIntoConstraints = false

        label.stringValue = title
        label.font = .systemFont(ofSize: 17, weight: .semibold)
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 36),
            widthAnchor.constraint(greaterThanOrEqualToConstant: style == .tab ? 150 : 130),
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 20),
            label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -20),
        ])
        applyStyle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setHighlighted(_ highlighted: Bool) {
        isHighlighted = highlighted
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
        onHover?()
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
        onClick?()
    }

    private func applyStyle() {
        switch (style, isHighlighted) {
        case (.tab, true):
            layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.14).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.55).cgColor
            label.textColor = Theme.nxWhite
        case (.tab, false):
            layer?.backgroundColor = NSColor(white: 1.0, alpha: isHovered ? 0.07 : 0.0).cgColor
            layer?.borderColor = Theme.subtleBorder.cgColor
            label.textColor = Theme.mutedText
        case (.action, true):
            layer?.backgroundColor = Theme.nxWhite.cgColor
            layer?.borderColor = Theme.nxWhite.cgColor
            label.textColor = Theme.background
        case (.action, false):
            layer?.backgroundColor = NSColor(white: 1.0, alpha: isHovered ? 0.12 : 0.06).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.18).cgColor
            label.textColor = NSColor(white: 1.0, alpha: 0.85)
        }
    }
}

/// "Keep these display settings?" prompt with an automatic revert countdown, so a mode the TV
/// cannot show (blank screen) always falls back without any input.
final class DisplayConfirmView: NSView {
    static let countdownSeconds = 15

    private let card = NSView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let detailLabel = NSTextField(labelWithString: "")
    private let countdownLabel = NSTextField(labelWithString: "")
    private let revertButton = PillButtonView(title: "Revert", style: .action)
    private let keepButton = PillButtonView(title: "Keep", style: .action)

    private var isKeepFocused = true
    private var remaining = DisplayConfirmView.countdownSeconds
    private var countdownTask: Task<Void, Never>?
    private var completion: ((Bool) -> Void)?

    var isActive: Bool {
        completion != nil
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
        countdownTask?.cancel()
    }

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = NSColor(white: 0, alpha: 0.55).cgColor
        isHidden = true

        card.wantsLayer = true
        card.layer?.backgroundColor = Theme.surface.cgColor
        card.layer?.cornerRadius = 22
        card.layer?.cornerCurve = .continuous
        card.layer?.borderWidth = 1
        card.layer?.borderColor = NSColor(white: 1.0, alpha: 0.16).cgColor
        card.translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)

        titleLabel.font = .systemFont(ofSize: 24, weight: .semibold)
        titleLabel.textColor = Theme.nxWhite
        titleLabel.alignment = .center
        detailLabel.font = .systemFont(ofSize: 17, weight: .medium)
        detailLabel.textColor = NSColor(white: 1.0, alpha: 0.78)
        detailLabel.alignment = .center
        countdownLabel.font = .monospacedDigitSystemFont(ofSize: 15, weight: .medium)
        countdownLabel.textColor = Theme.mutedText
        countdownLabel.alignment = .center

        revertButton.onHover = { [weak self] in self?.setKeepFocused(false) }
        revertButton.onClick = { [weak self] in self?.resolve(keep: false) }
        keepButton.onHover = { [weak self] in self?.setKeepFocused(true) }
        keepButton.onClick = { [weak self] in self?.resolve(keep: true) }

        let buttons = NSStackView(views: [revertButton, keepButton])
        buttons.orientation = .horizontal
        buttons.spacing = 16

        let stack = NSStackView(views: [titleLabel, detailLabel, countdownLabel, buttons])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 10
        stack.setCustomSpacing(22, after: countdownLabel)
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)

        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.centerYAnchor.constraint(equalTo: centerYAnchor),
            card.widthAnchor.constraint(equalToConstant: 520),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 30),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -28),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 28),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -28),
        ])
    }

    /// Shows the prompt. `completion(true)` = keep, `completion(false)` = revert (also on timeout).
    func present(title: String, detail: String, completion: @escaping (Bool) -> Void) {
        if isActive {
            resolve(keep: false)
        }
        self.completion = completion
        titleLabel.stringValue = title
        detailLabel.stringValue = detail
        remaining = Self.countdownSeconds
        updateCountdownLabel()
        setKeepFocused(true)
        isHidden = false
        alphaValue = 1
        SoundFX.play(.checkpoint)
        Haptics.play(.tick)

        countdownTask?.cancel()
        countdownTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard let self, !Task.isCancelled, isActive else { return }
                remaining -= 1
                updateCountdownLabel()
                if remaining <= 0 {
                    resolve(keep: false)
                    return
                }
            }
        }
    }

    /// Swallow clicks on the dimmed backdrop so they don't fall through and close Settings.
    override func mouseDown(with event: NSEvent) {}

    func moveFocus() {
        setKeepFocused(!isKeepFocused)
        SoundFX.play(.hover)
        Haptics.play(.tick)
    }

    func confirm() {
        resolve(keep: isKeepFocused)
    }

    func cancel() {
        resolve(keep: false)
    }

    private func setKeepFocused(_ keep: Bool) {
        isKeepFocused = keep
        keepButton.setHighlighted(keep)
        revertButton.setHighlighted(!keep)
    }

    private func updateCountdownLabel() {
        countdownLabel.stringValue = "Reverting in \(remaining)s"
    }

    private func resolve(keep: Bool) {
        guard let completion else { return }
        self.completion = nil
        countdownTask?.cancel()
        countdownTask = nil
        isHidden = true
        if !keep {
            SoundFX.play(.back)
        }
        completion(keep)
    }
}
