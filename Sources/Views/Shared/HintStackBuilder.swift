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

    static func viewModeIcon(for layout: GridLayout) -> NSImage {
        let cols: Int
        let rows: Int
        let square: CGFloat
        let gap: CGFloat
        let radius: CGFloat
        let lineWidth: CGFloat

        switch layout {
        case .compact:
            cols = 4; rows = 3; square = 5.0; gap = 1.8; radius = 1.1; lineWidth = 1.35
        case .cozy:
            cols = 3; rows = 2; square = 7.4; gap = 2.4; radius = 1.6; lineWidth = 1.45
        case .showcase:
            cols = 2; rows = 2; square = 8.4; gap = 2.8; radius = 1.9; lineWidth = 1.55
        case .shelfMedium:
            cols = 4; rows = 1; square = 6.6; gap = 2.0; radius = 1.5; lineWidth = 1.4
        case .shelf:
            cols = 3; rows = 1; square = 9.0; gap = 2.4; radius = 1.9; lineWidth = 1.55
        case .hero:
            let size = NSSize(width: 34, height: 22)
            let image = NSImage(size: size, flipped: false) { _ in
                NSColor.black.setStroke()
                let sq: CGFloat = 4.6
                let gap: CGFloat = 2.0
                let startX: CGFloat = 8.0
                for col in 0 ..< 3 {
                    let topRect = NSRect(x: startX + CGFloat(col) * (sq + gap), y: 14.2, width: sq, height: sq)
                    let topPath = NSBezierPath(roundedRect: topRect, xRadius: 1.1, yRadius: 1.1)
                    topPath.lineWidth = 1.35
                    topPath.stroke()
                }
                let heroRect = NSRect(x: 7.0, y: 2.6, width: 20.0, height: 8.8)
                let heroPath = NSBezierPath(roundedRect: heroRect, xRadius: 1.9, yRadius: 1.9)
                heroPath.lineWidth = 1.45
                heroPath.stroke()
                return true
            }
            image.isTemplate = true
            return image
        }

        let size = NSSize(width: 34, height: 22)
        let contentW = CGFloat(cols) * square + CGFloat(cols - 1) * gap
        let contentH = CGFloat(rows) * square + CGFloat(rows - 1) * gap
        let startX = (size.width - contentW) / 2
        let startY = (size.height - contentH) / 2

        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.black.setStroke()
            for row in 0 ..< rows {
                for col in 0 ..< cols {
                    let rect = NSRect(
                        x: startX + CGFloat(col) * (square + gap),
                        y: startY + CGFloat(row) * (square + gap),
                        width: square,
                        height: square
                    )
                    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
                    path.lineWidth = lineWidth
                    path.stroke()
                }
            }
            return true
        }
        image.isTemplate = true
        return image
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
