import AppKit
import QuartzCore

final class DescriptionModalView: NSView {
    private let modalShell = ModalCardOverlayView(scrimAlpha: 0.75, dismissOnBackdropClick: true)

    private var card: NSView {
        modalShell.card
    }

    private let titleLabel = NSTextField(wrappingLabelWithString: "")
    private let closeButton = ModalIconButton(
        symbol: "xmark.circle.fill",
        accessibilityDescription: "Close Description",
        pointSize: 24,
        buttonSize: 32,
        restAlpha: 0.75,
        hoverAlpha: 1.0,
        toolTip: "Close (Esc)"
    )
    private let scrollView = NSScrollView()
    private let docView = FlippedView()
    private let bodyLabel = NSTextField(wrappingLabelWithString: "")
    private let hintsStack = NSStackView()
    private var currentScale: CGFloat = 1.0
    private var lastStatus: ControllerStatus?
    private var lastDescription = ""
    private var cardPrefWConstraint: NSLayoutConstraint?
    private var cardPrefHConstraint: NSLayoutConstraint?
    private var cardMaxWConstraint: NSLayoutConstraint?
    private var cardMaxHConstraint: NSLayoutConstraint?
    private var titleTopConstraint: NSLayoutConstraint?
    private var titleLeadingConstraint: NSLayoutConstraint?
    private var titleTrailingConstraint: NSLayoutConstraint?
    private var closeTrailingConstraint: NSLayoutConstraint?
    private var scrollTopConstraint: NSLayoutConstraint?
    private var scrollLeadingConstraint: NSLayoutConstraint?
    private var scrollTrailingConstraint: NSLayoutConstraint?
    private var scrollBottomConstraint: NSLayoutConstraint?
    private var hintsBottomConstraint: NSLayoutConstraint?
    var onClose: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false
        isHidden = true

        modalShell.onBackdropClick = { [weak self] in
            self?.onClose?()
        }
        modalShell.install(in: self)

        titleLabel.font = .systemFont(ofSize: 28, weight: .bold)
        titleLabel.textColor = Theme.nxWhite
        titleLabel.isSelectable = false
        titleLabel.maximumNumberOfLines = 2
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(titleLabel)

        closeButton.onTap = { [weak self] in
            self?.onClose?()
        }
        card.addSubview(closeButton)

        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false
        scrollView.borderType = .noBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        docView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = docView
        card.addSubview(scrollView)

        bodyLabel.lineBreakMode = .byWordWrapping
        bodyLabel.usesSingleLineMode = false
        bodyLabel.isSelectable = false
        bodyLabel.cell?.wraps = true
        bodyLabel.translatesAutoresizingMaskIntoConstraints = false
        docView.addSubview(bodyLabel)

        hintsStack.orientation = .horizontal
        hintsStack.spacing = 24
        hintsStack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(hintsStack)

