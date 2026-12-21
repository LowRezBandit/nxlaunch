import AppKit
import QuartzCore

/// Shared row chrome matching `SettingsRowView` (`50pt` height, `12pt` continuous radius, `20pt` Title Case label).
class EditorRowContainer: NSView, HoverResettable {
    var onClick: (() -> Void)?

    let titleLabel = NSTextField(labelWithString: "")
    private var trackingAreaRef: NSTrackingArea?
    private(set) var isHovered = false
    private(set) var isFocused = false
    private var accentColor: NSColor = ProfileAccentColor.cyan.nsColor

    init(title: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1.5
        translatesAutoresizingMaskIntoConstraints = false

        titleLabel.stringValue = title
        titleLabel.font = .systemFont(ofSize: 20, weight: .medium)
        titleLabel.textColor = Theme.nxWhite
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 520),
            heightAnchor.constraint(equalToConstant: 50),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setRowState(focused: Bool, accent: NSColor) {
        isFocused = focused
        accentColor = accent
        applyVisualState()
    }

    func applyVisualState() {
        let alpha: CGFloat = isFocused ? 0.12 : (isHovered ? 0.08 : 0.04)
        layer?.backgroundColor = NSColor(white: 1.0, alpha: alpha).cgColor
        layer?.borderColor = if isFocused {
            accentColor.cgColor
        } else if isHovered {
            Theme.nxWhite.withAlphaComponent(0.30).cgColor
        } else {
            Theme.subtleBorder.cgColor
        }
        titleLabel.textColor = (isFocused || isHovered) ? .white : Theme.nxWhite.withAlphaComponent(0.92)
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
    }

    func setValue(_ value: String) {
        valueLabel.stringValue = value
        setAccessibilityValue(value)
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
    private let prevButton = NSButton()
    private let nextButton = NSButton()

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

    private func configureArrow(_ button: NSButton, symbol: String, action: Selector) {
        button.isBordered = false
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        button.symbolConfiguration = .init(pointSize: 14, weight: .semibold)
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

    func setValue(_ text: String) {
        valueLabel.stringValue = text
        setAccessibilityValue(text)
    }

    override func applyVisualState() {
        super.applyVisualState()
        let highlighted = isFocused || isHovered
        valueLabel.textColor = highlighted ? .white : Theme.mutedText
        prevButton.contentTintColor = highlighted ? .white : Theme.mutedText
        nextButton.contentTintColor = highlighted ? .white : Theme.mutedText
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
        layer?.cornerCurve = .continuous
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
