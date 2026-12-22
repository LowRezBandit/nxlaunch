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

    func setPulseAnimation(_ active: Bool) {
        let key = "nxPulseOpacity"
        guard active else {
            removeAnimation(forKey: key)
            return
        }
        guard animation(forKey: key) == nil else { return }
        let anim = CABasicAnimation(keyPath: "opacity")
        anim.fromValue = 1.0
        anim.toValue = 0.45
        anim.duration = 0.9
        anim.autoreverses = true
        anim.repeatCount = .infinity
        anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        add(anim, forKey: key)
    }

    func setCenteredScale(_ scale: CGFloat, in size: CGSize, duration: CFTimeInterval = 0.06) {
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = duration
            ctx.allowsImplicitAnimation = true
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            setAffineTransform(
                CGAffineTransform(
                    translationX: size.width * (1 - scale) / 2,
                    y: size.height * (1 - scale) / 2
                )
                .scaledBy(x: scale, y: scale)
            )
        }
    }

    /// Assigns a rounded-rect `shadowPath` matching `bounds` so CoreAnimation caches the shadow
    /// geometry instead of computing an offscreen alpha-channel blur pass.
    func updateRoundedShadowPath(cornerRadius radius: CGFloat? = nil) {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let rawRadius = radius ?? cornerRadius
        let clamped = min(rawRadius, min(bounds.width, bounds.height) * 0.5)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shadowPath = CGPath(
            roundedRect: bounds,
            cornerWidth: clamped,
            cornerHeight: clamped,
            transform: nil
        )
        CATransaction.commit()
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

final class ClickableDotView: NSView, HoverResettable {
    private let pageIndex: Int
    private let onTap: (Int) -> Void
    private var trackingAreaRef: NSTrackingArea?
    private var isActive = false
    private var isHovered = false
    private var isPressed = false

    init(pageIndex: Int, onTap: @escaping (Int) -> Void) {
        self.pageIndex = pageIndex
        self.onTap = onTap
        super.init(frame: .zero)
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setActive(_ active: Bool) {
        isActive = active
        updateAppearance()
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

    override func mouseEntered(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        isHovered = true
        updateAppearance()
    }

    override func mouseExited(with event: NSEvent) {
        clearHoverState()
    }

    func clearHoverState() {
        isHovered = false
        setPressed(false)
        updateAppearance()
    }

    override func cursorUpdate(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        NSCursor.pointingHand.set()
    }

    override func mouseDown(with event: NSEvent) {
        setPressed(true)
    }

    override func mouseDragged(with event: NSEvent) {
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        setPressed(inside)
    }

    override func mouseUp(with event: NSEvent) {
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        setPressed(false)
        if inside {
            onTap(pageIndex)
        }
    }

    private func setPressed(_ pressed: Bool) {
        guard isPressed != pressed else { return }
        isPressed = pressed
        layer?.setCenteredScale(pressed ? 0.90 : 1.0, in: bounds.size)
        updateAppearance()
    }

    private func updateAppearance() {
        if isActive {
            layer?.backgroundColor = Theme.nxWhite.withAlphaComponent(0.90).cgColor
        } else if isPressed {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.60).cgColor
        } else if isHovered {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.48).cgColor
        } else {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.22).cgColor
        }
    }
}

final class ClickableHintView: NSView, HoverResettable {
    private let onTap: (() -> Void)?
    private let label: NSTextField
    private var suffixLabel: NSTextField?
    private var iconView: NSImageView?
    private var inlineIconView: NSImageView?
    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false
    private var isPressed = false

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
        fatalError("init(coder:) has not been implemented")
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard onTap != nil else { return }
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

    override func mouseEntered(with event: NSEvent) {
        guard onTap != nil, CursorActivity.canHover(self, with: event) else { return }
        isHovered = true
        updateBackground()
        label.textColor = .white
        suffixLabel?.textColor = .white
        iconView?.contentTintColor = .white
        inlineIconView?.contentTintColor = .white
    }

    override func mouseExited(with event: NSEvent) {
        clearHoverState()
    }

    func clearHoverState() {
        guard onTap != nil else { return }
        isHovered = false
        setPressed(false)
        updateBackground()
        label.textColor = Theme.nxWhite.withAlphaComponent(0.90)
        suffixLabel?.textColor = Theme.nxWhite.withAlphaComponent(0.90)
        iconView?.contentTintColor = Theme.nxWhite.withAlphaComponent(0.90)
        inlineIconView?.contentTintColor = Theme.nxWhite.withAlphaComponent(0.90)
    }

    override func cursorUpdate(with event: NSEvent) {
        guard onTap != nil, CursorActivity.canHover(self, with: event) else { return }
        NSCursor.pointingHand.set()
    }

    override func mouseDown(with event: NSEvent) {
        guard onTap != nil else { return }
        setPressed(true)
    }

    override func mouseDragged(with event: NSEvent) {
        guard onTap != nil else { return }
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        setPressed(inside)
    }

    override func mouseUp(with event: NSEvent) {
        guard onTap != nil else { return }
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        setPressed(false)
        if inside {
            onTap?()
        }
    }

    private func setPressed(_ pressed: Bool) {
        guard isPressed != pressed else { return }
        isPressed = pressed
        layer?.setCenteredScale(pressed ? 0.94 : 1.0, in: bounds.size)
        updateBackground()
    }

    private func updateBackground() {
        if isPressed {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.18).cgColor
        } else if isHovered {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.10).cgColor
        } else {
            layer?.backgroundColor = nil
        }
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
        fatalError("init(coder:) has not been implemented")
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
                dot.setActive(isActive)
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
                dot.setActive(isActive)
            }
            layoutSubtreeIfNeeded()
        }
    }
}

