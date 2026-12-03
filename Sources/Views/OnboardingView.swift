import AppKit
import QuartzCore

/// First-launch console-style onboarding modal for configuring controller/display and games folder.
final class OnboardingView: NSView {
    enum Step: Int, CaseIterable {
        case welcome
        case folder
        case appearance
    }

    var onConfigChanged: ((LauncherConfig, Bool) -> Void)?
    var onChooseCustomFolder: (() -> Void)?
    var onComplete: ((LauncherConfig) -> Void)?

    private let card = NSView()
    private let stepLabel = NSTextField(labelWithString: "")
    private let stepDotsStack = NSStackView()
    private var stepDots: [NSView] = []
    private let skipButton = NSButton()
    private let contentStack = NSStackView()
    private let hintsStack = NSStackView()

    private var step: Step = .welcome
    private var selectedIndex = 0
    private var rowViews: [OnboardingRowView] = []
    private var config = LauncherConfig.defaultConfig
    private var controllerStatus = ControllerStatus(
        connected: false, batteryText: nil, glyphs: ControllerGlyphs()
    )
    private var folderCounts: [String: Int] = [:]
    private var isScanningCounts = false
    private var hasUserPickedFolder = false
    private var scanTask: Task<Void, Never>?
    private var lastMouseLocation: NSPoint?

    private let welcomeStatusLabel = NSTextField(labelWithString: "")
    private let welcomeStatusIcon = NSImageView()
    private let welcomeGamesLabel = NSTextField(labelWithString: "")
    private let welcomeGamesIcon = NSImageView()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    deinit {
        scanTask?.cancel()
    }

    override func layout() {
        super.layout()
        lastMouseLocation = NSEvent.mouseLocation
    }

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = NSColor(white: 0, alpha: 0.76).cgColor
        isHidden = true

