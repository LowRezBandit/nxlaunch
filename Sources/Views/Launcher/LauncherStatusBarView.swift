import AppKit
import IOKit.ps
import Network

final class LauncherStatusBarView: NSView {
    var onOpenSettings: (() -> Void)?
    var onOpenProfile: (() -> Void)?
    var onNotificationExpandedChanged: ((Bool) -> Void)? {
        didSet { profileAvatarButton.onNotificationExpandedChanged = onNotificationExpandedChanged }
    }

    let profileAvatarButton = ProfileAvatarBadgeView()
    private let headerStatusStack = NSStackView()
    private let wifiIconView = NSImageView()
    private let macBatteryStack = NSStackView()
    private let macBatteryIconView = NSImageView()
    private let macBatteryLabel = NSTextField(labelWithString: "")
    private let settingsButton = StatusBarIconButton(symbolName: "gearshape.fill", tooltip: "Settings (,)")
    private let clockLabel = NSTextField(labelWithString: "")

    private var clockTimer: DispatchSourceTimer?
    private let clockFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter
    }()

    private var batteryDisplayMode: BatteryDisplayMode = .battery
    private var pathMonitor: NWPathMonitor?
    private var currentScale: CGFloat = 1.0
    private var profileLeadingConstraint: NSLayoutConstraint?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
        startClock()
        startClockObservers()
        startNetworkMonitor()
        updateMacBatteryStatus()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        clockTimer?.cancel()
        clockTimer = nil
        pathMonitor?.cancel()
        pathMonitor = nil
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false

        clockLabel.font = .monospacedDigitSystemFont(ofSize: 20, weight: .medium)
        clockLabel.textColor = Theme.nxWhite.withAlphaComponent(0.90)
        clockLabel.translatesAutoresizingMaskIntoConstraints = false

        wifiIconView.image = NSImage(systemSymbolName: "wifi", accessibilityDescription: nil)
        wifiIconView.contentTintColor = Theme.nxWhite.withAlphaComponent(0.90)
        wifiIconView.symbolConfiguration = .init(pointSize: 19, weight: .medium)

        macBatteryIconView.contentTintColor = Theme.nxWhite.withAlphaComponent(0.90)
        macBatteryIconView.symbolConfiguration = .init(pointSize: 21, weight: .medium)
        macBatteryLabel.font = .monospacedDigitSystemFont(ofSize: 18, weight: .medium)
        macBatteryLabel.textColor = Theme.nxWhite.withAlphaComponent(0.90)
        macBatteryStack.orientation = .horizontal
        macBatteryStack.spacing = 6
        macBatteryStack.alignment = .centerY
        macBatteryStack.addArrangedSubview(macBatteryIconView)
        macBatteryStack.addArrangedSubview(macBatteryLabel)
        macBatteryStack.isHidden = true

        profileAvatarButton.onActivate = { [weak self] in self?.onOpenProfile?() }

        settingsButton.onActivate = { [weak self] in self?.onOpenSettings?() }

        headerStatusStack.orientation = .horizontal
        headerStatusStack.spacing = 18
        headerStatusStack.alignment = .centerY
        headerStatusStack.translatesAutoresizingMaskIntoConstraints = false
        headerStatusStack.addArrangedSubview(wifiIconView)
        headerStatusStack.addArrangedSubview(macBatteryStack)
        headerStatusStack.addArrangedSubview(settingsButton)
        headerStatusStack.addArrangedSubview(clockLabel)
        addSubview(headerStatusStack)

        NSLayoutConstraint.activate([
            headerStatusStack.trailingAnchor.constraint(equalTo: trailingAnchor),
            headerStatusStack.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    /// Installs the profile pill inside `host` (rather than `self`) so it can elevate cleanly above modal scrims while notifying.
    func installProfilePill(in host: NSView) {
        host.addSubview(profileAvatarButton, positioned: .above, relativeTo: self)
        let profileLeading = profileAvatarButton.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: 48)
        profileLeadingConstraint = profileLeading
        NSLayoutConstraint.activate([
            profileLeading,
            profileAvatarButton.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    func pauseClock() {
        clockTimer?.cancel()
        clockTimer = nil
    }

    func resumeClock() {
        updateClock()
        guard clockTimer == nil else { return }
        startClock()
    }

    func setBatteryDisplayMode(_ mode: BatteryDisplayMode) {
        batteryDisplayMode = mode
        updateMacBatteryStatus()
    }

    var avatarTrailingAnchor: NSLayoutXAxisAnchor {
        profileAvatarButton.trailingAnchor
    }

    var idleProfilePillWidth: CGFloat {
        profileAvatarButton.idleProfileWidth()
    }

    func setProfile(_ profile: PlayerProfile) {
        profileAvatarButton.setProfile(profile)
    }

    func updateLayout(for viewportSize: CGSize) {
        let scale = UIScale.factor(for: viewportSize)
        let rightStackWidth = headerStatusStack.fittingSize.width
        let availableMax = floor(viewportSize.width - round(48 * scale) - round(48 * scale) - rightStackWidth - round(24 * scale))
        profileAvatarButton.updateLayout(
            for: viewportSize,
            maxNotificationWidth: min(availableMax, round(620 * scale))
        )
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale

        profileLeadingConstraint?.constant = round(48 * scale)
        headerStatusStack.spacing = round(18 * scale)
        clockLabel.font = .monospacedDigitSystemFont(ofSize: round(20 * scale), weight: .medium)
        wifiIconView.symbolConfiguration = .init(pointSize: round(19 * scale), weight: .medium)
        macBatteryIconView.symbolConfiguration = .init(pointSize: round(21 * scale), weight: .medium)
        macBatteryLabel.font = .monospacedDigitSystemFont(ofSize: round(18 * scale), weight: .medium)
        macBatteryStack.spacing = round(6 * scale)
        settingsButton.updateScale(scale)
    }

    var isShowingNotification: Bool {
        profileAvatarButton.isShowingNotification
    }

    func showNotification(
        _ message: String,
        symbol: String? = nil,
        style: ToastStyle = .info,
        duration: TimeInterval = 2.6
    ) {
        profileAvatarButton.enqueueNotification(message, symbol: symbol, style: style, duration: duration)
    }

    func showProfileNotification(_ message: String, profile: PlayerProfile, duration: TimeInterval = 2.6) {
        profileAvatarButton.enqueueProfileNotification(message, profile: profile, duration: duration)
    }

    func setScanningNotification(_ scanning: Bool) {
        profileAvatarButton.setScanningNotification(scanning)
    }

    func dismissNotification() {
        profileAvatarButton.dismissCurrentNotification()
    }

    func clearNotifications(animated: Bool = true) {
        profileAvatarButton.clearNotifications(animated: animated)
    }

    func setProfileVisible(_ visible: Bool) {
        profileAvatarButton.setProfileVisible(visible)
    }

    func setProfileAvatar(_ avatar: ProfileAvatar) {
        profileAvatarButton.setAvatar(avatar)
    }

    func setProfileFocused(_ focused: Bool) {
        profileAvatarButton.setFocused(focused)
    }

    func pulseProfileBadge() {
        profileAvatarButton.pulseSelection()
    }

    func releaseAvatarCache() {
        profileAvatarButton.releaseCachedImage()
    }

    func reloadAvatarCache() {
        profileAvatarButton.reloadImage()
    }

    func setSettingsFocused(_ focused: Bool) {
        settingsButton.setFocused(focused)
    }

    // MARK: - Clock & Network

    private func startClock() {
        updateClock()
        let seconds = Calendar.current.component(.second, from: Date())
        let delay = TimeInterval(max(1, 60 - seconds))
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(wallDeadline: .now() + delay, repeating: 60.0, leeway: .seconds(1))
        timer.setEventHandler { [weak self] in
            self?.updateClock()
        }
        clockTimer = timer
        timer.resume()
    }

    private func startClockObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleSystemClockOrWake),
            name: .NSSystemClockDidChange,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(handleSystemClockOrWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
    }

    @objc private func handleSystemClockOrWake() {
        if clockTimer != nil {
            clockTimer?.cancel()
            clockTimer = nil
            startClock()
        } else {
            updateClock()
        }
    }

    private func updateClock() {
        clockLabel.stringValue = clockFormatter.string(from: Date())
        updateMacBatteryStatus()
    }

    private func startNetworkMonitor() {
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let connected = path.status == .satisfied
            let isWifi = path.usesInterfaceType(.wifi)
            let isWired = path.usesInterfaceType(.wiredEthernet)
            Task { @MainActor [weak self] in
                guard let self else { return }
                let symbol = if !connected {
                    "wifi.slash"
                } else if isWired, !isWifi {
                    "network"
                } else {
                    "wifi"
                }
                wifiIconView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
                wifiIconView.contentTintColor =
                    connected ? Theme.nxWhite.withAlphaComponent(0.85) : Theme.mutedText
            }
        }
        monitor.start(queue: DispatchQueue.global(qos: .utility))
        pathMonitor = monitor
    }

    // MARK: - Battery Helpers

    private func updateMacBatteryStatus() {
        guard
            let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
            let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef]
        else {
            macBatteryStack.isHidden = true
            return
        }
        for source in sources {
            guard
                let desc = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue()
                as? [String: Any],
                let type = desc[kIOPSTypeKey] as? String,
                type == kIOPSInternalBatteryType,
                let current = desc[kIOPSCurrentCapacityKey] as? Int,
                let maxCap = desc[kIOPSMaxCapacityKey] as? Int,
                maxCap > 0
            else { continue }

            guard batteryDisplayMode != .off else {
                macBatteryStack.isHidden = true
                return
            }
            let pct = max(0, min(100, Int(round(Double(current) / Double(maxCap) * 100.0))))
            let isCharging = (desc[kIOPSIsChargingKey] as? Bool) ?? false
            let normalTint = Theme.nxWhite.withAlphaComponent(0.90)
            let tint: NSColor = if isCharging {
                Theme.chargingBattery
            } else if pct <= 20 {
                Theme.lowBattery
            } else {
                normalTint
            }

            switch batteryDisplayMode {
            case .off:
                macBatteryStack.isHidden = true
            case .battery:
                macBatteryIconView.image = InputStatusStripView.makeBatteryImage(
                    percent: pct, isCharging: isCharging, tint: tint, pointSize: 18
                )
                macBatteryIconView.contentTintColor = isCharging ? nil : tint
                macBatteryIconView.isHidden = false
                macBatteryLabel.isHidden = true
                macBatteryStack.isHidden = false
            case .percentage:
                if isCharging {
                    macBatteryIconView.image = NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: nil)
                    macBatteryIconView.contentTintColor = Theme.chargingBattery
                    macBatteryIconView.isHidden = false
                } else {
                    macBatteryIconView.isHidden = true
                }
                macBatteryLabel.stringValue = "\(pct)%"
                macBatteryLabel.textColor = tint
                macBatteryLabel.isHidden = false
                macBatteryStack.isHidden = false
            }
            return
        }
        macBatteryStack.isHidden = true
    }
}

