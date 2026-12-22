import AppKit

final class SettingsRowView: ModalRowView {
    private let titleLabel = NSTextField(labelWithString: "")
    private let valueStack = NSStackView()
    private let prevButton = NSButton()
    private let valueLabel = NSTextField(labelWithString: "")
    private let nextButton = NSButton()
    private let browseButton = NSButton()
    private let chevronView = NSImageView()
    private let toggleSwitch = ToggleSwitchView()
    private let backgroundPicker = BackgroundPickerView()

    var onSelect: (() -> Bool)? {
        didSet { onHoverGate = onSelect }
    }

    private var onStep: ((Int) -> Void)?
    private var onBrowse: (() -> Void)?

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
        prevButton.target = self
        prevButton.action = #selector(handlePrev)

        nextButton.bezelStyle = .regularSquare
        nextButton.isBordered = false
        nextButton.title = ""
        nextButton.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: "Next")
        nextButton.symbolConfiguration = .init(pointSize: 14, weight: .semibold)
        nextButton.target = self
        nextButton.action = #selector(handleNext)

        browseButton.bezelStyle = .regularSquare
        browseButton.isBordered = false
        browseButton.title = ""
        browseButton.image = NSImage(systemSymbolName: "folder", accessibilityDescription: "Choose Custom Folder")
        browseButton.symbolConfiguration = .init(pointSize: 14, weight: .medium)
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

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 50),

            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),

            valueStack.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 16),
            valueStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            valueStack.centerYAnchor.constraint(equalTo: centerYAnchor),
            valueLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 360),

            backgroundPicker.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            backgroundPicker.centerYAnchor.constraint(equalTo: centerYAnchor),

            toggleSwitch.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
            toggleSwitch.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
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
        if isRowSelected {
            titleLabel.textColor = .white
            valueLabel.textColor = Theme.nxWhite.withAlphaComponent(0.95)
            prevButton.contentTintColor = NSColor(white: 1.0, alpha: 0.75)
            nextButton.contentTintColor = NSColor(white: 1.0, alpha: 0.75)
            browseButton.contentTintColor = NSColor(white: 1.0, alpha: 0.75)
            chevronView.contentTintColor = NSColor(white: 1.0, alpha: 0.80)
        } else {
            titleLabel.textColor = NSColor(white: 1.0, alpha: 0.78)
            valueLabel.textColor = NSColor(white: 1.0, alpha: 0.60)
            prevButton.contentTintColor = NSColor(white: 1.0, alpha: 0.45)
            nextButton.contentTintColor = NSColor(white: 1.0, alpha: 0.45)
            browseButton.contentTintColor = NSColor(white: 1.0, alpha: 0.45)
            chevronView.contentTintColor = NSColor(white: 1.0, alpha: 0.45)
        }
    }
}
