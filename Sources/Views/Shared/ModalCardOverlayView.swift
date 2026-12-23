import AppKit
import QuartzCore

/// Shared modal overlay shell owning the dimmed backdrop scrim, styled surface card,
/// backdrop-click dismissal, and standard fade/scale present & dismiss animations.
final class ModalCardOverlayView: NSView {
    let scrim = BackdropDismissView()
    let card = NSView()

    var onBackdropClick: (() -> Void)? {
        didSet { updateBackdropHandler() }
    }

    var canDismissOnBackdropClick: (() -> Bool)?

    var dismissOnBackdropClick: Bool {
        didSet { updateBackdropHandler() }
    }

    private var animationGeneration = 0
    private let baseCardCornerRadius: CGFloat
    private var currentScale: CGFloat = 1.0

    init(
        scrimAlpha: CGFloat = 0.70,
        cardCornerRadius: CGFloat = 24,
        dismissOnBackdropClick: Bool = true
    ) {
        baseCardCornerRadius = cardCornerRadius
        self.dismissOnBackdropClick = dismissOnBackdropClick
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        scrim.wantsLayer = true
        scrim.layer?.backgroundColor = NSColor(white: 0, alpha: scrimAlpha).cgColor
        scrim.translatesAutoresizingMaskIntoConstraints = false
        scrim.contentCard = card
        addSubview(scrim)

        card.wantsLayer = true
        card.layer?.backgroundColor = Theme.surface.cgColor
        card.layer?.cornerRadius = cardCornerRadius
        card.layer?.cornerCurve = .continuous
        card.layer?.borderWidth = 1
        card.layer?.borderColor = Theme.subtleBorder.cgColor
        card.layer?.shadowColor = NSColor.black.cgColor
        card.layer?.shadowOpacity = 0.65
        card.layer?.shadowRadius = 28
        card.layer?.shadowOffset = CGSize(width: 0, height: -6)
        card.translatesAutoresizingMaskIntoConstraints = false
        scrim.addSubview(card)

        NSLayoutConstraint.activate([
            scrim.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrim.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrim.topAnchor.constraint(equalTo: topAnchor),
            scrim.bottomAnchor.constraint(equalTo: bottomAnchor),
            card.centerXAnchor.constraint(equalTo: scrim.centerXAnchor),
            card.centerYAnchor.constraint(equalTo: scrim.centerYAnchor),
        ])

        updateBackdropHandler()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        let scale = UIScale.factor(for: bounds.size)
        if abs(scale - currentScale) > 0.01 {
            currentScale = scale
            card.layer?.cornerRadius = round(baseCardCornerRadius * scale)
            card.layer?.borderWidth = max(1, round(scale))
            card.layer?.shadowRadius = round(28 * scale)
            card.layer?.shadowOffset = CGSize(width: 0, height: -round(6 * scale))
        }
        card.layer?.updateRoundedShadowPath()
    }

    /// Pins this shell to fill `host` on all four edges.
    func install(in host: NSView) {
        host.addSubview(self)
        NSLayoutConstraint.activate([
            leadingAnchor.constraint(equalTo: host.leadingAnchor),
            trailingAnchor.constraint(equalTo: host.trailingAnchor),
            topAnchor.constraint(equalTo: host.topAnchor),
            bottomAnchor.constraint(equalTo: host.bottomAnchor),
        ])
    }

    /// Presents `host` with the standard fade + `0.94 -> 1.0` card scale-in animation.
    func present(in host: NSView, animated: Bool = true) {
        animationGeneration += 1
        host.alphaValue = animated ? 0 : 1
        host.isHidden = false
        host.layoutSubtreeIfNeeded()

        card.layer?.setAffineTransform(.identity)
        guard animated else { return }

        let size = card.bounds.size
        let startScale: CGFloat = 0.94
        let startTransform = CGAffineTransform(
            translationX: size.width * (1 - startScale) / 2,
            y: size.height * (1 - startScale) / 2
        ).scaledBy(x: startScale, y: startScale)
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
            host.animator().alphaValue = 1
        }
    }

    /// Dismisses `host` with the standard fade-out animation, guarded against rapid re-open.
    func dismiss(
        from host: NSView,
        animated: Bool = true,
        completion: (@MainActor () -> Void)? = nil
    ) {
        animationGeneration += 1
        let token = animationGeneration
        guard !host.isHidden else {
            completion?()
            return
        }
        guard animated else {
            host.isHidden = true
            host.alphaValue = 1
            completion?()
            return
        }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.15
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            host.animator().alphaValue = 0
        } completionHandler: { [weak self, weak host] in
            Task { @MainActor in
                guard let self, let host, self.animationGeneration == token else { return }
                host.isHidden = true
                host.alphaValue = 1
                completion?()
            }
        }
    }

    private func updateBackdropHandler() {
        if dismissOnBackdropClick {
            scrim.onBackdropClick = { [weak self] in
                guard let self else { return }
                if let canDismiss = canDismissOnBackdropClick, !canDismiss() {
                    return
                }
                onBackdropClick?()
            }
        } else {
            scrim.onBackdropClick = nil
        }
    }
}
