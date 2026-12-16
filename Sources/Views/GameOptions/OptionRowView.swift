import AppKit

final class OptionRowView: NSView, HoverResettable {
    private let titleLabel = NSTextField(labelWithString: "")
    private let modifiedDot = NSView()
    private let valueStack = NSStackView()
    private let prevButton = NSButton()
    private let valueLabel = NSTextField(labelWithString: "")
    private let nextButton = NSButton()
    private let lockPill = NSView()
    private let lockBadge = NSTextField(labelWithString: "env.txt")
    private let toggleSwitch = ToggleSwitchView()
    private let rangeBarTrack = NSView()
    private let rangeBarFill = NSView()
    private var rangeFillWidthConstraint: NSLayoutConstraint?

    private var isHovered = false
    private var isRowSelected = false
    private var trackingAreaRef: NSTrackingArea?

    var onHover: (() -> Bool)?
    var onActivate: (() -> Void)?
    private var onStep: ((Int) -> Void)?

    init(title: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1.5
        translatesAutoresizingMaskIntoConstraints = false

        titleLabel.stringValue = title
        titleLabel.font = .systemFont(ofSize: 19, weight: .medium)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        modifiedDot.wantsLayer = true
        modifiedDot.layer?.cornerRadius = 3.5
        modifiedDot.layer?.backgroundColor = Theme.cream.cgColor
        modifiedDot.isHidden = true
        modifiedDot.translatesAutoresizingMaskIntoConstraints = false

        prevButton.bezelStyle = .regularSquare
        prevButton.isBordered = false
        prevButton.title = ""
        prevButton.image = NSImage(systemSymbolName: "chevron.left", accessibilityDescription: "Previous")
        prevButton.symbolConfiguration = .init(pointSize: 13, weight: .semibold)
        prevButton.target = self
        prevButton.action = #selector(handlePrev)

        nextButton.bezelStyle = .regularSquare
        nextButton.isBordered = false
        nextButton.title = ""
        nextButton.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: "Next")
        nextButton.symbolConfiguration = .init(pointSize: 13, weight: .semibold)
        nextButton.target = self
        nextButton.action = #selector(handleNext)

        valueLabel.font = .monospacedDigitSystemFont(ofSize: 17, weight: .medium)
        valueLabel.alignment = .right
        valueLabel.lineBreakMode = .byTruncatingMiddle
        valueLabel.translatesAutoresizingMaskIntoConstraints = false

        lockPill.wantsLayer = true
        lockPill.layer?.backgroundColor = Theme.cream.withAlphaComponent(0.14).cgColor
        lockPill.layer?.cornerRadius = 6
        lockPill.layer?.cornerCurve = .continuous
        lockPill.isHidden = true
        lockPill.translatesAutoresizingMaskIntoConstraints = false

        lockBadge.font = .systemFont(ofSize: 11, weight: .semibold)
        lockBadge.textColor = Theme.cream
        lockBadge.translatesAutoresizingMaskIntoConstraints = false
        lockPill.addSubview(lockBadge)
        NSLayoutConstraint.activate([
            lockBadge.topAnchor.constraint(equalTo: lockPill.topAnchor, constant: 2),
            lockBadge.bottomAnchor.constraint(equalTo: lockPill.bottomAnchor, constant: -2),
            lockBadge.leadingAnchor.constraint(equalTo: lockPill.leadingAnchor, constant: 7),
            lockBadge.trailingAnchor.constraint(equalTo: lockPill.trailingAnchor, constant: -7),
        ])

