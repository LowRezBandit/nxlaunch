import AppKit

/// Empty-library placeholder displaying the configured search paths and quick action hints.
final class LauncherEmptyStateView: NSStackView {
    var onOpenSettings: (() -> Void)?
    var onRescan: (() -> Void)?

    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let pathPill = NSView()
    private let pathLabel = NSTextField(labelWithString: "")
    private let hintsStack = NSStackView()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    private func setup() {
        orientation = .vertical
        spacing = 14
        alignment = .centerX
        translatesAutoresizingMaskIntoConstraints = false
        isHidden = true

        iconView.image = NSImage(systemSymbolName: "folder.badge.questionmark", accessibilityDescription: nil)
        iconView.contentTintColor = Theme.nxWhite.withAlphaComponent(0.75)
        iconView.symbolConfiguration = .init(pointSize: 44, weight: .regular)
        iconView.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = .systemFont(ofSize: 28, weight: .semibold)
        titleLabel.textColor = Theme.nxWhite
        titleLabel.alignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        pathPill.wantsLayer = true
        pathPill.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.06).cgColor
        pathPill.layer?.cornerRadius = 10
        pathPill.layer?.cornerCurve = .continuous
        pathPill.layer?.borderWidth = 1
        pathPill.layer?.borderColor = Theme.subtleBorder.cgColor
        pathPill.translatesAutoresizingMaskIntoConstraints = false

        pathLabel.font = .monospacedSystemFont(ofSize: 15, weight: .medium)
        pathLabel.textColor = Theme.mutedText
        pathLabel.alignment = .center
        pathLabel.lineBreakMode = .byTruncatingMiddle
        pathLabel.translatesAutoresizingMaskIntoConstraints = false
        pathPill.addSubview(pathLabel)
        NSLayoutConstraint.activate([
            pathLabel.topAnchor.constraint(equalTo: pathPill.topAnchor, constant: 7),
            pathLabel.bottomAnchor.constraint(equalTo: pathPill.bottomAnchor, constant: -7),
            pathLabel.leadingAnchor.constraint(equalTo: pathPill.leadingAnchor, constant: 14),
            pathLabel.trailingAnchor.constraint(equalTo: pathPill.trailingAnchor, constant: -14),
            pathLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 720),
        ])

        hintsStack.orientation = .horizontal
        hintsStack.spacing = 28
        hintsStack.alignment = .centerY
        hintsStack.setHuggingPriority(.required, for: .horizontal)
        hintsStack.translatesAutoresizingMaskIntoConstraints = false

        addArrangedSubview(iconView)
        addArrangedSubview(titleLabel)
        addArrangedSubview(pathPill)
        addArrangedSubview(hintsStack)
        setCustomSpacing(24, after: pathPill)
    }

    func configure(config: LauncherConfig, glyphs: ControllerGlyphs, isControllerConnected: Bool) {
        let dirs = config.gamesDir.map { raw -> String in
            if raw == LauncherConfig.compileSentinel {
                return "nxCompile (\(LauncherConfig.nxCompileGamesDir() ?? "/Applications"))"
            }
            return raw
        }.joined(separator: ", ")
        titleLabel.stringValue = config.onlyNxnative ? "No nxnative Games Found" : "No Games Found"
        pathLabel.stringValue = dirs
        updateHints(glyphs: glyphs, isControllerConnected: isControllerConnected)
    }

    func updateHints(glyphs: ControllerGlyphs, isControllerConnected: Bool) {
        let hints: [(symbol: String, controllerText: String, keyboardText: String, action: (() -> Void)?)] = [
            (glyphs.menu, "Settings", "Settings (,)", { [weak self] in self?.onOpenSettings?() }),
            (glyphs.l3, "Rescan", "Rescan (R)", { [weak self] in self?.onRescan?() }),
        ]
        HintStackBuilder.populateHintStack(hintsStack, hints: hints, isControllerConnected: isControllerConnected)
    }
}
