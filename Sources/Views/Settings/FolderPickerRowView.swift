import AppKit

/// Hoverable shortcut chip button used in the folder picker header.
final class ShortcutChipButton: NSView, HoverResettable {
    private let label = NSTextField(labelWithString: "")
    private let iconView = NSImageView()
    private let onTap: () -> Void
    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false
    private var isFocused = false

    init(title: String, symbol: String, onTap: @escaping () -> Void) {
        self.onTap = onTap
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        translatesAutoresizingMaskIntoConstraints = false

        let row = NSStackView()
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

        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            row.topAnchor.constraint(equalTo: topAnchor, constant: 5),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5),
        ])
        applyStyle()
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
final class FolderPickerRowView: NSView, HoverResettable {
    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let isPrimary: Bool
    private var isHovered = false
    private var isFocused = false
    private var isRowSelected = false
    private var trackingAreaRef: NSTrackingArea?

    var onSelect: (() -> Void)?
    var onActivate: (() -> Void)?

    init(title: String, subtitle: String?, symbol: String, isPrimary: Bool) {
        self.isPrimary = isPrimary
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.cornerCurve = .circular
        layer?.borderWidth = 2
        translatesAutoresizingMaskIntoConstraints = false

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

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 42),
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 20),

            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: subtitleLabel.leadingAnchor, constant: -10),

            subtitleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            subtitleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            subtitleLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 220),
        ])
        applyStyle()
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
        guard CursorActivity.canHover(self, with: event) else { return }
        isHovered = true
        applyStyle()
        onSelect?()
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
        onActivate?()
    }

    func setSelected(_ selected: Bool) {
        isRowSelected = selected
        applyStyle()
    }

    private func applyStyle() {
        if isPrimary {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: isRowSelected ? 0.22 : (isHovered ? 0.14 : 0.09)).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: isRowSelected ? 0.85 : 0.25).cgColor
            iconView.contentTintColor = .white
            titleLabel.textColor = .white
            subtitleLabel.textColor = NSColor(white: 1.0, alpha: 0.75)
            return
        }
        if isRowSelected {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.11).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.65).cgColor
            iconView.contentTintColor = .white
            titleLabel.textColor = .white
            subtitleLabel.textColor = NSColor(white: 1.0, alpha: 0.72)
        } else {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: isHovered ? 0.06 : 0.03).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.07).cgColor
            iconView.contentTintColor = NSColor(white: 1.0, alpha: 0.68)
            titleLabel.textColor = NSColor(white: 1.0, alpha: 0.82)
            subtitleLabel.textColor = NSColor(white: 1.0, alpha: 0.50)
        }
    }
}