        rangeBarTrack.wantsLayer = true
        rangeBarTrack.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.14).cgColor
        rangeBarTrack.layer?.cornerRadius = 3
        rangeBarTrack.isHidden = true
        rangeBarTrack.translatesAutoresizingMaskIntoConstraints = false

        rangeBarFill.wantsLayer = true
        rangeBarFill.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.80).cgColor
        rangeBarFill.layer?.cornerRadius = 3
        rangeBarFill.translatesAutoresizingMaskIntoConstraints = false
        rangeBarTrack.addSubview(rangeBarFill)

        let fillWidth = rangeBarFill.widthAnchor.constraint(equalToConstant: 0)
        rangeFillWidthConstraint = fillWidth
        NSLayoutConstraint.activate([
            rangeBarTrack.widthAnchor.constraint(equalToConstant: 84),
            rangeBarTrack.heightAnchor.constraint(equalToConstant: 6),
            rangeBarFill.leadingAnchor.constraint(equalTo: rangeBarTrack.leadingAnchor),
            rangeBarFill.topAnchor.constraint(equalTo: rangeBarTrack.topAnchor),
            rangeBarFill.bottomAnchor.constraint(equalTo: rangeBarTrack.bottomAnchor),
            fillWidth,
        ])

        valueStack.orientation = .horizontal
        valueStack.spacing = 8
        valueStack.alignment = .centerY
        valueStack.translatesAutoresizingMaskIntoConstraints = false
        valueStack.addArrangedSubview(rangeBarTrack)
        valueStack.addArrangedSubview(prevButton)
        valueStack.addArrangedSubview(valueLabel)
        valueStack.addArrangedSubview(nextButton)
        valueStack.addArrangedSubview(lockPill)

        toggleSwitch.isHidden = true
        toggleSwitch.onToggle = { [weak self] in
            self?.onActivate?()
        }

        addSubview(modifiedDot)
        addSubview(titleLabel)
        addSubview(valueStack)
        addSubview(toggleSwitch)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 52),

            modifiedDot.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            modifiedDot.centerYAnchor.constraint(equalTo: centerYAnchor),
            modifiedDot.widthAnchor.constraint(equalToConstant: 7),
            modifiedDot.heightAnchor.constraint(equalToConstant: 7),

            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: valueStack.leadingAnchor, constant: -12),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: toggleSwitch.leadingAnchor, constant: -12),

            valueStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            valueStack.centerYAnchor.constraint(equalTo: centerYAnchor),

            toggleSwitch.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            toggleSwitch.centerYAnchor.constraint(equalTo: centerYAnchor),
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
            options: [.mouseEnteredAndExited, .mouseMoved, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event), onHover?() == true else { return }
        isHovered = true
        setSelected(isRowSelected)
    }

    override func mouseMoved(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event), onHover?() == true else { return }
        if !isHovered {
            isHovered = true
            setSelected(isRowSelected)
        }
    }

    override func mouseExited(with event: NSEvent) {
        clearHover()
    }

    func clearHoverState() {
        clearHover()
    }

    func clearHover() {
        guard isHovered else { return }
        isHovered = false
        setSelected(isRowSelected)
    }

    override func mouseDown(with event: NSEvent) {
        onActivate?()
    }

    @objc private func handlePrev() {
        onStep?(-1)
    }

    @objc private func handleNext() {
        onStep?(1)
    }

    func configureToggle(isOn: Bool, modified: Bool, animated: Bool = false) {
        modifiedDot.isHidden = !modified
        valueStack.isHidden = true
        toggleSwitch.isHidden = false
        toggleSwitch.setOn(isOn, animated: animated)
    }

    func configureChoice(text: String, modified: Bool, onStep: @escaping (Int) -> Void) {
        modifiedDot.isHidden = !modified
        toggleSwitch.isHidden = true
        valueStack.isHidden = false
        rangeBarTrack.isHidden = true
        lockPill.isHidden = true
        prevButton.isHidden = false
        nextButton.isHidden = false
        valueLabel.font = .monospacedDigitSystemFont(ofSize: 17, weight: modified ? .semibold : .medium)
        valueLabel.stringValue = text
        self.onStep = onStep
    }

    func configureRange(text: String, fraction: CGFloat, modified: Bool, onStep: @escaping (Int) -> Void) {
        modifiedDot.isHidden = !modified
        toggleSwitch.isHidden = true
        valueStack.isHidden = false
        rangeBarTrack.isHidden = false
        lockPill.isHidden = true
        prevButton.isHidden = false
        nextButton.isHidden = false
        valueLabel.font = .monospacedDigitSystemFont(ofSize: 17, weight: modified ? .semibold : .medium)
        valueLabel.stringValue = text
        rangeFillWidthConstraint?.constant = max(0, min(84, 84 * fraction))
        self.onStep = onStep
    }

    func configureLocked(valueText: String) {
        modifiedDot.isHidden = true
        toggleSwitch.isHidden = true
        valueStack.isHidden = false
        rangeBarTrack.isHidden = true
        prevButton.isHidden = true
        nextButton.isHidden = true
        lockPill.isHidden = false
        valueLabel.font = .monospacedDigitSystemFont(ofSize: 17, weight: .medium)
        valueLabel.stringValue = valueText
        onStep = nil
    }

    func configureAction(valueText: String, accentValue: Bool = false) {
        modifiedDot.isHidden = !accentValue
        toggleSwitch.isHidden = true
        valueStack.isHidden = false
        rangeBarTrack.isHidden = true
        prevButton.isHidden = true
        nextButton.isHidden = true
        lockPill.isHidden = true
        valueLabel.font = .monospacedDigitSystemFont(ofSize: 17, weight: accentValue ? .semibold : .medium)
        valueLabel.stringValue = valueText
        onStep = nil
    }

    func setSelected(_ selected: Bool) {
        isRowSelected = selected
        if selected {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.10).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.65).cgColor
            titleLabel.textColor = .white
            valueLabel.textColor = Theme.nxWhite
            prevButton.contentTintColor = NSColor(white: 1.0, alpha: 0.80)
            nextButton.contentTintColor = NSColor(white: 1.0, alpha: 0.80)
        } else {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: isHovered ? 0.06 : 0.03).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.07).cgColor
            titleLabel.textColor = NSColor(white: 1.0, alpha: 0.82)
            valueLabel.textColor = NSColor(white: 1.0, alpha: 0.60)
            prevButton.contentTintColor = NSColor(white: 1.0, alpha: 0.45)
            nextButton.contentTintColor = NSColor(white: 1.0, alpha: 0.45)
        }
    }
}
