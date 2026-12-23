import AppKit

/// "Display & Audio" settings tab: fullscreen, resolution, refresh rate, HDR, audio output, and UI sounds.
///
/// Left/Right on Resolution / Refresh Rate / Output Device only stages a pending change;
/// A / Return applies it and asks the host (via `onRequestConfirmation`) to run the
/// keep-or-revert countdown.
final class VideoOptionsView: NSView {
    enum Row: Int, CaseIterable {
        case fullscreen
        case resolution
        case refreshRate
        case hdr
        case soundOutput
        case uiSounds
        case restoreOnQuit
        case revertNow
    }

    var displayManager: DisplayManager? {
        get { controller.displayManager }
        set { controller.displayManager = newValue }
    }

    var audioOutputManager: AudioOutputManager? {
        get { controller.audioOutputManager }
        set { controller.audioOutputManager = newValue }
    }

    var screenProvider: (() -> NSScreen?)? {
        get { controller.screenProvider }
        set { controller.screenProvider = newValue }
    }

    var onToggleFullscreen: (() -> Void)?
    var onToggleUISounds: (() -> Void)?
    var onToggleRestoreOnQuit: (() -> Void)?

    var onDisplayPreferenceConfirmed: ((SavedDisplayPreference) -> Void)? {
        get { controller.onDisplayPreferenceConfirmed }
        set { controller.onDisplayPreferenceConfirmed = newValue }
    }

    var onAudioPreferenceConfirmed: ((SavedAudioPreference) -> Void)? {
        get { controller.onAudioPreferenceConfirmed }
        set { controller.onAudioPreferenceConfirmed = newValue }
    }

    var onPreferencesCleared: ((DisplayIdentity?) -> Void)? {
        get { controller.onPreferencesCleared }
        set { controller.onPreferencesCleared = newValue }
    }

    /// Host shows a keep/revert countdown and calls the completion with `true` to keep.
    var onRequestConfirmation: ((_ title: String, _ detail: String, _ completion: @escaping (Bool) -> Void) -> Void)? {
        get { controller.onRequestConfirmation }
        set { controller.onRequestConfirmation = newValue }
    }

    var onHintsChanged: (() -> Void)? {
        didSet { controller.onHintsChanged = onHintsChanged }
    }

    var fullscreen = true {
        didSet { refreshRows(animated: true) }
    }

    var soundsEnabled = true {
        didSet { refreshRows(animated: true) }
    }

    var restoreOnQuit = true {
        didSet { refreshRows(animated: true) }
    }

    private let controller = VideoOptionsController()
    private let infoLabel = NSTextField(labelWithString: "")
    private let statusLabel = NSTextField(labelWithString: "")
    private let stack = NSStackView()
    private var rowViews: [SettingsRowView] = []
    private var sectionHeaders: [ModalSectionHeaderLabel] = []
    private var infoHeightConstraint: NSLayoutConstraint?
    private var statusHeightConstraint: NSLayoutConstraint?
    private var currentScale: CGFloat = 1.0
    private var selectedRow = 0
    private var mouseGuard = MouseJitterGuard()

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
        controller.onStateChanged = { [weak self] animated in
            self?.refreshRows(animated: animated)
        }

        stack.orientation = .vertical
        stack.spacing = 12
        stack.alignment = .leading
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        infoLabel.font = .systemFont(ofSize: 15, weight: .medium)
        infoLabel.textColor = Theme.mutedText
        infoLabel.lineBreakMode = .byTruncatingTail
        infoLabel.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.font = .systemFont(ofSize: 14, weight: .medium)
        statusLabel.textColor = Theme.mutedText
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        stack.addArrangedSubview(infoLabel)
        stack.setCustomSpacing(18, after: infoLabel)

        let sections: [(header: String, rows: [(Row, String)])] = [
            (
                "DISPLAY",
                [(.fullscreen, "Fullscreen Mode"), (.resolution, "Resolution"), (.refreshRate, "Refresh Rate"), (.hdr, "HDR")]
            ),
            ("AUDIO", [(.soundOutput, "Output Device"), (.uiSounds, "UI Sounds")]),
            (
                "SAFETY",
                [(.restoreOnQuit, "Restore Display on Quit"), (.revertNow, "Revert to Desktop Settings")]
            ),
        ]

        for (sectionIndex, section) in sections.enumerated() {
            let header = ModalSectionHeaderLabel(section.header)
            sectionHeaders.append(header)
            if sectionIndex > 0, let prev = rowViews.last {
                stack.setCustomSpacing(18, after: prev)
            }
            stack.addArrangedSubview(header)
            stack.setCustomSpacing(8, after: header)
            for (row, title) in section.rows {
                let rowView = makeRowView(row: row, title: title)
                stack.addArrangedSubview(rowView)
                rowView.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
                rowViews.append(rowView)
            }
        }

        stack.setCustomSpacing(14, after: rowViews[rowViews.count - 1])
        stack.addArrangedSubview(statusLabel)

