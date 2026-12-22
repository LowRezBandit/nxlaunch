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
