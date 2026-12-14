import AppKit
import QuartzCore

extension CALayer {
    func animateKeyPath(
        _ keyPath: String,
        from fromValue: Any,
        to toValue: Any,
        duration: CFTimeInterval,
        timing: CAMediaTimingFunction
    ) {
        let anim = CABasicAnimation(keyPath: keyPath)
        anim.fromValue = fromValue
        anim.toValue = toValue
        anim.duration = duration
        anim.timingFunction = timing
        anim.fillMode = .backwards
        add(anim, forKey: keyPath)
    }
}

enum ToastStyle {
    case info
    case success
    case error
}

final class FlippedView: NSView {
    override var isFlipped: Bool {
        true
    }
}

final class BackdropDismissView: NSView {
    var onBackdropClick: (() -> Void)?
    weak var contentCard: NSView?

    override func mouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        if let contentCard, contentCard.frame.contains(pt) {
            return
        }
        onBackdropClick?()
    }
}

final class ClickableDotView: NSView {
    private let pageIndex: Int
    private let onTap: (Int) -> Void

    init(pageIndex: Int, onTap: @escaping (Int) -> Void) {
        self.pageIndex = pageIndex
        self.onTap = onTap
        super.init(frame: .zero)
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    override func mouseDown(with event: NSEvent) {
        onTap(pageIndex)
    }
}

final class ClickableHintView: NSView {
    private let onTap: (() -> Void)?
    private let label: NSTextField
    private var suffixLabel: NSTextField?
    private var iconView: NSImageView?
    private var inlineIconView: NSImageView?
    private var trackingAreaRef: NSTrackingArea?

    init(
        symbol: String?,
        inlineIcon: NSImage? = nil,
        text: String,
        suffixText: String? = nil,
        fontSize: CGFloat,
        glyphSize: CGFloat,
        onTap: (() -> Void)?
    ) {
        self.onTap = onTap
        label = NSTextField(labelWithString: text)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous
        translatesAutoresizingMaskIntoConstraints = false

        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 8
        row.alignment = .centerY
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        if let symbol {
            let img =
                NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
                    ?? NSImage(systemSymbolName: "circle", accessibilityDescription: nil)
            let icon = NSImageView(image: img ?? NSImage())
            icon.contentTintColor = Theme.nxWhite.withAlphaComponent(0.90)
            icon.symbolConfiguration = .init(pointSize: glyphSize, weight: .medium)
            icon.setContentCompressionResistancePriority(.required, for: .vertical)
            icon.setContentHuggingPriority(.required, for: .vertical)
            row.addArrangedSubview(icon)
            iconView = icon
        }

        label.font = .systemFont(ofSize: fontSize, weight: .medium)
        label.textColor = Theme.nxWhite.withAlphaComponent(0.90)
        row.addArrangedSubview(label)

        if let inlineIcon {
            row.setCustomSpacing(6, after: label)
            let icon = NSImageView(image: inlineIcon)
            icon.contentTintColor = Theme.nxWhite.withAlphaComponent(0.90)
            icon.setContentCompressionResistancePriority(.required, for: .vertical)
            icon.setContentHuggingPriority(.required, for: .vertical)
            row.addArrangedSubview(icon)
            inlineIconView = icon

            if let suffixText {
                row.setCustomSpacing(6, after: icon)
                let suffix = NSTextField(labelWithString: suffixText)
                suffix.font = .systemFont(ofSize: fontSize, weight: .medium)
                suffix.textColor = Theme.nxWhite.withAlphaComponent(0.90)
                row.addArrangedSubview(suffix)
                suffixLabel = suffix
            }
        }

        let hPad: CGFloat = onTap != nil ? 8 : 0
        let vPad: CGFloat = 4
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: hPad),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -hPad),
            row.topAnchor.constraint(equalTo: topAnchor, constant: vPad),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -vPad),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard onTap != nil else { return }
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
        guard onTap != nil else { return }
        layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.10).cgColor
        label.textColor = .white
        suffixLabel?.textColor = .white
        iconView?.contentTintColor = .white
        inlineIconView?.contentTintColor = .white
    }

    override func mouseExited(with event: NSEvent) {
        guard onTap != nil else { return }
        layer?.backgroundColor = nil
        label.textColor = Theme.nxWhite.withAlphaComponent(0.90)
        suffixLabel?.textColor = Theme.nxWhite.withAlphaComponent(0.90)
        iconView?.contentTintColor = Theme.nxWhite.withAlphaComponent(0.90)
        inlineIconView?.contentTintColor = Theme.nxWhite.withAlphaComponent(0.90)
    }

    override func mouseDown(with event: NSEvent) {
        onTap?()
    }
}

final class PageIndicatorView: NSView {
    private let stack = NSStackView()
    private var dots: [ClickableDotView] = []
    private var activeConstraints: [NSLayoutConstraint] = []
    private var currentPageCount = 0
    private var activePage = 0
    private var currentAxis: NSUserInterfaceLayoutOrientation = .vertical
    var onSelectPage: ((Int) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        stack.orientation = .vertical
        stack.spacing = 9
        stack.alignment = .centerX
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    func update(currentPage: Int, totalPages: Int, axis: NSUserInterfaceLayoutOrientation) {
        guard totalPages > 1 else {
            isHidden = true
            return
        }
        isHidden = false

        let clampedPage = max(0, min(totalPages - 1, currentPage))
        if totalPages != currentPageCount || axis != currentAxis {
            currentPageCount = totalPages
            currentAxis = axis
            stack.orientation = axis
            stack.alignment = axis == .vertical ? .centerX : .centerY
            for dot in dots {
                stack.removeArrangedSubview(dot)
                dot.removeFromSuperview()
            }
            dots.removeAll()
            activeConstraints.removeAll()

            for i in 0 ..< totalPages {
                let dot = ClickableDotView(pageIndex: i) { [weak self] page in
                    self?.onSelectPage?(page)
                }
                dot.layer?.cornerRadius = 4
                dot.translatesAutoresizingMaskIntoConstraints = false
                let isActive = i == clampedPage
                let primaryConstraint: NSLayoutConstraint
                if axis == .vertical {
                    primaryConstraint = dot.heightAnchor.constraint(equalToConstant: isActive ? 24 : 8)
                    NSLayoutConstraint.activate([
                        dot.widthAnchor.constraint(equalToConstant: 8),
                        primaryConstraint,
                    ])
                } else {
                    primaryConstraint = dot.widthAnchor.constraint(equalToConstant: isActive ? 24 : 8)
                    NSLayoutConstraint.activate([
                        primaryConstraint,
                        dot.heightAnchor.constraint(equalToConstant: 8),
                    ])
                }
                dot.layer?.backgroundColor =
                    (isActive ? Theme.nxWhite.withAlphaComponent(0.90) : NSColor(white: 1.0, alpha: 0.22)).cgColor
                stack.addArrangedSubview(dot)
                dots.append(dot)
                activeConstraints.append(primaryConstraint)
            }
            activePage = clampedPage
            return
        }

        guard clampedPage != activePage else { return }
        activePage = clampedPage
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            ctx.allowsImplicitAnimation = true
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            for (i, dot) in dots.enumerated() {
                let isActive = i == clampedPage
                activeConstraints[i].constant = isActive ? 24 : 8
                dot.layer?.backgroundColor =
                    (isActive ? Theme.nxWhite.withAlphaComponent(0.90) : NSColor(white: 1.0, alpha: 0.22)).cgColor
            }
            layoutSubtreeIfNeeded()
        }
    }
}
