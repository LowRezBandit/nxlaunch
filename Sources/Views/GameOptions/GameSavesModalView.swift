import AppKit

/// Console-style **Save Data** modal backed by `SaveDataBrowserView`.
/// Supports per-game (all players/slots), per-profile, and all-players views.
final class GameSavesModalView: NSView {
    var onClose: (() -> Void)?
    var onRevealInFinder: ((URL) -> Void)? {
        get { browser.onRevealInFinder }
        set { browser.onRevealInFinder = newValue }
    }

    var onToast: ((_ message: String, _ symbol: String) -> Void)? {
        get { browser.onToast }
        set { browser.onToast = newValue }
    }

    private let modalShell = ModalCardOverlayView(scrimAlpha: 0.70, dismissOnBackdropClick: false)

    private var card: NSView {
        modalShell.card
    }

    private let headerTitleStack = NSStackView()
    private let headerIconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "Save Data")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let closeButton = ModalCloseButton(accessibilityDescription: "Close Save Data")
    private let browser = SaveDataBrowserView()
    private let noteDivider = NSView()
    private let noteLabel = NSTextField(wrappingLabelWithString: "")
    private let hintsStack = NSStackView()

    private var currentScale: CGFloat = 1.0
    private var scaledConstraints: [String: NSLayoutConstraint] = [:]
    private var isGameRunning = false
    private var controllerStatus = ControllerStatus(connected: false, glyphs: ControllerGlyphs())

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        isHidden = true
        modalShell.install(in: self)

        titleLabel.font = .systemFont(ofSize: 28, weight: .semibold)
        titleLabel.textColor = Theme.nxWhite
        titleLabel.alignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        subtitleLabel.font = .systemFont(ofSize: 15, weight: .regular)
        subtitleLabel.textColor = Theme.mutedText
        subtitleLabel.alignment = .center
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false

        closeButton.onClose = { [weak self] in self?.onClose?() }

        noteDivider.wantsLayer = true
        noteDivider.layer?.backgroundColor = Theme.subtleBorder.cgColor
        noteDivider.translatesAutoresizingMaskIntoConstraints = false

        noteLabel.font = .systemFont(ofSize: 14, weight: .regular)
        noteLabel.textColor = Theme.mutedText
        noteLabel.maximumNumberOfLines = 2
        noteLabel.lineBreakMode = .byWordWrapping
        noteLabel.isSelectable = false
        noteLabel.translatesAutoresizingMaskIntoConstraints = false

        hintsStack.orientation = .horizontal
        hintsStack.spacing = 20
        hintsStack.alignment = .centerY
        hintsStack.translatesAutoresizingMaskIntoConstraints = false

        headerIconView.imageScaling = .scaleProportionallyUpOrDown
        headerIconView.wantsLayer = true
        headerIconView.layer?.cornerRadius = 8
        headerIconView.layer?.cornerCurve = .continuous
        headerIconView.layer?.masksToBounds = true
        headerIconView.isHidden = true
        headerIconView.translatesAutoresizingMaskIntoConstraints = false

        headerTitleStack.orientation = .horizontal
        headerTitleStack.spacing = 12
        headerTitleStack.alignment = .centerY
        headerTitleStack.translatesAutoresizingMaskIntoConstraints = false
        headerTitleStack.addArrangedSubview(headerIconView)
        headerTitleStack.addArrangedSubview(titleLabel)

        browser.isGameRunningProvider = { [weak self] in self?.isGameRunning ?? false }
        browser.onHeaderChanged = { [weak self] header in
            guard let self else { return }
            if let game = header.iconGame {
                headerIconView.image = GameSavesModalLayout.loadGameIcon(for: game)
                headerIconView.isHidden = false
            } else {
                headerIconView.image = nil
                headerIconView.isHidden = true
            }
            titleLabel.stringValue = header.title
            subtitleLabel.stringValue = header.subtitle
        }
        browser.onSelectionChanged = { [weak self] note in
            self?.noteLabel.stringValue = note
        }
        browser.onStateChanged = { [weak self] in
            self?.updateHints()
        }

        [headerTitleStack, subtitleLabel, closeButton, browser.statusLabel, browser.progressBanner, browser.scrollView, noteDivider, noteLabel, hintsStack]
            .forEach { card.addSubview($0) }

        let cardW = card.widthAnchor.constraint(equalToConstant: 780)
        let cardMaxH = card.heightAnchor.constraint(lessThanOrEqualTo: heightAnchor, constant: -64)
        let titleTop = headerTitleStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 24)
        let iconW = headerIconView.widthAnchor.constraint(equalToConstant: 34)
        let iconH = headerIconView.heightAnchor.constraint(equalToConstant: 34)
        let closeTrail = closeButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -24)
        let scrollH = browser.scrollView.heightAnchor.constraint(equalToConstant: 360)
        let hintsBot = hintsStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -22)
        let noteMinH = noteLabel.heightAnchor.constraint(greaterThanOrEqualToConstant: 20)
        scaledConstraints = [
            "cardW": cardW, "cardMaxH": cardMaxH, "titleTop": titleTop,
            "closeTrail": closeTrail, "scrollH": scrollH, "hintsBot": hintsBot,
            "iconW": iconW, "iconH": iconH, "noteMinH": noteMinH,
        ]

        NSLayoutConstraint.activate([
            cardW, cardMaxH,
            titleTop,
            headerTitleStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            headerTitleStack.trailingAnchor.constraint(lessThanOrEqualTo: closeButton.leadingAnchor, constant: -12),
            iconW, iconH,
            closeButton.centerYAnchor.constraint(equalTo: headerTitleStack.centerYAnchor),
            closeTrail,
            subtitleLabel.topAnchor.constraint(equalTo: headerTitleStack.bottomAnchor, constant: 4),
            subtitleLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 32),
            subtitleLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -32),
            browser.statusLabel.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 10),
            browser.statusLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 32),
            browser.statusLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -32),
            browser.progressBanner.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 8),
            browser.progressBanner.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 32),
            browser.progressBanner.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -32),
            browser.scrollView.topAnchor.constraint(equalTo: browser.progressBanner.bottomAnchor, constant: 10),
            browser.scrollView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 32),
            browser.scrollView.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -32),
            scrollH,
            noteDivider.topAnchor.constraint(equalTo: browser.scrollView.bottomAnchor, constant: 14),
            noteDivider.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 32),
            noteDivider.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -32),
            noteDivider.heightAnchor.constraint(equalToConstant: 1),
            noteLabel.topAnchor.constraint(equalTo: noteDivider.bottomAnchor, constant: 10),
            noteLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 32),
            noteLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -32),
            noteMinH,
            hintsStack.topAnchor.constraint(equalTo: noteLabel.bottomAnchor, constant: 14),
            hintsStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            hintsBot,
        ])
    }

    override func layout() {
        super.layout()
        let scale = UIScale.factor(for: bounds.size)
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale
        GameSavesModalLayout.applyScale(
            scale,
            to: .init(
                card: card, viewportWidth: bounds.width, scaledConstraints: scaledConstraints,
                titleLabel: titleLabel, subtitleLabel: subtitleLabel, statusLabel: browser.statusLabel,
                noteLabel: noteLabel, closeButton: closeButton, progressBanner: browser.progressBanner,
                scrollView: browser.scrollView, noteDivider: noteDivider, rowsStack: browser.rowsStack,
                hintsStack: hintsStack
            )
        )
        headerIconView.layer?.cornerRadius = round(8 * scale)
        headerTitleStack.spacing = round(12 * scale)
        browser.updateScale(scale)
        updateHints()
    }

    func present(
        for game: GameEntry,
        profiles: [PlayerProfile],
        customBackupDir: String?,
        controllerStatus: ControllerStatus,
        isGameRunning: Bool
    ) {
        reveal(scope: .game(game, profiles), customBackupDir: customBackupDir, controllerStatus: controllerStatus, isGameRunning: isGameRunning)
    }

    func presentAllPlayers(
        profiles: [PlayerProfile],
        games: [GameEntry],
        customBackupDir: String?,
        controllerStatus: ControllerStatus,
        isGameRunning: Bool
    ) {
        reveal(scope: .allPlayers(profiles, games), customBackupDir: customBackupDir, controllerStatus: controllerStatus, isGameRunning: isGameRunning)
    }

    func present(
        for profile: PlayerProfile,
        games: [GameEntry],
        allProfiles: [PlayerProfile] = [],
        customBackupDir: String?,
        controllerStatus: ControllerStatus,
        isGameRunning: Bool
    ) {
        reveal(scope: .profile(profile, games, allProfiles.isEmpty ? [profile] : allProfiles), customBackupDir: customBackupDir, controllerStatus: controllerStatus, isGameRunning: isGameRunning)
    }

    private func reveal(
        scope: SaveDataBrowserView.Scope,
        customBackupDir: String?,
        controllerStatus: ControllerStatus,
        isGameRunning: Bool
    ) {
        self.controllerStatus = controllerStatus
        self.isGameRunning = isGameRunning
        modalShell.present(in: self)
        browser.present(scope: scope, customBackupDir: customBackupDir)
        updateHints()
    }

    func updateBackupFolder(_ path: String?) {
        browser.updateBackupFolder(path)
    }

    func updateControllerStatus(_ status: ControllerStatus) {
        controllerStatus = status
        updateHints()
    }

    func setScrimVisible(_ visible: Bool) {
        modalShell.setScrimVisible(visible)
    }

    func dismiss() {
        browser.cancelWork()
        modalShell.dismiss(from: self)
    }

    func moveSelection(_ delta: Int) {
        browser.moveSelection(delta)
    }

    func confirmCurrentRow() {
        browser.confirmCurrentRow()
    }

    func handleBack() -> Bool {
        browser.handleBack()
    }

    private func updateHints() {
        GameSavesModalLayout.populateHints(
            in: hintsStack, isBusy: browser.isBusy, isOverviewRoot: browser.isOverviewRoot,
            status: controllerStatus, scale: currentScale
        )
    }
}
