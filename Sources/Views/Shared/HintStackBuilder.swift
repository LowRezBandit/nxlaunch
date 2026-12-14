import AppKit

enum HintStackBuilder {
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
            cols = 4; rows = 3; square = 4.2; gap = 1.6; radius = 1.0; lineWidth = 1.25
        case .cozy:
            cols = 3; rows = 2; square = 6.4; gap = 2.2; radius = 1.5; lineWidth = 1.4
        case .showcase:
            cols = 2; rows = 2; square = 7.2; gap = 2.6; radius = 1.8; lineWidth = 1.5
        case .shelfMedium:
            cols = 4; rows = 1; square = 5.6; gap = 1.8; radius = 1.4; lineWidth = 1.35
        case .shelf:
            cols = 3; rows = 1; square = 8.0; gap = 2.2; radius = 1.8; lineWidth = 1.5
        case .hero:
            let size = NSSize(width: 30, height: 18)
            let image = NSImage(size: size, flipped: false) { _ in
                NSColor.black.setStroke()
                let sq: CGFloat = 3.8
                let gap: CGFloat = 1.8
                let startX: CGFloat = 6.0
                for col in 0 ..< 3 {
                    let topRect = NSRect(x: startX + CGFloat(col) * (sq + gap), y: 11.8, width: sq, height: sq)
                    let topPath = NSBezierPath(roundedRect: topRect, xRadius: 1.0, yRadius: 1.0)
                    topPath.lineWidth = 1.25
                    topPath.stroke()
                }
                let heroRect = NSRect(x: 6.0, y: 2.2, width: 18.0, height: 7.4)
                let heroPath = NSBezierPath(roundedRect: heroRect, xRadius: 1.8, yRadius: 1.8)
                heroPath.lineWidth = 1.35
                heroPath.stroke()
                return true
            }
            image.isTemplate = true
            return image
        }

        let size = NSSize(width: 30, height: 18)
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
}
