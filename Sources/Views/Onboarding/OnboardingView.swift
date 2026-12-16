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
    private let welcomeView = OnboardingWelcomeView()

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

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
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
        card.layer?.backgroundColor = Theme.surface.cgColor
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
            cardLayer.animateKeyPath(
                "transform",
                from: NSValue(caTransform3D: CATransform3DMakeAffineTransform(startTransform)),
                to: NSValue(caTransform3D: CATransform3DIdentity),
                duration: 0.22,
                timing: CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            )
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
            welcomeView.updateControllerStatus(status.connected)
        }
    }

    func updateCustomFolder(_ path: String) {
        hasUserPickedFolder = true
        config.gamesDir = [path]
        onConfigChanged?(config, true)
        startFolderCountScan()
        if step == .folder {
            selectedIndex = OnboardingFolderScanner.folderPresets(currentDir: config.gamesDir.first).count + 2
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
        SoundFX.play(.hover)
        Haptics.play(.tick)
        refreshRowSelection()
    }

    func cycleCurrentRow(step delta: Int) {
        guard step == .folder else { return }
        let toggleIdx = OnboardingFolderScanner.folderPresets(currentDir: config.gamesDir.first).count + 1
        if selectedIndex == toggleIdx {
            toggleOnlyNxnative()
        }
    }

    func confirmCurrentRow() {
        switch step {
        case .welcome:
            advanceTo(.folder)
        case .folder:
            let presets = OnboardingFolderScanner.folderPresets(currentDir: config.gamesDir.first)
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
            SoundFX.play(.back)
            Haptics.play(.tick)
            step = .welcome
            selectedIndex = 0
            rebuildStep()
            updateHints()
        case .appearance:
            SoundFX.play(.back)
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
            selectedIndex = OnboardingFolderScanner.folderPresets(currentDir: config.gamesDir.first).count + 2
        } else {
            selectedIndex = 0
        }
        rebuildStep()
        updateHints()
    }

    private func finishOnboarding() {
        SoundFX.play(.success)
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

    private func startFolderCountScan() {
        scanTask?.cancel()
        isScanningCounts = true
        let presets = OnboardingFolderScanner.folderPresets(currentDir: config.gamesDir.first)
        let onlyNxnative = config.onlyNxnative
        scanTask = Task {
            let counts = await OnboardingFolderScanner.scanCounts(presets: presets, onlyNxnative: onlyNxnative)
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
                self.welcomeView.updateGamesSummary(
                    isScanning: false,
                    activeDir: self.config.gamesDir.first ?? "~/Applications/nxnative",
                    folderCounts: self.folderCounts
                )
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
            welcomeView.updateControllerStatus(controllerStatus.connected)
            welcomeView.updateGamesSummary(
                isScanning: isScanningCounts,
                activeDir: config.gamesDir.first ?? "~/Applications/nxnative",
                folderCounts: folderCounts
            )
            contentStack.addArrangedSubview(welcomeView)
            contentStack.setCustomSpacing(22, after: welcomeView)
            let startRow = makeActionRow(title: "Get Started", badge: nil, isPrimary: true, index: 0)
            contentStack.addArrangedSubview(startRow)
            startRow.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
            rowViews.append(startRow)
        case .folder:
            buildFolderStep()
        case .appearance:
            buildAppearanceStep()
        }
        refreshRowSelection()
    }

    private func buildFolderStep() {
        let presets = OnboardingFolderScanner.folderPresets(currentDir: config.gamesDir.first)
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
                title: OnboardingFolderScanner.displayLabel(for: preset),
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
            title: "Choose Custom Folder…", badge: "Browse", isPrimary: false, index: presets.count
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
            title: "Continue", badge: nil, isPrimary: true, index: presets.count + 2
        )
        contentStack.addArrangedSubview(continueRow)
        continueRow.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
        rowViews.append(continueRow)
    }

    private func buildAppearanceStep() {
        if let checkSym = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil) {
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

        let finishRow = makeActionRow(title: "Start Playing", badge: nil, isPrimary: true, index: 0)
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
        label.isSelectable = false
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
        var hints: [(symbol: String, controllerText: String, keyboardText: String, action: (() -> Void)?)] = []
        if step == .folder {
            hints.append(HintStackBuilder.item(symbol: "dpad", label: "Navigate", key: "Arrows"))
        }
        hints.append(HintStackBuilder.item(symbol: controllerStatus.glyphs.a, label: "Select", key: "Return"))
        hints.append(HintStackBuilder.item(symbol: controllerStatus.glyphs.b, label: backLabel, key: "Esc"))
        HintStackBuilder.populateHintStack(
            hintsStack, hints: hints, isControllerConnected: controllerStatus.connected
        )
    }
}
