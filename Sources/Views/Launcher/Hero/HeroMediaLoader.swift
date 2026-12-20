import AppKit

/// Handles async artwork, screenshot, and mosaic backdrop loading for `HeroStageCoordinator`.
@MainActor
final class HeroMediaLoader {
    private var artworkTask: Task<Void, Never>?
    private var mosaicTask: Task<Void, Never>?
    private var squircleTask: Task<Void, Never>?

    private var allGamesPool: [GameEntry] = []
    private var allGamesKeysSignature: [String] = []
    private var cachedAllGamesMosaic: NSImage?
    private var cachedSquircleMosaic: NSImage?

    var hasActiveArtworkTask: Bool {
        artworkTask != nil
    }

    deinit {
        artworkTask?.cancel()
        mosaicTask?.cancel()
        squircleTask?.cancel()
    }

    func cancelArtworkTask() {
        artworkTask?.cancel()
        artworkTask = nil
    }

    func cancelAllTasks() {
        cancelArtworkTask()
        mosaicTask?.cancel()
        mosaicTask = nil
        squircleTask?.cancel()
        squircleTask = nil
    }

    func cachedMosaic(backdropEnabled: Bool) -> NSImage? {
        backdropEnabled ? cachedAllGamesMosaic : cachedSquircleMosaic
    }

    func setAllGamesPool(
        _ games: [GameEntry],
        backdropEnabled: Bool,
        isHeroLayout: @escaping () -> Bool,
        currentSelectedTitleID: @escaping () -> String?,
        onMosaicReady: @escaping (_ image: NSImage, _ useScrim: Bool, _ direction: CGFloat) -> Void
    ) {
        let nextSignature = games.map { LauncherState.key(for: $0) }
        allGamesPool = games
        if nextSignature != allGamesKeysSignature {
            allGamesKeysSignature = nextSignature
            cachedAllGamesMosaic = nil
            mosaicTask?.cancel()
            mosaicTask = nil
        }
        if games.count > LauncherState.homeShelfLimit {
            prewarmMosaicIfNeeded(
                backdropEnabled: backdropEnabled,
                direction: 0,
                isHeroLayout: isHeroLayout,
                currentSelectedTitleID: currentSelectedTitleID,
                onReady: onMosaicReady
            )
        }
    }

    func prewarmMosaicIfNeeded(
        backdropEnabled: Bool,
        direction: CGFloat,
        isHeroLayout: @escaping () -> Bool,
        currentSelectedTitleID: @escaping () -> String?,
        onReady: @escaping (_ image: NSImage, _ useScrim: Bool, _ direction: CGFloat) -> Void
    ) {
        if backdropEnabled {
            guard cachedAllGamesMosaic == nil, mosaicTask == nil, !allGamesPool.isEmpty else { return }
            let pool = allGamesPool
            mosaicTask = Task { @MainActor [weak self] in
                let mosaic = await AllGamesMosaicBuilder.build(from: pool)
                guard let self, !Task.isCancelled else { return }
                mosaicTask = nil
                cachedAllGamesMosaic = mosaic
                if let mosaic, isHeroLayout(), currentSelectedTitleID() == nil {
                    onReady(mosaic, true, direction)
                }
            }
        } else {
            guard cachedSquircleMosaic == nil, squircleTask == nil else { return }
            squircleTask = Task { @MainActor [weak self] in
                let pattern = await AllGamesMosaicBuilder.buildSquirclePattern()
                guard let self, !Task.isCancelled else { return }
                squircleTask = nil
                cachedSquircleMosaic = pattern
                if let pattern, isHeroLayout(), currentSelectedTitleID() == nil {
                    onReady(pattern, false, direction)
                }
            }
        }
    }

    func loadArtwork(
        for titleID: String,
        allowNetwork: Bool,
        animated: Bool,
        onLoaded: @escaping (_ artwork: (banner: NSImage?, screenshots: [NSImage])) -> Void
    ) {
        artworkTask?.cancel()
        artworkTask = Task {
            let artwork: (banner: NSImage?, screenshots: [NSImage])
            if let cached = await MetadataService.shared.cachedArtwork(for: titleID) {
                artwork = cached
            } else {
                if animated {
                    try? await Task.sleep(nanoseconds: 35_000_000)
                }
                guard !Task.isCancelled else { return }
                artwork = await MetadataService.shared.loadArtwork(for: titleID, allowNetwork: allowNetwork)
            }
            guard !Task.isCancelled else { return }
            await MainActor.run {
                onLoaded(artwork)
            }
        }
    }
}
