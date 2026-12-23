import AppKit
import QuartzCore

final class HeroScreenshotTileView: NSView, HoverResettable {
    private let imageView = NSImageView()
    private let moreScrim = NSView()
    private let moreLabel = NSTextField(labelWithString: "")
    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false
    private var isFocused = false
    private var uiScale: CGFloat = 1.0
    private var widthConstraint: NSLayoutConstraint?
    private var heightConstraint: NSLayoutConstraint?
    var onActivate: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.06).cgColor
        layer?.borderWidth = 1.25
        layer?.borderColor = NSColor(white: 1.0, alpha: 0.16).cgColor
        translatesAutoresizingMaskIntoConstraints = false

        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(imageView)

        moreScrim.wantsLayer = true
        moreScrim.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.58).cgColor
        moreScrim.translatesAutoresizingMaskIntoConstraints = false
        moreScrim.isHidden = true
        addSubview(moreScrim)

        moreLabel.font = .systemFont(ofSize: 24, weight: .bold)
        moreLabel.textColor = Theme.nxWhite
        moreLabel.alignment = .center
        moreLabel.translatesAutoresizingMaskIntoConstraints = false
        moreScrim.addSubview(moreLabel)

        let widthC = widthAnchor.constraint(equalToConstant: 180)
        let heightC = heightAnchor.constraint(equalToConstant: 101)
        widthConstraint = widthC
        heightConstraint = heightC
        NSLayoutConstraint.activate([
            widthC,
            heightC,
            imageView.leadingAnchor.constraint(equalTo: leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: trailingAnchor),
            imageView.topAnchor.constraint(equalTo: topAnchor),
            imageView.bottomAnchor.constraint(equalTo: bottomAnchor),
            moreScrim.leadingAnchor.constraint(equalTo: leadingAnchor),
            moreScrim.trailingAnchor.constraint(equalTo: trailingAnchor),
            moreScrim.topAnchor.constraint(equalTo: topAnchor),
            moreScrim.bottomAnchor.constraint(equalTo: bottomAnchor),
            moreLabel.centerXAnchor.constraint(equalTo: moreScrim.centerXAnchor),
            moreLabel.centerYAnchor.constraint(equalTo: moreScrim.centerYAnchor),
        ])
    }

    func updateScale(_ scale: CGFloat) {
        uiScale = scale
        layer?.cornerRadius = round(10 * scale)
        moreLabel.font = .systemFont(ofSize: round(24 * scale), weight: .bold)
        widthConstraint?.constant = round(180 * scale)
        heightConstraint?.constant = round(101 * scale)
        applyVisualState(animated: false)
    }

    func setImage(_ image: NSImage?) {
        imageView.image = image
    }

    func setExtraCount(_ extra: Int) {
        if extra > 0 {
            moreLabel.stringValue = "+\(extra)"
            moreScrim.isHidden = false
        } else {
            moreLabel.stringValue = ""
            moreScrim.isHidden = true
        }
    }

    func setFocused(_ focused: Bool) {
        guard isFocused != focused else { return }
        isFocused = focused
        applyVisualState(animated: true)
    }

    private func applyVisualState(animated: Bool) {
        let scale: CGFloat = isFocused ? 1.06 : (isHovered ? 1.03 : 1.0)
        let borderColor: CGColor = isFocused
            ? Theme.nxWhite.cgColor
            : (isHovered ? Theme.nxWhite.withAlphaComponent(0.55).cgColor : NSColor(white: 1.0, alpha: 0.16).cgColor)
        let borderWidth: CGFloat = (isFocused ? 2.5 : 1.25) * uiScale

        let apply = {
            self.layer?.borderColor = borderColor
            self.layer?.borderWidth = borderWidth
            let size = self.bounds.size
            if size.width > 0, size.height > 0 {
                self.layer?.setAffineTransform(
                    CGAffineTransform(
                        translationX: size.width * (1 - scale) / 2,
                        y: size.height * (1 - scale) / 2
                    ).scaledBy(x: scale, y: scale)
                )
            }
        }

        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.14
                ctx.allowsImplicitAnimation = true
                apply()
            }
        } else {
            apply()
        }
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
        if !isFocused {
            applyVisualState(animated: true)
        }
    }

    override func mouseExited(with event: NSEvent) {
        clearHoverState()
    }

    func clearHoverState() {
        guard isHovered else { return }
        isHovered = false
        if !isFocused {
            applyVisualState(animated: true)
        }
    }

    override func mouseDown(with event: NSEvent) {
        onActivate?()
    }
}
