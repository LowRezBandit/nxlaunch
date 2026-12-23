import AppKit

final class BackgroundPickerView: NSView {
    private let stack = NSStackView()
    private var optionViews: [(style: LauncherBackgroundStyle, view: SwatchOptionView)] = []
    private var optionSizeConstraints: [(width: NSLayoutConstraint, height: NSLayoutConstraint)] = []
    private var dynamicLabel = NSTextField(labelWithString: "Dynamic")
    private var currentScale: CGFloat = 1.0
    var onSelect: ((LauncherBackgroundStyle) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false

        stack.orientation = .horizontal
        stack.spacing = 6
        stack.alignment = .centerY
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])

        for style in LauncherBackgroundStyle.allCases {
            let item = SwatchOptionView(style: style) { [weak self] chosen in
                self?.onSelect?(chosen)
            }
            if style == .dynamic {
                dynamicLabel.font = .systemFont(ofSize: 13, weight: .semibold)
                dynamicLabel.alignment = .center
                dynamicLabel.translatesAutoresizingMaskIntoConstraints = false
                item.addSubview(dynamicLabel)
                let hC = item.heightAnchor.constraint(equalToConstant: 24)
                let wC = item.widthAnchor.constraint(equalToConstant: 68)
                optionSizeConstraints.append((wC, hC))
                NSLayoutConstraint.activate([
                    hC,
                    wC,
                    dynamicLabel.centerXAnchor.constraint(equalTo: item.centerXAnchor),
                    dynamicLabel.centerYAnchor.constraint(equalTo: item.centerYAnchor),
                ])
                item.layer?.cornerRadius = 12
                item.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.12).cgColor
            } else {
                let wC = item.widthAnchor.constraint(equalToConstant: 18)
                let hC = item.heightAnchor.constraint(equalToConstant: 18)
                optionSizeConstraints.append((wC, hC))
                NSLayoutConstraint.activate([wC, hC])
                item.layer?.cornerRadius = 9
                item.layer?.backgroundColor = style.swatchColor?.cgColor
            }
            item.layer?.cornerCurve = .continuous
            stack.addArrangedSubview(item)
            optionViews.append((style, item))
        }
    }

    func updateScale(_ scale: CGFloat) {
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale
        stack.spacing = round(6 * scale)
        dynamicLabel.font = .systemFont(ofSize: round(13 * scale), weight: .semibold)
        for (i, entry) in optionViews.enumerated() where i < optionSizeConstraints.count {
            let dims = optionSizeConstraints[i]
            if entry.style == .dynamic {
                let h = round(24 * scale)
                dims.width.constant = round(68 * scale)
                dims.height.constant = h
                entry.view.layer?.cornerRadius = h / 2
            } else {
                let s = round(18 * scale)
                dims.width.constant = s
                dims.height.constant = s
                entry.view.layer?.cornerRadius = s / 2
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setSelected(_ selectedStyle: LauncherBackgroundStyle, rowSelected: Bool) {
        let accent = Theme.nxWhite
        for (style, view) in optionViews {
            let isCurrent = style == selectedStyle
            if style == .dynamic {
                dynamicLabel.textColor = isCurrent ? .white : NSColor(white: 1.0, alpha: 0.60)
                view.layer?.borderWidth = isCurrent ? 2 : 1
                view.layer?.borderColor =
                    isCurrent
                        ? (rowSelected ? accent.cgColor : NSColor(white: 1.0, alpha: 0.75).cgColor)
                        : NSColor(white: 1.0, alpha: 0.18).cgColor
            } else {
                view.layer?.borderWidth = isCurrent ? 2.5 : 1
                view.layer?.borderColor =
                    isCurrent
                        ? (rowSelected ? accent.cgColor : NSColor(white: 1.0, alpha: 0.75).cgColor)
                        : NSColor(white: 1.0, alpha: 0.25).cgColor
            }
        }
    }
}

private final class SwatchOptionView: NSView, HoverResettable {
    private let style: LauncherBackgroundStyle
    private let onTap: (LauncherBackgroundStyle) -> Void
    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false
    private var baseBorderColor: CGColor?

    init(style: LauncherBackgroundStyle, onTap: @escaping (LauncherBackgroundStyle) -> Void) {
        self.style = style
        self.onTap = onTap
        super.init(frame: .zero)
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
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

    override func cursorUpdate(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        NSCursor.pointingHand.set()
    }

    override func mouseEntered(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        isHovered = true
        baseBorderColor = layer?.borderColor
        layer?.borderColor = NSColor(white: 1.0, alpha: 0.70).cgColor
    }

    override func mouseExited(with event: NSEvent) {
        clearHoverState()
    }

    func clearHoverState() {
        guard isHovered else { return }
        isHovered = false
        layer?.borderColor = baseBorderColor
        baseBorderColor = nil
    }

    override func mouseDown(with event: NSEvent) {
        onTap(style)
    }
}
