import AppKit

/// Hoverable shortcut chip button used in the folder picker header.
final class ShortcutChipButton: NSView, HoverResettable {
    private let label = NSTextField(labelWithString: "")
    private let iconView = NSImageView()
    private let row = NSStackView()
    private let onTap: () -> Void
    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false
    private var isFocused = false
    private var padConstraints: [NSLayoutConstraint] = []

    init(title: String, symbol: String, onTap: @escaping () -> Void) {
        self.onTap = onTap
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        translatesAutoresizingMaskIntoConstraints = false

        row.orientation = .horizontal
        row.spacing = 6
        row.alignment = .centerY
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        iconView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        iconView.symbolConfiguration = .init(pointSize: 12, weight: .medium)
        label.stringValue = title
        label.font = .systemFont(ofSize: 13, weight: .medium)

        row.addArrangedSubview(iconView)
        row.addArrangedSubview(label)

        let lead = row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10)
        let trail = row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10)
        let top = row.topAnchor.constraint(equalTo: topAnchor, constant: 5)
        let bot = row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5)
        padConstraints = [lead, trail, top, bot]
        NSLayoutConstraint.activate([lead, trail, top, bot])
        applyStyle()
    }

    func updateScale(_ scale: CGFloat) {
        layer?.cornerRadius = round(8 * scale)
        row.spacing = round(6 * scale)
        iconView.symbolConfiguration = .init(pointSize: round(12 * scale), weight: .medium)
        label.font = .systemFont(ofSize: round(13 * scale), weight: .medium)
        if padConstraints.count == 4 {
            let hPad = round(10 * scale)
            let vPad = round(5 * scale)
            padConstraints[0].constant = hPad
            padConstraints[1].constant = -hPad
            padConstraints[2].constant = vPad
            padConstraints[3].constant = -vPad
        }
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

    override func cursorUpdate(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        NSCursor.pointingHand.set()
    }

    override func mouseEntered(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        isHovered = true
        applyStyle()
    }

    override func mouseExited(with event: NSEvent) {
        clearHoverState()
    }

    func clearHoverState() {
        guard isHovered else { return }
        isHovered = false
        applyStyle()
    }

    override func mouseDown(with event: NSEvent) {
        SoundFX.play(.select)
        Haptics.play(.tick)
        onTap()
    }

    func setFocused(_ focused: Bool) {
        guard isFocused != focused else { return }
        isFocused = focused
        applyStyle()
    }

    private func applyStyle() {
        let highlighted = isHovered || isFocused
        layer?.borderWidth = isFocused ? 2 : 1
        layer?.backgroundColor = NSColor(white: 1.0, alpha: isFocused ? 0.18 : (isHovered ? 0.14 : 0.06)).cgColor
        layer?.borderColor = NSColor(white: 1.0, alpha: isFocused ? 0.85 : (isHovered ? 0.30 : 0.12)).cgColor
        iconView.contentTintColor = highlighted ? .white : NSColor(white: 1.0, alpha: 0.72)
        label.textColor = highlighted ? .white : NSColor(white: 1.0, alpha: 0.80)
    }
}

/// Interactive row view representing a folder, shortcut, or action inside `FolderPickerView`.
final class FolderPickerRowView: ModalRowView {
    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private var heightConstraint: NSLayoutConstraint?
    private var iconWidthConstraint: NSLayoutConstraint?
    private var subtitleMaxWidthConstraint: NSLayoutConstraint?
    private var iconLeadingConstraint: NSLayoutConstraint?
    private var titleLeadingConstraint: NSLayoutConstraint?
    private var titleTrailingConstraint: NSLayoutConstraint?
    private var subtitleTrailingConstraint: NSLayoutConstraint?

    var onSelect: (() -> Void)? {
        didSet {
            onHoverGate = onSelect.map { handler in
                {
                    handler()
                    return true
                }
            }
        }
    }

    init(title: String, subtitle: String?, symbol: String, isPrimary: Bool) {
        super.init(cornerRadius: 10, isPrimary: isPrimary)

        iconView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        iconView.symbolConfiguration = .init(pointSize: 15, weight: .medium)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconView)

        titleLabel.stringValue = title
        titleLabel.font = .systemFont(ofSize: 16, weight: isPrimary ? .semibold : .medium)
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)

        subtitleLabel.stringValue = subtitle ?? ""
        subtitleLabel.font = .systemFont(ofSize: 13, weight: .medium)
        subtitleLabel.alignment = .right
        subtitleLabel.lineBreakMode = .byTruncatingMiddle
        subtitleLabel.isHidden = (subtitle == nil)
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(subtitleLabel)

        let hC = heightAnchor.constraint(equalToConstant: 42)
        let iconLead = iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14)
        let iconW = iconView.widthAnchor.constraint(equalToConstant: 20)
        let titleLead = titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10)
        let titleTrail = titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: subtitleLabel.leadingAnchor, constant: -10)
        let subTrail = subtitleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14)
        let subMaxW = subtitleLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 220)
        heightConstraint = hC
        iconLeadingConstraint = iconLead
        iconWidthConstraint = iconW
        titleLeadingConstraint = titleLead
        titleTrailingConstraint = titleTrail
        subtitleTrailingConstraint = subTrail
        subtitleMaxWidthConstraint = subMaxW
        NSLayoutConstraint.activate([
            hC,
            iconLead,
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconW,

            titleLead,
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleTrail,

            subTrail,
            subtitleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            subMaxW,
        ])
        applyRowChrome()
    }

    override func updateScale(_ scale: CGFloat) {
        super.updateScale(scale)
        heightConstraint?.constant = round(42 * scale)
        iconLeadingConstraint?.constant = round(14 * scale)
        iconWidthConstraint?.constant = round(20 * scale)
        titleLeadingConstraint?.constant = round(10 * scale)
        titleTrailingConstraint?.constant = -round(10 * scale)
        subtitleTrailingConstraint?.constant = -round(14 * scale)
        subtitleMaxWidthConstraint?.constant = round(220 * scale)
        iconView.symbolConfiguration = .init(pointSize: round(15 * scale), weight: .medium)
        titleLabel.font = .systemFont(ofSize: round(16 * scale), weight: isPrimaryStyle ? .semibold : .medium)
        subtitleLabel.font = .systemFont(ofSize: round(13 * scale), weight: .medium)
    }

    func setSelected(_ selected: Bool) {
        setRowSelected(selected)
    }

    override func updateContentStyle() {
        if isPrimaryStyle {
            iconView.contentTintColor = .white
            titleLabel.textColor = .white
            subtitleLabel.textColor = NSColor(white: 1.0, alpha: 0.75)
            return
        }
        if isRowSelected {
            iconView.contentTintColor = .white
            titleLabel.textColor = .white
            subtitleLabel.textColor = NSColor(white: 1.0, alpha: 0.72)
        } else {
            iconView.contentTintColor = NSColor(white: 1.0, alpha: 0.68)
            titleLabel.textColor = NSColor(white: 1.0, alpha: 0.82)
            subtitleLabel.textColor = NSColor(white: 1.0, alpha: 0.50)
        }
    }
}
