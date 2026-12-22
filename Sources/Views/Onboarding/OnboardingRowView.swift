import AppKit

final class OnboardingRowView: ModalRowView {
    private let titleLabel = NSTextField(labelWithString: "")
    private let badgeLabel = NSTextField(labelWithString: "")
    private let checkIcon = NSImageView()
    private let toggleSwitch = ToggleSwitchView()
    private let badgeHighlighted: Bool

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

    init(
        title: String,
        badge: String?,
        badgeHighlighted: Bool,
        checkmark: Bool,
        toggleState: Bool? = nil,
        isPrimary: Bool
    ) {
        self.badgeHighlighted = badgeHighlighted
        super.init(cornerRadius: 12, isPrimary: isPrimary)

        titleLabel.stringValue = title
        titleLabel.font = .systemFont(
            ofSize: isPrimary ? 19 : 20, weight: isPrimary ? .semibold : .medium
        )
        titleLabel.alignment = isPrimary ? .center : .left
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)

        checkIcon.image = NSImage(
            systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil
        )
        checkIcon.symbolConfiguration = .init(pointSize: 16, weight: .semibold)
        checkIcon.contentTintColor = NSColor.systemGreen
        checkIcon.isHidden = !checkmark
        checkIcon.translatesAutoresizingMaskIntoConstraints = false
        addSubview(checkIcon)

        badgeLabel.stringValue = badge ?? ""
        badgeLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        badgeLabel.alignment = .right
        badgeLabel.isHidden = (badge == nil || toggleState != nil)
        badgeLabel.setContentHuggingPriority(.required, for: .horizontal)
        badgeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        badgeLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(badgeLabel)

        toggleSwitch.isHidden = (toggleState == nil)
        if let toggleState {
            toggleSwitch.setOn(toggleState, animated: false)
            toggleSwitch.onToggle = { [weak self] in
                self?.onActivate?()
            }
        }
        addSubview(toggleSwitch)

        var constraints: [NSLayoutConstraint] = [
            heightAnchor.constraint(equalToConstant: 50),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
        ]

        if isPrimary {
            constraints.append(titleLabel.centerXAnchor.constraint(equalTo: centerXAnchor))
        } else if toggleState != nil {
            constraints.append(contentsOf: [
                titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
                toggleSwitch.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
                toggleSwitch.centerYAnchor.constraint(equalTo: centerYAnchor),
                titleLabel.trailingAnchor.constraint(
                    lessThanOrEqualTo: toggleSwitch.leadingAnchor, constant: -12
                ),
            ])
        } else {
            constraints.append(contentsOf: [
                titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
                badgeLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18),
                badgeLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
                badgeLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 108),
                checkIcon.trailingAnchor.constraint(equalTo: badgeLabel.leadingAnchor, constant: -8),
                checkIcon.centerYAnchor.constraint(equalTo: centerYAnchor),
                titleLabel.trailingAnchor.constraint(
                    lessThanOrEqualTo: checkIcon.leadingAnchor, constant: -10
                ),
            ])
        }

        NSLayoutConstraint.activate(constraints)
        applyRowChrome()
    }

    func setSelected(_ selected: Bool) {
        setRowSelected(selected)
    }

    override func updateContentStyle() {
        if isPrimaryStyle {
            titleLabel.textColor = .white
            return
        }
        if isRowSelected {
            titleLabel.textColor = .white
            badgeLabel.textColor = badgeHighlighted ? Theme.nxWhite : NSColor(white: 1.0, alpha: 0.75)
        } else {
            titleLabel.textColor = NSColor(white: 1.0, alpha: 0.80)
            badgeLabel.textColor = badgeHighlighted
                ? NSColor(white: 1.0, alpha: 0.75)
                : NSColor(white: 1.0, alpha: 0.45)
        }
    }
}
