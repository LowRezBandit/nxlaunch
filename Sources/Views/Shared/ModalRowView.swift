import AppKit

/// Shared base class for interactive modal rows with unified chrome, hover tracking, and click handling.
class ModalRowView: NSView, HoverResettable {
    var onHoverGate: (() -> Bool)?
    var onActivate: (() -> Void)?

    private(set) var isHovered = false
    private(set) var isRowSelected = false
    private(set) var isRowEnabled = true
    let isPrimaryStyle: Bool
    private let trackMouseMoved: Bool
    private let showPointingHandCursor: Bool
    private var trackingAreaRef: NSTrackingArea?

    /// Optional custom border color used when the row is selected/focused (defaults to translucent white).
    var focusBorderColor: NSColor? {
        didSet { applyRowChrome() }
    }

    init(
        cornerRadius: CGFloat = 12,
        isPrimary: Bool = false,
        trackMouseMoved: Bool = false,
        showPointingHandCursor: Bool = false
    ) {
        isPrimaryStyle = isPrimary
        self.trackMouseMoved = trackMouseMoved
        self.showPointingHandCursor = showPointingHandCursor
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = cornerRadius
        layer?.cornerCurve = .circular
        layer?.borderWidth = 2
        translatesAutoresizingMaskIntoConstraints = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setRowSelected(_ selected: Bool) {
        isRowSelected = selected
        applyRowChrome()
    }

    /// Dims the row and blocks pointer activation without changing its layout size.
    func setRowEnabled(_ enabled: Bool) {
        isRowEnabled = enabled
        alphaValue = enabled ? 1.0 : 0.45
    }

    /// Override in subclasses to tint labels, icons, and nested controls based on `isRowSelected` / `isHovered`.
    func updateContentStyle() {}

    func applyRowChrome() {
        let bgColor: CGColor
        let borderColor: CGColor
        if isPrimaryStyle {
            bgColor = NSColor(
                white: 1.0,
                alpha: isRowSelected ? 0.22 : (isHovered ? 0.14 : 0.10)
            ).cgColor
            borderColor = (focusBorderColor ?? NSColor(white: 1.0, alpha: isRowSelected ? 0.85 : 0.25)).cgColor
        } else if isRowSelected {
            bgColor = NSColor(white: 1.0, alpha: 0.10).cgColor
            borderColor = (focusBorderColor ?? NSColor(white: 1.0, alpha: 0.65)).cgColor
        } else {
            bgColor = NSColor(white: 1.0, alpha: isHovered ? 0.06 : 0.03).cgColor
            borderColor = (isHovered && showPointingHandCursor)
                ? Theme.nxWhite.withAlphaComponent(0.30).cgColor
                : NSColor(white: 1.0, alpha: 0.07).cgColor
        }
        layer?.transitionAppearance(
            backgroundColor: bgColor,
            borderColor: borderColor,
            duration: 0.10,
            animated: window != nil
        )
        updateContentStyle()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        var options: NSTrackingArea.Options = [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect]
        if trackMouseMoved {
            options.insert(.mouseMoved)
        }
        if showPointingHandCursor {
            options.insert(.cursorUpdate)
        }
        let area = NSTrackingArea(rect: bounds, options: options, owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        if let onHoverGate, !onHoverGate() {
            return
        }
        isHovered = true
        applyRowChrome()
    }

    override func mouseMoved(with event: NSEvent) {
        guard trackMouseMoved, CursorActivity.canHover(self, with: event) else { return }
        if let onHoverGate, !onHoverGate() {
            return
        }
        if !isHovered {
            isHovered = true
            applyRowChrome()
        }
    }

    override func mouseExited(with event: NSEvent) {
        clearHoverState()
    }

    func clearHoverState() {
        guard isHovered else { return }
        isHovered = false
        applyRowChrome()
    }

    override func cursorUpdate(with event: NSEvent) {
        guard showPointingHandCursor, CursorActivity.canHover(self, with: event) else { return }
        NSCursor.pointingHand.set()
    }

    override func mouseDown(with event: NSEvent) {
        guard isRowEnabled else { return }
        onActivate?()
    }
}

/// Shared uppercase tracked section header used across Settings, Video & Sound, Game Options, and Save Data.
final class ModalSectionHeaderLabel: NSTextField {
    init(_ title: String) {
        super.init(frame: .zero)
        isEditable = false
        isSelectable = false
        isBezeled = false
        drawsBackground = false
        attributedStringValue = NSAttributedString(
            string: title.uppercased(),
            attributes: [
                .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
                .foregroundColor: NSColor(white: 1.0, alpha: 0.62),
                .kern: 1.2,
            ]
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
