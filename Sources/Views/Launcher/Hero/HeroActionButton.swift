import AppKit
import QuartzCore

final class HeroActionButton: NSView, HoverResettable {
    private let stack = NSStackView()
    private let iconView = NSImageView()
    private let label = NSTextField(labelWithString: "")
    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false
    private var isFocused = false
    private let iconOnly: Bool
    private let symbolName: String
    private var uiScale: CGFloat = 1.0
    private var widthConstraint: NSLayoutConstraint?
    private var heightConstraint: NSLayoutConstraint?
    private var minWidthConstraint: NSLayoutConstraint?
    private var maxWidthConstraint: NSLayoutConstraint?
    private var stackLeadingConstraint: NSLayoutConstraint?
    private var stackTrailingConstraint: NSLayoutConstraint?
    var onActivate: (() -> Void)?

    init(title: String?, symbol: String) {
        iconOnly = (title == nil)
        symbolName = symbol
        super.init(frame: .zero)
        setup(title: title, symbol: symbol)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup(title: String?, symbol: String) {
        wantsLayer = true
        layer?.cornerRadius = 13
        layer?.cornerCurve = .continuous
        layer?.shadowColor = Theme.nxWhite.cgColor
        layer?.shadowOffset = .zero
        layer?.shadowRadius = 12
        translatesAutoresizingMaskIntoConstraints = false

        iconView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)?
            .withSymbolConfiguration(.init(pointSize: iconOnly ? 19 : 18, weight: .semibold))
        iconView.translatesAutoresizingMaskIntoConstraints = false

        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 10
        stack.setContentHuggingPriority(.required, for: .horizontal)
        stack.setContentCompressionResistancePriority(.required, for: .horizontal)
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(iconView)

        if let title {
            label.stringValue = title
            label.font = .systemFont(ofSize: 19, weight: .semibold)
            label.setContentHuggingPriority(.required, for: .horizontal)
            label.setContentCompressionResistancePriority(.required, for: .horizontal)
            label.translatesAutoresizingMaskIntoConstraints = false
            stack.addArrangedSubview(label)
        }
        addSubview(stack)

        setContentHuggingPriority(.required, for: .vertical)
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .vertical)
        setContentCompressionResistancePriority(.required, for: .horizontal)

        if iconOnly {
            let widthC = widthAnchor.constraint(equalToConstant: 50)
            let heightC = heightAnchor.constraint(equalToConstant: 50)
            widthConstraint = widthC
            heightConstraint = heightC
            NSLayoutConstraint.activate([
                widthC,
                heightC,
                stack.centerXAnchor.constraint(equalTo: centerXAnchor),
                stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            ])
        } else {
            let heightC = heightAnchor.constraint(equalToConstant: 50)
            let minWC = widthAnchor.constraint(greaterThanOrEqualToConstant: 164)
            let maxWC = widthAnchor.constraint(lessThanOrEqualToConstant: 260)
            let preferredWidth = widthAnchor.constraint(equalToConstant: 164)
            preferredWidth.priority = .defaultHigh
            let leadC = stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 28)
            let trailC = stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -28)
            heightConstraint = heightC
            minWidthConstraint = minWC
            maxWidthConstraint = maxWC
            widthConstraint = preferredWidth
            stackLeadingConstraint = leadC
            stackTrailingConstraint = trailC
            NSLayoutConstraint.activate([
                heightC,
                minWC,
                maxWC,
                preferredWidth,
                leadC,
                trailC,
                stack.centerXAnchor.constraint(equalTo: centerXAnchor),
                stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            ])
        }

        applyVisualState(animated: false)
    }

    func updateScale(_ scale: CGFloat) {
        uiScale = scale
        layer?.cornerRadius = round(13 * scale)
        layer?.shadowRadius = round(12 * scale)
        stack.spacing = round(10 * scale)
        iconView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: label.stringValue)?
            .withSymbolConfiguration(.init(pointSize: round((iconOnly ? 19 : 18) * scale), weight: .semibold))
        label.font = .systemFont(ofSize: round(19 * scale), weight: .semibold)
        heightConstraint?.constant = round(50 * scale)
        if iconOnly {
            widthConstraint?.constant = round(50 * scale)
        } else {
            minWidthConstraint?.constant = round(164 * scale)
            maxWidthConstraint?.constant = round(260 * scale)
            widthConstraint?.constant = round(164 * scale)
            let pad = round(28 * scale)
            stackLeadingConstraint?.constant = pad
            stackTrailingConstraint?.constant = -pad
        }
        applyVisualState(animated: false)
    }

    func setFocused(_ focused: Bool) {
        guard isFocused != focused else { return }
        isFocused = focused
        applyVisualState(animated: true)
    }

    func setTitle(_ title: String) {
        label.stringValue = title
    }

    private func applyVisualState(animated: Bool) {
        let bgColor: CGColor
        let borderColor: CGColor
        let borderWidth: CGFloat
        let textColor: NSColor
        let shadowOpacity: Float

        if isFocused {
            bgColor = Theme.nxWhite.cgColor
            borderColor = Theme.nxWhite.cgColor
            borderWidth = 2.5 * uiScale
            textColor = .black
            shadowOpacity = 0.45
        } else if !iconOnly {
            // Primary Play CTA: inverted white pill at rest & hover
            bgColor = Theme.nxWhite.withAlphaComponent(isHovered ? 1.0 : 0.92).cgColor
            borderColor = Theme.nxWhite.withAlphaComponent(isHovered ? 1.0 : 0.92).cgColor
            borderWidth = 1.0 * uiScale
            textColor = .black
            shadowOpacity = 0
        } else if isHovered {
            bgColor = Theme.surface.withAlphaComponent(0.96).cgColor
            borderColor = Theme.nxWhite.withAlphaComponent(0.45).cgColor
            borderWidth = 1.25 * uiScale
            textColor = Theme.nxWhite
            shadowOpacity = 0
        } else {
            bgColor = Theme.surface.withAlphaComponent(0.82).cgColor
            borderColor = Theme.subtleBorder.cgColor
            borderWidth = 1.0 * uiScale
            textColor = Theme.nxWhite.withAlphaComponent(0.92)
            shadowOpacity = 0
        }

        let scale: CGFloat = isFocused ? 1.05 : (isHovered ? 1.02 : 1.0)
        let apply = {
            self.layer?.backgroundColor = bgColor
            self.layer?.borderColor = borderColor
            self.layer?.borderWidth = borderWidth
            self.layer?.shadowOpacity = shadowOpacity
            self.label.textColor = textColor
            self.iconView.contentTintColor = textColor
            let size = self.bounds.size
            if size.width > 0, size.height > 0 {
                self.layer?.setAffineTransform(
                    CGAffineTransform(
                        translationX: size.width * (1 - scale) / 2,
                        y: size.height * (1 - scale) / 2
                    ).scaledBy(x: scale, y: scale)
                )
            }
        }

        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.14
                ctx.allowsImplicitAnimation = true
                apply()
            }
        } else {
            apply()
        }
    }

    override func layout() {
        super.layout()
        layer?.updateRoundedShadowPath()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .cursorUpdate, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func cursorUpdate(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        NSCursor.pointingHand.set()
    }

    override func mouseEntered(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        isHovered = true
        if !isFocused {
            applyVisualState(animated: true)
        }
    }

    override func mouseExited(with event: NSEvent) {
        clearHoverState()
    }

    func clearHoverState() {
        guard isHovered else { return }
        isHovered = false
        if !isFocused {
            applyVisualState(animated: true)
        }
    }

    override func mouseDown(with event: NSEvent) {
        onActivate?()
    }
}
