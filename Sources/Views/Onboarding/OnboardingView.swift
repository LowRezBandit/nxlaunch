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

    private let modalShell = ModalCardOverlayView(scrimAlpha: 0.70, dismissOnBackdropClick: false)

    private var card: NSView {
        modalShell.card
    }

    private let stepLabel = NSTextField(labelWithString: "")
    private let stepDotsStack = NSStackView()
    private var stepDots: [NSView] = []
    private var stepDotWidthConstraints: [NSLayoutConstraint] = []
    private var stepDotHeightConstraints: [NSLayoutConstraint] = []
    private var currentScale: CGFloat = 1.0
    private var cardWidthConstraint: NSLayoutConstraint?
    private var stepTopConstraint: NSLayoutConstraint?
    private var stepLeadingConstraint: NSLayoutConstraint?
    private var skipTrailingConstraint: NSLayoutConstraint?
    private var contentTopConstraint: NSLayoutConstraint?
    private var contentLeadingConstraint: NSLayoutConstraint?
    private var contentTrailingConstraint: NSLayoutConstraint?
    private var hintsTopConstraint: NSLayoutConstraint?
    private var hintsBottomConstraint: NSLayoutConstraint?
    private let skipButton = PointingHandButton()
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
    private var mouseGuard = MouseJitterGuard()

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
        mouseGuard.reset()
        applyScaleIfNeeded()
    }

    private func setup() {
        isHidden = true
        modalShell.install(in: self)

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
            let wC = dot.widthAnchor.constraint(equalToConstant: 20)
            let hC = dot.heightAnchor.constraint(equalToConstant: 6)
            wC.isActive = true
            hC.isActive = true
            stepDotWidthConstraints.append(wC)
            stepDotHeightConstraints.append(hC)
            stepDotsStack.addArrangedSubview(dot)
            stepDots.append(dot)
        }

        skipButton.bezelStyle = .regularSquare
        skipButton.isBordered = false
        skipButton.title = "Skip"
        skipButton.font = .systemFont(ofSize: 14, weight: .medium)
        skipButton.restTintColor = NSColor(white: 1.0, alpha: 0.55)
        skipButton.hoverTintColor = .white
        skipButton.contentTintColor = NSColor(white: 1.0, alpha: 0.55)
        skipButton.target = self
        skipButton.action = #selector(handleSkip)
        skipButton.translatesAutoresizingMaskIntoConstraints = false

        contentStack.wantsLayer = true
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

        let cardW = card.widthAnchor.constraint(equalToConstant: 720)
        let stepTop = stepLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 24)
        let stepLead = stepLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 32)
        let skipTrail = skipButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -28)
        let contentTop = contentStack.topAnchor.constraint(equalTo: stepLabel.bottomAnchor, constant: 24)
        let contentLead = contentStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 32)
        let contentTrail = contentStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -32)
        let hintsTop = hintsStack.topAnchor.constraint(equalTo: contentStack.bottomAnchor, constant: 24)
        let hintsBot = hintsStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -24)

        cardWidthConstraint = cardW
        stepTopConstraint = stepTop
        stepLeadingConstraint = stepLead
        skipTrailingConstraint = skipTrail
        contentTopConstraint = contentTop
        contentLeadingConstraint = contentLead
        contentTrailingConstraint = contentTrail
        hintsTopConstraint = hintsTop
        hintsBottomConstraint = hintsBot

        NSLayoutConstraint.activate([
            cardW,

            stepTop,
            stepLead,

            stepDotsStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            stepDotsStack.centerYAnchor.constraint(equalTo: stepLabel.centerYAnchor),

            skipTrail,
            skipButton.centerYAnchor.constraint(equalTo: stepLabel.centerYAnchor),

            contentTop,
            contentLead,
            contentTrail,

            hintsTop,
            hintsStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            hintsBot,
        ])
    }

    private func applyScaleIfNeeded() {
        let scale = UIScale.factor(for: bounds.size)
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale

        let targetW = round(720 * scale)
        cardWidthConstraint?.constant = bounds.width > 0 ? min(targetW, bounds.width - 64) : targetW
        stepLabel.font = .systemFont(ofSize: round(13 * scale), weight: .semibold)
        stepDotsStack.spacing = round(6 * scale)
        for i in stepDots.indices {
            stepDots[i].layer?.cornerRadius = round(3 * scale)
            if i < stepDotWidthConstraints.count {
                stepDotWidthConstraints[i].constant = round(20 * scale)
            }
            if i < stepDotHeightConstraints.count {
                stepDotHeightConstraints[i].constant = round(6 * scale)
            }
        }
        skipButton.font = .systemFont(ofSize: round(14 * scale), weight: .medium)
        contentStack.spacing = round(12 * scale)
        hintsStack.spacing = round(20 * scale)

        stepTopConstraint?.constant = round(24 * scale)
        stepLeadingConstraint?.constant = round(32 * scale)
        skipTrailingConstraint?.constant = -round(28 * scale)
        contentTopConstraint?.constant = round(24 * scale)
        contentLeadingConstraint?.constant = round(32 * scale)
        contentTrailingConstraint?.constant = -round(32 * scale)
        hintsTopConstraint?.constant = round(24 * scale)
        hintsBottomConstraint?.constant = -round(24 * scale)

        welcomeView.updateScale(scale)
        folderView.updateScale(scale)
        profileView.updateScale(scale)
        experienceView.updateScale(scale)
        completeView.updateScale(scale)
        for view in contentStack.arrangedSubviews {
            if let row = view as? OnboardingRowView {
                row.updateScale(scale)
            }
        }
        updateHints()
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
        mouseGuard.reset()

        rebuildStep()
        updateHints()
        startFolderCountScan()
        modalShell.present(in: self)
    }

    func dismiss() {
        scanTask?.cancel()
        modalShell.dismiss(from: self)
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
        rebuildStep(transition: .back)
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
        rebuildStep(transition: .forward)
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

    private func rebuildStep(transition: ModalTransitionDirection? = nil) {
        if let transition, window != nil, !isHidden {
            contentStack.layer?.animateContentTransition(direction: transition)
        }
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
        row.updateScale(currentScale)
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
        mouseGuard.shouldAcceptHover()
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
            hintsStack,
            hints: hints,
            isControllerConnected: controllerStatus.connected,
            fontSize: round(18 * currentScale),
            glyphSize: round(24 * currentScale)
        )
    }
}
