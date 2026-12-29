import AppKit

/// Embedded "Save Data" tab inside `SettingsView`, backed by `SaveDataBrowserView`.
final class SaveDataTabView: NSView {
    var onChooseBackupFolder: (() -> Void)?
    var onBackupFolderChanged: ((String?) -> Void)?
    var onRevealInFinder: ((URL) -> Void)? {
        get { browser.onRevealInFinder }
        set { browser.onRevealInFinder = newValue }
    }

    var onToast: ((_ message: String, _ symbol: String) -> Void)? {
        get { browser.onToast }
        set { browser.onToast = newValue }
    }

    var onHintsChanged: (() -> Void)?
    var contextProvider: (() -> (profiles: [PlayerProfile], games: [GameEntry], isGameRunning: Bool))?

    private let stack = NSStackView()
    private let breadcrumbLabel = NSTextField(labelWithString: "")
    private let browser = SaveDataBrowserView()

    private var breadcrumbHeightConstraint: NSLayoutConstraint?
    private var statusHeightConstraint: NSLayoutConstraint?
    private var scrollHeightConstraint: NSLayoutConstraint?

    private var customBackupDir: String?
    private var lastCustomBackupDir: String?

    private static let baseScrollHeight: CGFloat = 460

    var isBackupFolderRowSelected: Bool {
        browser.isOverviewRoot && browser.selectedIndex == 0 && browser.selectedItem?.title == "Backup Location"
    }

    var confirmHintLabel: String {
        guard let item = browser.selectedItem else { return "Select" }
        if item.title == "Backup Location" {
            return "Browse"
        }
        if item.title == "Cancel" {
            return "Cancel"
        }
        return item.showChevron ? "Open" : "Select"
    }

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
        isHidden = true

        stack.orientation = .vertical
        stack.spacing = 8
        stack.alignment = .leading
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        breadcrumbLabel.font = .systemFont(ofSize: 15, weight: .medium)
        breadcrumbLabel.textColor = Theme.mutedText
        breadcrumbLabel.lineBreakMode = .byTruncatingTail
        breadcrumbLabel.translatesAutoresizingMaskIntoConstraints = false

        browser.useSessionCache = true
        browser.showsAllPlayersBreadcrumb = true
        browser.isGameRunningProvider = { [weak self] in self?.contextProvider?().isGameRunning ?? false }
        browser.leadingSectionProvider = { [weak self] reachable in
            self?.makeBackupLocationSection(reachable: reachable)
        }
        browser.onHeaderChanged = { [weak self] header in
            self?.breadcrumbLabel.stringValue = header.breadcrumb
        }
        browser.onStateChanged = { [weak self] in
            self?.onHintsChanged?()
        }

        stack.addArrangedSubview(breadcrumbLabel)
        stack.addArrangedSubview(browser.statusLabel)
        stack.addArrangedSubview(browser.progressBanner)
        stack.addArrangedSubview(browser.scrollView)

        let bcH = breadcrumbLabel.heightAnchor.constraint(equalToConstant: 20)
        let stH = browser.statusLabel.heightAnchor.constraint(equalToConstant: 20)
        let scH = browser.scrollView.heightAnchor.constraint(equalToConstant: Self.baseScrollHeight)
        breadcrumbHeightConstraint = bcH
        statusHeightConstraint = stH
        scrollHeightConstraint = scH

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            breadcrumbLabel.widthAnchor.constraint(equalTo: stack.widthAnchor),
            bcH,
            browser.statusLabel.widthAnchor.constraint(equalTo: stack.widthAnchor),
            stH,
            browser.progressBanner.widthAnchor.constraint(equalTo: stack.widthAnchor),
            browser.scrollView.widthAnchor.constraint(equalTo: stack.widthAnchor),
            scH,
        ])
    }

    func updateScale(_ scale: CGFloat) {
        stack.spacing = round(8 * scale)
        breadcrumbLabel.font = .systemFont(ofSize: round(15 * scale), weight: .medium)
        breadcrumbHeightConstraint?.constant = round(20 * scale)
        statusHeightConstraint?.constant = round(20 * scale)
        scrollHeightConstraint?.constant = round(Self.baseScrollHeight * scale)
        browser.updateScale(scale)
    }

    func configure(customBackupDir: String?) {
        let changed = self.customBackupDir != customBackupDir
        self.customBackupDir = customBackupDir
        if let dir = customBackupDir, !dir.isEmpty {
            lastCustomBackupDir = dir
        }
        if changed {
            browser.invalidateCache()
        }
    }

    func activate() {
        let ctx = contextProvider?() ?? (profiles: [], games: [], isGameRunning: false)
        browser.present(scope: .allPlayers(ctx.profiles, ctx.games), customBackupDir: customBackupDir)
    }

    func deactivate() {
        browser.cancelWork()
    }

    func updateBackupFolder(_ path: String?) {
        if let path, !path.isEmpty {
            lastCustomBackupDir = path
            customBackupDir = path
        } else {
            customBackupDir = nil
        }
        browser.updateBackupFolder(customBackupDir, reloadIfVisible: !isHidden)
    }

    func invalidateCache() {
        browser.invalidateCache()
    }

    func moveSelection(_ delta: Int) {
        browser.moveSelection(delta)
    }

    func cycleCurrentRow(step: Int, isRepeat: Bool = false) {
        guard !isRepeat, !browser.isBusy, isBackupFolderRowSelected else { return }
        if customBackupDir != nil {
            lastCustomBackupDir = customBackupDir
            customBackupDir = nil
        } else if let prev = lastCustomBackupDir {
            customBackupDir = prev
        } else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        SoundFX.play(.check)
        Haptics.play(.tick)
        onBackupFolderChanged?(customBackupDir)
        browser.updateBackupFolder(customBackupDir, reloadIfVisible: true)
    }

    func confirmCurrentRow() {
        browser.confirmCurrentRow()
    }

    func handleBack() -> Bool {
        browser.handleBack()
    }

    private func makeBackupLocationSection(reachable: Bool) -> SaveDataSectionBuilder.Section {
        let hasCustom = (customBackupDir?.isEmpty == false)
        let label = SettingsConfigController.backupLocationLabel(for: customBackupDir)
        let tint: NSColor = (hasCustom && !reachable) ? Theme.lowBattery : Theme.nxWhite
        let item = SaveDataBrowserView.RowItem(
            title: "Backup Location",
            subtitle: label,
            badge: hasCustom ? (reachable ? "Connected" : "Offline") : "Default",
            artwork: .symbol("externaldrive.fill", tint: tint),
            showChevron: true,
            accent: false,
            note: "Press Return to browse, or Left/Right to toggle between default and custom backup folder.",
            onActivate: { [weak self] in
                SoundFX.play(.check)
                Haptics.play(.tick)
                self?.onChooseBackupFolder?()
            }
        )
        return SaveDataSectionBuilder.Section(title: "BACKUP LOCATION", items: [item])
    }
}
