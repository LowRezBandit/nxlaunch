import AppKit
import QuartzCore

/// Bottom launcher bar containing game count, sort/view mode pills, pagination status, and action hints.
final class LauncherFooterView: NSView {
    struct HintContext {
        let sortMode: SortMode
        let gridLayout: GridLayout
        let isHeroExpanded: Bool
        let focusZone: HeroFocusZone?
        let isPaginated: Bool
        let glyphs: ControllerGlyphs
        let isControllerConnected: Bool
    }

    var onToggleSort: (() -> Void)?
    var onToggleView: (() -> Void)?
    var onPrimaryConfirm: (() -> Void)?
    var onSecondaryBack: (() -> Void)?
    var onCardActivated: (() -> Void)?
    var onGameOptions: (() -> Void)?
    var onPageForward: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    var onQuit: (() -> Void)?

    private let gameCountLabel = NSTextField(labelWithString: "")
    private let bottomLeftStack = NSStackView()
    private let modeHintsStack = NSStackView()
    private let footerStack = NSStackView()
    private let pageStatusLabel = NSTextField(labelWithString: "")

    var pageStatusCenterYAnchor: NSLayoutYAxisAnchor {
        footerStack.centerYAnchor
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false

        gameCountLabel.font = .systemFont(ofSize: 18, weight: .medium)
        gameCountLabel.textColor = Theme.nxWhite.withAlphaComponent(0.90)
        gameCountLabel.alignment = .left
        gameCountLabel.translatesAutoresizingMaskIntoConstraints = false

        modeHintsStack.orientation = .horizontal
        modeHintsStack.spacing = 18
        modeHintsStack.alignment = .centerY

        bottomLeftStack.orientation = .horizontal
        bottomLeftStack.spacing = 20
        bottomLeftStack.alignment = .centerY
        bottomLeftStack.translatesAutoresizingMaskIntoConstraints = false
        bottomLeftStack.addArrangedSubview(gameCountLabel)
        bottomLeftStack.addArrangedSubview(modeHintsStack)
        addSubview(bottomLeftStack)

        pageStatusLabel.font = .monospacedDigitSystemFont(ofSize: 18, weight: .medium)
        pageStatusLabel.textColor = Theme.nxWhite.withAlphaComponent(0.90)
        pageStatusLabel.alignment = .center
        pageStatusLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(pageStatusLabel)

        footerStack.orientation = .horizontal
        footerStack.spacing = 20
        footerStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(footerStack)

        NSLayoutConstraint.activate([
            bottomLeftStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 48),
            bottomLeftStack.centerYAnchor.constraint(equalTo: footerStack.centerYAnchor),

            pageStatusLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            pageStatusLabel.centerYAnchor.constraint(equalTo: footerStack.centerYAnchor),

            footerStack.topAnchor.constraint(equalTo: topAnchor),
            footerStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -48),
            footerStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -22),
        ])
    }

    func updateGameCount(_ count: Int) {
        gameCountLabel.stringValue = "\(count) \(count == 1 ? "game" : "games")"
    }

    func setPageStatus(currentPage: Int, totalPages: Int?) {
        guard let totalPages else {
            pageStatusLabel.stringValue = ""
            pageStatusLabel.isHidden = true
            return
        }
        let font = NSFont.monospacedDigitSystemFont(ofSize: 18, weight: .semibold)
        let mutedFont = NSFont.monospacedDigitSystemFont(ofSize: 18, weight: .medium)
        let attr = NSMutableAttributedString(
            string: "\(currentPage)",
            attributes: [.font: font, .foregroundColor: Theme.nxWhite]
        )
        attr.append(
            NSAttributedString(
                string: " / \(totalPages)",
                attributes: [.font: mutedFont, .foregroundColor: Theme.nxWhite.withAlphaComponent(0.55)]
            )
        )
        pageStatusLabel.attributedStringValue = attr
        pageStatusLabel.isHidden = false
    }

    func pulseStatusBadge() {
        guard let layer = bottomLeftStack.layer else { return }
        let anim = CAKeyframeAnimation(keyPath: "transform.scale")
        anim.values = [1.0, 1.08, 1.0]
        anim.keyTimes = [0, 0.4, 1]
        anim.duration = 0.22
        anim.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(anim, forKey: "statusPulse")
    }

    func rebuildHints(_ context: HintContext) {
        let glyphs = context.glyphs
        let modeHints: [(symbol: String, inlineIcon: NSImage?, controllerText: String, keyboardText: String, suffixText: String?, action: (() -> Void)?)] = [
            (glyphs.y, nil, "Sort: \(context.sortMode.label)", "Sort: \(context.sortMode.label) (Tab)", nil, { [weak self] in self?.onToggleSort?() }),
            (glyphs.grid, HintStackBuilder.viewModeIcon(for: context.gridLayout), "View:", "View:", "(G)", { [weak self] in self?.onToggleView?() }),
        ]
        HintStackBuilder.populateHintStack(
            modeHintsStack, hints: modeHints, isControllerConnected: context.isControllerConnected, fontSize: 18, glyphSize: 22
        )

        var footerHints: [(symbol: String, controllerText: String, keyboardText: String, action: (() -> Void)?)]
        if context.gridLayout.isHero, context.isHeroExpanded {
            let primaryLabel = switch context.focusZone {
            case .actions(1): "Options"
            case .readMore: "Read"
            case .screenshots: "View"
            default: "Play"
            }
            footerHints = [
                (glyphs.a, primaryLabel, "\(primaryLabel) (Return)", { [weak self] in self?.onPrimaryConfirm?() }),
                (glyphs.x, "Options", "Options (O)", { [weak self] in self?.onGameOptions?() }),
                (glyphs.b, "Back", "Back (Esc)", { [weak self] in self?.onSecondaryBack?() }),
            ]
        } else {
            footerHints = [
                (glyphs.a, "Play", "Play (Return)", { [weak self] in self?.onCardActivated?() }),
                (glyphs.x, "Options", "Options (O)", { [weak self] in self?.onGameOptions?() }),
            ]
            if context.isPaginated {
                footerHints.append((glyphs.lb, "Page", "Page (PgUp/PgDn)", { [weak self] in self?.onPageForward?() }))
            }
            footerHints.append((glyphs.menu, "Settings", "Settings (,)", { [weak self] in self?.onOpenSettings?() }))
            footerHints.append((glyphs.b, "Quit", "Quit (Esc)", { [weak self] in self?.onQuit?() }))
        }
        HintStackBuilder.populateHintStack(
            footerStack, hints: footerHints, isControllerConnected: context.isControllerConnected, fontSize: 18, glyphSize: 22
        )
    }
}
