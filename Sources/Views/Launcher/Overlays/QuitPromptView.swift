import AppKit
import QuartzCore

final class QuitPromptView: NSView {
    private let scrim = BackdropDismissView()
    private let card = NSView()
    private let titleLabel = NSTextField(labelWithString: "Quit nxLaunch?")
    private let hintStack = NSStackView()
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

        titleLabel.font = .systemFont(ofSize: 30, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.alignment = .center
        titleLabel.maximumNumberOfLines = 0
        titleLabel.lineBreakMode = .byWordWrapping
        titleLabel.setContentCompressionResistancePriority(.required, for: .vertical)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        hintStack.orientation = .horizontal
        hintStack.spacing = 32
        hintStack.translatesAutoresizingMaskIntoConstraints = false

        card.addSubview(titleLabel)
        card.addSubview(hintStack)

        NSLayoutConstraint.activate([
            scrim.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrim.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrim.topAnchor.constraint(equalTo: topAnchor),
            scrim.bottomAnchor.constraint(equalTo: bottomAnchor),

            card.centerXAnchor.constraint(equalTo: scrim.centerXAnchor),
            card.centerYAnchor.constraint(equalTo: scrim.centerYAnchor),
            card.widthAnchor.constraint(equalToConstant: 580),

            titleLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 32),
            titleLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 28),
            titleLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -28),

            hintStack.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 24),
            hintStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            hintStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -28),
        ])
    }

    func configure(title: String, confirmTitle: String = "Quit", cancelTitle: String = "Cancel") {
        titleLabel.stringValue = title
        self.confirmTitle = confirmTitle
        self.cancelTitle = cancelTitle
    }

    func updateHints(glyphs: ControllerGlyphs, isControllerConnected: Bool) {
        let hints: [(symbol: String, controllerText: String, keyboardText: String, action: (() -> Void)?)] = [
            (glyphs.a, confirmTitle, "Return: \(confirmTitle)", { [weak self] in self?.onConfirmQuit?() }),
            (glyphs.b, cancelTitle, "Esc: \(cancelTitle)", { [weak self] in self?.onCancelQuit?() }),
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
