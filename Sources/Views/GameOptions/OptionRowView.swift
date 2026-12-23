import AppKit

final class OptionRowView: ModalRowView {
    private let titleLabel = NSTextField(labelWithString: "")
    private let modifiedDot = NSView()
    private let valueStack = NSStackView()
    private let prevButton = PointingHandButton()
    private let valueLabel = NSTextField(labelWithString: "")
    private let nextButton = PointingHandButton()
    private let lockPill = NSView()
    private let lockBadge = NSTextField(labelWithString: "env.txt")
    private let toggleSwitch = ToggleSwitchView()
    private let rangeBarTrack = NSView()
    private let rangeBarFill = NSView()
    private var rangeFillWidthConstraint: NSLayoutConstraint?
    private var heightConstraint: NSLayoutConstraint?
    private var trackWidthConstraint: NSLayoutConstraint?
    private var trackHeightConstraint: NSLayoutConstraint?
    private var dotWidthConstraint: NSLayoutConstraint?
    private var dotHeightConstraint: NSLayoutConstraint?
    private var dotLeadingConstraint: NSLayoutConstraint?
    private var titleLeadingConstraint: NSLayoutConstraint?
    private var titleValueTrailingConstraint: NSLayoutConstraint?
    private var titleToggleTrailingConstraint: NSLayoutConstraint?
    private var valueTrailingConstraint: NSLayoutConstraint?
    private var toggleTrailingConstraint: NSLayoutConstraint?
    private var lockBadgeInsets: [NSLayoutConstraint] = []
    private var lastRangeFraction: CGFloat = 0
    private var isModifiedFont = false

    var onHover: (() -> Bool)? {
        didSet { onHoverGate = onHover }
    }

    private var onStep: ((Int) -> Void)?

