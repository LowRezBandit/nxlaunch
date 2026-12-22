import AppKit
import QuartzCore

/// First-launch console-style onboarding modal for configuring controller/display and games folder.
final class OnboardingView: NSView {
    enum Step: Int, CaseIterable {
        case welcome
        case folder
        case profile
        case experience
        case complete
    }

    var onConfigChanged: ((LauncherConfig, Bool) -> Void)?
    var onChooseCustomFolder: (() -> Void)?
    var onCustomizeProfile: (() -> Void)?
    var onComplete: ((LauncherConfig) -> Void)?

    private let card = NSView()
    private let stepLabel = NSTextField(labelWithString: "")
    private let stepDotsStack = NSStackView()
    private var stepDots: [NSView] = []
    private let skipButton = NSButton()
    private let contentStack = NSStackView()
    private let hintsStack = NSStackView()
    private let welcomeView = OnboardingWelcomeView()
    private let folderView = OnboardingFolderView()
    private let profileView = OnboardingProfileView()
    private let experienceView = OnboardingExperienceView()
    private let completeView = OnboardingCompleteView()

    private var step: Step = .welcome
    private var selectedIndex = 0
    private var rowViews: [OnboardingRowView] = []
    private var config = LauncherConfig.defaultConfig
    private var activeProfile = PlayerProfile.defaultProfile()
    private var controllerStatus = ControllerStatus(
        connected: false, batteryText: nil, glyphs: ControllerGlyphs()
    )
    private var folderSummaries: [String: GameScanner.FolderScanSummary] = [:]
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
        layer?.backgroundColor = NSColor(white: 0, alpha: 0.70).cgColor
        isHidden = true