/// Interactive status-bar icon button with hover highlight and pointing-hand cursor.
private final class StatusBarIconButton: NSView, HoverResettable {
    var onActivate: (() -> Void)?

    private let iconView = NSImageView()
    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false
    private var isFocused = false
    private var widthConstraint: NSLayoutConstraint?
    private var heightConstraint: NSLayoutConstraint?
    private var iconWidthConstraint: NSLayoutConstraint?
    private var iconHeightConstraint: NSLayoutConstraint?

    init(symbolName: String, tooltip: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.cornerCurve = .circular
        layer?.borderWidth = 2
        toolTip = tooltip
        translatesAutoresizingMaskIntoConstraints = false

        iconView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: tooltip)
        iconView.symbolConfiguration = .init(pointSize: 18, weight: .medium)
        iconView.imageAlignment = .alignCenter
        iconView.imageScaling = .scaleProportionallyDown
        iconView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconView)

        let widthC = widthAnchor.constraint(equalToConstant: 32)
        let heightC = heightAnchor.constraint(equalToConstant: 32)
        let iconWC = iconView.widthAnchor.constraint(equalToConstant: 22)
        let iconHC = iconView.heightAnchor.constraint(equalToConstant: 22)
        widthConstraint = widthC
        heightConstraint = heightC
        iconWidthConstraint = iconWC
        iconHeightConstraint = iconHC
        NSLayoutConstraint.activate([
            widthC,
            heightC,
            iconWC,
            iconHC,
            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        applyVisualState()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateScale(_ scale: CGFloat) {
        let size = round(32 * scale)
        let iconSize = round(22 * scale)
        widthConstraint?.constant = size
        heightConstraint?.constant = size
        iconWidthConstraint?.constant = iconSize
        iconHeightConstraint?.constant = iconSize
        layer?.cornerRadius = round(8 * scale)
        layer?.borderWidth = max(1.5, round(2 * scale))
        iconView.symbolConfiguration = .init(pointSize: round(18 * scale), weight: .medium)
    }

    func setFocused(_ focused: Bool) {
        guard isFocused != focused else { return }
        isFocused = focused
        applyVisualState()
    }

    private func applyVisualState() {
        let highlighted = isFocused || isHovered
        layer?.backgroundColor = highlighted ? NSColor(white: 1.0, alpha: isFocused ? 0.16 : 0.12).cgColor : nil
        layer?.borderColor = isFocused ? Theme.nxWhite.withAlphaComponent(0.90).cgColor : NSColor.clear.cgColor
        iconView.contentTintColor = highlighted ? .white : Theme.nxWhite.withAlphaComponent(0.90)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .cursorUpdate, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        isHovered = true
        applyVisualState()
    }

    override func mouseExited(with event: NSEvent) {
        clearHoverState()
    }

    func clearHoverState() {
        guard isHovered else { return }
        isHovered = false
        applyVisualState()
    }

    override func cursorUpdate(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        NSCursor.pointingHand.set()
    }

    override func mouseDown(with event: NSEvent) {
        onActivate?()
    }
}
