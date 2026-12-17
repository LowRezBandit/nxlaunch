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

    private var overflowPool: [GameEntry] = []
    private var sampledKeys: [String] = []
    private var iconLoadTask: Task<Void, Never>?
    private var collageCycleTask: Task<Void, Never>?
    private var lastSwappedSlot = -1
    private var isCollageCyclingPaused = false
    private var isSelected = false
    private var isHovered = false
    private var useNeutralBorder = false
    private var trackingAreaRef: NSTrackingArea?

    var onSelect: (() -> Void)?
    var onActivate: (() -> Void)?

    deinit {
        iconLoadTask?.cancel()
        collageCycleTask?.cancel()
    }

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
        let maxScale: CGFloat = 1.12
        let baseSize = max(48, min(bounds.width / maxScale, bounds.height / maxScale))
        let fontSize = min(24, max(15, round(baseSize * 0.115)))
        let titleH = ceil(fontSize * 1.35)
        let minGap = max(12, round(baseSize * 0.065))
        let iconSize = max(48, floor(min(bounds.width / maxScale, (bounds.height - titleH - minGap) / maxScale)))
        let scaleExpand = ceil(iconSize * (maxScale - 1) / 2)
        let boxX = floor((bounds.width - iconSize) / 2)
        let boxY = titleH + minGap + scaleExpand

        let borderWidth = min(5.0, max(2.5, round(iconSize * 0.022 * 2) / 2))
        let inset = borderWidth * 2
        let imageSize = max(0, iconSize - inset * 2)
        let imageRadius = imageSize * 0.225
        let outerRadius = imageRadius + inset
        let diag = ceil(iconSize * 1.45)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        cardBox.frame = NSRect(x: boxX, y: boxY, width: iconSize, height: iconSize)
        cardBox.layer?.cornerRadius = outerRadius
        innerTile.frame = cardBox.bounds.insetBy(dx: inset, dy: inset)
        innerTile.layer?.cornerRadius = imageRadius
        let collagePad = floor(imageSize * 0.12)
        let collageGap = max(4, floor(imageSize * 0.06))
        let slotSize = max(12, floor((imageSize - collagePad * 2 - collageGap) / 2))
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
        borderMaskLayer.borderWidth = borderWidth
        borderMaskLayer.cornerRadius = outerRadius
        borderGradientLayer.bounds = CGRect(x: 0, y: 0, width: diag, height: diag)
        borderGradientLayer.position = CGPoint(x: cardBox.bounds.midX, y: cardBox.bounds.midY)
        CATransaction.commit()

        applySelectionTransform(animated: false)
    }

    func configureIcons(overflowGames: [GameEntry]) {
        overflowPool = overflowGames
        guard !overflowGames.isEmpty else {
            sampledKeys = []
            iconLoadTask?.cancel()
            iconLoadTask = nil
            stopCollageCycle()
            iconView.isHidden = false
            for slot in collageSlots {
                slot.image = nil
                slot.isHidden = true
            }
            return
        }

        let byKey = Dictionary(overflowGames.map { (LauncherState.key(for: $0), $0) }, uniquingKeysWith: { first, _ in first })
        let targetCount = min(4, overflowGames.count)
        let existingMatches = sampledKeys.compactMap { byKey[$0] }
        let selectedGames: [GameEntry]
        if existingMatches.count == targetCount {
            selectedGames = existingMatches
        } else {
            selectedGames = Array(overflowGames.shuffled().prefix(targetCount))
            sampledKeys = selectedGames.map { LauncherState.key(for: $0) }
        }

        iconView.isHidden = true
        for (index, slot) in collageSlots.enumerated() {
            slot.isHidden = index >= selectedGames.count
            if index >= selectedGames.count {
                slot.image = nil
            }
        }

        iconLoadTask?.cancel()
        iconLoadTask = Task { @MainActor [weak self] in
            await withTaskGroup(of: (Int, NSImage?).self) { group in
                for (index, entry) in selectedGames.enumerated() {
                    group.addTask {
                        let loaded = await GameAssetStore.shared.assets(for: entry.appURL, iconURL: entry.iconURL)
                        return (index, loaded?.image)
                    }
                }
                for await (index, image) in group {
                    guard !Task.isCancelled, let self, self.collageSlots.indices.contains(index) else { return }
                    self.collageSlots[index].image = image
                }
            }
        }
        updateCollageCycleState()
    }

    func setCollageCyclingPaused(_ paused: Bool) {
        guard paused != isCollageCyclingPaused else { return }
        isCollageCyclingPaused = paused
        updateCollageCycleState()
    }

    private func updateCollageCycleState() {
        let shouldRun = isSelected && !isCollageCyclingPaused && overflowPool.count > 4
        if shouldRun {
            guard collageCycleTask == nil else { return }
            collageCycleTask = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 6_500_000_000)
                    guard let self, !Task.isCancelled, isSelected, !isCollageCyclingPaused else { break }
                    await swapRandomCollageSlot()
                }
            }
        } else {
            stopCollageCycle()
        }
    }

    private func stopCollageCycle() {
        collageCycleTask?.cancel()
        collageCycleTask = nil
    }

    private func swapRandomCollageSlot() async {
        let activeSet = Set(sampledKeys)
        let candidates = overflowPool.filter { !activeSet.contains(LauncherState.key(for: $0)) }
        guard !candidates.isEmpty, sampledKeys.count == 4 else { return }

        let slotOptions = (0 ..< 4).filter { $0 != lastSwappedSlot }
        guard let slotIndex = slotOptions.randomElement(),
              let nextGame = candidates.randomElement()
        else { return }

        let loaded = await GameAssetStore.shared.assets(for: nextGame.appURL, iconURL: nextGame.iconURL)
        guard !Task.isCancelled, isSelected, !isCollageCyclingPaused,
              let image = loaded?.image,
              collageSlots.indices.contains(slotIndex),
              sampledKeys.indices.contains(slotIndex)
        else { return }

        lastSwappedSlot = slotIndex
        sampledKeys[slotIndex] = LauncherState.key(for: nextGame)
        let slot = collageSlots[slotIndex]
        let fade = CATransition()
        fade.type = .fade
        fade.duration = 0.45
        fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        slot.layer?.add(fade, forKey: "collageSwap")
        slot.image = image
    }

    func setSelected(_ selected: Bool, animated: Bool) {
        guard selected != isSelected else { return }
        isSelected = selected
        layer?.zPosition = selected ? 10 : 0
        if selected, let parent = superview {
            parent.addSubview(self, positioned: .above, relativeTo: nil)
        }
        applySelectionTransform(animated: animated)
        updateCollageCycleState()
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
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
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

        CATransaction.begin()
        CATransaction.setDisableActions(true)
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
        CATransaction.commit()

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
