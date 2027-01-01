import AppKit
import QuartzCore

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
        layer?.cornerCurve = .circular
        layer?.borderWidth = 2
        translatesAutoresizingMaskIntoConstraints = false
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(name)

        label.stringValue = name
        label.font = .systemFont(ofSize: 19, weight: .semibold)
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false

        checkIcon.image = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: "Current")
        checkIcon.symbolConfiguration = .init(pointSize: 15, weight: .semibold)
        checkIcon.translatesAutoresizingMaskIntoConstraints = false
        checkIcon.isHidden = true

        addSubview(label)
        addSubview(checkIcon)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 176),
            heightAnchor.constraint(equalToConstant: 50),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            label.trailingAnchor.constraint(lessThanOrEqualTo: checkIcon.leadingAnchor, constant: -6),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            checkIcon.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            checkIcon.centerYAnchor.constraint(equalTo: centerYAnchor),
            checkIcon.widthAnchor.constraint(equalToConstant: 17),
            checkIcon.heightAnchor.constraint(equalToConstant: 17),
        ])
    }

    func updateScale(_ scale: CGFloat) {
        layer?.cornerRadius = round(12 * scale)
        layer?.borderWidth = max(1.5, round(2 * scale))
        label.font = .systemFont(ofSize: round(19 * scale), weight: .semibold)
        checkIcon.symbolConfiguration = .init(pointSize: round(15 * scale), weight: .semibold)
        for constraint in constraints {
            if constraint.firstItem === self, constraint.secondItem == nil {
                if constraint.firstAttribute == .width {
                    constraint.constant = round(176 * scale)
                } else if constraint.firstAttribute == .height {
                    constraint.constant = round(50 * scale)
                }
            } else if constraint.firstItem === label, constraint.firstAttribute == .leading {
                constraint.constant = round(14 * scale)
            } else if constraint.firstItem === label, constraint.firstAttribute == .trailing {
                constraint.constant = -round(6 * scale)
            } else if constraint.firstItem === checkIcon, constraint.firstAttribute == .trailing {
                constraint.constant = -round(12 * scale)
            }
        }
        let checkSize = round(17 * scale)
        for constraint in checkIcon.constraints where constraint.secondItem == nil {
            if constraint.firstAttribute == .width || constraint.firstAttribute == .height {
                constraint.constant = checkSize
            }
        }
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
        let borderColor: CGColor = if isFocused {
            accentColor.cgColor
        } else if isSelected {
            accentColor.withAlphaComponent(0.55).cgColor
        } else if isHovered {
            Theme.nxWhite.withAlphaComponent(0.30).cgColor
        } else {
            Theme.subtleBorder.cgColor
        }
        layer?.transitionAppearance(
            backgroundColor: NSColor(white: 1.0, alpha: alpha).cgColor,
            borderColor: borderColor,
            duration: 0.10,
            animated: window != nil
        )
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
        layer?.cornerCurve = .circular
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

    func updateScale(_ scale: CGFloat) {
        layer?.cornerRadius = round(16 * scale)
        layer?.borderWidth = max(1.5, round(2 * scale))
        nameLabel.font = .systemFont(ofSize: round(13 * scale), weight: .semibold)
        checkIcon.symbolConfiguration = .init(pointSize: round(16 * scale), weight: .semibold)
        for constraint in constraints {
            if constraint.firstItem === self, constraint.secondItem == nil {
                if constraint.firstAttribute == .width {
                    constraint.constant = round(132 * scale)
                } else if constraint.firstAttribute == .height {
                    constraint.constant = round(88 * scale)
                }
            } else if constraint.firstItem === checkIcon, constraint.firstAttribute == .top {
                constraint.constant = round(6 * scale)
            } else if constraint.firstItem === checkIcon, constraint.firstAttribute == .trailing {
                constraint.constant = -round(6 * scale)
            }
        }
        let checkSize = round(16 * scale)
        for constraint in checkIcon.constraints where constraint.secondItem == nil {
            if constraint.firstAttribute == .width || constraint.firstAttribute == .height {
                constraint.constant = checkSize
            }
        }
        let imgSize = round(44 * scale)
        for constraint in imageView.constraints where constraint.secondItem == nil {
            if constraint.firstAttribute == .width || constraint.firstAttribute == .height {
                constraint.constant = imgSize
            }
        }
        if let nameMaxW = nameLabel.constraints.first(where: { $0.firstAttribute == .width && $0.secondItem == nil }) {
            nameMaxW.constant = round(118 * scale)
        }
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
        let borderColor: CGColor = if isFocused {
            accentColor.cgColor
        } else if isSelected {
            accentColor.withAlphaComponent(0.55).cgColor
        } else if isHovered {
            Theme.nxWhite.withAlphaComponent(0.30).cgColor
        } else {
            Theme.subtleBorder.cgColor
        }
        layer?.transitionAppearance(
            backgroundColor: NSColor(white: 1.0, alpha: alpha).cgColor,
            borderColor: borderColor,
            duration: 0.10,
            animated: window != nil
        )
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
