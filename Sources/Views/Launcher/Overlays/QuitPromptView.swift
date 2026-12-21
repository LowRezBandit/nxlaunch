import AppKit
import QuartzCore

final class QuitPromptView: NSView {
    private let scrim = BackdropDismissView()
    private let card = NSView()
    private let titleLabel = NSTextField(labelWithString: "Quit nxLaunch?")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let hintStack = NSStackView()
    private let textStack = NSStackView()
    private var confirmTitle = "Quit"
    private var cancelTitle = "Cancel"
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

        scrim.wantsLayer = true
        scrim.layer?.backgroundColor = NSColor(white: 0, alpha: 0.65).cgColor
        scrim.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scrim)

        card.wantsLayer = true
        card.layer?.backgroundColor = Theme.surface.cgColor
        card.layer?.cornerRadius = 24
        card.layer?.cornerCurve = .continuous
        card.layer?.borderWidth = 1
        card.layer?.borderColor = Theme.subtleBorder.cgColor
        card.translatesAutoresizingMaskIntoConstraints = false
        scrim.addSubview(card)
        scrim.contentCard = card
        scrim.onBackdropClick = { [weak self] in
            self?.onCancelQuit?()
        }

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

        NSLayoutConstraint.activate([
            scrim.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrim.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrim.topAnchor.constraint(equalTo: topAnchor),
            scrim.bottomAnchor.constraint(equalTo: bottomAnchor),

            card.centerXAnchor.constraint(equalTo: scrim.centerXAnchor),
            card.centerYAnchor.constraint(equalTo: scrim.centerYAnchor),
            card.widthAnchor.constraint(equalToConstant: 580),

            textStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 32),
            textStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 32),
            textStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -32),
            titleLabel.widthAnchor.constraint(lessThanOrEqualTo: textStack.widthAnchor),
            subtitleLabel.widthAnchor.constraint(lessThanOrEqualTo: textStack.widthAnchor),

            hintStack.topAnchor.constraint(equalTo: textStack.bottomAnchor, constant: 24),
            hintStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            hintStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -28),
        ])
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
        let hints: [(symbol: String, controllerText: String, keyboardText: String, action: (() -> Void)?)] = [
            HintStackBuilder.item(symbol: glyphs.a, label: confirmTitle, key: "Return") { [weak self] in
                self?.onConfirmQuit?()
            },
            HintStackBuilder.item(symbol: glyphs.b, label: cancelTitle, key: "Esc") { [weak self] in
                self?.onCancelQuit?()
            },
        ]
        HintStackBuilder.populateHintStack(hintStack, hints: hints, isControllerConnected: isControllerConnected)
    }

    func setVisible(_ visible: Bool) {
        if visible {
            alphaValue = 0
            isHidden = false
            layoutSubtreeIfNeeded()

            let size = card.bounds.size
            let startScale: CGFloat = 0.94
            let startTransform = CGAffineTransform(
                translationX: size.width * (1 - startScale) / 2,
                y: size.height * (1 - startScale) / 2
            ).scaledBy(x: startScale, y: startScale)
            card.layer?.setAffineTransform(.identity)
            card.layer?.animateKeyPath(
                "transform",
                from: NSValue(caTransform3D: CATransform3DMakeAffineTransform(startTransform)),
                to: NSValue(caTransform3D: CATransform3DIdentity),
                duration: 0.20,
                timing: CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            )

            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.18
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                animator().alphaValue = 1
            }
        } else {
            guard !isHidden else { return }
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.15
                ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
                animator().alphaValue = 0
            } completionHandler: { [weak self] in
                Task { @MainActor in
                    guard let self, self.alphaValue == 0 else { return }
                    self.isHidden = true
                }
            }
        }
    }
}
