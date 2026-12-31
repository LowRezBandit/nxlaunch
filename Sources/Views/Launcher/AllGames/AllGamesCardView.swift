import AppKit
import QuartzCore

/// Dedicated 13th-slot shelf tile that opens the All Games library stage.
final class AllGamesCardView: NSView, HoverResettable {
    private let cardBox = NSView()
    private let innerTile = NSView()
    private let iconView = NSImageView()
    private let collageSlots: [NSImageView] = (0 ..< 4).map { _ in NSImageView() }
    private let borderContainerLayer = CALayer()
    private let borderMaskLayer = CALayer()
    private let borderGradientLayer = CAGradientLayer()

    private let collageCycler = AllGamesCollageCycler()
    private var isSelected = false
    private var isHovered = false
    private var useNeutralBorder = false
    private var trackingAreaRef: NSTrackingArea?

    var onSelect: (() -> Void)?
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

        cardBox.wantsLayer = true
        cardBox.layer?.backgroundColor = NSColor.clear.cgColor
        cardBox.layer?.cornerCurve = .continuous
        cardBox.layer?.masksToBounds = true

        innerTile.wantsLayer = true
        innerTile.layer?.backgroundColor = Theme.surface.cgColor
        innerTile.layer?.cornerCurve = .continuous
        innerTile.layer?.masksToBounds = true
        innerTile.layer?.borderWidth = 1
        innerTile.layer?.borderColor = Theme.subtleBorder.cgColor

        let config = NSImage.SymbolConfiguration(pointSize: 38, weight: .medium)
        iconView.image = NSImage(systemSymbolName: "square.grid.2x2.fill", accessibilityDescription: "All Games")?
            .withSymbolConfiguration(config)
        iconView.contentTintColor = Theme.nxWhite.withAlphaComponent(0.92)
        iconView.imageScaling = .scaleProportionallyDown
        iconView.translatesAutoresizingMaskIntoConstraints = false
        innerTile.addSubview(iconView)

