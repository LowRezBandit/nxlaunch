import AppKit
import QuartzCore

final class DescriptionModalView: NSView {
    private let card = NSView()
    private let titleLabel = NSTextField(wrappingLabelWithString: "")
    private let closeButton = NSButton()
    private let scrollView = NSScrollView()
    private let docView = FlippedView()
    private let bodyLabel = NSTextField(wrappingLabelWithString: "")
    private let hintsStack = NSStackView()
    var onClose: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.75).cgColor
        translatesAutoresizingMaskIntoConstraints = false
        isHidden = true

        card.wantsLayer = true
        card.layer?.backgroundColor = Theme.surface.cgColor
        card.layer?.cornerRadius = 24
        card.layer?.cornerCurve = .continuous
        card.layer?.borderWidth = 1
        card.layer?.borderColor = Theme.subtleBorder.cgColor
        card.translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)

        titleLabel.font = .systemFont(ofSize: 28, weight: .bold)
        titleLabel.textColor = Theme.nxWhite
        titleLabel.maximumNumberOfLines = 2
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(titleLabel)

        closeButton.bezelStyle = .regularSquare
        closeButton.isBordered = false
        closeButton.title = ""
        closeButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 24, weight: .medium))
        closeButton.contentTintColor = Theme.nxWhite.withAlphaComponent(0.75)
        closeButton.target = self
        closeButton.action = #selector(handleClose)
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(closeButton)

        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.borderType = .noBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        docView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = docView
        card.addSubview(scrollView)

        bodyLabel.lineBreakMode = .byWordWrapping
        bodyLabel.usesSingleLineMode = false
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

        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.centerYAnchor.constraint(equalTo: centerYAnchor),
            card.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -96),
            card.heightAnchor.constraint(lessThanOrEqualTo: heightAnchor, constant: -96),
            prefW,
            prefH,

            titleLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 28),
            titleLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 34),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: closeButton.leadingAnchor, constant: -16),

            closeButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            closeButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -28),
            closeButton.widthAnchor.constraint(equalToConstant: 32),
            closeButton.heightAnchor.constraint(equalToConstant: 32),

            scrollView.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 20),
            scrollView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 34),
            scrollView.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -34),
            scrollView.bottomAnchor.constraint(equalTo: hintsStack.topAnchor, constant: -20),

            docView.leadingAnchor.constraint(equalTo: scrollView.contentView.leadingAnchor),
            docView.trailingAnchor.constraint(equalTo: scrollView.contentView.trailingAnchor),
            docView.topAnchor.constraint(equalTo: scrollView.contentView.topAnchor),
            docView.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),

            bodyLabel.topAnchor.constraint(equalTo: docView.topAnchor),
            bodyLabel.leadingAnchor.constraint(equalTo: docView.leadingAnchor),
            bodyLabel.trailingAnchor.constraint(equalTo: docView.trailingAnchor),
            bodyLabel.bottomAnchor.constraint(equalTo: docView.bottomAnchor, constant: -12),

            hintsStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -24),
            hintsStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),
        ])
    }

    func present(title: String, description: String, status: ControllerStatus?) {
        titleLabel.stringValue = title
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 6
        style.paragraphSpacing = 12
        style.lineBreakMode = .byWordWrapping
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 22, weight: .regular),
            .foregroundColor: Theme.nxWhite.withAlphaComponent(0.92),
            .paragraphStyle: style,
        ]
        bodyLabel.attributedStringValue = NSAttributedString(string: description, attributes: attrs)
        scrollView.contentView.scroll(to: .zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
        updateHints(status: status)

        alphaValue = 0
        isHidden = false
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            animator().alphaValue = 1
        }
    }

    func dismiss() {
        guard !isHidden else { return }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.15
            animator().alphaValue = 0
        } completionHandler: { [weak self] in
            Task { @MainActor in
                self?.isHidden = true
            }
        }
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
        let glyphs = status?.glyphs ?? ControllerGlyphs()
        let isController = status?.connected ?? false
        let hints: [(symbol: String, controllerText: String, keyboardText: String)] = [
            ("dpad", "Scroll", "Up / Down: Scroll"),
            (glyphs.b, "Close", "Esc: Close"),
        ]
        HintStackBuilder.populateHintStack(hintsStack, hints: hints, isControllerConnected: isController)
    }

    override func mouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        if !card.frame.contains(pt) {
            onClose?()
        }
    }

    @objc private func handleClose() {
        onClose?()
    }
}
