import AppKit
import QuartzCore

final class ToastOverlayView: NSView {
    private let stack = NSStackView()
    private let scanSpinner = NSProgressIndicator()
    private let iconView = NSImageView()
    private let label = NSTextField(labelWithString: "")
    private var dismissTask: Task<Void, Never>?
    private var isShowingScanToast = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    deinit {
        dismissTask?.cancel()
    }

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = NSColor(white: 0.08, alpha: 0.94).cgColor
        layer?.cornerRadius = 18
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

        iconView.symbolConfiguration = .init(pointSize: 18, weight: .semibold)
        iconView.contentTintColor = Theme.nxWhite
        iconView.translatesAutoresizingMaskIntoConstraints = false

        label.font = .systemFont(ofSize: 18, weight: .semibold)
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

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10),
        ])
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
        guard !isHidden else { return }
        let timing = CAMediaTimingFunction(name: .easeIn)
        layer?.animateKeyPath(
            "transform",
            from: NSValue(caTransform3D: CATransform3DIdentity),
            to: NSValue(caTransform3D: CATransform3DMakeTranslation(0, 6, 0)),
            duration: 0.16,
            timing: timing
        )
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.22
            ctx.timingFunction = timing
            animator().alphaValue = 0
        } completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self, self.alphaValue == 0 else { return }
                self.layer?.setAffineTransform(.identity)
                self.isHidden = true
            }
        }
    }

    private func present() {
        let wasHidden = isHidden || alphaValue < 0.05
        isHidden = false
        layoutSubtreeIfNeeded()
        let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
        layer?.setAffineTransform(.identity)
        if wasHidden {
            alphaValue = 0
            layer?.animateKeyPath(
                "transform",
                from: NSValue(caTransform3D: CATransform3DMakeTranslation(0, 8, 0)),
                to: NSValue(caTransform3D: CATransform3DIdentity),
                duration: 0.20,
                timing: timing
            )
        }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            ctx.timingFunction = timing
            animator().alphaValue = 1
        }
    }
}
