import AppKit

final class OnboardingWelcomeView: NSView {
    private let stack = NSStackView()
    private let statusIcon = NSImageView()
    private let statusLabel = NSTextField(labelWithString: "")
    private let gamesIcon = NSImageView()
    private let gamesLabel = NSTextField(labelWithString: "")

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

        let subtitle = NSTextField(wrappingLabelWithString: "Your nxnative game console experience for macOS.")
        subtitle.font = .systemFont(ofSize: 16, weight: .regular)
        subtitle.textColor = NSColor(white: 1.0, alpha: 0.65)
        subtitle.isSelectable = false
        subtitle.alignment = .center
        subtitle.preferredMaxLayoutWidth = 580

        stack.addArrangedSubview(title)
        stack.setCustomSpacing(6, after: title)
        stack.addArrangedSubview(subtitle)
        stack.setCustomSpacing(20, after: subtitle)

        statusIcon.contentTintColor = Theme.nxWhite
        statusIcon.symbolConfiguration = .init(pointSize: 18, weight: .medium)
        statusLabel.font = .systemFont(ofSize: 16, weight: .medium)
        statusLabel.textColor = Theme.nxWhite
        let statusPill = makePill(icon: statusIcon, label: statusLabel, vPad: 10)
        stack.addArrangedSubview(statusPill)
        stack.setCustomSpacing(10, after: statusPill)

        gamesIcon.symbolConfiguration = .init(pointSize: 17, weight: .medium)
        gamesLabel.font = .systemFont(ofSize: 15, weight: .medium)
        let gamesPill = makePill(icon: gamesIcon, label: gamesLabel, vPad: 9)
        stack.addArrangedSubview(gamesPill)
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
        row.spacing = 10
        row.alignment = .centerY
        row.translatesAutoresizingMaskIntoConstraints = false
        pill.addSubview(row)

        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 18),
            row.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -18),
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

    func updateGamesSummary(
        isScanning: Bool,
        activeDir: String,
        folderCounts: [String: Int]
    ) {
        if isScanning {
            gamesIcon.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)
            gamesIcon.contentTintColor = NSColor(white: 1.0, alpha: 0.70)
            gamesLabel.textColor = NSColor(white: 1.0, alpha: 0.75)
            gamesLabel.stringValue = "Scanning for installed games…"
            return
        }
        let count = folderCounts[activeDir] ?? 0
        if count > 0 {
            gamesIcon.image = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil)
            gamesIcon.contentTintColor = NSColor.systemGreen
            gamesLabel.textColor = Theme.nxWhite
            let noun = count == 1 ? "game" : "games"
            gamesLabel.stringValue = "Found \(count) \(noun) in \(SettingsConfigController.displayLabel(for: activeDir))"
        } else {
            gamesIcon.image = NSImage(systemSymbolName: "folder", accessibilityDescription: nil)
            gamesIcon.contentTintColor = NSColor(white: 1.0, alpha: 0.65)
            gamesLabel.textColor = NSColor(white: 1.0, alpha: 0.75)
            gamesLabel.stringValue = "No games detected yet — choose your games folder next"
        }
    }
}