        for slot in collageSlots {
            slot.wantsLayer = true
            slot.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.06).cgColor
            slot.layer?.cornerCurve = .continuous
            slot.layer?.masksToBounds = true
            slot.imageScaling = .scaleProportionallyUpOrDown
            slot.isHidden = true
            innerTile.addSubview(slot)
        }

        NSLayoutConstraint.activate([
            iconView.centerXAnchor.constraint(equalTo: innerTile.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: innerTile.centerYAnchor),
            iconView.widthAnchor.constraint(lessThanOrEqualTo: innerTile.widthAnchor, multiplier: 0.44),
            iconView.heightAnchor.constraint(lessThanOrEqualTo: innerTile.heightAnchor, multiplier: 0.44),
        ])

        borderMaskLayer.backgroundColor = nil
        borderMaskLayer.borderWidth = 4.0
        borderMaskLayer.borderColor = NSColor.white.cgColor
        borderMaskLayer.cornerCurve = .continuous

        borderGradientLayer.type = .conic
        borderGradientLayer.startPoint = CGPoint(x: 0.5, y: 0.5)
        borderGradientLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        borderGradientLayer.locations = [0.0, 0.125, 0.25, 0.375, 0.5, 0.625, 0.75, 0.875, 1.0]

        borderContainerLayer.opacity = 0
        borderContainerLayer.mask = borderMaskLayer
        borderContainerLayer.addSublayer(borderGradientLayer)

        cardBox.addSubview(innerTile)
        cardBox.layer?.addSublayer(borderContainerLayer)
        addSubview(cardBox)
    }

    override func layout() {
        super.layout()
        let scale = UIScale.factor(for: window?.contentView?.bounds.size ?? .zero)
        let maxScale: CGFloat = 1.12
        let baseSize = max(48 * scale, min(bounds.width / maxScale, bounds.height / maxScale))
        let fontSize = min(round(24 * scale), max(round(15 * scale), round(baseSize * 0.115)))
        let titleH = ceil(fontSize * 1.35)
        let minGap = max(round(12 * scale), round(baseSize * 0.065))
        let iconSize = max(
            48 * scale, floor(min(bounds.width / maxScale, (bounds.height - titleH - minGap) / maxScale))
        )
        let scaleExpand = ceil(iconSize * (maxScale - 1) / 2)
        let boxX = floor((bounds.width - iconSize) / 2)
        let boxY = titleH + minGap + scaleExpand

        let borderWidth = min(5.0 * scale, max(2.5 * scale, round(iconSize * 0.022 * 2) / 2))
        let inset = borderWidth * 2
        let imageSize = max(0, iconSize - inset * 2)
        let imageRadius = imageSize * 0.225
        let outerRadius = imageRadius + inset
        let diag = ceil(iconSize * 1.45)

        CATransaction.withoutActions {
            cardBox.frame = NSRect(x: boxX, y: boxY, width: iconSize, height: iconSize)
            cardBox.layer?.cornerRadius = outerRadius
            innerTile.frame = cardBox.bounds.insetBy(dx: inset, dy: inset)
            innerTile.layer?.cornerRadius = imageRadius
            let collagePad = floor(imageSize * 0.12)
            let collageGap = max(round(4 * scale), floor(imageSize * 0.06))
            let slotSize = max(round(12 * scale), floor((imageSize - collagePad * 2 - collageGap) / 2))
            let slotRadius = slotSize * 0.22
            let gridOriginX = floor((imageSize - (slotSize * 2 + collageGap)) / 2)
            let gridOriginY = floor((imageSize - (slotSize * 2 + collageGap)) / 2)
            for (index, slot) in collageSlots.enumerated() {
                let col = index % 2
                let row = 1 - (index / 2)
                let slotX = gridOriginX + CGFloat(col) * (slotSize + collageGap)
                let slotY = gridOriginY + CGFloat(row) * (slotSize + collageGap)
                slot.frame = NSRect(x: slotX, y: slotY, width: slotSize, height: slotSize)
                slot.layer?.cornerRadius = slotRadius
            }
            borderContainerLayer.frame = cardBox.bounds
            borderMaskLayer.frame = cardBox.bounds
            innerTile.layer?.borderWidth = max(1, round(scale))
            iconView.symbolConfiguration = .init(pointSize: round(38 * scale), weight: .medium)
            borderMaskLayer.borderWidth = borderWidth
            borderMaskLayer.cornerRadius = outerRadius
            borderGradientLayer.bounds = CGRect(x: 0, y: 0, width: diag, height: diag)
            borderGradientLayer.position = CGPoint(x: cardBox.bounds.midX, y: cardBox.bounds.midY)
        }

        applySelectionTransform(animated: false)
    }

    func configureIcons(overflowGames: [GameEntry], fallbackGames: [GameEntry] = []) {
        collageCycler.configure(
            overflowGames: overflowGames,
            fallbackGames: fallbackGames,
            fallbackIconView: iconView,
            collageSlots: collageSlots
        )
    }

    func setCollageCyclingPaused(_ paused: Bool) {
        collageCycler.setPaused(paused, collageSlots: collageSlots)
    }

    func setSelected(_ selected: Bool, animated: Bool) {
        guard selected != isSelected else { return }
        isSelected = selected
        layer?.zPosition = selected ? 10 : 0
        if selected, let parent = superview {
            parent.addSubview(self, positioned: .above, relativeTo: nil)
        }
        applySelectionTransform(animated: animated)
        collageCycler.setSelected(selected, collageSlots: collageSlots)
    }

    func setUseNeutralBorder(_ neutral: Bool, animated: Bool) {
        guard neutral != useNeutralBorder else { return }
        useNeutralBorder = neutral
        if isSelected {
            applySelectionTransform(animated: animated)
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
        if !isSelected {
            applySelectionTransform(animated: true)
        }
    }

    override func mouseExited(with event: NSEvent) {
        clearHoverState()
    }

    func clearHoverState() {
        guard isHovered else { return }
        isHovered = false
        if !isSelected {
            applySelectionTransform(animated: true)
        }
    }

    override func mouseDown(with event: NSEvent) {
        onSelect?()
        onActivate?()
    }

    func pressIn() {
        let size = cardBox.bounds.size
        let scale: CGFloat = 0.97
        let liftY: CGFloat = isSelected ? 4 : 0
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.06
            ctx.allowsImplicitAnimation = true
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            cardBox.layer?.setAffineTransform(
                CGAffineTransform(
                    translationX: size.width * (1 - scale) / 2,
                    y: size.height * (1 - scale) / 2 + liftY
                )
                .scaledBy(x: scale, y: scale)
            )
        }
    }

    func bump(_ direction: NavDirection) {
        guard let layer else { return }
        let offset: CGFloat = 10
        let dx: CGFloat
        let dy: CGFloat
        switch direction {
        case .left: dx = -offset; dy = 0
        case .right: dx = offset; dy = 0
        case .up: dx = 0; dy = offset
        case .down: dx = 0; dy = -offset
        }
        let anim = CAKeyframeAnimation(keyPath: "transform")
        let rest = CATransform3DIdentity
        let nudged = CATransform3DMakeTranslation(dx, dy, 0)
        anim.values = [
            NSValue(caTransform3D: rest),
            NSValue(caTransform3D: nudged),
            NSValue(caTransform3D: rest),
        ]
        anim.keyTimes = [0, 0.35, 1]
        anim.duration = 0.20
        anim.timingFunctions = [
            CAMediaTimingFunction(name: .easeOut),
            CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0),
        ]
        layer.add(anim, forKey: "boundaryBump")
    }

    private func applySelectionTransform(animated: Bool) {
        let scale: CGFloat = isSelected ? 1.50 : (isHovered ? 1.02 : 1.0)
        let liftY: CGFloat = isSelected ? 4 : 0
        let highlight = useNeutralBorder ? Theme.nxWhite : Theme.cream
        let midStep = highlight.withBrightnessFactor(0.74)
        let deepStep = highlight.withBrightnessFactor(0.48)
        let size = cardBox.bounds.size

        CATransaction.withoutActions {
            borderGradientLayer.colors = [
                highlight.cgColor,
                midStep.cgColor,
                deepStep.cgColor,
                midStep.cgColor,
                highlight.cgColor,
                midStep.cgColor,
                deepStep.cgColor,
                midStep.cgColor,
                highlight.cgColor,
            ]
        }

        let transform = CGAffineTransform(
            translationX: size.width * (1 - scale) / 2,
            y: size.height * (1 - scale) / 2 + liftY
        )
        .scaledBy(x: scale, y: scale)

        let duration = animated ? 0.14 : 0.0
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = duration
            ctx.allowsImplicitAnimation = animated
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            cardBox.layer?.setAffineTransform(transform)
            borderContainerLayer.opacity = isSelected ? 1.0 : 0.0
        }

        if isSelected {
            if borderGradientLayer.animation(forKey: "nxBorderSpin") == nil {
                let spin = CABasicAnimation(keyPath: "transform.rotation.z")
                spin.fromValue = 0.0
                spin.toValue = Double.pi * 2.0
                spin.duration = 4.2
                spin.repeatCount = .infinity
                spin.isRemovedOnCompletion = false
                borderGradientLayer.add(spin, forKey: "nxBorderSpin")
            }
            iconView.contentTintColor = Theme.nxWhite
        } else {
            borderGradientLayer.removeAnimation(forKey: "nxBorderSpin")
            iconView.contentTintColor = Theme.nxWhite.withAlphaComponent(0.92)
        }
    }
}
