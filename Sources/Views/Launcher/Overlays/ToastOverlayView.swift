import AppKit
import QuartzCore

final class ToastOverlayView: NSView {
    private let stack = NSStackView()
    private let scanSpinner = NSProgressIndicator()
    private let iconView = NSImageView()
    private let label = NSTextField(labelWithString: "")
    private var dismissTask: Task<Void, Never>?
    private var isShowingScanToast = false
    private var isDismissing = false
    private var currentScale: CGFloat = 1.0
    private var leadingConstraint: NSLayoutConstraint?
    private var trailingConstraint: NSLayoutConstraint?
    private var topConstraint: NSLayoutConstraint?
    private var bottomConstraint: NSLayoutConstraint?
    private var maxWidthConstraint: NSLayoutConstraint?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        dismissTask?.cancel()
    }

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = NSColor(white: 0.08, alpha: 0.94).cgColor
        layer?.cornerRadius = 20
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1.25
        layer?.borderColor = NSColor(white: 1.0, alpha: 0.16).cgColor
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.55
        layer?.shadowRadius = 14
        layer?.shadowOffset = CGSize(width: 0, height: -3)
        isHidden = true
        alphaValue = 0
        translatesAutoresizingMaskIntoConstraints = false

        scanSpinner.style = .spinning
        scanSpinner.controlSize = .small
        scanSpinner.isIndeterminate = true
        scanSpinner.appearance = NSAppearance(named: .darkAqua)
        scanSpinner.translatesAutoresizingMaskIntoConstraints = false
        scanSpinner.isHidden = true

        iconView.symbolConfiguration = .init(pointSize: 20, weight: .semibold)
        iconView.contentTintColor = Theme.nxWhite
        iconView.translatesAutoresizingMaskIntoConstraints = false

        label.font = .systemFont(ofSize: 20, weight: .semibold)
        label.textColor = Theme.nxWhite
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false

        stack.orientation = .horizontal
        stack.spacing = 10
        stack.alignment = .centerY
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(scanSpinner)
        stack.addArrangedSubview(iconView)
        stack.addArrangedSubview(label)
        addSubview(stack)

        let leading = stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 22)
        let trailing = stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -22)
        let top = stack.topAnchor.constraint(equalTo: topAnchor, constant: 12)
        let bottom = stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12)
        let maxWidth = widthAnchor.constraint(lessThanOrEqualToConstant: 680)
        leadingConstraint = leading
        trailingConstraint = trailing
        topConstraint = top
        bottomConstraint = bottom
        maxWidthConstraint = maxWidth

        NSLayoutConstraint.activate([leading, trailing, top, bottom, maxWidth])
    }

    func updateLayout(for viewportSize: CGSize) {
        guard viewportSize.width > 0, viewportSize.height > 0 else { return }
        let scale = min(max(viewportSize.height / 1080.0, 0.88), 1.5)
        maxWidthConstraint?.constant = floor(min(viewportSize.width * 0.62, 680 * scale))
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale

        layer?.cornerRadius = 20 * scale
        iconView.symbolConfiguration = .init(pointSize: round(20 * scale), weight: .semibold)
        label.font = .systemFont(ofSize: round(20 * scale), weight: .semibold)
        stack.spacing = round(10 * scale)

        let hPad = round(22 * scale)
        let vPad = round(12 * scale)
        leadingConstraint?.constant = hPad
        trailingConstraint?.constant = -hPad
        topConstraint?.constant = vPad
        bottomConstraint?.constant = -vPad
    }

    func setScanning(_ scanning: Bool) {
        if scanning {
            dismissTask?.cancel()
            dismissTask = nil
            isShowingScanToast = true
            label.stringValue = "Scanning…"
            iconView.image = nil
            iconView.isHidden = true
            scanSpinner.isHidden = false
            scanSpinner.startAnimation(nil)
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.16).cgColor
            present()
        } else {
            scanSpinner.stopAnimation(nil)
            scanSpinner.isHidden = true
            if isShowingScanToast {
                isShowingScanToast = false
                hide()
            }
        }
    }

    func show(
        _ message: String,
        symbol: String? = nil,
        style: ToastStyle = .info,
        duration: TimeInterval = 2.6
    ) {
        dismissTask?.cancel()
        isShowingScanToast = false
        scanSpinner.stopAnimation(nil)
        scanSpinner.isHidden = true

        label.stringValue = message
        if let symbol, let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) {
            iconView.image = image
            iconView.isHidden = false
        } else {
            iconView.image = nil
            iconView.isHidden = true
        }

        switch style {
        case .info:
            iconView.contentTintColor = Theme.nxWhite
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.16).cgColor
        case .success:
            iconView.contentTintColor = NSColor(srgbRed: 0.44, green: 0.88, blue: 0.60, alpha: 1.0)
            layer?.borderColor = NSColor(srgbRed: 0.44, green: 0.88, blue: 0.60, alpha: 0.35).cgColor
        case .error:
            iconView.contentTintColor = NSColor(srgbRed: 1.0, green: 0.44, blue: 0.44, alpha: 1.0)
            layer?.borderColor = NSColor(srgbRed: 1.0, green: 0.44, blue: 0.44, alpha: 0.45).cgColor
        }

        present()

        dismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
            guard let self, !Task.isCancelled else { return }
            hide()
        }
    }

    func hide() {
        dismissTask?.cancel()
        dismissTask = nil
        guard !isHidden, !isDismissing else { return }
        isDismissing = true
        let timing = CAMediaTimingFunction(name: .easeIn)
        let targetTransform = CATransform3DMakeTranslation(0, -8 * currentScale, 0)
        layer?.removeAnimation(forKey: "transform")
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.transform = targetTransform
        CATransaction.commit()
        layer?.animateKeyPath(
            "transform",
            from: NSValue(caTransform3D: CATransform3DIdentity),
            to: NSValue(caTransform3D: targetTransform),
            duration: 0.20,
            timing: timing
        )
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.20
            ctx.timingFunction = timing
            animator().alphaValue = 0
        } completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self, self.isDismissing else { return }
                self.isDismissing = false
                self.isHidden = true
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                self.layer?.transform = CATransform3DIdentity
                CATransaction.commit()
            }
        }
    }

    private func present() {
        let wasHidden = isHidden || isDismissing || alphaValue < 0.05
        isDismissing = false
        isHidden = false
        layoutSubtreeIfNeeded()
        let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
        layer?.removeAnimation(forKey: "transform")
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.transform = CATransform3DIdentity
        CATransaction.commit()
        if wasHidden {
            alphaValue = 0
            layer?.animateKeyPath(
                "transform",
                from: NSValue(caTransform3D: CATransform3DMakeTranslation(0, -8 * currentScale, 0)),
                to: NSValue(caTransform3D: CATransform3DIdentity),
                duration: 0.20,
                timing: timing
            )
        }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.20
            ctx.timingFunction = timing
            animator().alphaValue = 1
        }
    }
}
