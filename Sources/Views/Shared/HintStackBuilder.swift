import AppKit

enum HintStackBuilder {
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
        for arrangedSubview in stack.arrangedSubviews {
            stack.removeArrangedSubview(arrangedSubview)
            arrangedSubview.removeFromSuperview()
        }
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

    static func sortModeIcon(for mode: SortMode) -> NSImage? {
        switch mode {
        case .recent:
            NSImage(systemSymbolName: "clock.arrow.circlepath", accessibilityDescription: "Sort: Recent")?
                .withSymbolConfiguration(.init(pointSize: 19, weight: .medium))
        case .alphabetical:
            makeAlphabeticalSortIcon(first: "A", second: "Z")
        case .reverseAlphabetical:
            makeAlphabeticalSortIcon(first: "Z", second: "A")
        }
    }

    private static func makeAlphabeticalSortIcon(first: String, second: String) -> NSImage {
        let size = NSSize(width: 34, height: 22)
        let image = NSImage(size: size, flipped: false) { bounds in
            let font = NSFont.systemFont(ofSize: 12.5, weight: .bold)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: NSColor.black,
            ]
            let firstAttr = NSAttributedString(string: first, attributes: attrs)
            let secondAttr = NSAttributedString(string: second, attributes: attrs)
            let firstSize = firstAttr.size()
            let secondSize = secondAttr.size()
            let textY = (bounds.height - firstSize.height) * 0.5 + 0.5
            firstAttr.draw(at: NSPoint(x: 1.5, y: textY))
            secondAttr.draw(at: NSPoint(x: bounds.width - secondSize.width - 1.5, y: textY))

            NSColor.black.setStroke()
            let midX = bounds.midX
            let arrow = NSBezierPath()
            arrow.lineWidth = 1.6
            arrow.lineCapStyle = .round
            arrow.lineJoinStyle = .round
            arrow.move(to: NSPoint(x: midX, y: 15.5))
            arrow.line(to: NSPoint(x: midX, y: 6.5))
            arrow.move(to: NSPoint(x: midX - 2.8, y: 9.3))
            arrow.line(to: NSPoint(x: midX, y: 6.5))
            arrow.line(to: NSPoint(x: midX + 2.8, y: 9.3))
            arrow.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }
}
