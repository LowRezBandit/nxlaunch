import AppKit

final class OnboardingRowView: ModalRowView {
    private let titleLabel = NSTextField(labelWithString: "")
    private let badgeLabel = NSTextField(labelWithString: "")
    private let checkIcon = NSImageView()
    private let toggleSwitch = ToggleSwitchView()
    private let badgeHighlighted: Bool
    private var heightConstraint: NSLayoutConstraint?
    private var titleLeadingConstraint: NSLayoutConstraint?
    private var titleTrailingConstraint: NSLayoutConstraint?
    private var trailingControlConstraint: NSLayoutConstraint?
    private var badgeMinWidthConstraint: NSLayoutConstraint?
    private var checkTrailingConstraint: NSLayoutConstraint?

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

        let heightC = heightAnchor.constraint(equalToConstant: 50)
        heightConstraint = heightC
        var constraints: [NSLayoutConstraint] = [
            heightC,
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
        ]

        if isPrimary {
            constraints.append(titleLabel.centerXAnchor.constraint(equalTo: centerXAnchor))
        } else if toggleState != nil {
            let lead = titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18)
            let togTrail = toggleSwitch.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18)
            let titleTrail = titleLabel.trailingAnchor.constraint(
                lessThanOrEqualTo: toggleSwitch.leadingAnchor, constant: -12
            )
            titleLeadingConstraint = lead
            trailingControlConstraint = togTrail
            titleTrailingConstraint = titleTrail
            constraints.append(contentsOf: [
                lead,
                togTrail,
                toggleSwitch.centerYAnchor.constraint(equalTo: centerYAnchor),
                titleTrail,
            ])
        } else {
            let lead = titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18)
            let badgeTrail = badgeLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -18)
            let badgeMinW = badgeLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 108)
            let checkTrail = checkIcon.trailingAnchor.constraint(equalTo: badgeLabel.leadingAnchor, constant: -8)
            let titleTrail = titleLabel.trailingAnchor.constraint(
                lessThanOrEqualTo: checkIcon.leadingAnchor, constant: -10
            )
            titleLeadingConstraint = lead
            trailingControlConstraint = badgeTrail
            badgeMinWidthConstraint = badgeMinW
            checkTrailingConstraint = checkTrail
            titleTrailingConstraint = titleTrail
            constraints.append(contentsOf: [
                lead,
                badgeTrail,
                badgeLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
                badgeMinW,
                checkTrail,
                checkIcon.centerYAnchor.constraint(equalTo: centerYAnchor),
                titleTrail,
            ])
        }

        NSLayoutConstraint.activate(constraints)
        applyRowChrome()
    }

    override func updateScale(_ scale: CGFloat) {
        super.updateScale(scale)
        heightConstraint?.constant = round(50 * scale)
        titleLeadingConstraint?.constant = round(18 * scale)
        trailingControlConstraint?.constant = -round(18 * scale)
        badgeMinWidthConstraint?.constant = round(108 * scale)
        checkTrailingConstraint?.constant = -round(8 * scale)
        titleTrailingConstraint?.constant = -round((toggleSwitch.isHidden ? 10 : 12) * scale)
        titleLabel.font = .systemFont(
            ofSize: round((isPrimaryStyle ? 19 : 20) * scale),
            weight: isPrimaryStyle ? .semibold : .medium
        )
        badgeLabel.font = .systemFont(ofSize: round(14 * scale), weight: .semibold)
        checkIcon.symbolConfiguration = .init(pointSize: round(16 * scale), weight: .semibold)
        toggleSwitch.updateScale(scale)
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