        let infoH = infoLabel.heightAnchor.constraint(equalToConstant: 20)
        let statusH = statusLabel.heightAnchor.constraint(equalToConstant: 18)
        infoHeightConstraint = infoH
        statusHeightConstraint = statusH
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            infoLabel.widthAnchor.constraint(equalTo: stack.widthAnchor),
            // Fixed heights so loading / error text never shifts adjacent rows.
            infoH,
            statusLabel.widthAnchor.constraint(equalTo: stack.widthAnchor),
            statusH,
        ])

        refreshRows(animated: false)
    }

    func updateScale(_ scale: CGFloat) {
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale
        stack.spacing = round(12 * scale)
        stack.setCustomSpacing(round(18 * scale), after: infoLabel)
        infoLabel.font = .systemFont(ofSize: round(15 * scale), weight: .medium)
        statusLabel.font = .systemFont(ofSize: round(14 * scale), weight: .medium)
        infoHeightConstraint?.constant = round(20 * scale)
        statusHeightConstraint?.constant = round(18 * scale)
        for header in sectionHeaders {
            header.updateScale(scale)
        }
        for row in rowViews {
            row.updateScale(scale)
        }
    }

    private func makeRowView(row: Row, title: String) -> SettingsRowView {
        let rowView = SettingsRowView(title: title)
        let rowIndex = row.rawValue
        rowView.onSelect = { [weak self] in
            guard let self, mouseGuard.shouldAcceptHover() else { return false }
            if selectedRow != rowIndex {
                selectedRow = rowIndex
                SoundFX.play(.hover)
                refreshRows(animated: true)
                onHintsChanged?()
            }
            return true
        }
        rowView.onActivate = { [weak self] in
            guard let self else { return }
            selectedRow = rowIndex
            confirmCurrentRow()
        }
        return rowView
    }

    // MARK: - Lifecycle

    /// Called when the tab becomes visible.
    func activate() {
        mouseGuard.reset()
        rowViews.forEach { $0.clearHover() }
        controller.resetForActivation()
    }

    /// Called when the tab is hidden or Settings closes; discards staged (unapplied) changes.
    func deactivate() {
        controller.discardPendingChanges()
    }

    func resetSelection() {
        selectedRow = 0
    }

    /// Re-reads the display and audio output state; keeps the last values on screen while refreshing.
    func reload() {
        controller.reload()
    }

    func reloadAudio() {
        controller.reloadAudio()
    }

    // MARK: - Input

    func moveSelection(_ delta: Int) {
        let next = selectedRow + delta
        guard next >= 0, next < rowViews.count else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        selectedRow = next
        mouseGuard.reset()
        rowViews.forEach { $0.clearHover() }
        SoundFX.play(.hover)
        Haptics.play(.tick)
        refreshRows(animated: true)
        rowViews[selectedRow].scrollToVisible(rowViews[selectedRow].bounds.insetBy(dx: 0, dy: -8))
        onHintsChanged?()
    }

    func cycleCurrentRow(step: Int, isRepeat: Bool = false) {
        guard let row = Row(rawValue: selectedRow) else { return }
        switch row {
        case .resolution:
            controller.stageResolution(step: step)
        case .refreshRate:
            controller.stageRefreshRate(step: step)
        case .soundOutput:
            controller.stageSoundOutput(step: step)
        case .fullscreen, .hdr, .uiSounds, .restoreOnQuit:
            guard !isRepeat else { return }
            confirmCurrentRow()
        case .revertNow:
            break
        }
    }

    func confirmCurrentRow() {
        guard let row = Row(rawValue: selectedRow) else { return }
        switch row {
        case .fullscreen:
            onToggleFullscreen?()
        case .resolution, .refreshRate, .soundOutput:
            controller.applyPendingChanges(from: row)
        case .hdr:
            controller.toggleHDR()
        case .uiSounds:
            onToggleUISounds?()
        case .restoreOnQuit:
            onToggleRestoreOnQuit?()
        case .revertNow:
            controller.revertToDesktop()
        }
    }

    var confirmHintLabel: String {
        switch Row(rawValue: selectedRow) {
        case .resolution, .refreshRate, .soundOutput:
            "Apply"
        case .revertNow:
            "Revert"
        default:
            "Toggle"
        }
    }

    // MARK: - Rendering

    private func refreshRows(animated: Bool) {
        guard rowViews.count == Row.allCases.count else { return }
        let state = controller.loadedState
        let activity = controller.activity
        let busy = activity != nil

        switch controller.phase {
        case .loading:
            infoLabel.stringValue = "Detecting display…"
        case let .failed(message):
            infoLabel.stringValue = message
        case let .loaded(state):
            let hdrText = state.hdrSupported ? (state.hdrEnabled ? "HDR On" : "HDR Off") : "SDR"
            let modeText = state.current?.consoleLabel ?? "Unknown mode"
            infoLabel.stringValue = "\(controller.displayName) · \(modeText) · \(hdrText)"
        }

        let placeholder = switch controller.phase {
        case .loading: "Loading…"
        case .failed: "Unavailable"
        case .loaded: "Unknown"
        }
        let effective = controller.effectiveOption
        let pendingSuffix = controller.pendingOption != nil ? "  (Press A to Apply)" : ""

        let fullscreenRow = rowViews[Row.fullscreen.rawValue]
        fullscreenRow.configure(
            isOn: fullscreen, selected: selectedRow == Row.fullscreen.rawValue, animated: animated
        )
        fullscreenRow.setEnabled(true)

        configureStepRow(
            .resolution,
            text: activity == .resolution
                ? "Applying…"
                : effective.map { ($0.resolution.consoleLabel) + pendingSuffix } ?? placeholder,
            enabled: state != nil && !busy
        )
        configureStepRow(
            .refreshRate,
            text: activity == .refreshRate
                ? "Applying…"
                : effective.map { ($0.refreshLabel) + pendingSuffix } ?? placeholder,
            enabled: state != nil && !busy
        )

        let hdrRow = rowViews[Row.hdr.rawValue]
        if activity == .hdr {
            hdrRow.configure(text: "Applying…", selected: selectedRow == Row.hdr.rawValue)
            hdrRow.setEnabled(true)
        } else if let state, state.hdrSupported {
            hdrRow.configure(isOn: state.hdrEnabled, selected: selectedRow == Row.hdr.rawValue, animated: animated)
            hdrRow.setEnabled(!busy)
        } else {
            hdrRow.configure(
                text: state == nil ? placeholder : "Not Supported",
                selected: selectedRow == Row.hdr.rawValue
            )
            hdrRow.setEnabled(false)
        }

        let audioState = controller.audioState
        let pendingAudioDevice = controller.pendingAudioDevice
        let effectiveAudio = pendingAudioDevice ?? audioState?.currentDevice
        let audioSuffix = pendingAudioDevice != nil ? "  (Press A to Apply)" : ""
        let audioText: String = if activity == .soundOutput {
            "Applying…"
        } else if let effectiveAudio {
            effectiveAudio.name + audioSuffix
        } else if audioState == nil {
            "Loading…"
        } else {
            "No Output Devices"
        }
        configureStepRow(
            .soundOutput,
            text: audioText,
            enabled: !(audioState?.devices.isEmpty ?? true) && !busy
        )

        let soundsRow = rowViews[Row.uiSounds.rawValue]
        soundsRow.configure(
            isOn: soundsEnabled, selected: selectedRow == Row.uiSounds.rawValue, animated: animated
        )
        soundsRow.setEnabled(true)

        let restoreRow = rowViews[Row.restoreOnQuit.rawValue]
        restoreRow.configure(
            isOn: restoreOnQuit, selected: selectedRow == Row.restoreOnQuit.rawValue, animated: animated
        )
        restoreRow.setEnabled(true)

        let revertRow = rowViews[Row.revertNow.rawValue]
        let hasSnapshot = controller.hasSnapshot
        revertRow.configure(
            text: activity == .revertNow ? "Restoring…" : (hasSnapshot ? "Revert Now" : "No Changes"),
            selected: selectedRow == Row.revertNow.rawValue
        )
        revertRow.setEnabled(activity == .revertNow || (hasSnapshot && !busy))

        refreshStatusLabel(activity: activity)
    }

    private func refreshStatusLabel(activity: VideoOptionsView.Row?) {
        if let errorMessage = controller.errorMessage {
            statusLabel.textColor = Theme.lowBattery
            statusLabel.stringValue = errorMessage
        } else if activity == .soundOutput {
            statusLabel.textColor = Theme.mutedText
            statusLabel.stringValue = "Switching audio output device…"
        } else if activity != nil {
            statusLabel.textColor = Theme.mutedText
            statusLabel.stringValue = "Applying display change… the screen may flicker."
        } else if let pendingOption = controller.pendingOption {
            statusLabel.textColor = Theme.nxWhite
            statusLabel.stringValue = "Pending: \(pendingOption.consoleLabel) — select Apply to switch"
        } else if let pendingAudioDevice = controller.pendingAudioDevice {
            statusLabel.textColor = Theme.nxWhite
            statusLabel.stringValue = "Pending: \(pendingAudioDevice.name) — select Apply to switch"
        } else {
            statusLabel.textColor = Theme.mutedText
            statusLabel.stringValue = "Changes last until logout and ask for confirmation before keeping."
        }
    }

    private func configureStepRow(_ row: Row, text: String, enabled: Bool) {
        let rowView = rowViews[row.rawValue]
        rowView.configure(
            text: text,
            steppable: true,
            selected: selectedRow == row.rawValue,
            onStep: { [weak self] step in
                guard let self else { return }
                selectedRow = row.rawValue
                cycleCurrentRow(step: step)
                onHintsChanged?()
            }
        )
        rowView.setEnabled(enabled || controller.activity == row)
    }
}