        card.wantsLayer = true
        card.layer?.backgroundColor =
            NSColor(srgbRed: 0.105, green: 0.105, blue: 0.118, alpha: 1.0).cgColor
        card.layer?.cornerRadius = 24
        card.layer?.cornerCurve = .continuous
        card.layer?.borderWidth = 1
        card.layer?.borderColor = NSColor(white: 1.0, alpha: 0.12).cgColor
        card.translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)

        stepLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        stepLabel.textColor = NSColor(white: 1.0, alpha: 0.55)
        stepLabel.translatesAutoresizingMaskIntoConstraints = false

        stepDotsStack.orientation = .horizontal
        stepDotsStack.spacing = 6
        stepDotsStack.alignment = .centerY
        stepDotsStack.translatesAutoresizingMaskIntoConstraints = false
        for _ in Step.allCases {
            let dot = NSView()
            dot.wantsLayer = true
            dot.layer?.cornerRadius = 3
            dot.translatesAutoresizingMaskIntoConstraints = false
            dot.widthAnchor.constraint(equalToConstant: 20).isActive = true
            dot.heightAnchor.constraint(equalToConstant: 6).isActive = true
            stepDotsStack.addArrangedSubview(dot)
            stepDots.append(dot)
        }

        skipButton.bezelStyle = .regularSquare
        skipButton.isBordered = false
        skipButton.title = "Skip"
        skipButton.font = .systemFont(ofSize: 14, weight: .medium)
        skipButton.contentTintColor = NSColor(white: 1.0, alpha: 0.55)
        skipButton.target = self
        skipButton.action = #selector(handleSkip)
        skipButton.translatesAutoresizingMaskIntoConstraints = false

        contentStack.orientation = .vertical
        contentStack.spacing = 12
        contentStack.alignment = .centerX
        contentStack.translatesAutoresizingMaskIntoConstraints = false

        hintsStack.orientation = .horizontal
        hintsStack.spacing = 24
        hintsStack.alignment = .centerY
        hintsStack.translatesAutoresizingMaskIntoConstraints = false

        card.addSubview(stepLabel)
        card.addSubview(stepDotsStack)
        card.addSubview(skipButton)
        card.addSubview(contentStack)
        card.addSubview(hintsStack)

        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.centerYAnchor.constraint(equalTo: centerYAnchor),
            card.widthAnchor.constraint(equalToConstant: 720),

            stepLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 24),
            stepLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 32),

            stepDotsStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            stepDotsStack.centerYAnchor.constraint(equalTo: stepLabel.centerYAnchor),

            skipButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -28),
            skipButton.centerYAnchor.constraint(equalTo: stepLabel.centerYAnchor),

            contentStack.topAnchor.constraint(equalTo: stepLabel.bottomAnchor, constant: 24),
            contentStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 32),
            contentStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -32),

            hintsStack.topAnchor.constraint(equalTo: contentStack.bottomAnchor, constant: 24),
            hintsStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            hintsStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -24),
        ])
    }

    func present(with config: LauncherConfig, controllerStatus: ControllerStatus) {
        self.config = config
        self.controllerStatus = controllerStatus
        step = .welcome
        selectedIndex = 0
        hasUserPickedFolder = false
        lastMouseLocation = NSEvent.mouseLocation

        rebuildStep()
        updateHints()
        startFolderCountScan()

        alphaValue = 0
        isHidden = false
        layoutSubtreeIfNeeded()

        let size = card.bounds.size
        let startScale: CGFloat = 0.94
        let startTransform = CGAffineTransform(
            translationX: size.width * (1 - startScale) / 2,
            y: size.height * (1 - startScale) / 2
        ).scaledBy(x: startScale, y: startScale)
        if let cardLayer = card.layer {
            cardLayer.setAffineTransform(.identity)
            let anim = CABasicAnimation(keyPath: "transform")
            anim.fromValue = NSValue(caTransform3D: CATransform3DMakeAffineTransform(startTransform))
            anim.toValue = NSValue(caTransform3D: CATransform3DIdentity)
            anim.duration = 0.22
            anim.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            anim.fillMode = .backwards
            cardLayer.add(anim, forKey: "transform")
        }

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.20
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().alphaValue = 1
        }
    }

    func dismiss() {
        scanTask?.cancel()
        guard !isHidden else { return }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            animator().alphaValue = 0
        } completionHandler: { [weak self] in
            guard let self, alphaValue == 0 else { return }
            isHidden = true
        }
    }

    func updateControllerStatus(_ status: ControllerStatus) {
        controllerStatus = status
        updateHints()
        if step == .welcome {
            updateWelcomeStatusPill()
        }
    }

    func updateCustomFolder(_ path: String) {
        hasUserPickedFolder = true
        config.gamesDir = [path]
        onConfigChanged?(config, true)
        startFolderCountScan()
        if step == .folder {
            selectedIndex = folderPresets().count + 2
            rebuildStep()
        }
    }

    func moveSelection(_ delta: Int) {
        guard !rowViews.isEmpty else { return }
        let next = selectedIndex + delta
        guard next >= 0, next < rowViews.count else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        selectedIndex = next
        SoundFX.play(.focus)
        Haptics.play(.tick)
        refreshRowSelection()
    }

    func cycleCurrentRow(step delta: Int) {
        switch step {
        case .welcome, .appearance:
            break
        case .folder:
            let toggleIdx = folderPresets().count + 1
            if selectedIndex == toggleIdx {
                toggleOnlyNxnative()
            }
        }
    }

    func confirmCurrentRow() {
        switch step {
        case .welcome:
            advanceTo(.folder)
        case .folder:
            let presets = folderPresets()
            if selectedIndex < presets.count {
                hasUserPickedFolder = true
                config.gamesDir = [presets[selectedIndex]]
                SoundFX.play(.check)
                Haptics.play(.tick)
                onConfigChanged?(config, true)
                rebuildStep()
            } else if selectedIndex == presets.count {
                SoundFX.play(.check)
                Haptics.play(.tick)
                onChooseCustomFolder?()
            } else if selectedIndex == presets.count + 1 {
                toggleOnlyNxnative()
            } else {
                advanceTo(.appearance)
            }
        case .appearance:
            finishOnboarding()
        }
    }

    func goBackOrSkip() {
        switch step {
        case .welcome:
            handleSkip()
        case .folder:
            SoundFX.play(.cancel)
            Haptics.play(.tick)
            step = .welcome
            selectedIndex = 0
            rebuildStep()
            updateHints()
        case .appearance:
            SoundFX.play(.cancel)
            Haptics.play(.tick)
            step = .folder
            selectedIndex = 0
            rebuildStep()
            updateHints()
        }
    }

    @objc private func handleSkip() {
        SoundFX.play(.cancel)
        Haptics.play(.tick)
        onComplete?(config)
    }

    private func advanceTo(_ nextStep: Step) {
        SoundFX.play(.select)
        Haptics.play(.tick)
        step = nextStep
        if nextStep == .folder,
           let active = config.gamesDir.first,
           (folderCounts[active] ?? 0) > 0
        {
            selectedIndex = folderPresets().count + 2
        } else {
            selectedIndex = 0
        }
        rebuildStep()
        updateHints()
    }

    private func finishOnboarding() {
        SoundFX.play(.select)
        Haptics.play(.launch)
        onComplete?(config)
    }

    private func toggleOnlyNxnative() {
        config.onlyNxnative.toggle()
        SoundFX.play(config.onlyNxnative ? .toggleOn : .toggleOff)
        Haptics.play(.tick)
        onConfigChanged?(config, true)
        startFolderCountScan()
        rebuildStep()
    }

    private func toggleFullscreen() {
        config.fullscreen.toggle()
        SoundFX.play(config.fullscreen ? .toggleOn : .toggleOff)
        Haptics.play(.tick)
        onConfigChanged?(config, false)
        rebuildStep()
    }

    private func cycleBackground(step delta: Int) {
        let options = LauncherBackgroundStyle.allCases
        if let idx = options.firstIndex(of: config.backgroundStyle) {
            let nextIdx = (idx + delta + options.count) % options.count
            config.backgroundStyle = options[nextIdx]
        } else {
            config.backgroundStyle = .dynamic
        }
        SoundFX.play(.check)
        Haptics.play(.tick)
        onConfigChanged?(config, false)
        rebuildStep()
    }

    private func folderPresets() -> [String] {
        var list: [String] = []
        if LauncherConfig.nxCompileGamesDir() != nil {
            list.append(LauncherConfig.compileSentinel)
        }
        let defaults = ["~/Applications/nxnative", "~/Applications", "/Applications"]
        for dir in defaults {
            list.append(dir)
        }
        if let current = config.gamesDir.first, !list.contains(current) {
            list.insert(current, at: 0)
        }
        return list
    }

    private func displayLabel(for rawDir: String) -> String {
        if rawDir == LauncherConfig.compileSentinel {
            let resolved = LauncherConfig.nxCompileGamesDir() ?? "/Applications"
            return "nxCompile (\(resolved))"
        }
        switch rawDir {
        case "~/Applications/nxnative":
            return "nxnative (~/Applications/nxnative)"
        case "~/Applications":
            return "User Applications (~/Applications)"
        case "/Applications":
            return "System Applications (/Applications)"
        default:
            return "Custom (\(rawDir))"
        }
    }

    private func startFolderCountScan() {
        scanTask?.cancel()
        isScanningCounts = true
        let presets = folderPresets()
        let onlyNxnative = config.onlyNxnative
        scanTask = Task {
            let counts = await Task.detached(priority: .userInitiated) { () -> [String: Int] in
                var result: [String: Int] = [:]
                for preset in presets {
                    if Task.isCancelled {
                        return result
                    }
                    let probeConfig = LauncherConfig(gamesDir: [preset], onlyNxnative: onlyNxnative)
                    result[preset] = GameScanner.scan(config: probeConfig).count
                }
                return result
            }.value
            guard !Task.isCancelled else { return }
            self.folderCounts = counts
            self.isScanningCounts = false
            if !self.hasUserPickedFolder,
               let current = self.config.gamesDir.first,
               (counts[current] ?? 0) == 0,
               let best = presets.first(where: { (counts[$0] ?? 0) > 0 })
            {
                self.config.gamesDir = [best]
                self.onConfigChanged?(self.config, true)
            }
            if self.step == .welcome {
                self.updateWelcomeGamesPill()
            } else if self.step == .folder {
                self.rebuildStep()
            }
        }
    }

    private func rebuildStep() {
        stepLabel.stringValue = "STEP \(step.rawValue + 1) OF \(Step.allCases.count)"
        for (idx, dot) in stepDots.enumerated() {
            dot.layer?.backgroundColor =
                (idx == step.rawValue)
                    ? Theme.nxWhite.cgColor
                    : NSColor(white: 1.0, alpha: 0.22).cgColor
        }

        for arrangedSubview in contentStack.arrangedSubviews {
            contentStack.removeArrangedSubview(arrangedSubview)
            arrangedSubview.removeFromSuperview()
        }
        rowViews.removeAll()

        switch step {
        case .welcome:
            buildWelcomeStep()
        case .folder:
            buildFolderStep()
        case .appearance:
            buildAppearanceStep()
        }
        refreshRowSelection()
    }

    private func buildWelcomeStep() {
        if let appIcon = NSApp.applicationIconImage {
            let iconView = NSImageView(image: appIcon)
            iconView.imageScaling = .scaleProportionallyUpOrDown
            iconView.translatesAutoresizingMaskIntoConstraints = false
            iconView.widthAnchor.constraint(equalToConstant: 88).isActive = true
            iconView.heightAnchor.constraint(equalToConstant: 88).isActive = true
            contentStack.addArrangedSubview(iconView)
            contentStack.setCustomSpacing(16, after: iconView)
        }

        let title = makeTitle("Welcome to nxLaunch")
        let subtitle = makeSubtitle("Your nxnative game console experience for macOS.")
        contentStack.addArrangedSubview(title)
        contentStack.setCustomSpacing(6, after: title)
        contentStack.addArrangedSubview(subtitle)
        contentStack.setCustomSpacing(20, after: subtitle)

        let statusPill = NSView()
        statusPill.wantsLayer = true
        statusPill.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.06).cgColor
        statusPill.layer?.borderColor = NSColor(white: 1.0, alpha: 0.12).cgColor
        statusPill.layer?.borderWidth = 1
        statusPill.layer?.cornerRadius = 12
        statusPill.layer?.cornerCurve = .continuous
        statusPill.translatesAutoresizingMaskIntoConstraints = false

        let pillRow = NSStackView()
        pillRow.orientation = .horizontal
        pillRow.spacing = 10
        pillRow.alignment = .centerY
        pillRow.translatesAutoresizingMaskIntoConstraints = false

        welcomeStatusIcon.contentTintColor = Theme.nxWhite
        welcomeStatusIcon.symbolConfiguration = .init(pointSize: 18, weight: .medium)
        welcomeStatusLabel.font = .systemFont(ofSize: 16, weight: .medium)
        welcomeStatusLabel.textColor = Theme.nxWhite

        pillRow.addArrangedSubview(welcomeStatusIcon)
        pillRow.addArrangedSubview(welcomeStatusLabel)
        statusPill.addSubview(pillRow)
        NSLayoutConstraint.activate([
            pillRow.leadingAnchor.constraint(equalTo: statusPill.leadingAnchor, constant: 18),
            pillRow.trailingAnchor.constraint(equalTo: statusPill.trailingAnchor, constant: -18),
            pillRow.topAnchor.constraint(equalTo: statusPill.topAnchor, constant: 10),
            pillRow.bottomAnchor.constraint(equalTo: statusPill.bottomAnchor, constant: -10),
        ])
        contentStack.addArrangedSubview(statusPill)
        contentStack.setCustomSpacing(10, after: statusPill)
        updateWelcomeStatusPill()

        let gamesPill = NSView()
        gamesPill.wantsLayer = true
        gamesPill.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.06).cgColor
        gamesPill.layer?.borderColor = NSColor(white: 1.0, alpha: 0.12).cgColor
        gamesPill.layer?.borderWidth = 1
        gamesPill.layer?.cornerRadius = 12
        gamesPill.layer?.cornerCurve = .continuous
        gamesPill.translatesAutoresizingMaskIntoConstraints = false

        let gamesRow = NSStackView()
        gamesRow.orientation = .horizontal
        gamesRow.spacing = 10
        gamesRow.alignment = .centerY
        gamesRow.translatesAutoresizingMaskIntoConstraints = false

        welcomeGamesIcon.symbolConfiguration = .init(pointSize: 17, weight: .medium)
        welcomeGamesLabel.font = .systemFont(ofSize: 15, weight: .medium)

        gamesRow.addArrangedSubview(welcomeGamesIcon)
        gamesRow.addArrangedSubview(welcomeGamesLabel)
        gamesPill.addSubview(gamesRow)
        NSLayoutConstraint.activate([
            gamesRow.leadingAnchor.constraint(equalTo: gamesPill.leadingAnchor, constant: 18),
            gamesRow.trailingAnchor.constraint(equalTo: gamesPill.trailingAnchor, constant: -18),
            gamesRow.topAnchor.constraint(equalTo: gamesPill.topAnchor, constant: 9),
            gamesRow.bottomAnchor.constraint(equalTo: gamesPill.bottomAnchor, constant: -9),
        ])
        contentStack.addArrangedSubview(gamesPill)
        contentStack.setCustomSpacing(22, after: gamesPill)
        updateWelcomeGamesPill()

        let startRow = makeActionRow(title: "Get Started", badge: nil, isPrimary: true, index: 0)
        contentStack.addArrangedSubview(startRow)
        startRow.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
        rowViews.append(startRow)
    }

    private func updateWelcomeStatusPill() {
        if controllerStatus.connected {
            let sym = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil)
            welcomeStatusIcon.image = sym
            welcomeStatusIcon.contentTintColor = NSColor.systemGreen
            welcomeStatusLabel.stringValue = "Controller Ready"
        } else {
            let sym = NSImage(systemSymbolName: "keyboard", accessibilityDescription: nil)
            welcomeStatusIcon.image = sym
            welcomeStatusIcon.contentTintColor = NSColor.systemGreen
            welcomeStatusLabel.stringValue = "Keyboard & Mouse Ready"
        }
    }

    private func updateWelcomeGamesPill() {
        if isScanningCounts {
            welcomeGamesIcon.image = NSImage(
                systemSymbolName: "magnifyingglass", accessibilityDescription: nil
            )
            welcomeGamesIcon.contentTintColor = NSColor(white: 1.0, alpha: 0.70)
            welcomeGamesLabel.textColor = NSColor(white: 1.0, alpha: 0.75)
            welcomeGamesLabel.stringValue = "Scanning for installed games…"
            return
        }
        let activeDir = config.gamesDir.first ?? "~/Applications/nxnative"
        let count = folderCounts[activeDir] ?? 0
        if count > 0 {
            welcomeGamesIcon.image = NSImage(
                systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil
            )
            welcomeGamesIcon.contentTintColor = NSColor.systemGreen
            welcomeGamesLabel.textColor = Theme.nxWhite
            let noun = count == 1 ? "game" : "games"
            welcomeGamesLabel.stringValue = "Found \(count) \(noun) in \(displayLabel(for: activeDir))"
        } else {
            welcomeGamesIcon.image = NSImage(systemSymbolName: "folder", accessibilityDescription: nil)
            welcomeGamesIcon.contentTintColor = NSColor(white: 1.0, alpha: 0.65)
            welcomeGamesLabel.textColor = NSColor(white: 1.0, alpha: 0.75)
            welcomeGamesLabel.stringValue = "No games detected yet — choose your games folder next"
        }
    }

    private func buildFolderStep() {
        let presets = folderPresets()
        let allZero = !isScanningCounts && presets.allSatisfy { (folderCounts[$0] ?? 0) == 0 }
        let subtitleText = if allZero, config.onlyNxnative {
            "No nxnative games found — try another folder or turn off 'Scan only nxnative Games'."
        } else {
            "Select where nxLaunch should look for your installed games."
        }

        let title = makeTitle("Choose Your Games Folder")
        let subtitle = makeSubtitle(subtitleText)
        contentStack.addArrangedSubview(title)
        contentStack.setCustomSpacing(6, after: title)
        contentStack.addArrangedSubview(subtitle)
        contentStack.setCustomSpacing(16, after: subtitle)

        let activeDir = config.gamesDir.first
        for (idx, preset) in presets.enumerated() {
            let countText: String
            if isScanningCounts, folderCounts[preset] == nil {
                countText = "Scanning…"
            } else {
                let count = folderCounts[preset] ?? 0
                countText = count == 1 ? "1 game" : "\(count) games"
            }
            let hasGames = (folderCounts[preset] ?? 0) > 0
            let isActive = (preset == activeDir)
            let row = makeActionRow(
                title: displayLabel(for: preset),
                badge: isActive ? "Selected · \(countText)" : countText,
                badgeHighlighted: hasGames,
                checkmark: hasGames,
                isPrimary: false,
                index: idx
            )
            contentStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
            rowViews.append(row)
        }

        let customRow = makeActionRow(
            title: "Choose Custom Folder…",
            badge: "Browse",
            isPrimary: false,
            index: presets.count
        )
        contentStack.addArrangedSubview(customRow)
        customRow.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
        rowViews.append(customRow)

        let filterRow = makeActionRow(
            title: "Scan only nxnative Games",
            badge: nil,
            toggleState: config.onlyNxnative,
            isPrimary: false,
            index: presets.count + 1
        )
        contentStack.addArrangedSubview(filterRow)
        filterRow.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
        contentStack.setCustomSpacing(16, after: filterRow)
        rowViews.append(filterRow)

        let continueRow = makeActionRow(
            title: "Continue",
            badge: nil,
            isPrimary: true,
            index: presets.count + 2
        )
        contentStack.addArrangedSubview(continueRow)
        continueRow.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
        rowViews.append(continueRow)
    }

    private func buildAppearanceStep() {
        if let checkSym = NSImage(
            systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil
        ) {
            let iconView = NSImageView(image: checkSym)
            iconView.contentTintColor = NSColor.systemGreen
            iconView.symbolConfiguration = .init(pointSize: 52, weight: .medium)
            iconView.translatesAutoresizingMaskIntoConstraints = false
            contentStack.addArrangedSubview(iconView)
            contentStack.setCustomSpacing(16, after: iconView)
        }

        let title = makeTitle("Setup Complete")
        let subtitle = makeSubtitle(
            "You're all set! Open Settings anytime (Menu + or ,) to customize display, themes, or your games folder."
        )
        subtitle.maximumNumberOfLines = 2
        subtitle.preferredMaxLayoutWidth = 560
        contentStack.addArrangedSubview(title)
        contentStack.setCustomSpacing(8, after: title)
        contentStack.addArrangedSubview(subtitle)
        contentStack.setCustomSpacing(24, after: subtitle)

        let finishRow = makeActionRow(
            title: "Start Playing",
            badge: nil,
            isPrimary: true,
            index: 0
        )
        contentStack.addArrangedSubview(finishRow)
        finishRow.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
        rowViews.append(finishRow)
    }

    private func makeTitle(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 28, weight: .semibold)
        label.textColor = .white
        label.alignment = .center
        return label
    }

    private func makeSubtitle(_ text: String) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: 16, weight: .regular)
        label.textColor = NSColor(white: 1.0, alpha: 0.65)
        label.alignment = .center
        label.preferredMaxLayoutWidth = 580
        return label
    }

    private func makeActionRow(
        title: String,
        badge: String?,
        badgeHighlighted: Bool = false,
        checkmark: Bool = false,
        toggleState: Bool? = nil,
        isPrimary: Bool,
        index: Int
    ) -> OnboardingRowView {
        let row = OnboardingRowView(
            title: title,
            badge: badge,
            badgeHighlighted: badgeHighlighted,
            checkmark: checkmark,
            toggleState: toggleState,
            isPrimary: isPrimary
        )
        row.onSelect = { [weak self] in
            guard let self else { return }
            let currentMouse = NSEvent.mouseLocation
            if let last = lastMouseLocation,
               hypot(currentMouse.x - last.x, currentMouse.y - last.y) <= 1.0
            {
                return
            }
            lastMouseLocation = currentMouse
            guard selectedIndex != index else { return }
            selectedIndex = index
            SoundFX.play(.focus)
            refreshRowSelection()
        }
        row.onActivate = { [weak self] in
            guard let self else { return }
            selectedIndex = index
            confirmCurrentRow()
        }
        return row
    }

    private func refreshRowSelection() {
        for (idx, row) in rowViews.enumerated() {
            row.setSelected(idx == selectedIndex)
        }
    }

    private func updateHints() {
        let backLabel = step == .welcome ? "Skip" : "Back"
        var hints: [(symbol: String, controllerText: String, keyboardText: String)] = []
        if step == .folder {
            hints.append(("dpad", "Navigate", "Arrows: Navigate"))
        }
        hints.append((controllerStatus.glyphs.a, "Select", "Return: Select"))
        hints.append((controllerStatus.glyphs.b, backLabel, "Esc: \(backLabel)"))
        LauncherView.populateHintStack(
            hintsStack, hints: hints, isControllerConnected: controllerStatus.connected
        )
    }
}

