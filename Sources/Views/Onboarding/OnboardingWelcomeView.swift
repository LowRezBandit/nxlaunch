import AppKit

final class OnboardingWelcomeView: NSView {
    private let stack = NSStackView()
    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "Welcome to nxLaunch")
    private let subtitleLabel = NSTextField(
        wrappingLabelWithString:
        "Let's get your games library, player profile, and launcher preferences set up in a few quick steps."
    )
    private let roadmapRow = NSStackView()
    private let statusIcon = NSImageView()
    private let statusLabel = NSTextField(labelWithString: "")
    private var iconWidthConstraint: NSLayoutConstraint?
    private var iconHeightConstraint: NSLayoutConstraint?
    private var currentScale: CGFloat = 1.0

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false

        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])

        if let appIcon = NSApp.applicationIconImage {
            iconView.image = appIcon
            iconView.imageScaling = .scaleProportionallyUpOrDown
            iconView.translatesAutoresizingMaskIntoConstraints = false
            let wC = iconView.widthAnchor.constraint(equalToConstant: 88)
            let hC = iconView.heightAnchor.constraint(equalToConstant: 88)
            iconWidthConstraint = wC
            iconHeightConstraint = hC
            wC.isActive = true
            hC.isActive = true
            stack.addArrangedSubview(iconView)
            stack.setCustomSpacing(16, after: iconView)
        }

        titleLabel.font = .systemFont(ofSize: 28, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.alignment = .center

        subtitleLabel.font = .systemFont(ofSize: 16, weight: .regular)
        subtitleLabel.textColor = NSColor(white: 1.0, alpha: 0.65)
        subtitleLabel.isSelectable = false
        subtitleLabel.alignment = .center
        subtitleLabel.maximumNumberOfLines = 2
        subtitleLabel.preferredMaxLayoutWidth = 520

        stack.addArrangedSubview(titleLabel)
        stack.setCustomSpacing(6, after: titleLabel)
        stack.addArrangedSubview(subtitleLabel)
        stack.setCustomSpacing(20, after: subtitleLabel)

        populateRoadmapRow()
        stack.addArrangedSubview(roadmapRow)
        stack.setCustomSpacing(16, after: roadmapRow)

        statusIcon.contentTintColor = Theme.nxWhite
        statusIcon.symbolConfiguration = .init(pointSize: 16, weight: .medium)
        statusLabel.font = .systemFont(ofSize: 15, weight: .medium)
        statusLabel.textColor = Theme.nxWhite
        let statusPill = makePill(icon: statusIcon, label: statusLabel, vPad: 9)
        stack.addArrangedSubview(statusPill)
    }

    func updateScale(_ scale: CGFloat) {
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale

        iconWidthConstraint?.constant = round(88 * scale)
        iconHeightConstraint?.constant = round(88 * scale)
        if iconView.superview != nil {
            stack.setCustomSpacing(round(16 * scale), after: iconView)
        }
        titleLabel.font = .systemFont(ofSize: round(28 * scale), weight: .semibold)
        subtitleLabel.font = .systemFont(ofSize: round(16 * scale), weight: .regular)
        subtitleLabel.preferredMaxLayoutWidth = round(520 * scale)
        stack.setCustomSpacing(round(6 * scale), after: titleLabel)
        stack.setCustomSpacing(round(20 * scale), after: subtitleLabel)
        stack.setCustomSpacing(round(16 * scale), after: roadmapRow)
        statusIcon.symbolConfiguration = .init(pointSize: round(16 * scale), weight: .medium)
        statusLabel.font = .systemFont(ofSize: round(15 * scale), weight: .medium)
        populateRoadmapRow()
    }

    private func populateRoadmapRow() {
        let scale = currentScale
        for view in roadmapRow.arrangedSubviews {
            roadmapRow.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        let items: [(String, String)] = [
            ("folder.fill", "Library"),
            ("person.crop.circle.fill", "Profile"),
            ("slider.horizontal.3", "Experience"),
        ]
        roadmapRow.orientation = .horizontal
        roadmapRow.spacing = round(12 * scale)
        roadmapRow.alignment = .centerY
        roadmapRow.translatesAutoresizingMaskIntoConstraints = false

        for (index, item) in items.enumerated() {
            let chip = NSView()
            chip.wantsLayer = true
            chip.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.05).cgColor
            chip.layer?.borderColor = NSColor(white: 1.0, alpha: 0.10).cgColor
            chip.layer?.borderWidth = max(1, round(scale))
            chip.layer?.cornerRadius = round(10 * scale)
            chip.layer?.cornerCurve = .continuous
            chip.translatesAutoresizingMaskIntoConstraints = false

            let icon = NSImageView()
            icon.image = NSImage(systemSymbolName: item.0, accessibilityDescription: nil)
            icon.symbolConfiguration = .init(pointSize: round(13 * scale), weight: .medium)
            icon.contentTintColor = NSColor(white: 1.0, alpha: 0.78)

            let label = NSTextField(labelWithString: item.1)
            label.font = .systemFont(ofSize: round(14 * scale), weight: .medium)
            label.textColor = NSColor(white: 1.0, alpha: 0.85)

            let inner = NSStackView(views: [icon, label])
            inner.orientation = .horizontal
            inner.spacing = round(7 * scale)
            inner.alignment = .centerY
            inner.translatesAutoresizingMaskIntoConstraints = false
            chip.addSubview(inner)

            let hPad = round(12 * scale)
            let vPad = round(7 * scale)
            NSLayoutConstraint.activate([
                inner.leadingAnchor.constraint(equalTo: chip.leadingAnchor, constant: hPad),
                inner.trailingAnchor.constraint(equalTo: chip.trailingAnchor, constant: -hPad),
                inner.topAnchor.constraint(equalTo: chip.topAnchor, constant: vPad),
                inner.bottomAnchor.constraint(equalTo: chip.bottomAnchor, constant: -vPad),
            ])
            roadmapRow.addArrangedSubview(chip)

            if index < items.count - 1 {
                let arrow = NSImageView()
                arrow.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil)
                arrow.symbolConfiguration = .init(pointSize: round(10 * scale), weight: .semibold)
                arrow.contentTintColor = NSColor(white: 1.0, alpha: 0.30)
                roadmapRow.addArrangedSubview(arrow)
            }
        }
    }

    private func makePill(icon: NSImageView, label: NSTextField, vPad: CGFloat) -> NSView {
        let pill = NSView()
        pill.wantsLayer = true
        pill.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.06).cgColor
        pill.layer?.borderColor = NSColor(white: 1.0, alpha: 0.12).cgColor
        pill.layer?.borderWidth = 1
        pill.layer?.cornerRadius = 12
        pill.layer?.cornerCurve = .continuous
        pill.translatesAutoresizingMaskIntoConstraints = false

        let row = NSStackView(views: [icon, label])
        row.orientation = .horizontal
        row.spacing = 8
        row.alignment = .centerY
        row.translatesAutoresizingMaskIntoConstraints = false
        pill.addSubview(row)

        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -16),
            row.topAnchor.constraint(equalTo: pill.topAnchor, constant: vPad),
            row.bottomAnchor.constraint(equalTo: pill.bottomAnchor, constant: -vPad),
        ])
        return pill
    }

    func updateControllerStatus(_ connected: Bool) {
        if connected {
            statusIcon.image = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil)
            statusIcon.contentTintColor = NSColor.systemGreen
            statusLabel.stringValue = "Controller Ready"
        } else {
            statusIcon.image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: nil)
            statusIcon.contentTintColor = NSColor.systemGreen
            statusLabel.stringValue = "Keyboard & Mouse Ready"
        }
    }
}
