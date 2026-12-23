import AppKit
import QuartzCore

/// Shared row chrome matching `SettingsRowView` (`50pt` height, `12pt` continuous radius, `20pt` Title Case label).
class EditorRowContainer: ModalRowView {
    var onClick: (() -> Void)? {
        didSet { onActivate = onClick }
    }

    let titleLabel = NSTextField(labelWithString: "")
    private var widthConstraint: NSLayoutConstraint?
    private var heightConstraint: NSLayoutConstraint?
    private var titleLeadingConstraint: NSLayoutConstraint?
    var isFocused: Bool {
        isRowSelected
    }

    init(title: String) {
        super.init(cornerRadius: 12, showPointingHandCursor: true, emphasizeHoverBorder: true)

        titleLabel.stringValue = title
        titleLabel.font = .systemFont(ofSize: 20, weight: .medium)
        titleLabel.textColor = Theme.nxWhite
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)

        let wC = widthAnchor.constraint(equalToConstant: 520)
        let hC = heightAnchor.constraint(equalToConstant: 50)
        let lead = titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18)
        widthConstraint = wC
        heightConstraint = hC
        titleLeadingConstraint = lead
        NSLayoutConstraint.activate([
            wC,
            hC,
            lead,
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    override func updateScale(_ scale: CGFloat) {
        super.updateScale(scale)
        widthConstraint?.constant = round(520 * scale)
        heightConstraint?.constant = round(50 * scale)
        titleLeadingConstraint?.constant = round(18 * scale)
        titleLabel.font = .systemFont(ofSize: round(20 * scale), weight: .medium)
    }

    func setRowState(focused: Bool, accent: NSColor) {
        focusBorderColor = accent
        setRowSelected(focused)
    }

    override func updateContentStyle() {
        applyVisualState()
    }

    func applyVisualState() {
        titleLabel.textColor = (isFocused || isHovered) ? .white : Theme.nxWhite.withAlphaComponent(0.92)
    }
}

final class EditorSummaryRow: EditorRowContainer {
    private let valueLabel = NSTextField(labelWithString: "")
    private let chevron = NSImageView()

    override init(title: String) {
        super.init(title: title)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(title)

        valueLabel.font = .systemFont(ofSize: 18, weight: .medium)
        valueLabel.textColor = Theme.mutedText
        valueLabel.alignment = .right
        valueLabel.lineBreakMode = .byTruncatingTail

        chevron.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil)
        chevron.symbolConfiguration = .init(pointSize: 14, weight: .semibold)
        chevron.contentTintColor = Theme.mutedText

        let trailingStack = NSStackView(views: [valueLabel, chevron])
        trailingStack.orientation = .horizontal
        trailingStack.alignment = .centerY
        trailingStack.spacing = 8
        trailingStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(trailingStack)

        NSLayoutConstraint.activate([
            trailingStack.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 16),
            trailingStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            trailingStack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        self.trailingStack = trailingStack
    }

    private var trailingStack: NSStackView?

    func setValue(_ value: String) {
        valueLabel.stringValue = value
        setAccessibilityValue(value)
    }

    override func updateScale(_ scale: CGFloat) {
        super.updateScale(scale)
        valueLabel.font = .systemFont(ofSize: round(18 * scale), weight: .medium)
        chevron.symbolConfiguration = .init(pointSize: round(14 * scale), weight: .semibold)
        trailingStack?.spacing = round(8 * scale)
        for constraint in constraints {
            if constraint.firstItem === trailingStack, constraint.firstAttribute == .trailing {
                constraint.constant = -round(18 * scale)
            } else if constraint.firstItem === trailingStack, constraint.firstAttribute == .leading {
                constraint.constant = round(16 * scale)
            }
        }
    }

    override func applyVisualState() {
        super.applyVisualState()
        let highlighted = isFocused || isHovered
        valueLabel.textColor = highlighted ? .white : Theme.mutedText
        chevron.contentTintColor = highlighted ? .white : Theme.mutedText
    }
}

final class EditorColorRow: EditorRowContainer {
    var onSelectColor: ((Int) -> Void)?
    private let swatchStack = NSStackView()
    private var swatches: [ColorSwatchCell] = []

    init(title: String, colors: [ProfileAccentColor]) {
        super.init(title: title)
        swatchStack.orientation = .horizontal
        swatchStack.alignment = .centerY
        swatchStack.spacing = 8
        swatchStack.translatesAutoresizingMaskIntoConstraints = false

        for (idx, color) in colors.enumerated() {
            let swatch = ColorSwatchCell(color: color)
            swatch.onClick = { [weak self] in
                self?.onSelectColor?(idx)
            }
            swatches.append(swatch)
            swatchStack.addArrangedSubview(swatch)
        }
        addSubview(swatchStack)

        NSLayoutConstraint.activate([
            swatchStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            swatchStack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    override func updateScale(_ scale: CGFloat) {
        super.updateScale(scale)
        swatchStack.spacing = round(8 * scale)
        if let trailing = constraints.first(where: { $0.firstItem === swatchStack && $0.firstAttribute == .trailing }) {
            trailing.constant = -round(14 * scale)
        }
        for swatch in swatches {
            swatch.updateScale(scale)
        }
    }

    func updateSelection(selectedIndex: Int, focused: Bool, accent: NSColor) {
        setRowState(focused: focused, accent: accent)
        for (idx, swatch) in swatches.enumerated() {
            swatch.setState(selected: idx == selectedIndex, focused: focused && idx == selectedIndex)
        }
    }
}

final class EditorStepperRow: EditorRowContainer {
    var onStep: ((Int) -> Void)?

    private let valueLabel = NSTextField(labelWithString: "")
    private let prevButton = PointingHandButton()
    private let nextButton = PointingHandButton()

    override init(title: String) {
        super.init(title: title)
        setAccessibilityElement(true)
        setAccessibilityRole(.incrementor)
        setAccessibilityLabel(title)

        valueLabel.font = .systemFont(ofSize: 18, weight: .medium)
        valueLabel.textColor = Theme.mutedText
        valueLabel.alignment = .center

        configureArrow(prevButton, symbol: "chevron.left", action: #selector(handlePrev))
        configureArrow(nextButton, symbol: "chevron.right", action: #selector(handleNext))

        let controls = NSStackView(views: [prevButton, valueLabel, nextButton])
        controls.orientation = .horizontal
        controls.alignment = .centerY
        controls.spacing = 6
        controls.translatesAutoresizingMaskIntoConstraints = false
        addSubview(controls)
        self.controls = controls

        NSLayoutConstraint.activate([
            controls.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            controls.centerYAnchor.constraint(equalTo: centerYAnchor),
            prevButton.widthAnchor.constraint(equalToConstant: 26),
            prevButton.heightAnchor.constraint(equalToConstant: 26),
            nextButton.widthAnchor.constraint(equalToConstant: 26),
            nextButton.heightAnchor.constraint(equalToConstant: 26),
            valueLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 136),
        ])
    }

    private var controls: NSStackView?

    private func configureArrow(_ button: PointingHandButton, symbol: String, action: Selector) {
        button.isBordered = false
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        button.symbolConfiguration = .init(pointSize: 14, weight: .semibold)
        button.restTintColor = Theme.mutedText
        button.hoverTintColor = .white
        button.contentTintColor = Theme.mutedText
        button.target = self
        button.action = action
        button.translatesAutoresizingMaskIntoConstraints = false
    }

    @objc private func handlePrev() {
        onStep?(-1)
    }

    @objc private func handleNext() {
        onStep?(1)
    }

    override func updateScale(_ scale: CGFloat) {
        super.updateScale(scale)
        valueLabel.font = .systemFont(ofSize: round(18 * scale), weight: .medium)
        prevButton.symbolConfiguration = .init(pointSize: round(14 * scale), weight: .semibold)
        nextButton.symbolConfiguration = .init(pointSize: round(14 * scale), weight: .semibold)
        controls?.spacing = round(6 * scale)
        if let trailing = constraints.first(where: { $0.firstItem === controls && $0.firstAttribute == .trailing }) {
            trailing.constant = -round(14 * scale)
        }
        let btnSize = round(26 * scale)
        for btn in [prevButton, nextButton] {
            for constraint in btn.constraints where constraint.secondItem == nil {
                if constraint.firstAttribute == .width || constraint.firstAttribute == .height {
                    constraint.constant = btnSize
                }
            }
        }
        if let minW = valueLabel.constraints.first(where: { $0.firstAttribute == .width && $0.secondItem == nil }) {
            minW.constant = round(136 * scale)
        }
    }

    func setValue(_ text: String) {
        valueLabel.stringValue = text
        setAccessibilityValue(text)
    }

    override func applyVisualState() {
        super.applyVisualState()
        let highlighted = isFocused || isHovered
        valueLabel.textColor = highlighted ? .white : Theme.mutedText
        let arrowTint: NSColor = highlighted ? .white : Theme.mutedText
        prevButton.restTintColor = arrowTint
        prevButton.contentTintColor = arrowTint
        nextButton.restTintColor = arrowTint
        nextButton.contentTintColor = arrowTint
    }
}

final class ColorSwatchCell: NSView, HoverResettable {
    var onClick: (() -> Void)?
    private let dot = NSView()
    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false
    private var isSelected = false
    private var isFocused = false

    init(color: ProfileAccentColor) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 15
        layer?.cornerCurve = .circular
        layer?.borderWidth = 2
        translatesAutoresizingMaskIntoConstraints = false
        toolTip = color.displayName
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("\(color.displayName) accent color")
        dot.wantsLayer = true
        dot.layer?.cornerRadius = 10
        dot.layer?.backgroundColor = color.nsColor.cgColor
        dot.translatesAutoresizingMaskIntoConstraints = false
        addSubview(dot)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 30),
            heightAnchor.constraint(equalToConstant: 30),
            dot.widthAnchor.constraint(equalToConstant: 20),
            dot.heightAnchor.constraint(equalToConstant: 20),
            dot.centerXAnchor.constraint(equalTo: centerXAnchor),
            dot.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    func updateScale(_ scale: CGFloat) {
        let size = round(30 * scale)
        let dotSize = round(20 * scale)
        layer?.cornerRadius = size / 2
        layer?.borderWidth = max(1.5, round(2 * scale))
        dot.layer?.cornerRadius = dotSize / 2
        if let wC = constraints.first(where: { $0.firstAttribute == .width && $0.secondItem == nil }) {
            wC.constant = size
        }
        if let hC = constraints.first(where: { $0.firstAttribute == .height && $0.secondItem == nil }) {
            hC.constant = size
        }
        if let dW = dot.constraints.first(where: { $0.firstAttribute == .width && $0.secondItem == nil }) {
            dW.constant = dotSize
        }
        if let dH = dot.constraints.first(where: { $0.firstAttribute == .height && $0.secondItem == nil }) {
            dH.constant = dotSize
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setState(selected: Bool, focused: Bool) {
        isSelected = selected
        isFocused = focused
        applyVisualState()
    }

    private func applyVisualState() {
        layer?.borderColor = if isFocused {
            NSColor.white.cgColor
        } else if isSelected {
            Theme.nxWhite.withAlphaComponent(0.60).cgColor
        } else if isHovered {
            Theme.nxWhite.withAlphaComponent(0.32).cgColor
        } else {
            NSColor.clear.cgColor
        }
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
        applyVisualState()
    }

    override func mouseExited(with event: NSEvent) {
        clearHoverState()
    }

    func clearHoverState() {
        guard isHovered else { return }
        isHovered = false
        applyVisualState()
    }

    override func cursorUpdate(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        NSCursor.pointingHand.set()
    }

    override func mouseDown(with event: NSEvent) {
        onClick?()
    }
}
