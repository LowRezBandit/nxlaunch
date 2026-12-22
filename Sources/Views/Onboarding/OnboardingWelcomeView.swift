import AppKit

final class OnboardingWelcomeView: NSView {
    private let stack = NSStackView()
    private let statusIcon = NSImageView()
    private let statusLabel = NSTextField(labelWithString: "")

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
            let iconView = NSImageView(image: appIcon)
            iconView.imageScaling = .scaleProportionallyUpOrDown
            iconView.translatesAutoresizingMaskIntoConstraints = false
            iconView.widthAnchor.constraint(equalToConstant: 88).isActive = true
            iconView.heightAnchor.constraint(equalToConstant: 88).isActive = true
            stack.addArrangedSubview(iconView)
            stack.setCustomSpacing(16, after: iconView)
        }

        let title = NSTextField(labelWithString: "Welcome to nxLaunch")
        title.font = .systemFont(ofSize: 28, weight: .semibold)
        title.textColor = .white
        title.alignment = .center

        let subtitleText =
            "Let's get your games library, player profile, and launcher preferences set up in a few quick steps."
        let subtitle = NSTextField(wrappingLabelWithString: subtitleText)
        subtitle.font = .systemFont(ofSize: 16, weight: .regular)
        subtitle.textColor = NSColor(white: 1.0, alpha: 0.65)
        subtitle.isSelectable = false
        subtitle.alignment = .center
        subtitle.maximumNumberOfLines = 2
        subtitle.preferredMaxLayoutWidth = 520

        stack.addArrangedSubview(title)
        stack.setCustomSpacing(6, after: title)
        stack.addArrangedSubview(subtitle)
        stack.setCustomSpacing(20, after: subtitle)

        let roadmap = makeRoadmapRow()
        stack.addArrangedSubview(roadmap)
        stack.setCustomSpacing(16, after: roadmap)

        statusIcon.contentTintColor = Theme.nxWhite
        statusIcon.symbolConfiguration = .init(pointSize: 16, weight: .medium)
        statusLabel.font = .systemFont(ofSize: 15, weight: .medium)
        statusLabel.textColor = Theme.nxWhite
        let statusPill = makePill(icon: statusIcon, label: statusLabel, vPad: 9)
        stack.addArrangedSubview(statusPill)
    }

    private func makeRoadmapRow() -> NSView {
        let items: [(String, String)] = [
            ("folder.fill", "Library"),
            ("person.crop.circle.fill", "Profile"),
            ("slider.horizontal.3", "Experience"),
        ]
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 12
        row.alignment = .centerY
        row.translatesAutoresizingMaskIntoConstraints = false

        for (index, item) in items.enumerated() {
            let chip = NSView()
            chip.wantsLayer = true
            chip.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.05).cgColor
            chip.layer?.borderColor = NSColor(white: 1.0, alpha: 0.10).cgColor
            chip.layer?.borderWidth = 1
            chip.layer?.cornerRadius = 10
            chip.layer?.cornerCurve = .continuous
            chip.translatesAutoresizingMaskIntoConstraints = false

            let icon = NSImageView()
            icon.image = NSImage(systemSymbolName: item.0, accessibilityDescription: nil)
            icon.symbolConfiguration = .init(pointSize: 13, weight: .medium)
            icon.contentTintColor = NSColor(white: 1.0, alpha: 0.78)

            let label = NSTextField(labelWithString: item.1)
            label.font = .systemFont(ofSize: 14, weight: .medium)
            label.textColor = NSColor(white: 1.0, alpha: 0.85)

            let inner = NSStackView(views: [icon, label])
            inner.orientation = .horizontal
            inner.spacing = 7
            inner.alignment = .centerY
            inner.translatesAutoresizingMaskIntoConstraints = false
            chip.addSubview(inner)

            NSLayoutConstraint.activate([
                inner.leadingAnchor.constraint(equalTo: chip.leadingAnchor, constant: 12),
                inner.trailingAnchor.constraint(equalTo: chip.trailingAnchor, constant: -12),
                inner.topAnchor.constraint(equalTo: chip.topAnchor, constant: 7),
                inner.bottomAnchor.constraint(equalTo: chip.bottomAnchor, constant: -7),
            ])
            row.addArrangedSubview(chip)

            if index < items.count - 1 {
                let arrow = NSImageView()
                arrow.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil)
                arrow.symbolConfiguration = .init(pointSize: 10, weight: .semibold)
                arrow.contentTintColor = NSColor(white: 1.0, alpha: 0.30)
                row.addArrangedSubview(arrow)
            }
        }
        return row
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
