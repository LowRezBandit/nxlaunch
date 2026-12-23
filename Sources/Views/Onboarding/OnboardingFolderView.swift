import AppKit

/// Step 2 ("Choose Your Games Folder") onboarding content builder.
final class OnboardingFolderView: NSView {
    private let stack = NSStackView()
    private let iconStrip = OnboardingIconStripView()
    private var currentScale: CGFloat = 1.0

    func updateScale(_ scale: CGFloat) {
        currentScale = scale
        stack.spacing = round(12 * scale)
        iconStrip.updateScale(scale)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        stack.orientation = .vertical
        stack.spacing = 12
        stack.alignment = .centerX
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func rebuild(
        config: LauncherConfig,
        presets: [String],
        summaries: [String: GameScanner.FolderScanSummary],
        isScanning: Bool,
        makeRow: (_ title: String, _ badge: String?, _ highlighted: Bool, _ checkmark: Bool, _ toggle: Bool?, _ primary: Bool, _ index: Int) -> OnboardingRowView
    ) -> [OnboardingRowView] {
        for subview in stack.arrangedSubviews {
            stack.removeArrangedSubview(subview)
            subview.removeFromSuperview()
        }

        let allZero = !isScanning && presets.allSatisfy { (summaries[$0]?.count ?? 0) == 0 }
        let subtitleText = if allZero, config.onlyNxnative {
            "No nxnative games found — try another folder or turn off 'Scan only nxnative Games'."
        } else {
            "Select where nxLaunch should look for your games."
        }

        let title = NSTextField(labelWithString: "Choose Your Games Folder")
        title.font = .systemFont(ofSize: round(28 * currentScale), weight: .semibold)
        title.textColor = .white
        title.alignment = .center

        let subtitle = NSTextField(wrappingLabelWithString: subtitleText)
        subtitle.font = .systemFont(ofSize: round(16 * currentScale), weight: .regular)
        subtitle.textColor = NSColor(white: 1.0, alpha: 0.65)
        subtitle.isSelectable = false
        subtitle.alignment = .center
        subtitle.preferredMaxLayoutWidth = round(580 * currentScale)

        stack.addArrangedSubview(title)
        stack.setCustomSpacing(round(6 * currentScale), after: title)
        stack.addArrangedSubview(subtitle)
        stack.setCustomSpacing(round(16 * currentScale), after: subtitle)

        var builtRows: [OnboardingRowView] = []
        let activeDir = config.gamesDir.first
        for (idx, preset) in presets.enumerated() {
            let countText: String
            if isScanning, summaries[preset] == nil {
                countText = "Scanning…"
            } else {
                let count = summaries[preset]?.count ?? 0
                countText = count == 1 ? "1 game" : "\(count) games"
            }
            let hasGames = (summaries[preset]?.count ?? 0) > 0
            let isActive = (preset == activeDir)
            let row = makeRow(
                SettingsConfigController.displayLabel(for: preset),
                isActive ? "Selected · \(countText)" : countText,
                hasGames,
                hasGames,
                nil,
                false,
                idx
            )
            stack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            builtRows.append(row)
        }

        let customRow = makeRow("Choose Custom Folder…", "Browse", false, false, nil, false, presets.count)
        stack.addArrangedSubview(customRow)
        customRow.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        builtRows.append(customRow)

        let filterRow = makeRow("Scan only nxnative Games", nil, false, false, config.onlyNxnative, false, presets.count + 1)
        stack.addArrangedSubview(filterRow)
        filterRow.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        builtRows.append(filterRow)

        let activeSummary = activeDir.flatMap { summaries[$0] }
        iconStrip.update(
            games: activeSummary?.sampleGames ?? [],
            totalCount: activeSummary?.count ?? 0
        )
        if !iconStrip.isHidden {
            stack.setCustomSpacing(14, after: filterRow)
            stack.addArrangedSubview(iconStrip)
            iconStrip.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            stack.setCustomSpacing(14, after: iconStrip)
        } else {
            stack.setCustomSpacing(16, after: filterRow)
        }

        let continueRow = makeRow("Continue", nil, false, false, nil, true, presets.count + 2)
        stack.addArrangedSubview(continueRow)
        continueRow.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        builtRows.append(continueRow)

        return builtRows
    }
}