        let prefW = card.widthAnchor.constraint(equalToConstant: 860)
        prefW.priority = .defaultHigh
        let prefH = card.heightAnchor.constraint(equalToConstant: 600)
        prefH.priority = .defaultHigh
        let maxW = card.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -96)
        let maxH = card.heightAnchor.constraint(lessThanOrEqualTo: heightAnchor, constant: -96)
        let titleTop = titleLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 28)
        let titleLead = titleLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 34)
        let titleTrail = titleLabel.trailingAnchor.constraint(
            lessThanOrEqualTo: closeButton.leadingAnchor, constant: -16
        )
        let closeTrail = closeButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -28)
        let scrollTop = scrollView.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 20)
        let scrollLead = scrollView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 34)
        let scrollTrail = scrollView.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -34)
        let scrollBot = scrollView.bottomAnchor.constraint(equalTo: hintsStack.topAnchor, constant: -20)
        let hintsBot = hintsStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -24)

        cardPrefWConstraint = prefW
        cardPrefHConstraint = prefH
        cardMaxWConstraint = maxW
        cardMaxHConstraint = maxH
        titleTopConstraint = titleTop
        titleLeadingConstraint = titleLead
        titleTrailingConstraint = titleTrail
        closeTrailingConstraint = closeTrail
        scrollTopConstraint = scrollTop
        scrollLeadingConstraint = scrollLead
        scrollTrailingConstraint = scrollTrail
        scrollBottomConstraint = scrollBot
        hintsBottomConstraint = hintsBot

        NSLayoutConstraint.activate([
            maxW,
            maxH,
            prefW,
            prefH,

            titleTop,
            titleLead,
            titleTrail,

            closeButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            closeTrail,

            scrollTop,
            scrollLead,
            scrollTrail,
            scrollBot,

            docView.leadingAnchor.constraint(equalTo: scrollView.contentView.leadingAnchor),
            docView.trailingAnchor.constraint(equalTo: scrollView.contentView.trailingAnchor),
            docView.topAnchor.constraint(equalTo: scrollView.contentView.topAnchor),
            docView.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),

            bodyLabel.topAnchor.constraint(equalTo: docView.topAnchor),
            bodyLabel.leadingAnchor.constraint(equalTo: docView.leadingAnchor),
            bodyLabel.trailingAnchor.constraint(equalTo: docView.trailingAnchor),
            bodyLabel.bottomAnchor.constraint(equalTo: docView.bottomAnchor, constant: -12),

            hintsBot,
            hintsStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),
        ])
    }

    override func layout() {
        super.layout()
        let scale = UIScale.factor(for: bounds.size)
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale

        cardPrefWConstraint?.constant = round(860 * scale)
        cardPrefHConstraint?.constant = round(600 * scale)
        cardMaxWConstraint?.constant = -round(96 * scale)
        cardMaxHConstraint?.constant = -round(96 * scale)
        titleLabel.font = .systemFont(ofSize: round(28 * scale), weight: .bold)
        titleTopConstraint?.constant = round(28 * scale)
        titleLeadingConstraint?.constant = round(34 * scale)
        titleTrailingConstraint?.constant = -round(16 * scale)
        closeButton.updateScale(scale)
        closeTrailingConstraint?.constant = -round(28 * scale)
        scrollTopConstraint?.constant = round(20 * scale)
        scrollLeadingConstraint?.constant = round(34 * scale)
        scrollTrailingConstraint?.constant = -round(34 * scale)
        scrollBottomConstraint?.constant = -round(20 * scale)
        hintsStack.spacing = round(24 * scale)
        hintsBottomConstraint?.constant = -round(24 * scale)
        if !lastDescription.isEmpty {
            applyBodyText(lastDescription)
        }
        updateHints(status: lastStatus)
    }

    private func applyBodyText(_ description: String) {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = round(6 * currentScale)
        style.paragraphSpacing = round(12 * currentScale)
        style.lineBreakMode = .byWordWrapping
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: round(22 * currentScale), weight: .regular),
            .foregroundColor: Theme.nxWhite.withAlphaComponent(0.92),
            .paragraphStyle: style,
        ]
        bodyLabel.attributedStringValue = NSAttributedString(string: description, attributes: attrs)
    }

    func present(title: String, description: String, status: ControllerStatus?) {
        CursorActivity.clearAllHoverStates()
        titleLabel.stringValue = title
        lastDescription = description
        applyBodyText(description)
        scrollView.contentView.scroll(to: .zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
        updateHints(status: status)

        modalShell.present(in: self)
    }

    func dismiss() {
        modalShell.dismiss(from: self)
    }

    func scrollBy(_ deltaY: CGFloat) {
        let clip = scrollView.contentView
        let docH = docView.frame.height
        let maxY = max(0, docH - clip.bounds.height)
        let nextY = max(0, min(maxY, clip.bounds.origin.y + deltaY))
        clip.scroll(to: NSPoint(x: 0, y: nextY))
        scrollView.reflectScrolledClipView(clip)
    }

    func updateHints(status: ControllerStatus?) {
        lastStatus = status
        let glyphs = status?.glyphs ?? ControllerGlyphs()
        let isController = status?.connected ?? false
        let hints: [(symbol: String, controllerText: String, keyboardText: String, action: (() -> Void)?)] = [
            HintStackBuilder.item(symbol: "dpad", label: "Scroll", key: "Up / Down"),
            HintStackBuilder.item(symbol: glyphs.b, label: "Close", key: "Esc") { [weak self] in
                self?.onClose?()
            },
        ]
        HintStackBuilder.populateHintStack(
            hintsStack,
            hints: hints,
            isControllerConnected: isController,
            fontSize: round(18 * currentScale),
            glyphSize: round(24 * currentScale)
        )
    }
}
