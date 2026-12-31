import AppKit
import QuartzCore

final class QuitPromptView: NSView {
    private let modalShell = ModalCardOverlayView(scrimAlpha: 0.65, dismissOnBackdropClick: true)

    private var card: NSView {
        modalShell.card
    }

    private let titleLabel = NSTextField(labelWithString: "Quit nxLaunch?")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let hintStack = NSStackView()
    private let textStack = NSStackView()
    private var confirmTitle = "Quit"
    private var cancelTitle = "Cancel"
    private var currentScale: CGFloat = 1.0
    private var lastGlyphs = ControllerGlyphs()
    private var lastControllerConnected = false
    private var cardWidthConstraint: NSLayoutConstraint?
    private var textTopConstraint: NSLayoutConstraint?
    private var textLeadingConstraint: NSLayoutConstraint?
    private var textTrailingConstraint: NSLayoutConstraint?
    private var hintTopConstraint: NSLayoutConstraint?
    private var hintBottomConstraint: NSLayoutConstraint?
    var onConfirmQuit: (() -> Void)?
    var onCancelQuit: (() -> Void)?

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
        isHidden = true

        modalShell.onBackdropClick = { [weak self] in
            self?.onCancelQuit?()
        }
        modalShell.install(in: self)

        titleLabel.font = .systemFont(ofSize: 28, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.alignment = .center
        titleLabel.maximumNumberOfLines = 0
        titleLabel.lineBreakMode = .byWordWrapping
        titleLabel.setContentCompressionResistancePriority(.required, for: .vertical)

        subtitleLabel.font = .systemFont(ofSize: 17, weight: .medium)
        subtitleLabel.textColor = Theme.mutedText
        subtitleLabel.alignment = .center
        subtitleLabel.maximumNumberOfLines = 0
        subtitleLabel.lineBreakMode = .byWordWrapping
        subtitleLabel.setContentCompressionResistancePriority(.required, for: .vertical)
        subtitleLabel.isHidden = true

        textStack.orientation = .vertical
        textStack.alignment = .centerX
        textStack.spacing = 8
        textStack.translatesAutoresizingMaskIntoConstraints = false
        textStack.addArrangedSubview(titleLabel)
        textStack.addArrangedSubview(subtitleLabel)

        hintStack.orientation = .horizontal
        hintStack.spacing = 32
        hintStack.translatesAutoresizingMaskIntoConstraints = false

        card.addSubview(textStack)
        card.addSubview(hintStack)

        let cardW = card.widthAnchor.constraint(equalToConstant: 580)
        let textTop = textStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 32)
        let textLead = textStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 32)
        let textTrail = textStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -32)
        let hintTop = hintStack.topAnchor.constraint(equalTo: textStack.bottomAnchor, constant: 24)
        let hintBot = hintStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -28)
        cardWidthConstraint = cardW
        textTopConstraint = textTop
        textLeadingConstraint = textLead
        textTrailingConstraint = textTrail
        hintTopConstraint = hintTop
        hintBottomConstraint = hintBot

        NSLayoutConstraint.activate([
            cardW,

            textTop,
            textLead,
            textTrail,
            titleLabel.widthAnchor.constraint(lessThanOrEqualTo: textStack.widthAnchor),
            subtitleLabel.widthAnchor.constraint(lessThanOrEqualTo: textStack.widthAnchor),

            hintTop,
            hintStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            hintBot,
        ])
    }

    override func layout() {
        super.layout()
        let scale = UIScale.factor(for: bounds.size)
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale

        let targetW = round(580 * scale)
        cardWidthConstraint?.constant = bounds.width > 0 ? min(targetW, bounds.width - 64) : targetW
        titleLabel.font = .systemFont(ofSize: round(28 * scale), weight: .semibold)
        subtitleLabel.font = .systemFont(ofSize: round(17 * scale), weight: .medium)
        textStack.spacing = round(8 * scale)
        hintStack.spacing = round(32 * scale)
        textTopConstraint?.constant = round(32 * scale)
        textLeadingConstraint?.constant = round(32 * scale)
        textTrailingConstraint?.constant = -round(32 * scale)
        hintTopConstraint?.constant = round(24 * scale)
        hintBottomConstraint?.constant = -round(28 * scale)
        updateHints(glyphs: lastGlyphs, isControllerConnected: lastControllerConnected)
    }

    func configure(
        title: String,
        subtitle: String? = nil,
        confirmTitle: String = "Quit",
        cancelTitle: String = "Cancel"
    ) {
        titleLabel.stringValue = title
        if let subtitle, !subtitle.isEmpty {
            subtitleLabel.stringValue = subtitle
            subtitleLabel.isHidden = false
        } else {
            subtitleLabel.stringValue = ""
            subtitleLabel.isHidden = true
        }
        self.confirmTitle = confirmTitle
        self.cancelTitle = cancelTitle
    }

    func updateHints(glyphs: ControllerGlyphs, isControllerConnected: Bool) {
        lastGlyphs = glyphs
        lastControllerConnected = isControllerConnected
        let hints: [(symbol: String, controllerText: String, keyboardText: String, action: (() -> Void)?)] = [
            HintStackBuilder.item(symbol: glyphs.a, label: confirmTitle, key: "Return") { [weak self] in
                self?.onConfirmQuit?()
            },
            HintStackBuilder.item(symbol: glyphs.b, label: cancelTitle, key: "Esc") { [weak self] in
                self?.onCancelQuit?()
            },
        ]
        HintStackBuilder.populateHintStack(
            hintStack,
            hints: hints,
            isControllerConnected: isControllerConnected,
            fontSize: HintStackBuilder.defaultFontSize(scale: currentScale),
            glyphSize: HintStackBuilder.defaultGlyphSize(scale: currentScale)
        )
    }

    func setVisible(_ visible: Bool) {
        if visible {
            modalShell.present(in: self)
        } else {
            modalShell.dismiss(from: self)
        }
    }
}
