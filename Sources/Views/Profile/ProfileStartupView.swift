import AppKit
import QuartzCore

/// 10-foot console-style startup profile selector featuring a living game-art backdrop
/// and pure floating borderless circular avatars in the lower third.
final class ProfileStartupView: NSView {
    var onSelectProfile: ((PlayerProfile) -> Void)?
    var onAddProfile: (() -> Void)?
    var onQuit: (() -> Void)?

    private let ambientGradientLayer = CAGradientLayer()
    private let fallbackIconsContainer = CALayer()
    private let fallbackIconsWall = CALayer()
    private let backdropContainer = CALayer()
    private let vignetteLayer = CAGradientLayer()

    private let contentStack = NSStackView()
    private let avatarsViewport = EdgeFadedViewportView()
    private let avatarsTrack = NSView()
    private let avatarsRow = NSStackView()
    private let metadataStack = NSStackView()
    private let nameLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let hintBar = NSStackView()

    private var currentScale: CGFloat = 1.0
    private var contentBottomConstraint: NSLayoutConstraint?
    private var hintBottomConstraint: NSLayoutConstraint?
    private var avatarsTrackCenterXConstraint: NSLayoutConstraint?

    private weak var store: ProfileStore?
    private var controllerStatus = ControllerStatus(connected: false, glyphs: ControllerGlyphs())
    private var avatarViews: [ProfileStartupAvatarView] = []
    private var focusedIndex = 0
    private var isOpen = false
    private let artworkTargetOpacity: Float = 1.0
    private var backdropTransitionToken = 0
    private var artworkTask: Task<Void, Never>?
    private var iconLoadTask: Task<Void, Never>?
    private var backdropRequestToken = 0
    private var currentBackdropTitleID: String?
    private var recentGameProvider: ((PlayerProfile) -> (game: GameEntry, timestamp: Double)?)?
    private var allowNetworkMetadata = false
    private let cgImageCache = NSCache<NSImage, CGImage>()
    private let bannerCache = NSCache<NSString, NSImage>()
    private var loadedIconImages: [CGImage] = []
    private var pendingIconGames: [GameEntry] = []
    private var hasBuiltFallbackWall = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        artworkTask?.cancel()
        iconLoadTask?.cancel()
    }

    private func setup() {
        isHidden = true
        alphaValue = 0
        wantsLayer = true
        layer?.backgroundColor = Theme.background.cgColor
        layer?.masksToBounds = true

        ambientGradientLayer.type = .radial
        ambientGradientLayer.startPoint = CGPoint(x: 0.5, y: 0.25)
        ambientGradientLayer.endPoint = CGPoint(x: 1.45, y: 1.35)
        ambientGradientLayer.locations = [0.0, 0.5, 1.0]
        layer?.addSublayer(ambientGradientLayer)

        fallbackIconsContainer.masksToBounds = true
        fallbackIconsContainer.opacity = 0
        fallbackIconsContainer.addSublayer(fallbackIconsWall)
        layer?.addSublayer(fallbackIconsContainer)

        backdropContainer.masksToBounds = true
        backdropContainer.opacity = 1.0
        layer?.addSublayer(backdropContainer)

        // Bottom-heavy vignette dims opaque 1.0 artwork layers identically to 0.48 alpha, preventing stacking flashes.
        vignetteLayer.type = .axial
        vignetteLayer.startPoint = CGPoint(x: 0.5, y: 1.0)
        vignetteLayer.endPoint = CGPoint(x: 0.5, y: 0.0)
        vignetteLayer.colors = [
            Theme.background.withAlphaComponent(0.74).cgColor,
            Theme.background.withAlphaComponent(0.85).cgColor,
            Theme.background.withAlphaComponent(0.96).cgColor,
            Theme.background.withAlphaComponent(0.99).cgColor,
        ]
        vignetteLayer.locations = [0.0, 0.42, 0.70, 1.0]
        layer?.addSublayer(vignetteLayer)

        avatarsViewport.translatesAutoresizingMaskIntoConstraints = false

        avatarsTrack.wantsLayer = true
        avatarsTrack.layer?.masksToBounds = false
        avatarsTrack.translatesAutoresizingMaskIntoConstraints = false

        avatarsRow.orientation = .horizontal
        avatarsRow.spacing = 44
        avatarsRow.alignment = .centerY
        avatarsRow.translatesAutoresizingMaskIntoConstraints = false
        avatarsTrack.addSubview(avatarsRow)
        avatarsViewport.addSubview(avatarsTrack)

        let trackCenterX = avatarsTrack.centerXAnchor.constraint(equalTo: avatarsViewport.centerXAnchor)
        avatarsTrackCenterXConstraint = trackCenterX

        NSLayoutConstraint.activate([
            avatarsRow.topAnchor.constraint(equalTo: avatarsTrack.topAnchor),
            avatarsRow.bottomAnchor.constraint(equalTo: avatarsTrack.bottomAnchor),
            avatarsRow.leadingAnchor.constraint(equalTo: avatarsTrack.leadingAnchor),
            avatarsRow.trailingAnchor.constraint(equalTo: avatarsTrack.trailingAnchor),
            trackCenterX,
            avatarsTrack.topAnchor.constraint(equalTo: avatarsViewport.topAnchor),
            avatarsTrack.bottomAnchor.constraint(equalTo: avatarsViewport.bottomAnchor),
        ])

        nameLabel.font = .systemFont(ofSize: 38, weight: .bold)
        nameLabel.textColor = Theme.nxWhite
        nameLabel.alignment = .center
        nameLabel.lineBreakMode = .byTruncatingTail
        let nameShadow = NSShadow()
        nameShadow.shadowColor = NSColor.black.withAlphaComponent(0.65)
        nameShadow.shadowBlurRadius = 14
        nameShadow.shadowOffset = NSSize(width: 0, height: -2)
        nameLabel.shadow = nameShadow

        subtitleLabel.font = .systemFont(ofSize: 17, weight: .medium)
        subtitleLabel.textColor = Theme.mutedText
        subtitleLabel.alignment = .center
        subtitleLabel.lineBreakMode = .byTruncatingTail

        metadataStack.orientation = .vertical
        metadataStack.alignment = .centerX
        metadataStack.spacing = 6
        metadataStack.addArrangedSubview(nameLabel)
        metadataStack.addArrangedSubview(subtitleLabel)
        metadataStack.translatesAutoresizingMaskIntoConstraints = false

        contentStack.orientation = .vertical
        contentStack.alignment = .centerX
        contentStack.spacing = 32
        contentStack.addArrangedSubview(avatarsViewport)
        contentStack.addArrangedSubview(metadataStack)
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(contentStack)

        hintBar.orientation = .horizontal
        hintBar.spacing = 24
        hintBar.alignment = .centerY
        hintBar.alphaValue = 0.72
        hintBar.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hintBar)

        let contentBottom = contentStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -112)
        let hintBottom = hintBar.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -34)
        contentBottomConstraint = contentBottom
        hintBottomConstraint = hintBottom

        NSLayoutConstraint.activate([
            contentStack.leadingAnchor.constraint(equalTo: leadingAnchor),
            contentStack.trailingAnchor.constraint(equalTo: trailingAnchor),
            avatarsViewport.widthAnchor.constraint(equalTo: contentStack.widthAnchor),
            contentBottom,
            metadataStack.widthAnchor.constraint(lessThanOrEqualToConstant: 780),
            hintBottom,
            hintBar.centerXAnchor.constraint(equalTo: centerXAnchor),
        ])
    }

    override func layout() {
        super.layout()
        let scale = UIScale.factor(for: bounds.size)
        if abs(scale - currentScale) > 0.01 {
            currentScale = scale
            nameLabel.font = .systemFont(ofSize: round(38 * scale), weight: .bold)
            subtitleLabel.font = .systemFont(ofSize: round(17 * scale), weight: .medium)
            avatarsRow.spacing = round(44 * scale)
            metadataStack.spacing = round(6 * scale)
            contentStack.spacing = round(32 * scale)
            hintBar.spacing = round(24 * scale)
            contentBottomConstraint?.constant = -round(112 * scale)
            hintBottomConstraint?.constant = -round(34 * scale)
            for (idx, avatarView) in avatarViews.enumerated() {
                avatarView.updateScale(scale)
                avatarView.setFocused(idx == focusedIndex, animated: false)
            }
            rebuildHints()
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ambientGradientLayer.frame = bounds
        fallbackIconsContainer.frame = bounds
        backdropContainer.frame = bounds
        for sublayer in backdropContainer.sublayers ?? [] {
            sublayer.frame = backdropContainer.bounds
        }
        vignetteLayer.frame = bounds
        CATransaction.commit()
        if !loadedIconImages.isEmpty, !hasBuiltFallbackWall {
            buildFallbackIconWall(images: loadedIconImages)
        }
        if avatarsTrack.layer?.animation(forKey: "avatarsRowScroll") == nil {
            updateAvatarsScrollPosition(animated: false)
        }
    }

    func present(
        store: ProfileStore,
        controllerStatus: ControllerStatus,
        games: [GameEntry] = [],
        recentGameProvider: ((PlayerProfile) -> (game: GameEntry, timestamp: Double)?)? = nil,
        allowNetworkMetadata: Bool = false
    ) {
        self.store = store
        self.controllerStatus = controllerStatus
        self.allowNetworkMetadata = allowNetworkMetadata
        if let recentGameProvider {
            self.recentGameProvider = recentGameProvider
        } else if let fallback = games.first {
            self.recentGameProvider = { _ in (fallback, 0) }
        }
        isOpen = true
        rebuildAvatars()
        rebuildHints()

        isHidden = false
        alphaValue = 1
        pendingIconGames = games
        layoutSubtreeIfNeeded()
        updateFocusedState(animated: false)
        animateAvatarsEntrance()
    }

    func updateBackdropGames(_ games: [GameEntry]) {
        guard isOpen, !games.isEmpty else { return }
        pendingIconGames = games
        if recentGameProvider == nil, let fallback = games.first {
            recentGameProvider = { _ in (fallback, 0) }
        }
        updateMetadataAndBackdrop(animated: true)
    }

    private func loadFallbackIconsIfNeeded(from games: [GameEntry]) {
        guard isOpen, !hasBuiltFallbackWall, iconLoadTask == nil else { return }
        let urls = Array(games.compactMap(\.iconURL).prefix(18))
        guard !urls.isEmpty else { return }
        iconLoadTask = Task { @MainActor [weak self] in
            let images = await Task.detached(priority: .utility) { () -> [CGImage] in
                var decoded: [CGImage] = []
                decoded.reserveCapacity(urls.count)
                for url in urls {
                    guard !Task.isCancelled else { break }
                    if let image = NSImage(contentsOf: url),
                       let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
                    {
                        decoded.append(cg)
                    }
                }
                return decoded
            }.value
            guard let self, isOpen, !images.isEmpty else { return }
            iconLoadTask = nil
            loadedIconImages = images
            buildFallbackIconWall(images: images)
            let showingHero = currentBackdropTitleID != nil
            setFallbackIconsVisible(!showingHero, animated: true)
        }
    }

    private func buildFallbackIconWall(images: [CGImage]) {
        guard bounds.width > 0, bounds.height > 0, !images.isEmpty else { return }
        hasBuiltFallbackWall = true

        let scale = UIScale.factor(for: bounds.size)
        let w = max(bounds.width, round(1280 * scale))
        let h = max(bounds.height, round(720 * scale))
        let tileSize = round(184 * scale)
        let gap = round(26 * scale)
        let step = tileSize + gap
        let cols = Int(ceil(w * 1.35 / step)) + 2
        let rows = Int(ceil(h * 1.35 / step)) + 2
        let wallW = CGFloat(cols) * step
        let wallH = CGFloat(rows) * step

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fallbackIconsWall.removeAllAnimations()
        fallbackIconsWall.sublayers?.forEach { $0.removeFromSuperlayer() }
        fallbackIconsWall.bounds = CGRect(x: 0, y: 0, width: wallW, height: wallH)
        let basePosition = CGPoint(x: w * 0.5, y: h * 0.5)
        fallbackIconsWall.position = basePosition

        var tilt = CATransform3DIdentity
        tilt = CATransform3DRotate(tilt, 8 * .pi / 180, 1, 0, 0)
        tilt = CATransform3DRotate(tilt, -6 * .pi / 180, 0, 0, 1)
        fallbackIconsWall.transform = tilt

        for row in 0 ..< rows {
            for col in 0 ..< cols {
                let idx = row * cols + col
                let tile = CALayer()
                tile.bounds = CGRect(x: 0, y: 0, width: tileSize, height: tileSize)
                let staggerX = row.isMultiple(of: 2) ? 0 : step * 0.5
                tile.position = CGPoint(
                    x: CGFloat(col) * step + tileSize * 0.5 + staggerX - step * 0.25,
                    y: CGFloat(row) * step + tileSize * 0.5
                )
                tile.cornerRadius = tileSize * 0.22
                tile.cornerCurve = .continuous
                tile.masksToBounds = true
                tile.contentsGravity = .resizeAspectFill
                tile.contents = images[idx % images.count]
                fallbackIconsWall.addSublayer(tile)
            }
        }
        CATransaction.commit()

        let drift = CABasicAnimation(keyPath: "position")
        let driftX = round(36 * scale)
        let driftY = round(20 * scale)
        drift.fromValue = CGPoint(x: basePosition.x - driftX, y: basePosition.y - driftY)
        drift.toValue = CGPoint(x: basePosition.x + driftX, y: basePosition.y + driftY)
        drift.duration = 42
        drift.autoreverses = true
        drift.repeatCount = .infinity
        drift.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        fallbackIconsWall.add(drift, forKey: "fallbackIconDrift")
    }

    private func setFallbackIconsVisible(_ visible: Bool, animated: Bool) {
        if visible, !hasBuiltFallbackWall, !pendingIconGames.isEmpty {
            loadFallbackIconsIfNeeded(from: pendingIconGames)
        }
        let target: Float = visible && hasBuiltFallbackWall ? 0.16 : 0.0
        let current = fallbackIconsContainer.presentation()?.opacity ?? fallbackIconsContainer.opacity
        guard abs(current - target) > 0.005 else { return }
        if animated {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = current
            fade.toValue = target
            fade.duration = 0.18
            fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
            fallbackIconsContainer.add(fade, forKey: "fallbackIconsFade")
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fallbackIconsContainer.opacity = target
        CATransaction.commit()
    }

    func dismiss(completion: (() -> Void)? = nil) {
        guard isOpen else {
            completion?()
            return
        }
        isOpen = false
        backdropRequestToken += 1
        artworkTask?.cancel()
        artworkTask = nil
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
                clearAvatars()
                completion?()
            }
        }
    }

    func updateControllerStatus(_ status: ControllerStatus) {
        controllerStatus = status
        guard isOpen else { return }
        rebuildHints()
    }

    func moveSelection(_ dir: NavDirection) {
        guard isOpen, !avatarViews.isEmpty else { return }
        guard dir == .left || dir == .right else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        let delta = dir == .right ? 1 : -1
        let nextIndex = focusedIndex + delta
        guard nextIndex >= 0, nextIndex < avatarViews.count else {
            GameCardAnimator.bump(layer: avatarsRow.layer, direction: dir)
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        focusedIndex = nextIndex
        SoundFX.play(.hover)
        Haptics.play(.tick)
        updateFocusedState(animated: true)
    }

    private var hasAddOption: Bool {
        store?.canAddProfile ?? false
    }

    private func profile(at index: Int) -> PlayerProfile? {
        guard let store else { return nil }
        let profileIndex = index - (hasAddOption ? 1 : 0)
        return store.profiles.indices.contains(profileIndex) ? store.profiles[profileIndex] : nil
    }

    func confirmCurrent() {
        guard isOpen else { return }
        if let selected = profile(at: focusedIndex) {
            if avatarViews.indices.contains(focusedIndex) {
                avatarViews[focusedIndex].animateSelectPop()
            }
            SoundFX.play(.success)
            Haptics.play(.tick)
            onSelectProfile?(selected)
        } else if hasAddOption, focusedIndex == 0 {
            SoundFX.play(.open)
            Haptics.play(.tick)
            onAddProfile?()
        }
    }

    func reloadCards() {
        guard isOpen else { return }
        rebuildAvatars()
        updateFocusedState(animated: false)
    }

    func requestQuit() {
        guard isOpen else { return }
        SoundFX.play(.stop)
        onQuit?()
    }

    private func rebuildAvatars() {
        clearAvatars()
        guard let store else { return }
        if bounds.width > 0 {
            let scale = UIScale.factor(for: bounds.size)
            if abs(scale - currentScale) > 0.01 {
                currentScale = scale
                avatarsRow.spacing = round(44 * scale)
            }
        }

        if store.canAddProfile {
            appendAvatar { $0.configureAsAdd() }
        }
        for profile in store.profiles {
            appendAvatar { $0.configure(profile: profile) }
        }

        // Always default to the first real profile (never the leading Add Profile item).
        focusedIndex = hasAddOption && !store.profiles.isEmpty ? 1 : 0
    }

    private func appendAvatar(configure: (ProfileStartupAvatarView) -> Void) {
        let idx = avatarViews.count
        let view = ProfileStartupAvatarView()
        view.updateScale(currentScale)
        configure(view)
        view.onHoverChanged = { [weak self] hovering in
            guard let self, hovering, isOpen, focusedIndex != idx else { return }
            focusedIndex = idx
            SoundFX.play(.hover)
            Haptics.play(.tick)
            updateFocusedState(animated: true)
        }
        view.onClick = { [weak self] in
            guard let self else { return }
            focusedIndex = idx
            confirmCurrent()
        }
        avatarViews.append(view)
        avatarsRow.addArrangedSubview(view)
    }

    private func clearAvatars() {
        for avatarView in avatarViews {
            avatarView.releaseCachedImage()
        }
        avatarsRow.removeAllArrangedSubviews()
        avatarViews.removeAll()
    }

    private func clearBackdrop() {
        backdropTransitionToken += 1
        currentBackdropTitleID = nil
        cgImageCache.removeAllObjects()
        bannerCache.removeAllObjects()
        loadedIconImages.removeAll()
        hasBuiltFallbackWall = false
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fallbackIconsWall.removeAllAnimations()
        fallbackIconsContainer.removeAllAnimations()
        fallbackIconsWall.sublayers?.forEach { $0.removeFromSuperlayer() }
        fallbackIconsContainer.opacity = 0
        backdropContainer.removeAllAnimations()
        backdropContainer.sublayers?.forEach {
            $0.removeAllAnimations()
            $0.removeFromSuperlayer()
        }
        backdropContainer.opacity = 1.0
        CATransaction.commit()
    }

    private func animateAvatarsEntrance() {
        guard let stackLayer = contentStack.layer else { return }
        stackLayer.removeAnimation(forKey: "startupContentRise")
        let timing = CAMediaTimingFunction(controlPoints: 0.25, 0.90, 0.35, 1.0)

        let rise = CABasicAnimation(keyPath: "transform.translation.y")
        rise.fromValue = -round(18 * currentScale)
        rise.toValue = CGFloat(0)
        rise.duration = 0.28
        rise.timingFunction = timing
        stackLayer.add(rise, forKey: "startupContentRise")

        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = Float(0.0)
        fade.toValue = Float(1.0)
        fade.duration = 0.24
        fade.timingFunction = timing
        stackLayer.opacity = 1.0
        stackLayer.add(fade, forKey: "startupContentFade")
    }

    private func updateFocusedState(animated: Bool) {
        for (idx, avatarView) in avatarViews.enumerated() {
            avatarView.setFocused(idx == focusedIndex, animated: animated)
        }
        updateAvatarsScrollPosition(animated: animated)
        updateMetadataAndBackdrop(animated: animated)
    }

    private func updateAvatarsScrollPosition(animated: Bool) {
        guard !avatarViews.isEmpty,
              avatarViews.indices.contains(focusedIndex),
              let trackLayer = avatarsTrack.layer
        else { return }
        let targetOffset: CGFloat
        if avatarsRow.bounds.width > 0 {
            let rowMid = avatarsRow.bounds.midX
            let itemMid = avatarViews[focusedIndex].frame.midX
            targetOffset = round(rowMid - itemMid)
        } else {
            let count = CGFloat(avatarViews.count)
            let centerIndex = (count - 1) * 0.5
            let itemStep = round(ProfileStartupAvatarView.baseDiameter * currentScale) + avatarsRow.spacing
            targetOffset = round((centerIndex - CGFloat(focusedIndex)) * itemStep)
        }
        let prevConstant = avatarsTrackCenterXConstraint?.constant ?? 0
        let prevLayerTx = trackLayer.presentation()?.transform.m41 ?? trackLayer.transform.m41
        let prevVisualOffset = prevConstant + prevLayerTx
        let deltaFromNewRest = prevVisualOffset - targetOffset

        avatarsTrackCenterXConstraint?.constant = targetOffset

        if animated, abs(deltaFromNewRest) > 0.5 {
            let slide = CABasicAnimation(keyPath: "transform")
            slide.fromValue = CATransform3DMakeTranslation(deltaFromNewRest, 0, 0)
            slide.toValue = CATransform3DIdentity
            slide.duration = 0.22
            slide.timingFunction = CAMediaTimingFunction(controlPoints: 0.25, 0.90, 0.35, 1.0)
            trackLayer.add(slide, forKey: "avatarsRowScroll")
        } else if !animated {
            trackLayer.removeAnimation(forKey: "avatarsRowScroll")
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trackLayer.transform = CATransform3DIdentity
        CATransaction.commit()
    }

    private func updateMetadataAndBackdrop(animated: Bool) {
        guard store != nil else { return }
        let profile = profile(at: focusedIndex)
        let recent = profile.flatMap { recentGameProvider?($0) }
        let recentGame = recent?.game

        let nextTitle = profile?.name ?? "New Profile"
        let nextSubtitle = buildSubtitleAttributed(
            recentGame: recentGame,
            hasProfile: profile != nil
        )

        let accent = profile?.accentColor.nsColor ?? Theme.nxWhite
        updateAmbientGradient(accent: accent, animated: animated)
        updateMetadataText(title: nextTitle, subtitle: nextSubtitle, animated: animated)

        guard let recentGame, !recentGame.titleID.isEmpty else {
            backdropRequestToken += 1
            artworkTask?.cancel()
            artworkTask = nil
            fadeOutArtwork(animated: animated)
            setFallbackIconsVisible(true, animated: animated)
            return
        }

        let titleID = recentGame.titleID
        if titleID == currentBackdropTitleID {
            setFallbackIconsVisible(false, animated: animated)
            return
        }
        let token = backdropRequestToken + 1
        backdropRequestToken = token
        artworkTask?.cancel()
        artworkTask = nil

        if let cachedBanner = bannerCache.object(forKey: titleID as NSString) {
            crossfadeBackdrop(to: cachedBanner, titleID: titleID, animated: animated)
            setFallbackIconsVisible(false, animated: animated)
            return
        }

        let allowNetwork = allowNetworkMetadata
        artworkTask = Task { [weak self] in
            let artwork = if let cached = await MetadataService.shared.cachedArtwork(for: titleID) {
                cached
            } else {
                await MetadataService.shared.loadArtwork(for: titleID, allowNetwork: allowNetwork)
            }
            guard !Task.isCancelled else { return }
            await MainActor.run { [weak self] in
                guard let self, isOpen, token == backdropRequestToken else { return }
                if let banner = artwork.banner {
                    bannerCache.setObject(banner, forKey: titleID as NSString)
                    crossfadeBackdrop(to: banner, titleID: titleID, animated: animated)
                    setFallbackIconsVisible(false, animated: animated)
                } else {
                    fadeOutArtwork(animated: animated)
                    setFallbackIconsVisible(true, animated: animated)
                }
            }
        }
    }

    private func buildSubtitleAttributed(
        recentGame: GameEntry?,
        hasProfile: Bool
    ) -> NSAttributedString {
        let baseFont = NSFont.systemFont(ofSize: round(17 * currentScale), weight: .medium)
        let boldFont = NSFont.systemFont(ofSize: round(17 * currentScale), weight: .semibold)
        let mutedAttrs: [NSAttributedString.Key: Any] = [
            .font: baseFont,
            .foregroundColor: Theme.mutedText,
        ]
        guard let recentGame else {
            let text = hasProfile ? "Ready to play" : "Create a new player"
            return NSAttributedString(string: text, attributes: mutedAttrs)
        }
        let result = NSMutableAttributedString(string: "Last played ", attributes: mutedAttrs)
        result.append(NSAttributedString(
            string: recentGame.title,
            attributes: [
                .font: boldFont,
                .foregroundColor: Theme.nxWhite.withAlphaComponent(0.92),
            ]
        ))
        return result
    }

    private func updateMetadataText(title: String, subtitle: NSAttributedString, animated: Bool) {
        let changed = nameLabel.stringValue != title || subtitleLabel.stringValue != subtitle.string
        guard changed else { return }
        metadataStack.layer?.removeAnimation(forKey: "metadataFade")
        nameLabel.stringValue = title
        subtitleLabel.attributedStringValue = subtitle
        if animated, let layer = metadataStack.layer {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = Float(0.35)
            fade.toValue = Float(1.0)
            fade.duration = 0.10
            fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
            layer.opacity = 1.0
            layer.add(fade, forKey: "metadataFade")
        }
    }

    private func updateAmbientGradient(accent: NSColor, animated: Bool) {
        let colors: [CGColor] = [
            accent.withAlphaComponent(0.10).cgColor,
            accent.withAlphaComponent(0.03).cgColor,
            Theme.background.cgColor,
        ]
        CATransaction.begin()
        if animated {
            CATransaction.setAnimationDuration(0.28)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeInEaseOut))
        } else {
            CATransaction.setDisableActions(true)
        }
        ambientGradientLayer.colors = colors
        CATransaction.commit()
    }

    private func crossfadeBackdrop(to image: NSImage, titleID: String, animated: Bool) {
        currentBackdropTitleID = titleID
        backdropTransitionToken += 1
        let token = backdropTransitionToken
        let duration: CFTimeInterval = 0.18
        let timing = CAMediaTimingFunction(name: .easeOut)

        // If this title's layer is already on top (e.g. rapid A -> B -> A mid-fade), reuse it cleanly.
        if let topLayer = backdropContainer.sublayers?.last, topLayer.name == titleID {
            let currentAlpha = topLayer.presentation()?.opacity ?? topLayer.opacity
            let olderLayers = Array((backdropContainer.sublayers ?? []).dropLast())
            animateBackdropLayers(
                targetLayer: topLayer,
                targetFrom: currentAlpha,
                olderLayers: olderLayers,
                duration: duration,
                timing: timing,
                animated: animated,
                token: token
            )
            return
        }

        let resolvedCG: CGImage?
        if let cached = cgImageCache.object(forKey: image) {
            resolvedCG = cached
        } else if let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            cgImageCache.setObject(cg, forKey: image)
            resolvedCG = cg
        } else {
            resolvedCG = nil
        }

        let olderLayers = backdropContainer.sublayers ?? []
        let newLayer = CALayer()
        newLayer.name = titleID
        newLayer.backgroundColor = Theme.background.cgColor
        newLayer.contentsGravity = .resizeAspectFill
        newLayer.masksToBounds = true
        newLayer.frame = backdropContainer.bounds
        newLayer.contents = resolvedCG ?? image
        newLayer.opacity = animated ? 0.0 : artworkTargetOpacity

        let kenBurns = CABasicAnimation(keyPath: "transform")
        kenBurns.fromValue = NSValue(caTransform3D: CATransform3DIdentity)
        kenBurns.toValue = NSValue(caTransform3D: CATransform3DMakeScale(1.045, 1.045, 1.0))
        kenBurns.duration = 26
        kenBurns.autoreverses = true
        kenBurns.repeatCount = .infinity
        kenBurns.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        newLayer.add(kenBurns, forKey: "startupKenBurns")

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        backdropContainer.addSublayer(newLayer)
        CATransaction.commit()

        animateBackdropLayers(
            targetLayer: newLayer,
            targetFrom: 0.0,
            olderLayers: olderLayers,
            duration: duration,
            timing: timing,
            animated: animated,
            token: token
        )
    }

    private func animateBackdropLayers(
        targetLayer: CALayer,
        targetFrom: Float,
        olderLayers: [CALayer],
        duration: CFTimeInterval,
        timing: CAMediaTimingFunction,
        animated: Bool,
        token: Int
    ) {
        if !animated {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            targetLayer.removeAnimation(forKey: "backdropOpacity")
            targetLayer.opacity = artworkTargetOpacity
            for layer in olderLayers {
                layer.removeAllAnimations()
                layer.removeFromSuperlayer()
            }
            CATransaction.commit()
            return
        }

        let olderFroms = olderLayers.map { $0.presentation()?.opacity ?? $0.opacity }

        CATransaction.begin()
        CATransaction.setAnimationDuration(duration)
        CATransaction.setAnimationTimingFunction(timing)
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, token == backdropTransitionToken else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for layer in olderLayers {
                layer.removeAllAnimations()
                layer.removeFromSuperlayer()
            }
            CATransaction.commit()
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        targetLayer.opacity = artworkTargetOpacity
        for layer in olderLayers {
            layer.opacity = 0.0
        }
        CATransaction.commit()

        if abs(targetFrom - artworkTargetOpacity) > 0.005 {
            let fadeIn = CABasicAnimation(keyPath: "opacity")
            fadeIn.fromValue = targetFrom
            fadeIn.toValue = artworkTargetOpacity
            fadeIn.duration = duration
            fadeIn.timingFunction = timing
            targetLayer.add(fadeIn, forKey: "backdropOpacity")
        } else {
            targetLayer.removeAnimation(forKey: "backdropOpacity")
        }

        for (layer, fromAlpha) in zip(olderLayers, olderFroms) {
            if fromAlpha > 0.005 {
                let fadeOut = CABasicAnimation(keyPath: "opacity")
                fadeOut.fromValue = fromAlpha
                fadeOut.toValue = Float(0.0)
                fadeOut.duration = duration
                fadeOut.timingFunction = timing
                layer.add(fadeOut, forKey: "backdropOpacity")
            } else {
                layer.removeAnimation(forKey: "backdropOpacity")
            }
        }
        CATransaction.commit()
    }

    private func fadeOutArtwork(animated: Bool) {
        guard currentBackdropTitleID != nil else { return }
        currentBackdropTitleID = nil
        backdropTransitionToken += 1
        let token = backdropTransitionToken
        let existing = backdropContainer.sublayers ?? []
        guard !existing.isEmpty else { return }

        guard animated else {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for layer in existing {
                layer.removeAllAnimations()
                layer.removeFromSuperlayer()
            }
            CATransaction.commit()
            return
        }

        let duration: CFTimeInterval = 0.18
        let timing = CAMediaTimingFunction(name: .easeOut)
        let froms = existing.map { $0.presentation()?.opacity ?? $0.opacity }

        CATransaction.begin()
        CATransaction.setAnimationDuration(duration)
        CATransaction.setAnimationTimingFunction(timing)
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, token == backdropTransitionToken else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for layer in existing {
                layer.removeAllAnimations()
                layer.removeFromSuperlayer()
            }
            CATransaction.commit()
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for layer in existing {
            layer.opacity = 0.0
        }
        CATransaction.commit()

        for (layer, fromAlpha) in zip(existing, froms) where fromAlpha > 0.005 {
            let fadeOut = CABasicAnimation(keyPath: "opacity")
            fadeOut.fromValue = fromAlpha
            fadeOut.toValue = Float(0.0)
            fadeOut.duration = duration
            fadeOut.timingFunction = timing
            layer.add(fadeOut, forKey: "backdropOpacity")
        }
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
            fontSize: HintStackBuilder.defaultFontSize(scale: currentScale),
            glyphSize: HintStackBuilder.defaultGlyphSize(scale: currentScale)
        )
    }
}
