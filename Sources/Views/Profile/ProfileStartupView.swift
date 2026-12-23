import AppKit
import QuartzCore

/// Full-stage PS5-style "Who's playing?" boot screen with a drifting squircle game icon wall.
final class ProfileStartupView: NSView {
    var onSelectProfile: ((PlayerProfile) -> Void)?
    var onAddProfile: (() -> Void)?
    var onQuit: (() -> Void)?

    private let mosaicContainer = CALayer()
    private let wallLayer = CALayer()
    private let scrimLayer = CAGradientLayer()
    private let bottomAccentLayer = CAGradientLayer()
    private let titleLabel = NSTextField(labelWithString: "Who's playing?")
    private let greetingLabel = NSTextField(labelWithString: "")
    private let headerStack = NSStackView()
    private let centerStack = NSStackView()
    private let cardsRow = NSStackView()
    private let hintBar = NSStackView()
    private var currentScale: CGFloat = 1.0
    private var centerYConstraint: NSLayoutConstraint?
    private var hintBottomConstraint: NSLayoutConstraint?

    private weak var store: ProfileStore?
    private var controllerStatus = ControllerStatus(connected: false, glyphs: ControllerGlyphs())
    private var cardTiles: [ProfileCardTileView] = []
    private var focusedIndex = 0
    private var isOpen = false
    private var iconLoadTask: Task<Void, Never>?
    private var loadedIconImages: [CGImage] = []
    private var hasBuiltBackdrop = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        iconLoadTask?.cancel()
    }

    private func setup() {
        isHidden = true
        alphaValue = 0
        wantsLayer = true
        layer?.backgroundColor = Theme.background.cgColor
        layer?.masksToBounds = true

        var perspective = CATransform3DIdentity
        perspective.m34 = -1.0 / 1200.0
        mosaicContainer.sublayerTransform = perspective
        mosaicContainer.opacity = 0
        mosaicContainer.addSublayer(wallLayer)
        layer?.addSublayer(mosaicContainer)

        scrimLayer.type = .radial
        scrimLayer.startPoint = CGPoint(x: 0.5, y: 0.5)
        scrimLayer.endPoint = CGPoint(x: 1.0, y: 1.0)
        scrimLayer.colors = [
            Theme.background.withAlphaComponent(0.50).cgColor,
            Theme.background.withAlphaComponent(0.78).cgColor,
            Theme.background.withAlphaComponent(0.95).cgColor,
        ]
        scrimLayer.locations = [0.0, 0.55, 1.0]
        layer?.addSublayer(scrimLayer)

        bottomAccentLayer.type = .axial
        bottomAccentLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        bottomAccentLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        bottomAccentLayer.locations = [0.0, 0.55, 1.0]
        bottomAccentLayer.opacity = 0
        layer?.addSublayer(bottomAccentLayer)

        titleLabel.font = .systemFont(ofSize: 36, weight: .bold)
        titleLabel.textColor = Theme.nxWhite
        titleLabel.alignment = .center
        let titleShadow = NSShadow()
        titleShadow.shadowColor = NSColor.black.withAlphaComponent(0.65)
        titleShadow.shadowBlurRadius = 12
        titleShadow.shadowOffset = NSSize(width: 0, height: -2)
        titleLabel.shadow = titleShadow

        greetingLabel.font = .systemFont(ofSize: 18, weight: .medium)
        greetingLabel.textColor = Theme.mutedText
        greetingLabel.alignment = .center

        headerStack.addArrangedSubview(titleLabel)
        headerStack.addArrangedSubview(greetingLabel)
        headerStack.orientation = .vertical
        headerStack.alignment = .centerX
        headerStack.spacing = 8

        cardsRow.orientation = .horizontal
        cardsRow.spacing = 24
        cardsRow.alignment = .centerY
        cardsRow.translatesAutoresizingMaskIntoConstraints = false

        centerStack.addArrangedSubview(headerStack)
        centerStack.addArrangedSubview(cardsRow)
        centerStack.orientation = .vertical
        centerStack.alignment = .centerX
        centerStack.spacing = 40
        centerStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(centerStack)

        hintBar.orientation = .horizontal
        hintBar.spacing = 28
        hintBar.alignment = .centerY
        hintBar.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hintBar)

        let centerY = centerStack.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -56)
        let hintBottom = hintBar.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -40)
        centerYConstraint = centerY
        hintBottomConstraint = hintBottom

        NSLayoutConstraint.activate([
            centerStack.centerXAnchor.constraint(equalTo: centerXAnchor),
            centerY,
            cardsRow.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 48),
            cardsRow.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -48),

            hintBottom,
            hintBar.centerXAnchor.constraint(equalTo: centerXAnchor),
        ])
    }

    override func layout() {
        super.layout()
        let scale = UIScale.factor(for: bounds.size)
        if abs(scale - currentScale) > 0.01 {
            currentScale = scale
            titleLabel.font = .systemFont(ofSize: round(36 * scale), weight: .bold)
            greetingLabel.font = .systemFont(ofSize: round(18 * scale), weight: .medium)
            headerStack.spacing = round(8 * scale)
            cardsRow.spacing = round(24 * scale)
            centerStack.spacing = round(40 * scale)
            hintBar.spacing = round(28 * scale)
            centerYConstraint?.constant = -round(56 * scale)
            hintBottomConstraint?.constant = -round(40 * scale)
            for tile in cardTiles {
                tile.updateScale(scale)
            }
            rebuildHints()
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        var perspective = CATransform3DIdentity
        perspective.m34 = -1.0 / (1200.0 * UIScale.factor(for: bounds.size))
        mosaicContainer.sublayerTransform = perspective
        mosaicContainer.frame = bounds
        scrimLayer.frame = bounds
        bottomAccentLayer.frame = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height * 0.32)
        CATransaction.commit()
        if !loadedIconImages.isEmpty, !hasBuiltBackdrop {
            buildMosaicWall(images: loadedIconImages)
        }
    }

    private static func greetingText() -> String {
        let hour = Calendar.current.component(.hour, from: Date())
        let period = if hour < 12 {
            "Good morning"
        } else if hour < 18 {
            "Good afternoon"
        } else {
            "Good evening"
        }
        return "\(period) · Pick a player to jump in"
    }

    func present(store: ProfileStore, controllerStatus: ControllerStatus, games: [GameEntry] = []) {
        self.store = store
        self.controllerStatus = controllerStatus
        greetingLabel.stringValue = Self.greetingText()
        isOpen = true
        rebuildCards()
        rebuildHints()

        isHidden = false
        alphaValue = 1
        layoutSubtreeIfNeeded()
        bottomAccentLayer.opacity = 1
        updateAmbientGlow(animated: false)
        animateCardsEntrance()
        updateBackdropGames(games)
    }

    func updateBackdropGames(_ games: [GameEntry]) {
        guard isOpen, !hasBuiltBackdrop else { return }
        let iconURLs = games.compactMap(\.iconURL).prefix(20)
        guard !iconURLs.isEmpty else { return }
        let urls = Array(iconURLs)
        iconLoadTask?.cancel()
        iconLoadTask = Task { @MainActor [weak self] in
            let images = await Task.detached(priority: .utility) { () -> [CGImage] in
                var decoded: [CGImage] = []
                decoded.reserveCapacity(urls.count)
                for url in urls {
                    guard !Task.isCancelled else { break }
                    if let image = NSImage(contentsOf: url),
                       let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
                    {
                        decoded.append(cgImage)
                    }
                }
                return decoded
            }.value
            guard let self, isOpen, !images.isEmpty else { return }
            loadedIconImages = images
            buildMosaicWall(images: images)
        }
    }

    private func buildMosaicWall(images: [CGImage]) {
        guard bounds.width > 0, bounds.height > 0, !images.isEmpty else { return }
        hasBuiltBackdrop = true

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        wallLayer.removeAllAnimations()
        wallLayer.sublayers?.forEach { $0.removeFromSuperlayer() }

        let w = max(bounds.width, 1280)
        let h = max(bounds.height, 720)
        let tileSize: CGFloat = 216
        let gap: CGFloat = 24
        let step = tileSize + gap
        let cols = Int(ceil(w * 1.45 / step)) + 2
        let rows = Int(ceil(h * 1.45 / step)) + 2
        let wallW = CGFloat(cols) * step
        let wallH = CGFloat(rows) * step

        wallLayer.bounds = CGRect(x: 0, y: 0, width: wallW, height: wallH)
        let basePosition = CGPoint(x: w * 0.5, y: h * 0.5)
        wallLayer.position = basePosition

        var tilt = CATransform3DIdentity
        tilt = CATransform3DRotate(tilt, 10 * .pi / 180, 1, 0, 0)
        tilt = CATransform3DRotate(tilt, -8 * .pi / 180, 0, 0, 1)
        wallLayer.transform = tilt

        let appIconCG = NSApp.applicationIconImage?.cgImage(forProposedRect: nil, context: nil, hints: nil)
        let pool = images.shuffled()
        for row in 0 ..< rows {
            for col in 0 ..< cols {
                let tileIndex = row * cols + col
                let tile = CALayer()
                tile.bounds = CGRect(x: 0, y: 0, width: tileSize, height: tileSize)
                let staggerX: CGFloat = row.isMultiple(of: 2) ? 0 : step * 0.5
                tile.position = CGPoint(
                    x: CGFloat(col) * step + tileSize * 0.5 + staggerX - step * 0.25,
                    y: CGFloat(row) * step + tileSize * 0.5
                )
                tile.cornerRadius = tileSize * 0.225
                tile.cornerCurve = .continuous
                tile.masksToBounds = true
                tile.contentsGravity = .resizeAspectFill
                tile.backgroundColor = Theme.surface.cgColor
                if let appIconCG, (tileIndex + 7).isMultiple(of: 15) {
                    tile.contents = appIconCG
                    tile.opacity = 0.65
                } else {
                    tile.contents = pool[tileIndex % pool.count]
                }
                wallLayer.addSublayer(tile)
            }
        }
        CATransaction.commit()

        let drift = CABasicAnimation(keyPath: "position")
        drift.fromValue = CGPoint(x: basePosition.x - 42, y: basePosition.y - 24)
        drift.toValue = CGPoint(x: basePosition.x + 42, y: basePosition.y + 24)
        drift.duration = 36
        drift.autoreverses = true
        drift.repeatCount = .infinity
        drift.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        wallLayer.add(drift, forKey: "startupDrift")

        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = Float(0)
        fade.toValue = Float(0.28)
        fade.duration = 0.55
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        mosaicContainer.opacity = 0.28
        mosaicContainer.add(fade, forKey: "startupMosaicFade")
    }

    private func animateCardsEntrance() {
        for (idx, tile) in cardTiles.enumerated() {
            tile.alphaValue = 0
            tile.layer?.removeAnimation(forKey: "startupRise")
            let baseTransform = tile.layer?.transform ?? CATransform3DIdentity
            let startTransform = CATransform3DTranslate(baseTransform, 0, -22, 0)
            let anim = CABasicAnimation(keyPath: "transform")
            anim.fromValue = NSValue(caTransform3D: startTransform)
            anim.toValue = NSValue(caTransform3D: baseTransform)
            anim.duration = 0.28
            anim.beginTime = CACurrentMediaTime() + Double(idx) * 0.05
            anim.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            anim.fillMode = .backwards
            tile.layer?.add(anim, forKey: "startupRise")

            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.24
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                tile.animator().alphaValue = 1
            }
        }
    }

    func dismiss(completion: (() -> Void)? = nil) {
        guard isOpen else {
            completion?()
            return
        }
        isOpen = false
        iconLoadTask?.cancel()
        iconLoadTask = nil
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.22
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().alphaValue = 0
        } completionHandler: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, !isOpen else { return }
                isHidden = true
                clearBackdrop()
                clearCards()
                completion?()
            }
        }
    }

    private func clearBackdrop() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        wallLayer.removeAllAnimations()
        mosaicContainer.removeAllAnimations()
        wallLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
        mosaicContainer.opacity = 0
        CATransaction.commit()
        loadedIconImages.removeAll()
        hasBuiltBackdrop = false
    }

    func updateControllerStatus(_ status: ControllerStatus) {
        controllerStatus = status
        guard isOpen else { return }
        rebuildHints()
    }

    func moveSelection(_ dir: NavDirection) {
        guard isOpen, !cardTiles.isEmpty else { return }
        guard dir == .left || dir == .right else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        let delta = dir == .right ? 1 : -1
        focusedIndex = (focusedIndex + delta + cardTiles.count) % cardTiles.count
        SoundFX.play(.hover)
        Haptics.play(.tick)
        updateFocus()
    }

    func confirmCurrent() {
        guard isOpen, let store else { return }
        if focusedIndex < store.profiles.count {
            let selected = store.profiles[focusedIndex]
            SoundFX.play(.check)
            Haptics.play(.tick)
            onSelectProfile?(selected)
        } else if store.canAddProfile {
            SoundFX.play(.open)
            Haptics.play(.tick)
            onAddProfile?()
        }
    }

    func reloadCards() {
        guard isOpen else { return }
        rebuildCards()
    }

    func requestQuit() {
        guard isOpen else { return }
        SoundFX.play(.stop)
        onQuit?()
    }

    private func rebuildCards() {
        clearCards()
        guard let store else { return }

        for (idx, profile) in store.profiles.enumerated() {
            let tile = ProfileCardTileView()
            tile.updateScale(currentScale)
            tile.configure(profile: profile, isActive: false, isGameRunning: false)
            tile.onClick = { [weak self] in
                guard let self else { return }
                focusedIndex = idx
                confirmCurrent()
            }
            cardTiles.append(tile)
            cardsRow.addArrangedSubview(tile)
        }

        if store.canAddProfile {
            let addIdx = cardTiles.count
            let addTile = ProfileCardTileView()
            addTile.updateScale(currentScale)
            addTile.configureAsAdd()
            addTile.onClick = { [weak self] in
                guard let self else { return }
                focusedIndex = addIdx
                confirmCurrent()
            }
            cardTiles.append(addTile)
            cardsRow.addArrangedSubview(addTile)
        }

        focusedIndex = store.profiles.firstIndex { $0.slot == store.activeSlot } ?? 0
        updateFocus(animated: false)
    }

    private func clearCards() {
        for view in cardsRow.arrangedSubviews {
            cardsRow.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        cardTiles.removeAll()
    }

    private func updateFocus(animated: Bool = true) {
        for (idx, tile) in cardTiles.enumerated() {
            tile.setFocused(idx == focusedIndex)
        }
        updateAmbientGlow(animated: animated)
    }

    private func updateAmbientGlow(animated: Bool) {
        let accent: NSColor = if let store, store.profiles.indices.contains(focusedIndex) {
            store.profiles[focusedIndex].accentColor.nsColor
        } else {
            Theme.nxWhite
        }
        let colors: [CGColor] = [
            accent.withAlphaComponent(0.11).cgColor,
            accent.withAlphaComponent(0.04).cgColor,
            NSColor.clear.cgColor,
        ]
        CATransaction.begin()
        if animated {
            CATransaction.setAnimationDuration(0.32)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        } else {
            CATransaction.setDisableActions(true)
        }
        bottomAccentLayer.colors = colors
        CATransaction.commit()
    }

    private func rebuildHints() {
        let glyphs = controllerStatus.glyphs
        let hints = [
            HintStackBuilder.item(symbol: glyphs.a, label: "Select", key: "Return") { [weak self] in
                self?.confirmCurrent()
            },
            HintStackBuilder.item(symbol: glyphs.b, label: "Quit", key: "Esc") { [weak self] in
                self?.requestQuit()
            },
        ]
        HintStackBuilder.populateHintStack(
            hintBar,
            hints: hints,
            isControllerConnected: controllerStatus.connected,
            fontSize: round(18 * currentScale),
            glyphSize: round(24 * currentScale)
        )
    }
}
