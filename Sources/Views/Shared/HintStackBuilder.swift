import AppKit

enum HintStackBuilder {
    static func defaultFontSize(scale: CGFloat) -> CGFloat {
        round(18 * scale)
    }

    static func defaultGlyphSize(scale: CGFloat) -> CGFloat {
        round(22 * scale)
    }

    static func makeTabShoulderGlyph(
        accessibilityDescription: String,
        scale: CGFloat = 1.0
    ) -> NSImageView {
        let view = NSImageView()
        view.contentTintColor = Theme.nxWhite.withAlphaComponent(0.65)
        view.symbolConfiguration = .init(pointSize: round(18 * scale), weight: .medium)
        view.setContentHuggingPriority(.required, for: .horizontal)
        view.setContentCompressionResistancePriority(.required, for: .horizontal)
        view.translatesAutoresizingMaskIntoConstraints = false
        view.isHidden = true
        view.setAccessibilityLabel(accessibilityDescription)
        return view
    }

    static func updateTabShoulderGlyph(
        _ view: NSImageView,
        symbol: String,
        isVisible: Bool,
        scale: CGFloat
    ) {
        view.isHidden = !isVisible
        guard isVisible else { return }
        view.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        view.symbolConfiguration = .init(pointSize: round(18 * scale), weight: .medium)
    }

    static func item(
        symbol: String,
        label: String,
        key: String,
        action: (() -> Void)? = nil
    ) -> (symbol: String, controllerText: String, keyboardText: String, action: (() -> Void)?) {
        (symbol, label, "\(label) (\(key))", action)
    }

    static func populateHintStack(
        _ stack: NSStackView,
        hints: [(symbol: String, controllerText: String, keyboardText: String)],
        isControllerConnected: Bool,
        fontSize: CGFloat = 18,
        glyphSize: CGFloat = 24
    ) {
        let mapped = hints.map { ($0.symbol, $0.controllerText, $0.keyboardText, (() -> Void)?.none) }
        populateHintStack(
            stack,
            hints: mapped,
            isControllerConnected: isControllerConnected,
            fontSize: fontSize,
            glyphSize: glyphSize
        )
    }

    static func populateHintStack(
        _ stack: NSStackView,
        hints: [(symbol: String, controllerText: String, keyboardText: String, action: (() -> Void)?)],
        isControllerConnected: Bool,
        fontSize: CGFloat = 18,
        glyphSize: CGFloat = 24
    ) {
        let mapped = hints.map {
            ($0.symbol, NSImage?.none, $0.controllerText, $0.keyboardText, String?.none, $0.action)
        }
        populateHintStack(
            stack,
            hints: mapped,
            isControllerConnected: isControllerConnected,
            fontSize: fontSize,
            glyphSize: glyphSize
        )
    }

    static func populateHintStack(
        _ stack: NSStackView,
        hints: [(
            symbol: String,
            inlineIcon: NSImage?,
            controllerText: String,
            keyboardText: String,
            suffixText: String?,
            action: (() -> Void)?
        )],
        isControllerConnected: Bool,
        fontSize: CGFloat = 18,
        glyphSize: CGFloat = 24
    ) {
        stack.removeAllArrangedSubviews()
        for hint in hints {
            let symbol = isControllerConnected ? hint.symbol : nil
            let text = isControllerConnected ? hint.controllerText : hint.keyboardText
            let suffixText = isControllerConnected ? nil : hint.suffixText
            stack.addArrangedSubview(
                ClickableHintView(
                    symbol: symbol,
                    inlineIcon: hint.inlineIcon,
                    text: text,
                    suffixText: suffixText,
                    fontSize: fontSize,
                    glyphSize: glyphSize,
                    onTap: hint.action
                )
            )
        }
    }

    static func sortModeIcon(for mode: SortMode, scale: CGFloat = 1.0) -> NSImage? {
        switch mode {
        case .recent:
            NSImage(systemSymbolName: "clock.arrow.circlepath", accessibilityDescription: "Sort: Recent")?
                .withSymbolConfiguration(.init(pointSize: round(19 * scale), weight: .medium))
        case .alphabetical:
            makeAlphabeticalSortIcon(first: "A", second: "Z", scale: scale)
        case .reverseAlphabetical:
            makeAlphabeticalSortIcon(first: "Z", second: "A", scale: scale)
        }
    }

    private static func makeAlphabeticalSortIcon(first: String, second: String, scale: CGFloat) -> NSImage {
        let size = NSSize(width: round(34 * scale), height: round(22 * scale))
        let image = NSImage(size: size, flipped: false) { bounds in
            let font = NSFont.systemFont(ofSize: 12.5 * scale, weight: .bold)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: NSColor.black,
            ]
            let firstAttr = NSAttributedString(string: first, attributes: attrs)
            let secondAttr = NSAttributedString(string: second, attributes: attrs)
            let secondSize = secondAttr.size()
            let firstSize = firstAttr.size()
            let textY = (bounds.height - firstSize.height) * 0.5 + 0.5 * scale
            let edgePad = 1.5 * scale
            firstAttr.draw(at: NSPoint(x: edgePad, y: textY))
            secondAttr.draw(at: NSPoint(x: bounds.width - secondSize.width - edgePad, y: textY))

            NSColor.black.setStroke()
            let midX = bounds.midX
            let arrow = NSBezierPath()
            arrow.lineWidth = 1.6 * scale
            arrow.lineCapStyle = .round
            arrow.lineJoinStyle = .round
            arrow.move(to: NSPoint(x: midX, y: 15.5 * scale))
            arrow.line(to: NSPoint(x: midX, y: 6.5 * scale))
            arrow.move(to: NSPoint(x: midX - 2.8 * scale, y: 9.3 * scale))
            arrow.line(to: NSPoint(x: midX, y: 6.5 * scale))
            arrow.line(to: NSPoint(x: midX + 2.8 * scale, y: 9.3 * scale))
            arrow.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }
}