private final class OnboardingRowView: NSView {
    private let titleLabel = NSTextField(labelWithString: "")
    private let badgeLabel = NSTextField(labelWithString: "")
    private let checkIcon = NSImageView()
    private let toggleSwitch = ToggleSwitchView()
    private let isPrimary: Bool
    private let badgeHighlighted: Bool
    private var isHovered = false
    private var isRowSelected = false
    private var trackingAreaRef: NSTrackingArea?

    var onSelect: (() -> Void)?
    var onActivate: (() -> Void)?

    init(
        title: String,
        badge: String?,
        badgeHighlighted: Bool,
        checkmark: Bool,
        toggleState: Bool? = nil,
        isPrimary: Bool
    ) {
        self.isPrimary = isPrimary
        self.badgeHighlighted = badgeHighlighted
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1.5
        translatesAutoresizingMaskIntoConstraints = false

        titleLabel.stringValue = title
        titleLabel.font = .systemFont(
            ofSize: isPrimary ? 19 : 18, weight: isPrimary ? .semibold : .medium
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
            heightAnchor.constraint(equalToConstant: 48),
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
        applyStyle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        applyStyle()
        onSelect?()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        applyStyle()
    }

    override func mouseDown(with event: NSEvent) {
        onActivate?()
    }

    func setSelected(_ selected: Bool) {
        isRowSelected = selected
        applyStyle()
    }

    private func applyStyle() {
        if isPrimary {
            layer?.backgroundColor =
                NSColor(white: 1.0, alpha: isRowSelected ? 0.22 : (isHovered ? 0.14 : 0.10)).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: isRowSelected ? 0.85 : 0.25).cgColor
            titleLabel.textColor = .white
            return
        }
        if isRowSelected {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.11).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.65).cgColor
            titleLabel.textColor = .white
            badgeLabel.textColor =
                badgeHighlighted
                    ? Theme.nxWhite
                    : NSColor(white: 1.0, alpha: 0.75)
        } else {
            layer?.backgroundColor = NSColor(white: 1.0, alpha: isHovered ? 0.06 : 0.03).cgColor
            layer?.borderColor = NSColor(white: 1.0, alpha: 0.07).cgColor
            titleLabel.textColor = NSColor(white: 1.0, alpha: 0.80)
            badgeLabel.textColor =
                badgeHighlighted
                    ? NSColor(white: 1.0, alpha: 0.75)
                    : NSColor(white: 1.0, alpha: 0.45)
        }
    }
}
