import AppKit

final class SettingsRowView: ModalRowView {
    private let titleLabel = NSTextField(labelWithString: "")
    private let valueStack = NSStackView()
    private let prevButton = PointingHandButton()
    private let valueLabel = NSTextField(labelWithString: "")
    private let nextButton = PointingHandButton()
    private let browseButton = PointingHandButton()
    private let chevronView = NSImageView()
    private let toggleSwitch = ToggleSwitchView()
    private let backgroundPicker = BackgroundPickerView()

    var onSelect: (() -> Bool)? {
        didSet { onHoverGate = onSelect }
    }

    private var onStep: ((Int) -> Void)?
    private var onBrowse: (() -> Void)?
    private var heightConstraint: NSLayoutConstraint?
    private var titleLeadingConstraint: NSLayoutConstraint?
    private var valueLeadingConstraint: NSLayoutConstraint?
    private var valueTrailingConstraint: NSLayoutConstraint?
    private var valueMaxWidthConstraint: NSLayoutConstraint?
    private var pickerTrailingConstraint: NSLayoutConstraint?
    private var toggleTrailingConstraint: NSLayoutConstraint?

    init(title: String) {
        super.init(cornerRadius: 12)

        titleLabel.stringValue = title
        titleLabel.font = .systemFont(ofSize: 20, weight: .medium)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        prevButton.bezelStyle = .regularSquare
        prevButton.isBordered = false
        prevButton.title = ""
        prevButton.image = NSImage(systemSymbolName: "chevron.left", accessibilityDescription: "Previous")
        prevButton.symbolConfiguration = .init(pointSize: 14, weight: .semibold)
        prevButton.hoverTintColor = .white
        prevButton.target = self
        prevButton.action = #selector(handlePrev)

        nextButton.bezelStyle = .regularSquare
        nextButton.isBordered = false
        nextButton.title = ""
        nextButton.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: "Next")
        nextButton.symbolConfiguration = .init(pointSize: 14, weight: .semibold)
        nextButton.hoverTintColor = .white
        nextButton.target = self
        nextButton.action = #selector(handleNext)

        browseButton.bezelStyle = .regularSquare
        browseButton.isBordered = false
        browseButton.title = ""
        browseButton.image = NSImage(systemSymbolName: "folder", accessibilityDescription: "Choose Custom Folder")
        browseButton.symbolConfiguration = .init(pointSize: 14, weight: .medium)
        browseButton.hoverTintColor = .white
        browseButton.target = self
        browseButton.action = #selector(handleBrowse)
        browseButton.isHidden = true

