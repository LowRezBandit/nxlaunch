import AppKit

final class SettingsRowView: NSView, HoverResettable {
    private let titleLabel = NSTextField(labelWithString: "")
    private let valueStack = NSStackView()
    private let prevButton = NSButton()
    private let valueLabel = NSTextField(labelWithString: "")
    private let nextButton = NSButton()
    private let browseButton = NSButton()
    private let toggleSwitch = ToggleSwitchView()
    private let backgroundPicker = BackgroundPickerView()
    private var isHovered = false
    private var isRowSelected = false
    private var isRowEnabled = true
    private var trackingAreaRef: NSTrackingArea?

    var onSelect: (() -> Bool)?
    var onActivate: (() -> Void)?
    private var onStep: ((Int) -> Void)?
    private var onBrowse: (() -> Void)?

    init(title: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1.5
        translatesAutoresizingMaskIntoConstraints = false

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

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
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
        guard CursorActivity.canHover(self, with: event), onSelect?() == true else { return }
        isHovered = true
        applySelectionStyle(isRowSelected)
    }

    func clearHoverState() {
        clearHover()
    }

    func clearHover() {
        guard isHovered else { return }
        isHovered = false
        applySelectionStyle(isRowSelected)
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        applySelectionStyle(isRowSelected)
    }

    override func mouseDown(with event: NSEvent) {
        guard isRowEnabled else { return }
        onActivate?()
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
        isRowEnabled = enabled
        alphaValue = enabled ? 1.0 : 0.45
    }

    private func applySelectionStyle(_ selected: Bool) {
        isRowSelected = selected
        if selected {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.10).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.65).cgColor
            titleLabel.textColor = .white
            valueLabel.textColor = Theme.nxWhite.withAlphaComponent(0.95)
            prevButton.contentTintColor = NSColor(white: 1.0, alpha: 0.75)
            nextButton.contentTintColor = NSColor(white: 1.0, alpha: 0.75)
            browseButton.contentTintColor = NSColor(white: 1.0, alpha: 0.75)
        } else {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: isHovered ? 0.06 : 0.03).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.07).cgColor
            titleLabel.textColor = NSColor(white: 1.0, alpha: 0.78)
            valueLabel.textColor = NSColor(white: 1.0, alpha: 0.60)
            prevButton.contentTintColor = NSColor(white: 1.0, alpha: 0.45)
            nextButton.contentTintColor = NSColor(white: 1.0, alpha: 0.45)
            browseButton.contentTintColor = NSColor(white: 1.0, alpha: 0.45)
        }
    }
}
