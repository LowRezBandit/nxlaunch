import AppKit
import QuartzCore

final class PickerTabButton: NSView, HoverResettable {
    var onClick: (() -> Void)?
    private let label = NSTextField(labelWithString: "")
    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false
    private var isSelected = false
    private var accentColor: NSColor = ProfileAccentColor.cyan.nsColor

    init(title: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1.5
        translatesAutoresizingMaskIntoConstraints = false
        setAccessibilityElement(true)
        setAccessibilityRole(.radioButton)
        setAccessibilityLabel(title)

        label.stringValue = title
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 32),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setSelected(_ selected: Bool, accent: NSColor) {
        isSelected = selected
        accentColor = accent
        applyVisualState()
    }

    private func applyVisualState() {
        layer?.backgroundColor = if isSelected {
            accentColor.withAlphaComponent(0.24).cgColor
        } else {
            NSColor(white: 1.0, alpha: isHovered ? 0.10 : 0.04).cgColor
        }
        layer?.borderColor = if isSelected {
            accentColor.withAlphaComponent(0.85).cgColor
        } else if isHovered {
            Theme.nxWhite.withAlphaComponent(0.28).cgColor
        } else {
            NSColor.clear.cgColor
        }
        label.textColor = (isSelected || isHovered) ? .white : Theme.mutedText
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

final class NameOptionTile: NSView, HoverResettable {
    var onClick: (() -> Void)?
    private let label = NSTextField(labelWithString: "")
    private let checkIcon = NSImageView()
    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false
    private var isFocused = false
    private var isSelected = false
    private var accentColor: NSColor = ProfileAccentColor.cyan.nsColor

    init(name: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1.5
        translatesAutoresizingMaskIntoConstraints = false
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(name)

        label.stringValue = name
        label.font = .systemFont(ofSize: 16, weight: .semibold)
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false

        checkIcon.image = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: "Current")
        checkIcon.symbolConfiguration = .init(pointSize: 14, weight: .semibold)
        checkIcon.translatesAutoresizingMaskIntoConstraints = false
        checkIcon.isHidden = true

        addSubview(label)
        addSubview(checkIcon)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 176),
            heightAnchor.constraint(equalToConstant: 46),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            label.trailingAnchor.constraint(lessThanOrEqualTo: checkIcon.leadingAnchor, constant: -6),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            checkIcon.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            checkIcon.centerYAnchor.constraint(equalTo: centerYAnchor),
            checkIcon.widthAnchor.constraint(equalToConstant: 16),
            checkIcon.heightAnchor.constraint(equalToConstant: 16),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setState(focused: Bool, selected: Bool, accent: NSColor) {
        isFocused = focused
        isSelected = selected
        accentColor = accent
        checkIcon.isHidden = !selected
        checkIcon.contentTintColor = accent
        applyVisualState()
    }

    private func applyVisualState() {
        let alpha: CGFloat = isFocused ? 0.16 : (isHovered ? 0.10 : (isSelected ? 0.08 : 0.04))
        layer?.backgroundColor = NSColor(white: 1.0, alpha: alpha).cgColor
        layer?.borderColor = if isFocused {
            accentColor.cgColor
        } else if isSelected {
            accentColor.withAlphaComponent(0.55).cgColor
        } else if isHovered {
            Theme.nxWhite.withAlphaComponent(0.30).cgColor
        } else {
            Theme.subtleBorder.cgColor
        }
        label.textColor = (isFocused || isHovered || isSelected) ? .white : Theme.nxWhite.withAlphaComponent(0.86)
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

final class AvatarOptionTile: NSView, HoverResettable {
    var onClick: (() -> Void)?
    private let avatar: ProfileAvatar
    private let imageView = NSImageView()
    private let nameLabel = NSTextField(labelWithString: "")
    private let checkIcon = NSImageView()
    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false
    private var isFocused = false
    private var isSelected = false
    private var accentColor: NSColor = ProfileAccentColor.cyan.nsColor

    init(avatar: ProfileAvatar) {
        self.avatar = avatar
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 16
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 2
        translatesAutoresizingMaskIntoConstraints = false
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(avatar.displayName)

        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.translatesAutoresizingMaskIntoConstraints = false

        nameLabel.stringValue = avatar.displayName
        nameLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        nameLabel.alignment = .center
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.translatesAutoresizingMaskIntoConstraints = false

        checkIcon.image = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: "Current")
        checkIcon.symbolConfiguration = .init(pointSize: 16, weight: .semibold)
        checkIcon.translatesAutoresizingMaskIntoConstraints = false
        checkIcon.isHidden = true

        let stack = NSStackView(views: [imageView, nameLabel])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        addSubview(checkIcon)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 132),
            heightAnchor.constraint(equalToConstant: 88),
            imageView.widthAnchor.constraint(equalToConstant: 44),
            imageView.heightAnchor.constraint(equalToConstant: 44),
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            nameLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 118),
            checkIcon.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            checkIcon.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            checkIcon.widthAnchor.constraint(equalToConstant: 16),
            checkIcon.heightAnchor.constraint(equalToConstant: 16),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func reloadImage() {
        if imageView.image == nil {
            imageView.image = NSImage(named: avatar.assetName)
        }
    }

    func releaseCachedImage() {
        imageView.image = nil
    }

    func setState(focused: Bool, selected: Bool, accent: NSColor) {
        isFocused = focused
        isSelected = selected
        accentColor = accent
        checkIcon.isHidden = !selected
        checkIcon.contentTintColor = accent
        applyVisualState()
    }

    private func applyVisualState() {
        let alpha: CGFloat = isFocused ? 0.16 : (isHovered ? 0.10 : (isSelected ? 0.08 : 0.04))
        layer?.backgroundColor = NSColor(white: 1.0, alpha: alpha).cgColor
        layer?.borderColor = if isFocused {
            accentColor.cgColor
        } else if isSelected {
            accentColor.withAlphaComponent(0.55).cgColor
        } else if isHovered {
            Theme.nxWhite.withAlphaComponent(0.30).cgColor
        } else {
            Theme.subtleBorder.cgColor
        }
        nameLabel.textColor = (isFocused || isHovered || isSelected) ? .white : Theme.nxWhite.withAlphaComponent(0.84)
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
