import AppKit
import IOKit.ps
import Network

final class LauncherStatusBarView: NSView {
    private let headerStatusStack = NSStackView()
    private let inputStatusStack = NSStackView()
    private var lastInputStatusSignature: String?
    private let wifiIconView = NSImageView()
    private let macBatteryStack = NSStackView()
    private let macBatteryIconView = NSImageView()
    private let macBatteryLabel = NSTextField(labelWithString: "")
    private let clockLabel = NSTextField(labelWithString: "")

    private var clockTimer: DispatchSourceTimer?
    private let clockFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        return formatter
    }()

    private var batteryDisplayMode: BatteryDisplayMode = .battery
    private var pathMonitor: NWPathMonitor?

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
        fatalError()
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

        inputStatusStack.orientation = .horizontal
        inputStatusStack.spacing = 10
        inputStatusStack.alignment = .centerY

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

        headerStatusStack.orientation = .horizontal
        headerStatusStack.spacing = 18
        headerStatusStack.alignment = .centerY
        headerStatusStack.translatesAutoresizingMaskIntoConstraints = false
        headerStatusStack.addArrangedSubview(inputStatusStack)
        headerStatusStack.addArrangedSubview(wifiIconView)
        headerStatusStack.addArrangedSubview(macBatteryStack)
        headerStatusStack.addArrangedSubview(clockLabel)
        addSubview(headerStatusStack)

        NSLayoutConstraint.activate([
            headerStatusStack.trailingAnchor.constraint(equalTo: trailingAnchor),
            headerStatusStack.centerYAnchor.constraint(equalTo: centerYAnchor),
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

    func setBatteryDisplayMode(_ mode: BatteryDisplayMode, status: ControllerStatus?) {
        batteryDisplayMode = mode
        refreshInputStatus(status: status)
        updateMacBatteryStatus()
    }

    func refreshInputStatus(status: ControllerStatus?) {
        let connected = status?.connected ?? false
        let controllers = status?.controllers ?? []
        let signature = "\(connected)|\(batteryDisplayMode.rawValue)|\(controllers.map { "\($0.playerNumber):\($0.batteryText ?? ""):\($0.isCharging):\($0.isLowBattery)" }.joined(separator: ","))"
        guard signature != lastInputStatusSignature else { return }
        lastInputStatusSignature = signature

        for view in inputStatusStack.arrangedSubviews {
            inputStatusStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        let normalTint = Theme.nxWhite.withAlphaComponent(0.90)
        guard connected, !controllers.isEmpty else {
            inputStatusStack.addArrangedSubview(
                makeInputStatusItem(symbolName: "keyboard", text: nil, tint: normalTint)
            )
            return
        }

        if controllers.count == 1 {
            let controller = controllers[0]
            let bat = batteryDisplayParts(for: controller, normalTint: normalTint)
            inputStatusStack.addArrangedSubview(
                makeControllerStatusItem(
                    ControllerStatusAppearance(
                        leadingSymbol: "gamecontroller.fill",
                        leadingText: nil,
                        leadingTint: controller.isLowBattery ? Theme.lowBattery : normalTint,
                        batteryImage: bat.image,
                        batteryText: bat.text,
                        batteryTint: bat.tint
                    )
                )
            )
            return
        }

        let anyLow = controllers.contains(where: \.isLowBattery)
        let anyCharging = controllers.contains(where: \.isCharging)
        if controllers.count <= 4 {
            inputStatusStack.addArrangedSubview(
                makeInputStatusItem(symbolName: "gamecontroller.fill", text: nil, tint: normalTint)
            )
            for controller in controllers {
                let bat = batteryDisplayParts(for: controller, normalTint: normalTint)
                inputStatusStack.addArrangedSubview(
                    makeControllerStatusItem(
                        ControllerStatusAppearance(
                            leadingSymbol: nil,
                            leadingText: "P\(controller.playerNumber)",
                            leadingTint: normalTint,
                            batteryImage: bat.image,
                            batteryText: bat.text,
                            batteryTint: bat.tint
                        )
                    )
                )
            }
            return
        }

        let summaryText = if batteryDisplayMode == .percentage,
                             let minPct = controllers.compactMap(\.batteryPercent).min()
        {
            "×\(controllers.count) · min \(minPct)%"
        } else {
            "×\(controllers.count)"
        }
        let summaryTint: NSColor = if anyLow {
            Theme.lowBattery
        } else if anyCharging {
            Theme.chargingBattery
        } else {
            normalTint
        }
        inputStatusStack.addArrangedSubview(
            makeInputStatusItem(
                symbolName: "gamecontroller.fill",
                text: summaryText,
                tint: summaryTint
            )
        )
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
                macBatteryIconView.image = Self.makeBatteryImage(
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

    private static func batterySymbolName(percent: Int?, isCharging: Bool) -> String? {
        guard let percent else { return isCharging ? "battery.100" : nil }
        if percent >= 85 {
            return "battery.100"
        }
        if percent >= 60 {
            return "battery.75"
        }
        if percent >= 35 {
            return "battery.50"
        }
        if percent >= 15 {
            return "battery.25"
        }
        return "battery.0"
    }

    private static func makeBatteryImage(
        percent: Int?,
        isCharging: Bool,
        tint: NSColor,
        pointSize: CGFloat
    ) -> NSImage? {
        guard let symbolName = batterySymbolName(percent: percent, isCharging: isCharging),
              let baseImage = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
                  .withSymbolConfiguration(.init(pointSize: pointSize, weight: .medium))
        else { return nil }

        guard isCharging,
              let tintedBattery = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
                  .withSymbolConfiguration(
                      NSImage.SymbolConfiguration(pointSize: pointSize, weight: .medium)
                          .applying(.init(paletteColors: [tint]))
                  ),
              let cutoutBolt = NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: nil)?
                  .withSymbolConfiguration(.init(pointSize: pointSize * 0.78, weight: .bold)),
              let boltImage = NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: nil)?
                  .withSymbolConfiguration(
                      NSImage.SymbolConfiguration(pointSize: pointSize * 0.62, weight: .bold)
                          .applying(.init(paletteColors: [.white]))
                  )
        else {
            return baseImage
        }

        let canvasSize = baseImage.size
        let composited = NSImage(size: canvasSize, flipped: false) { bounds in
            tintedBattery.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 1.0)

            let bodyCenterX = (bounds.width - 1.5) * 0.5
            let bodyCenterY = bounds.height * 0.5
            let cutoutRect = NSRect(
                x: bodyCenterX - cutoutBolt.size.width * 0.5,
                y: bodyCenterY - cutoutBolt.size.height * 0.5,
                width: cutoutBolt.size.width,
                height: cutoutBolt.size.height
            )
            cutoutBolt.draw(in: cutoutRect, from: .zero, operation: .destinationOut, fraction: 1.0)

            let boltRect = NSRect(
                x: bodyCenterX - boltImage.size.width * 0.5,
                y: bodyCenterY - boltImage.size.height * 0.5,
                width: boltImage.size.width,
                height: boltImage.size.height
            )
            boltImage.draw(in: boltRect, from: .zero, operation: .sourceOver, fraction: 1.0)
            return true
        }
        composited.isTemplate = false
        return composited
    }

    private func batteryDisplayParts(
        for controller: ConnectedControllerInfo,
        normalTint: NSColor
    ) -> (image: NSImage?, text: String?, tint: NSColor) {
        let tint = batteryTint(for: controller, normalTint: normalTint)
        switch batteryDisplayMode {
        case .off:
            return (nil, nil, normalTint)
        case .battery:
            return (
                Self.makeBatteryImage(
                    percent: controller.batteryPercent,
                    isCharging: controller.isCharging,
                    tint: tint,
                    pointSize: 18
                ),
                nil,
                tint
            )
        case .percentage:
            let boltImage = controller.isCharging
                ? NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 15, weight: .medium))
                : nil
            return (boltImage, controller.batteryText, tint)
        }
    }

    private func batteryTint(for controller: ConnectedControllerInfo, normalTint: NSColor) -> NSColor {
        if controller.isCharging {
            return Theme.chargingBattery
        }
        if controller.isLowBattery {
            return Theme.lowBattery
        }
        return normalTint
    }

    private struct ControllerStatusAppearance {
        let leadingSymbol: String?
        let leadingText: String?
        let leadingTint: NSColor
        let batteryImage: NSImage?
        let batteryText: String?
        let batteryTint: NSColor
    }

    private func makeControllerStatusItem(_ appearance: ControllerStatusAppearance) -> NSView {
        let leadingSymbol = appearance.leadingSymbol
        let leadingText = appearance.leadingText
        let leadingTint = appearance.leadingTint
        let batteryImage = appearance.batteryImage
        let batteryText = appearance.batteryText
        let batteryTint = appearance.batteryTint
        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.spacing = 4
        stack.alignment = .centerY

        if let leadingSymbol {
            let icon = NSImageView()
            icon.image = NSImage(systemSymbolName: leadingSymbol, accessibilityDescription: nil)
            icon.contentTintColor = leadingTint
            icon.symbolConfiguration = .init(pointSize: 21, weight: .medium)
            stack.addArrangedSubview(icon)
        }

        if let leadingText, !leadingText.isEmpty {
            let label = NSTextField(labelWithString: leadingText)
            label.font = .monospacedDigitSystemFont(ofSize: 16, weight: .semibold)
            label.textColor = leadingTint
            stack.addArrangedSubview(label)
        }

        if let batteryImage {
            let batIcon = NSImageView()
            batIcon.image = batteryImage
            batIcon.contentTintColor = batteryImage.isTemplate ? batteryTint : nil
            stack.addArrangedSubview(batIcon)
        }

        if let batteryText, !batteryText.isEmpty {
            let label = NSTextField(labelWithString: batteryText)
            label.font = .monospacedDigitSystemFont(ofSize: 16, weight: .medium)
            label.textColor = batteryTint
            stack.addArrangedSubview(label)
        }

        return stack
    }

    private func makeInputStatusItem(symbolName: String, text: String?, tint: NSColor) -> NSView {
        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.spacing = 5
        stack.alignment = .centerY

        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
        icon.contentTintColor = tint
        icon.symbolConfiguration = .init(pointSize: 21, weight: .medium)
        stack.addArrangedSubview(icon)

        if let text, !text.isEmpty {
            let label = NSTextField(labelWithString: text)
            label.font = .monospacedDigitSystemFont(ofSize: 18, weight: .medium)
            label.textColor = tint
            stack.addArrangedSubview(label)
        }
        return stack
    }
}