    init(title: String) {
        super.init(cornerRadius: 12, trackMouseMoved: true)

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
        prevButton.hoverTintColor = .white
        prevButton.target = self
        prevButton.action = #selector(handlePrev)

        nextButton.bezelStyle = .regularSquare
        nextButton.isBordered = false
        nextButton.title = ""
        nextButton.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: "Next")
        nextButton.symbolConfiguration = .init(pointSize: 13, weight: .semibold)
        nextButton.hoverTintColor = .white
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
        let lockTop = lockBadge.topAnchor.constraint(equalTo: lockPill.topAnchor, constant: 2)
        let lockBot = lockBadge.bottomAnchor.constraint(equalTo: lockPill.bottomAnchor, constant: -2)
        let lockLead = lockBadge.leadingAnchor.constraint(equalTo: lockPill.leadingAnchor, constant: 7)
        let lockTrail = lockBadge.trailingAnchor.constraint(equalTo: lockPill.trailingAnchor, constant: -7)
        lockBadgeInsets = [lockTop, lockBot, lockLead, lockTrail]
        NSLayoutConstraint.activate([lockTop, lockBot, lockLead, lockTrail])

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
        let trackW = rangeBarTrack.widthAnchor.constraint(equalToConstant: 84)
        let trackH = rangeBarTrack.heightAnchor.constraint(equalToConstant: 6)
        rangeFillWidthConstraint = fillWidth
        trackWidthConstraint = trackW
        trackHeightConstraint = trackH
        NSLayoutConstraint.activate([
            trackW,
            trackH,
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

        let hC = heightAnchor.constraint(equalToConstant: 52)
        let dotLead = modifiedDot.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12)
        let dotW = modifiedDot.widthAnchor.constraint(equalToConstant: 7)
        let dotH = modifiedDot.heightAnchor.constraint(equalToConstant: 7)
        let titleLead = titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24)
        let titleValTrail = titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: valueStack.leadingAnchor, constant: -12)
        let titleTogTrail = titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: toggleSwitch.leadingAnchor, constant: -12)
        let valTrail = valueStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16)
        let togTrail = toggleSwitch.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16)
        heightConstraint = hC
        dotLeadingConstraint = dotLead
        dotWidthConstraint = dotW
        dotHeightConstraint = dotH
        titleLeadingConstraint = titleLead
        titleValueTrailingConstraint = titleValTrail
        titleToggleTrailingConstraint = titleTogTrail
        valueTrailingConstraint = valTrail
        toggleTrailingConstraint = togTrail
        NSLayoutConstraint.activate([
            hC,

            dotLead,
            modifiedDot.centerYAnchor.constraint(equalTo: centerYAnchor),
            dotW,
            dotH,

            titleLead,
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleValTrail,
            titleTogTrail,

            valTrail,
            valueStack.centerYAnchor.constraint(equalTo: centerYAnchor),

            togTrail,
            toggleSwitch.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    override func updateScale(_ scale: CGFloat) {
        super.updateScale(scale)
        heightConstraint?.constant = round(52 * scale)
        dotLeadingConstraint?.constant = round(12 * scale)
        titleLeadingConstraint?.constant = round(24 * scale)
        titleValueTrailingConstraint?.constant = -round(12 * scale)
        titleToggleTrailingConstraint?.constant = -round(12 * scale)
        valueTrailingConstraint?.constant = -round(16 * scale)
        toggleTrailingConstraint?.constant = -round(16 * scale)
        if lockBadgeInsets.count == 4 {
            lockBadgeInsets[0].constant = round(2 * scale)
            lockBadgeInsets[1].constant = -round(2 * scale)
            lockBadgeInsets[2].constant = round(7 * scale)
            lockBadgeInsets[3].constant = -round(7 * scale)
        }
        titleLabel.font = .systemFont(ofSize: round(19 * scale), weight: .medium)
        valueLabel.font = .monospacedDigitSystemFont(
            ofSize: round(17 * scale), weight: isModifiedFont ? .semibold : .medium
        )
        lockBadge.font = .systemFont(ofSize: round(11 * scale), weight: .semibold)
        lockPill.layer?.cornerRadius = round(6 * scale)
        prevButton.symbolConfiguration = .init(pointSize: round(13 * scale), weight: .semibold)
        nextButton.symbolConfiguration = .init(pointSize: round(13 * scale), weight: .semibold)
        valueStack.spacing = round(8 * scale)
        let dotSize = round(7 * scale)
        dotWidthConstraint?.constant = dotSize
        dotHeightConstraint?.constant = dotSize
        modifiedDot.layer?.cornerRadius = dotSize / 2
        let trackW = round(84 * scale)
        let trackH = round(6 * scale)
        trackWidthConstraint?.constant = trackW
        trackHeightConstraint?.constant = trackH
        rangeBarTrack.layer?.cornerRadius = trackH / 2
        rangeBarFill.layer?.cornerRadius = trackH / 2
        rangeFillWidthConstraint?.constant = max(0, min(trackW, trackW * lastRangeFraction))
        toggleSwitch.updateScale(scale)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func clearHover() {
        clearHoverState()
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
        isModifiedFont = modified
        valueLabel.font = .monospacedDigitSystemFont(ofSize: round(17 * uiScale), weight: modified ? .semibold : .medium)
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
        isModifiedFont = modified
        lastRangeFraction = fraction
        valueLabel.font = .monospacedDigitSystemFont(ofSize: round(17 * uiScale), weight: modified ? .semibold : .medium)
        valueLabel.stringValue = text
        let trackW = round(84 * uiScale)
        rangeFillWidthConstraint?.constant = max(0, min(trackW, trackW * fraction))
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
        isModifiedFont = false
        valueLabel.font = .monospacedDigitSystemFont(ofSize: round(17 * uiScale), weight: .medium)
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
        isModifiedFont = accentValue
        valueLabel.font = .monospacedDigitSystemFont(
            ofSize: round(17 * uiScale), weight: accentValue ? .semibold : .medium
        )
        valueLabel.stringValue = valueText
        onStep = nil
    }

    func setSelected(_ selected: Bool) {
        setRowSelected(selected)
    }

    override func updateContentStyle() {
        let controlTint = NSColor(white: 1.0, alpha: isRowSelected ? 0.80 : 0.45)
        if isRowSelected {
            titleLabel.textColor = .white
            valueLabel.textColor = Theme.nxWhite
        } else {
            titleLabel.textColor = NSColor(white: 1.0, alpha: 0.82)
            valueLabel.textColor = NSColor(white: 1.0, alpha: 0.60)
        }
        prevButton.restTintColor = controlTint
        nextButton.restTintColor = controlTint
    }
}
