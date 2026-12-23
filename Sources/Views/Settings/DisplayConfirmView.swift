import AppKit

/// "Keep these display settings?" prompt with an automatic revert countdown, so a mode the TV
/// cannot show (blank screen) always falls back without any input.
final class DisplayConfirmView: NSView {
    static let countdownSeconds = 15

    private let modalShell = ModalCardOverlayView(
        scrimAlpha: 0.55,
        cardCornerRadius: 22,
        dismissOnBackdropClick: false
    )

    private var card: NSView {
        modalShell.card
    }

    private let titleLabel = NSTextField(labelWithString: "")
    private let detailLabel = NSTextField(labelWithString: "")
    private let countdownLabel = NSTextField(labelWithString: "")
    private let revertButton = TabButtonView(title: "Revert", minWidth: 130, style: .action)
    private let keepButton = TabButtonView(title: "Keep", minWidth: 130, style: .action)
    private let buttonsStack = NSStackView()
    private let contentStack = NSStackView()
    private var cardWidthConstraint: NSLayoutConstraint?
    private var stackTopConstraint: NSLayoutConstraint?
    private var stackBottomConstraint: NSLayoutConstraint?
    private var stackLeadingConstraint: NSLayoutConstraint?
    private var stackTrailingConstraint: NSLayoutConstraint?
    private var currentScale: CGFloat = 1.0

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
        isHidden = true
        modalShell.install(in: self)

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

        buttonsStack.addArrangedSubview(revertButton)
        buttonsStack.addArrangedSubview(keepButton)
        buttonsStack.orientation = .horizontal
        buttonsStack.spacing = 16

        contentStack.addArrangedSubview(titleLabel)
        contentStack.addArrangedSubview(detailLabel)
        contentStack.addArrangedSubview(countdownLabel)
        contentStack.addArrangedSubview(buttonsStack)
        contentStack.orientation = .vertical
        contentStack.alignment = .centerX
        contentStack.spacing = 10
        contentStack.setCustomSpacing(22, after: countdownLabel)
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(contentStack)

        let cardW = card.widthAnchor.constraint(equalToConstant: 520)
        let stackTop = contentStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 30)
        let stackBot = contentStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -28)
        let stackLead = contentStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 28)
        let stackTrail = contentStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -28)
        cardWidthConstraint = cardW
        stackTopConstraint = stackTop
        stackBottomConstraint = stackBot
        stackLeadingConstraint = stackLead
        stackTrailingConstraint = stackTrail

        NSLayoutConstraint.activate([
            cardW,
            stackTop,
            stackBot,
            stackLead,
            stackTrail,
        ])
    }

    override func layout() {
        super.layout()
        let scale = UIScale.factor(for: bounds.size)
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale

        let targetW = round(520 * scale)
        cardWidthConstraint?.constant = bounds.width > 0 ? min(targetW, bounds.width - 64) : targetW
        titleLabel.font = .systemFont(ofSize: round(24 * scale), weight: .semibold)
        detailLabel.font = .systemFont(ofSize: round(17 * scale), weight: .medium)
        countdownLabel.font = .monospacedDigitSystemFont(ofSize: round(15 * scale), weight: .medium)
        buttonsStack.spacing = round(16 * scale)
        contentStack.spacing = round(10 * scale)
        contentStack.setCustomSpacing(round(22 * scale), after: countdownLabel)
        stackTopConstraint?.constant = round(30 * scale)
        stackBottomConstraint?.constant = -round(28 * scale)
        stackLeadingConstraint?.constant = round(28 * scale)
        stackTrailingConstraint?.constant = -round(28 * scale)
        revertButton.updateScale(scale)
        keepButton.updateScale(scale)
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
        modalShell.present(in: self)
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
        keepButton.setSelected(keep)
        revertButton.setSelected(!keep)
    }

    private func updateCountdownLabel() {
        countdownLabel.stringValue = "Reverting in \(remaining)s"
    }

    private func resolve(keep: Bool) {
        guard let completion else { return }
        self.completion = nil
        countdownTask?.cancel()
        countdownTask = nil
        modalShell.dismiss(from: self, animated: false)
        if !keep {
            SoundFX.play(.back)
        }
        completion(keep)
    }
}
