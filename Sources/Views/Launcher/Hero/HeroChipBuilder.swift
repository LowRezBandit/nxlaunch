import AppKit

/// Factory for metadata and stat pill chips used in `HeroDetailsView`.
enum HeroChipBuilder {
    @MainActor
    static func makeChip(_ text: String, scale: CGFloat = 1.0) -> NSView {
        let pill = NSView()
        pill.wantsLayer = true
        pill.layer?.backgroundColor = Theme.surface.withAlphaComponent(0.82).cgColor
        pill.layer?.cornerRadius = round(9 * scale)
        pill.layer?.cornerCurve = .continuous
        pill.layer?.borderWidth = 1
        pill.layer?.borderColor = Theme.subtleBorder.cgColor
        pill.setContentHuggingPriority(.required, for: .horizontal)
        pill.setContentCompressionResistancePriority(.required, for: .horizontal)
        pill.translatesAutoresizingMaskIntoConstraints = false

        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: round(15 * scale), weight: .semibold)
        label.textColor = Theme.nxWhite.withAlphaComponent(0.94)
        label.translatesAutoresizingMaskIntoConstraints = false
        pill.addSubview(label)

        let hPad = round(13 * scale)
        let vPad = round(6 * scale)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: hPad),
            label.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -hPad),
            label.topAnchor.constraint(equalTo: pill.topAnchor, constant: vPad),
            label.bottomAnchor.constraint(equalTo: pill.bottomAnchor, constant: -vPad),
        ])
        return pill
    }

    @MainActor
    static func makeStatChip(symbol: String, text: String, scale: CGFloat = 1.0) -> NSView {
        let pill = NSView()
        pill.wantsLayer = true
        pill.layer?.backgroundColor = Theme.surface.withAlphaComponent(0.76).cgColor
        pill.layer?.cornerRadius = round(10 * scale)
        pill.layer?.cornerCurve = .continuous
        pill.layer?.borderWidth = 1
        pill.layer?.borderColor = Theme.subtleBorder.cgColor
        pill.setContentHuggingPriority(.required, for: .horizontal)
        pill.setContentCompressionResistancePriority(.required, for: .horizontal)
        pill.translatesAutoresizingMaskIntoConstraints = false

        let iconView = NSImageView()
        iconView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: round(13.5 * scale), weight: .semibold))
        iconView.contentTintColor = Theme.nxWhite.withAlphaComponent(0.78)
        iconView.setContentHuggingPriority(.required, for: .horizontal)
        iconView.setContentCompressionResistancePriority(.required, for: .horizontal)
        iconView.translatesAutoresizingMaskIntoConstraints = false

        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: round(15 * scale), weight: .semibold)
        label.textColor = Theme.nxWhite.withAlphaComponent(0.94)
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        label.translatesAutoresizingMaskIntoConstraints = false

        let row = NSStackView(views: [iconView, label])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = round(7 * scale)
        row.setHuggingPriority(.required, for: .horizontal)
        row.setContentHuggingPriority(.required, for: .horizontal)
        row.setContentCompressionResistancePriority(.required, for: .horizontal)
        row.translatesAutoresizingMaskIntoConstraints = false
        pill.addSubview(row)

        NSLayoutConstraint.activate([
            pill.heightAnchor.constraint(equalToConstant: round(34 * scale)),
            row.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: round(13 * scale)),
            row.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -round(14 * scale)),
            row.centerYAnchor.constraint(equalTo: pill.centerYAnchor),
        ])
        return pill
    }
}