/// Circular icon button with hover highlight, pointing-hand cursor, and press-down feedback.
class ModalIconButton: NSView, HoverResettable {
    var onTap: (() -> Void)?

    private let iconView = NSImageView()
    private let restAlpha: CGFloat
    private let hoverAlpha: CGFloat
    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false
    private var isPressed = false

    init(
        symbol: String,
        accessibilityDescription: String,
        pointSize: CGFloat,
        buttonSize: CGFloat,
        restAlpha: CGFloat = 0.75,
        hoverAlpha: CGFloat = 1.0,
        toolTip: String? = nil
    ) {
        self.restAlpha = restAlpha
        self.hoverAlpha = hoverAlpha
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = buttonSize / 2
        layer?.cornerCurve = .continuous
        self.toolTip = toolTip
        translatesAutoresizingMaskIntoConstraints = false

        iconView.image = NSImage(
            systemSymbolName: symbol,
            accessibilityDescription: accessibilityDescription
        )
        iconView.symbolConfiguration = .init(pointSize: pointSize, weight: .medium)
        iconView.contentTintColor = NSColor(white: 1.0, alpha: restAlpha)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconView)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: buttonSize),
            heightAnchor.constraint(equalToConstant: buttonSize),
            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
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

    override func mouseEntered(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        isHovered = true
        updateAppearance()
    }

    override func mouseExited(with event: NSEvent) {
        clearHoverState()
    }

    func clearHoverState() {
        isHovered = false
        setPressed(false)
        updateAppearance()
    }

    override func cursorUpdate(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        NSCursor.pointingHand.set()
    }

    override func mouseDown(with event: NSEvent) {
        setPressed(true)
    }

    override func mouseDragged(with event: NSEvent) {
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        setPressed(inside)
    }

    override func mouseUp(with event: NSEvent) {
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        setPressed(false)
        if inside {
            onTap?()
        }
    }

    private func setPressed(_ pressed: Bool) {
        guard isPressed != pressed else { return }
        isPressed = pressed
        layer?.setCenteredScale(pressed ? 0.94 : 1.0, in: bounds.size)
        updateAppearance()
    }

    private func updateAppearance() {
        if isPressed {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.20).cgColor
            iconView.contentTintColor = NSColor(white: 1.0, alpha: hoverAlpha)
        } else if isHovered {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.12).cgColor
            iconView.contentTintColor = NSColor(white: 1.0, alpha: hoverAlpha)
        } else {
            layer?.backgroundColor = nil
            iconView.contentTintColor = NSColor(white: 1.0, alpha: restAlpha)
        }
    }
}

/// Circular modal close button (`xmark.circle.fill`) with hover highlight and pointing-hand cursor.
final class ModalCloseButton: ModalIconButton {
    var onClose: (() -> Void)? {
        didSet { onTap = onClose }
    }

    init(accessibilityDescription: String) {
        super.init(
            symbol: "xmark.circle.fill",
            accessibilityDescription: accessibilityDescription,
            pointSize: 20,
            buttonSize: 28,
            restAlpha: 0.45,
            hoverAlpha: 0.90,
            toolTip: "Close (Esc)"
        )
    }
}

@MainActor
protocol HoverResettable: AnyObject {
    func clearHoverState()
}

@MainActor
enum CursorActivity {
    private(set) static var isHidden = false
    private static var isSystemCursorHidden = false
    private static var accumulatedMovement: CGFloat = 0
    private static var hiddenAt: Date = .distantPast

    /// Deliberate pointer distance (in points) required to reveal the cursor after suppression.
    private static let revealDistanceThreshold: CGFloat = 28
    /// Brief window after hiding during which macOS may emit synthetic activation/focus `mouseMoved` events.
    private static let syntheticGracePeriod: TimeInterval = 0.20

    static func hideUntilMouseMoves() {
        isHidden = true
        accumulatedMovement = 0
        hiddenAt = Date()
        clearAllHoverStates()
        if !isSystemCursorHidden {
            NSCursor.hide()
            isSystemCursorHidden = true
        }
    }

    static func handleMouseEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown, .rightMouseDown:
            markMouseActive()
        case .mouseMoved:
            guard isHidden, Date().timeIntervalSince(hiddenAt) >= syntheticGracePeriod else { return }
            accumulatedMovement += hypot(event.deltaX, event.deltaY)
            if accumulatedMovement >= revealDistanceThreshold {
                markMouseActive()
            }
        default:
            break
        }
    }

    static func clearAllHoverStates() {
        for window in NSApp.windows {
            window.contentView?.clearHoverStatesRecursively()
        }
    }

    static func canHover(_ view: NSView, with event: NSEvent) -> Bool {
        guard !isHidden, let contentView = view.window?.contentView else { return false }
        let pt = contentView.convert(event.locationInWindow, from: nil)
        guard let hit = contentView.hitTest(pt) else { return false }
        return hit.isDescendant(of: view)
    }

    static func markMouseActive() {
        accumulatedMovement = 0
        isHidden = false
        if isSystemCursorHidden {
            NSCursor.unhide()
            isSystemCursorHidden = false
        }
    }
}

private extension NSView {
    func clearHoverStatesRecursively() {
        if let resettable = self as? HoverResettable {
            resettable.clearHoverState()
        }
        for subview in subviews {
            subview.clearHoverStatesRecursively()
        }
    }
}