        chevronView.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil)
        chevronView.symbolConfiguration = .init(pointSize: 13, weight: .semibold)
        chevronView.isHidden = true

        valueLabel.font = .systemFont(ofSize: 18, weight: .medium)
        valueLabel.alignment = .right
        valueLabel.lineBreakMode = .byTruncatingMiddle
        valueLabel.translatesAutoresizingMaskIntoConstraints = false

        valueStack.orientation = .horizontal
        valueStack.spacing = 6
        valueStack.alignment = .centerY
        valueStack.translatesAutoresizingMaskIntoConstraints = false
        valueStack.addArrangedSubview(prevButton)
        valueStack.addArrangedSubview(valueLabel)
        valueStack.addArrangedSubview(nextButton)
        valueStack.addArrangedSubview(browseButton)
        valueStack.addArrangedSubview(chevronView)

        toggleSwitch.isHidden = true
        toggleSwitch.onToggle = { [weak self] in
            self?.onActivate?()
        }
        backgroundPicker.isHidden = true

        addSubview(titleLabel)
        addSubview(valueStack)
        addSubview(toggleSwitch)
        addSubview(backgroundPicker)

        let hC = heightAnchor.constraint(equalToConstant: 50)
        let titleLead = titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18)
        let valLead = valueStack.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 16)
        let valTrail = valueStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18)
        let valMaxW = valueLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 360)
        let pickTrail = backgroundPicker.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18)
        let togTrail = toggleSwitch.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18)
        heightConstraint = hC
        titleLeadingConstraint = titleLead
        valueLeadingConstraint = valLead
        valueTrailingConstraint = valTrail
        valueMaxWidthConstraint = valMaxW
        pickerTrailingConstraint = pickTrail
        toggleTrailingConstraint = togTrail

        NSLayoutConstraint.activate([
            hC,

            titleLead,
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),

            valLead,
            valTrail,
            valueStack.centerYAnchor.constraint(equalTo: centerYAnchor),
            valMaxW,

            pickTrail,
            backgroundPicker.centerYAnchor.constraint(equalTo: centerYAnchor),

            togTrail,
            toggleSwitch.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    override func updateScale(_ scale: CGFloat) {
        super.updateScale(scale)
        heightConstraint?.constant = round(50 * scale)
        titleLabel.font = .systemFont(ofSize: round(20 * scale), weight: .medium)
        valueLabel.font = .systemFont(ofSize: round(18 * scale), weight: .medium)
        valueStack.spacing = round(6 * scale)
        prevButton.symbolConfiguration = .init(pointSize: round(14 * scale), weight: .semibold)
        nextButton.symbolConfiguration = .init(pointSize: round(14 * scale), weight: .semibold)
        browseButton.symbolConfiguration = .init(pointSize: round(14 * scale), weight: .medium)
        chevronView.symbolConfiguration = .init(pointSize: round(13 * scale), weight: .semibold)
        titleLeadingConstraint?.constant = round(18 * scale)
        valueLeadingConstraint?.constant = round(16 * scale)
        valueTrailingConstraint?.constant = -round(18 * scale)
        valueMaxWidthConstraint?.constant = round(360 * scale)
        pickerTrailingConstraint?.constant = -round(18 * scale)
        toggleTrailingConstraint?.constant = -round(18 * scale)
        toggleSwitch.updateScale(scale)
        backgroundPicker.updateScale(scale)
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

    @objc private func handleBrowse() {
        onBrowse?()
    }

    func configure(
        text: String,
        steppable: Bool = false,
        showChevron: Bool = false,
        selected: Bool,
        onStep: ((Int) -> Void)? = nil,
        onBrowse: (() -> Void)? = nil
    ) {
        toggleSwitch.isHidden = true
        backgroundPicker.isHidden = true
        valueStack.isHidden = false
        prevButton.isHidden = !steppable
        nextButton.isHidden = !steppable
        browseButton.isHidden = (onBrowse == nil)
        chevronView.isHidden = !showChevron
        self.onStep = onStep
        self.onBrowse = onBrowse
        valueLabel.stringValue = text
        applySelectionStyle(selected)
    }

    func configure(isOn: Bool, selected: Bool, animated: Bool) {
        valueStack.isHidden = true
        backgroundPicker.isHidden = true
        toggleSwitch.isHidden = false
        toggleSwitch.setOn(isOn, animated: animated)
        applySelectionStyle(selected)
    }

    func configure(
        backgroundStyle: LauncherBackgroundStyle,
        selected: Bool,
        onSelect: @escaping (LauncherBackgroundStyle) -> Void
    ) {
        valueStack.isHidden = true
        toggleSwitch.isHidden = true
        backgroundPicker.isHidden = false
        backgroundPicker.onSelect = onSelect
        backgroundPicker.setSelected(backgroundStyle, rowSelected: selected)
        applySelectionStyle(selected)
    }

    /// Dims the row and blocks pointer activation for unavailable settings without changing its size.
    func setEnabled(_ enabled: Bool) {
        setRowEnabled(enabled)
    }

    private func applySelectionStyle(_ selected: Bool) {
        setRowSelected(selected)
    }

    override func updateContentStyle() {
        let controlTint = NSColor(white: 1.0, alpha: isRowSelected ? 0.75 : 0.45)
        if isRowSelected {
            titleLabel.textColor = .white
            valueLabel.textColor = Theme.nxWhite.withAlphaComponent(0.95)
            chevronView.contentTintColor = NSColor(white: 1.0, alpha: 0.80)
        } else {
            titleLabel.textColor = NSColor(white: 1.0, alpha: 0.78)
            valueLabel.textColor = NSColor(white: 1.0, alpha: 0.60)
            chevronView.contentTintColor = NSColor(white: 1.0, alpha: 0.45)
        }
        prevButton.restTintColor = controlTint
        nextButton.restTintColor = controlTint
        browseButton.restTintColor = controlTint
    }
}
