import AppKit

final class ToggleSwitchView: NSView {
    private let thumb = NSView()
    private var isOn = false
    var onToggle: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 13
        layer?.cornerCurve = .continuous
        translatesAutoresizingMaskIntoConstraints = false

        thumb.wantsLayer = true
        thumb.layer?.cornerRadius = 10
        thumb.layer?.backgroundColor = NSColor.white.cgColor
        thumb.layer?.shadowColor = NSColor.black.cgColor
        thumb.layer?.shadowOpacity = 0.25
        thumb.layer?.shadowRadius = 2
        thumb.layer?.shadowOffset = CGSize(width: 0, height: -1)
        thumb.layer?.shadowPath = CGPath(ellipseIn: CGRect(x: 0, y: 0, width: 20, height: 20), transform: nil)
        addSubview(thumb)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 46),
            heightAnchor.constraint(equalToConstant: 26),
        ])
        applyState(animated: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setOn(_ on: Bool, animated: Bool) {
        isOn = on
        applyState(animated: animated)
    }

    private func applyState(animated: Bool) {
        let trackColor =
            isOn
                ? NSColor(white: 1.0, alpha: 0.42).cgColor
                : NSColor(white: 1.0, alpha: 0.16).cgColor
        let thumbFrame = NSRect(x: isOn ? 23 : 3, y: 3, width: 20, height: 20)

        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.16
                ctx.allowsImplicitAnimation = true
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                layer?.backgroundColor = trackColor
                thumb.animator().frame = thumbFrame
            }
        } else {
            layer?.backgroundColor = trackColor
            thumb.frame = thumbFrame
        }
    }

    override func mouseDown(with event: NSEvent) {
        onToggle?()
    }
}
