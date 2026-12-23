import AppKit

/// Displays the connected keyboard/controller icons and battery status in the launcher footer.
final class InputStatusStripView: NSStackView {
    private var lastSignature: String?
    private var lastStatus: ControllerStatus?
    private var batteryDisplayMode: BatteryDisplayMode = .battery
    private var currentScale: CGFloat = 1.0

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        orientation = .horizontal
        spacing = 10
        alignment = .centerY
        setHuggingPriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        translatesAutoresizingMaskIntoConstraints = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setBatteryDisplayMode(_ mode: BatteryDisplayMode, status: ControllerStatus?) {
        batteryDisplayMode = mode
        refresh(status: status)
    }

    func updateScale(_ scale: CGFloat) {
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale
        spacing = round(10 * scale)
        lastSignature = nil
        refresh(status: lastStatus)
    }

    func refresh(status: ControllerStatus?) {
        lastStatus = status
        let connected = status?.connected ?? false
        let controllers = status?.controllers ?? []
        let signature = "\(connected)|\(batteryDisplayMode.rawValue)|" +
            controllers.map { "\($0.playerNumber):\($0.batteryText ?? ""):\($0.isCharging):\($0.isLowBattery)" }
            .joined(separator: ",")
        guard signature != lastSignature else { return }
        lastSignature = signature

        for view in arrangedSubviews {
            removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        let normalTint = Theme.nxWhite.withAlphaComponent(0.90)
        guard connected, !controllers.isEmpty else {
            addArrangedSubview(makeInputStatusItem(symbolName: "keyboard", text: nil, tint: normalTint))
            return
        }

        if controllers.count == 1 {
            let controller = controllers[0]
            let bat = batteryDisplayParts(for: controller, normalTint: normalTint)
            addArrangedSubview(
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
            addArrangedSubview(makeInputStatusItem(symbolName: "gamecontroller.fill", text: nil, tint: normalTint))
            for controller in controllers {
                let bat = batteryDisplayParts(for: controller, normalTint: normalTint)
                addArrangedSubview(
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
        addArrangedSubview(makeInputStatusItem(symbolName: "gamecontroller.fill", text: summaryText, tint: summaryTint))
    }

    static func batterySymbolName(percent: Int?, isCharging: Bool) -> String? {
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

    static func makeBatteryImage(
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
                    pointSize: round(18 * currentScale)
                ),
                nil,
                tint
            )
        case .percentage:
            let boltImage = controller.isCharging
                ? NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: round(15 * currentScale), weight: .medium))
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
        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.spacing = round(4 * currentScale)
        stack.alignment = .centerY

        if let leadingSymbol = appearance.leadingSymbol {
            let icon = NSImageView()
            icon.image = NSImage(systemSymbolName: leadingSymbol, accessibilityDescription: nil)
            icon.contentTintColor = appearance.leadingTint
            icon.symbolConfiguration = .init(pointSize: round(21 * currentScale), weight: .medium)
            stack.addArrangedSubview(icon)
        }

        if let leadingText = appearance.leadingText, !leadingText.isEmpty {
            let label = NSTextField(labelWithString: leadingText)
            label.font = .monospacedDigitSystemFont(ofSize: round(16 * currentScale), weight: .semibold)
            label.textColor = appearance.leadingTint
            stack.addArrangedSubview(label)
        }

        if let batteryImage = appearance.batteryImage {
            let batIcon = NSImageView()
            batIcon.image = batteryImage
            batIcon.contentTintColor = batteryImage.isTemplate ? appearance.batteryTint : nil
            stack.addArrangedSubview(batIcon)
        }

        if let batteryText = appearance.batteryText, !batteryText.isEmpty {
            let label = NSTextField(labelWithString: batteryText)
            label.font = .monospacedDigitSystemFont(ofSize: round(16 * currentScale), weight: .medium)
            label.textColor = appearance.batteryTint
            stack.addArrangedSubview(label)
        }

        return stack
    }

    private func makeInputStatusItem(symbolName: String, text: String?, tint: NSColor) -> NSView {
        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.spacing = round(5 * currentScale)
        stack.alignment = .centerY

        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
        icon.contentTintColor = tint
        icon.symbolConfiguration = .init(pointSize: round(21 * currentScale), weight: .medium)
        stack.addArrangedSubview(icon)

        if let text, !text.isEmpty {
            let label = NSTextField(labelWithString: text)
            label.font = .monospacedDigitSystemFont(ofSize: round(18 * currentScale), weight: .medium)
            label.textColor = tint
            stack.addArrangedSubview(label)
        }
        return stack
    }
}
