import AppKit

final class BackgroundPickerView: NSView {
    private var optionViews: [(style: LauncherBackgroundStyle, view: NSView)] = []
    private var dynamicLabel = NSTextField(labelWithString: "Dynamic")
    var onSelect: ((LauncherBackgroundStyle) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView()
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
                NSLayoutConstraint.activate([
                    item.heightAnchor.constraint(equalToConstant: 24),
                    item.widthAnchor.constraint(equalToConstant: 68),
                    dynamicLabel.centerXAnchor.constraint(equalTo: item.centerXAnchor),
                    dynamicLabel.centerYAnchor.constraint(equalTo: item.centerYAnchor),
                ])
                item.layer?.cornerRadius = 12
                item.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.12).cgColor
            } else {
                NSLayoutConstraint.activate([
                    item.widthAnchor.constraint(equalToConstant: 18),
                    item.heightAnchor.constraint(equalToConstant: 18),
                ])
                item.layer?.cornerRadius = 9
                item.layer?.backgroundColor = style.swatchColor?.cgColor
            }
            item.layer?.cornerCurve = .continuous
            stack.addArrangedSubview(item)
            optionViews.append((style, item))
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

private final class SwatchOptionView: NSView {
    private let style: LauncherBackgroundStyle
    private let onTap: (LauncherBackgroundStyle) -> Void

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

    override func mouseDown(with event: NSEvent) {
        onTap(style)
    }
}
