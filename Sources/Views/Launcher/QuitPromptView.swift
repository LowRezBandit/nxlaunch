import AppKit
import QuartzCore

final class QuitPromptView: NSView {
    private let scrim = BackdropDismissView()
    private let card = NSView()
    private let hintStack = NSStackView()
    var onConfirmQuit: (() -> Void)?
    var onCancelQuit: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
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

        let title = NSTextField(labelWithString: "Quit nxLaunch?")
        title.font = .systemFont(ofSize: 34, weight: .semibold)
        title.textColor = .white
        title.alignment = .center
        title.translatesAutoresizingMaskIntoConstraints = false

        hintStack.orientation = .horizontal
        hintStack.spacing = 32
        hintStack.translatesAutoresizingMaskIntoConstraints = false

        card.addSubview(title)
        card.addSubview(hintStack)

        NSLayoutConstraint.activate([
            scrim.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrim.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrim.topAnchor.constraint(equalTo: topAnchor),
            scrim.bottomAnchor.constraint(equalTo: bottomAnchor),

            card.centerXAnchor.constraint(equalTo: scrim.centerXAnchor),
            card.centerYAnchor.constraint(equalTo: scrim.centerYAnchor),
            card.widthAnchor.constraint(equalToConstant: 520),

            title.topAnchor.constraint(equalTo: card.topAnchor, constant: 32),
            title.centerXAnchor.constraint(equalTo: card.centerXAnchor),

            hintStack.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 24),
            hintStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            hintStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -28),
        ])
    }

    func updateHints(glyphs: ControllerGlyphs, isControllerConnected: Bool) {
        let hints: [(symbol: String, controllerText: String, keyboardText: String, action: (() -> Void)?)] = [
            (glyphs.a, "Quit", "Return: Quit", { [weak self] in self?.onConfirmQuit?() }),
            (glyphs.b, "Cancel", "Esc: Cancel", { [weak self] in self?.onCancelQuit?() }),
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