        card.wantsLayer = true
        card.layer?.backgroundColor = Theme.surface.cgColor
        card.layer?.cornerRadius = 24
        card.layer?.cornerCurve = .continuous
        card.layer?.borderWidth = 1
        card.layer?.borderColor = NSColor(white: 1.0, alpha: 0.12).cgColor
        card.layer?.shadowColor = NSColor.black.cgColor
        card.layer?.shadowOpacity = 0.65
        card.layer?.shadowRadius = 28
        card.layer?.shadowOffset = CGSize(width: 0, height: -6)
        card.translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)

        experienceView.onSelectRow = { [weak self] idx in
            guard let self, shouldAcceptMouseHover() else { return false }
            guard selectedIndex != idx else { return true }
            selectedIndex = idx
            SoundFX.play(.focus)
            refreshRowSelection()
            return true
        }
        experienceView.onActivateRow = { [weak self] row in
            guard let self else { return }
            selectedIndex = row.rawValue
            activateExperienceRow(row)
        }
        experienceView.onSelectBackgroundStyle = { [weak self] style in
            self?.setBackgroundStyle(style)
        }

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
        hintsStack.spacing = 20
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

    func present(
        with config: LauncherConfig,
        controllerStatus: ControllerStatus,
        profile: PlayerProfile = .defaultProfile()
    ) {
        self.config = config
        self.controllerStatus = controllerStatus
        activeProfile = profile
        profileView.updateProfile(profile)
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

    func updateActiveProfile(_ profile: PlayerProfile) {
        activeProfile = profile
        profileView.updateProfile(profile)
        if step == .complete {
            updateCompleteSummary()
        }
    }

    func updateCustomFolder(_ path: String) {
        hasUserPickedFolder = true
        config.gamesDir = [path]
        onConfigChanged?(config, false)
        startFolderCountScan()
        if step == .folder {
            selectedIndex = GameScanner.folderPresets(currentDir: config.gamesDir.first).count + 2
            rebuildStep()
        }
    }

    func moveSelection(_ delta: Int) {
        let count = selectableRowCount
        guard count > 0 else { return }
        let next = selectedIndex + delta
        guard next >= 0, next < count else {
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
        switch step {
        case .folder:
            let toggleIdx = GameScanner.folderPresets(currentDir: config.gamesDir.first).count + 1
            if selectedIndex == toggleIdx {
                toggleOnlyNxnative()
            }
        case .experience:
            guard let row = OnboardingExperienceView.Row(rawValue: selectedIndex) else { return }
            if row == .backgroundStyle {
                let all = LauncherBackgroundStyle.allCases
                let current = all.firstIndex(of: config.backgroundStyle) ?? 0
                let next = (current + delta + all.count) % all.count
                setBackgroundStyle(all[next])
            } else {
                activateExperienceRow(row)
            }
        case .welcome, .profile, .complete:
            break
        }
    }

    func confirmCurrentRow() {
        switch step {
        case .welcome:
            advanceTo(.folder)
        case .folder:
            let presets = GameScanner.folderPresets(currentDir: config.gamesDir.first)
            if selectedIndex < presets.count {
                hasUserPickedFolder = true
                config.gamesDir = [presets[selectedIndex]]
                SoundFX.play(.check)
                Haptics.play(.tick)
                onConfigChanged?(config, false)
                rebuildStep()
            } else if selectedIndex == presets.count {
                SoundFX.play(.check)
                Haptics.play(.tick)
                onChooseCustomFolder?()
            } else if selectedIndex == presets.count + 1 {
                toggleOnlyNxnative()
            } else {
                advanceTo(.profile)
            }
        case .profile:
            if selectedIndex == 0 {
                SoundFX.play(.select)
                Haptics.play(.tick)
                onCustomizeProfile?()
            } else {
                advanceTo(.experience)
            }
        case .experience:
            if let row = OnboardingExperienceView.Row(rawValue: selectedIndex) {
                activateExperienceRow(row)
            } else {
                advanceTo(.complete)
            }
        case .complete:
            finishOnboarding()
        }
    }

    func goBackOrSkip() {
        switch step {
        case .welcome:
            handleSkip()
        case .folder:
            goBack(to: .welcome)
        case .profile:
            goBack(to: .folder)
        case .experience:
            goBack(to: .profile)
        case .complete:
            goBack(to: .experience)
        }
    }

    private func goBack(to target: Step) {
        SoundFX.play(.back)
        Haptics.play(.tick)
        step = target
        selectedIndex = 0
        rebuildStep()
        updateHints()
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
           (folderSummaries[active]?.count ?? 0) > 0
        {
            selectedIndex = GameScanner.folderPresets(currentDir: config.gamesDir.first).count + 2
        } else if nextStep == .profile {
            selectedIndex = 1
        } else if nextStep == .experience {
            selectedIndex = OnboardingExperienceView.Row.allCases.count
        } else {
            selectedIndex = 0
        }
        rebuildStep()
        updateHints()
    }

    private func activateExperienceRow(_ row: OnboardingExperienceView.Row) {
        switch row {
        case .fullscreen:
            config.fullscreen.toggle()
            SoundFX.play(config.fullscreen ? .toggleOn : .toggleOff)
            Haptics.play(.tick)
        case .backgroundStyle:
            let all = LauncherBackgroundStyle.allCases
            let next = ((all.firstIndex(of: config.backgroundStyle) ?? 0) + 1) % all.count
            setBackgroundStyle(all[next])
            return
        case .onlineMetadata:
            config.onlineMetadataEnabled.toggle()
            SoundFX.play(config.onlineMetadataEnabled ? .toggleOn : .toggleOff)
            Haptics.play(.tick)
        case .heroBackdrop:
            config.heroBackdropEnabled.toggle()
            SoundFX.play(config.heroBackdropEnabled ? .toggleOn : .toggleOff)
            Haptics.play(.tick)
        case .soundsEnabled:
            config.soundsEnabled.toggle()
            SoundFX.isEnabled = config.soundsEnabled
            if config.soundsEnabled {
                SoundFX.play(.toggleOn)
            }
            Haptics.play(.tick)
        case .hapticsEnabled:
            config.hapticsEnabled.toggle()
            Haptics.isEnabled = config.hapticsEnabled
            SoundFX.play(config.hapticsEnabled ? .toggleOn : .toggleOff)
            if config.hapticsEnabled {
                Haptics.play(.tick)
            }
        }
        onConfigChanged?(config, false)
        experienceView.update(config: config, selectedIndex: selectedIndex, animated: true)
    }

    private func setBackgroundStyle(_ style: LauncherBackgroundStyle) {
        guard config.backgroundStyle != style else { return }
        config.backgroundStyle = style
        SoundFX.play(.check)
        Haptics.play(.tick)
        onConfigChanged?(config, false)
        experienceView.update(config: config, selectedIndex: selectedIndex, animated: true)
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
        onConfigChanged?(config, false)
        startFolderCountScan()
        rebuildStep()
    }

    private func startFolderCountScan() {
        scanTask?.cancel()
        isScanningCounts = true
        let presets = GameScanner.folderPresets(currentDir: config.gamesDir.first)
        let onlyNxnative = config.onlyNxnative
        scanTask = Task {
            let summaries = await GameScanner.scanSummaries(presets: presets, onlyNxnative: onlyNxnative)
            guard !Task.isCancelled else { return }
            self.folderSummaries = summaries
            self.isScanningCounts = false
            if !self.hasUserPickedFolder,
               let current = self.config.gamesDir.first,
               (summaries[current]?.count ?? 0) == 0,
               let best = presets.first(where: { (summaries[$0]?.count ?? 0) > 0 })
            {
                self.config.gamesDir = [best]
                self.onConfigChanged?(self.config, false)
            }
            if self.step == .folder {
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
            contentStack.addArrangedSubview(welcomeView)
            contentStack.setCustomSpacing(24, after: welcomeView)
            let startRow = makeActionRow(title: "Get Started", badge: nil, isPrimary: true, index: 0)
            contentStack.addArrangedSubview(startRow)
            startRow.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
            rowViews.append(startRow)
        case .folder:
            buildFolderStep()
        case .profile:
            buildProfileStep()
        case .experience:
            buildExperienceStep()
        case .complete:
            buildCompleteStep()
        }
        refreshRowSelection()
    }

    private func buildFolderStep() {
        let presets = GameScanner.folderPresets(currentDir: config.gamesDir.first)
        rowViews = folderView.rebuild(
            config: config,
            presets: presets,
            summaries: folderSummaries,
            isScanning: isScanningCounts,
            makeRow: { [weak self] title, badge, highlighted, checkmark, toggle, primary, idx in
                guard let self else {
                    return OnboardingRowView(
                        title: title,
                        badge: badge,
                        badgeHighlighted: highlighted,
                        checkmark: checkmark,
                        toggleState: toggle,
                        isPrimary: primary
                    )
                }
                return makeActionRow(
                    title: title,
                    badge: badge,
                    badgeHighlighted: highlighted,
                    checkmark: checkmark,
                    toggleState: toggle,
                    isPrimary: primary,
                    index: idx
                )
            }
        )
        contentStack.addArrangedSubview(folderView)
        folderView.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
    }

    private func buildProfileStep() {
        profileView.updateProfile(activeProfile)
        contentStack.addArrangedSubview(profileView)
        contentStack.setCustomSpacing(22, after: profileView)

        let customizeRow = makeActionRow(
            title: "Customize Profile", badge: "Optional", isPrimary: false, index: 0
        )
        contentStack.addArrangedSubview(customizeRow)
        customizeRow.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
        rowViews.append(customizeRow)

        let continueRow = makeActionRow(title: "Continue", badge: nil, isPrimary: true, index: 1)
        contentStack.addArrangedSubview(continueRow)
        continueRow.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
        rowViews.append(continueRow)
    }

    private func buildExperienceStep() {
        experienceView.update(config: config, selectedIndex: selectedIndex, animated: false)
        contentStack.addArrangedSubview(experienceView)
        experienceView.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
        contentStack.setCustomSpacing(18, after: experienceView)

        let continueRow = makeActionRow(
            title: "Continue", badge: nil, isPrimary: true, index: OnboardingExperienceView.Row.allCases.count
        )
        contentStack.addArrangedSubview(continueRow)
        continueRow.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
        rowViews.append(continueRow)
    }

    private func buildCompleteStep() {
        updateCompleteSummary()
        contentStack.addArrangedSubview(completeView)
        completeView.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
        contentStack.setCustomSpacing(22, after: completeView)

        let finishRow = makeActionRow(title: "Start Playing", badge: nil, isPrimary: true, index: 0)
        contentStack.addArrangedSubview(finishRow)
        finishRow.widthAnchor.constraint(equalTo: contentStack.widthAnchor).isActive = true
        rowViews.append(finishRow)
    }

    private func updateCompleteSummary() {
        let activeDir = config.gamesDir.first
        let count = activeDir.flatMap { folderSummaries[$0]?.count } ?? 0
        let label = activeDir.map { SettingsConfigController.displayLabel(for: $0) }
        completeView.updateSummary(
            folderLabel: label,
            gameCount: count,
            profile: activeProfile,
            config: config
        )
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
            guard let self, shouldAcceptMouseHover(), selectedIndex != index else { return }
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

    private var selectableRowCount: Int {
        step == .experience ? OnboardingExperienceView.Row.allCases.count + rowViews.count : rowViews.count
    }

    private func shouldAcceptMouseHover() -> Bool {
        let currentMouse = NSEvent.mouseLocation
        if let last = lastMouseLocation,
           hypot(currentMouse.x - last.x, currentMouse.y - last.y) <= 1.0
        {
            return false
        }
        lastMouseLocation = currentMouse
        return true
    }

    private func refreshRowSelection() {
        if step == .experience {
            experienceView.update(config: config, selectedIndex: selectedIndex, animated: false)
            let continueIndex = OnboardingExperienceView.Row.allCases.count
            for (idx, row) in rowViews.enumerated() {
                row.setSelected(idx + continueIndex == selectedIndex)
            }
            return
        }
        for (idx, row) in rowViews.enumerated() {
            row.setSelected(idx == selectedIndex)
        }
    }

    private func updateHints() {
        let backLabel = step == .welcome ? "Skip" : "Back"
        var hints: [(symbol: String, controllerText: String, keyboardText: String, action: (() -> Void)?)] = []
        if step != .welcome {
            hints.append(HintStackBuilder.item(symbol: "dpad", label: "Navigate", key: "Arrows"))
        }
        if step == .experience {
            hints.append(HintStackBuilder.item(symbol: "dpad", label: "Adjust", key: "← →"))
        }
        hints.append(HintStackBuilder.item(symbol: controllerStatus.glyphs.a, label: "Select", key: "Return"))
        hints.append(HintStackBuilder.item(symbol: controllerStatus.glyphs.b, label: backLabel, key: "Esc"))
        HintStackBuilder.populateHintStack(
            hintsStack, hints: hints, isControllerConnected: controllerStatus.connected
        )
    }
}
