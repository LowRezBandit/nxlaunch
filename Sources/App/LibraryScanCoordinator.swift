import AppKit

@MainActor
final class LibraryScanCoordinator {
    private var isScanning = false
    private var pendingRescan = false
    private var pendingRescanFeedback = false
    private var knownGameCount: Int?
    private var prewarmTask: Task<Void, Never>?
    private var hasDeferredHomeWork = false
    private var pendingDeferredMetadata: [String: GameMetadata] = [:]

    func rescan(
        config: LauncherConfig,
        libraryStore: LibraryStore,
        activeProfile: PlayerProfile = .defaultProfile(),
        controllerStatusProvider: @escaping () -> ControllerStatus,
        launcherView: LauncherView,
        playFeedback: Bool = false,
        forceMetadataRefresh: Bool = false,
        deferUIUpdates: @escaping () -> Bool = { false },
        beforeScan: @escaping () -> Void,
        onGamesUpdated: (([GameEntry]) -> Void)? = nil
    ) {
        if isScanning {
            pendingRescan = true
            pendingRescanFeedback = pendingRescanFeedback || playFeedback
            return
        }
        isScanning = true
        let previousCount = knownGameCount
        beforeScan()

        if playFeedback || previousCount == nil {
            launcherView.setScanning(true)
        }
        if playFeedback {
            SoundFX.play(.loading)
        }

        let scanStartedAt = Date()
        Task {
            let scannedGames = await Task.detached(priority: .userInitiated) {
                GameScanner.scan(config: config)
            }.value
            let titleIDs = scannedGames.map(\.titleID).filter { !$0.isEmpty }
            let cachedMetadata = (!forceMetadataRefresh && !titleIDs.isEmpty)
                ? await MetadataService.shared.loadCachedMetadata(for: titleIDs)
                : [:]

            if playFeedback {
                let elapsed = Date().timeIntervalSince(scanStartedAt)
                let minDisplay: TimeInterval = 0.45
                if elapsed < minDisplay {
                    try? await Task.sleep(nanoseconds: UInt64((minDisplay - elapsed) * 1_000_000_000))
                }
            }

            await MainActor.run {
                if !cachedMetadata.isEmpty {
                    libraryStore.updateMinimumAges(from: cachedMetadata)
                }
                let games = libraryStore.updateScannedGames(scannedGames, profile: activeProfile)
                onGamesUpdated?(games)
                knownGameCount = games.count
                isScanning = false
                launcherView.setScanning(false)

                if deferUIUpdates(), !playFeedback {
                    hasDeferredHomeWork = true
                    pendingDeferredMetadata = cachedMetadata
                    let visible = libraryStore.visibleGames(for: activeProfile)
                    let priorityGames = LauncherState.recentHomeGames(
                        from: visible,
                        lastPlayed: libraryStore.state.lastPlayed(for: activeProfile),
                        activeKey: nil
                    )
                    let priorityKeys = Set(priorityGames.map { LauncherState.key(for: $0) })
                    let prioritized = priorityGames + games.filter { !priorityKeys.contains(LauncherState.key(for: $0)) }
                    prewarmTask?.cancel()
                    prewarmTask = Task(priority: .utility) {
                        await GameAssetStore.shared.prewarm(games: prioritized)
                    }
                    return
                }

                hasDeferredHomeWork = false
                pendingDeferredMetadata = [:]
                let visibleGames = libraryStore.visibleGames(for: activeProfile)
                let state = libraryStore.state
                launcherView.updateLastPlayed(
                    state.lastPlayed(for: activeProfile),
                    playTime: state.playTimeSeconds(for: activeProfile)
                )
                launcherView.setGames(
                    visibleGames,
                    config: config,
                    selectedKey: previousCount == nil ? nil : state.lastSelectedKey,
                    sortMode: state.sortMode,
                    gridLayout: state.gridLayout
                )
                if previousCount == nil {
                    launcherView.resetHomeToFirstSlot()
                }
                if !cachedMetadata.isEmpty {
                    launcherView.updateMetadata(cachedMetadata)
                }
                launcherView.updateControllerStatus(
                    controllerStatusProvider(),
                    sortMode: state.sortMode,
                    gridLayout: state.gridLayout
                )

                prewarmTask?.cancel()
                prewarmTask = Task {
                    await GameAssetStore.shared.prewarm(games: games)
                }

                hydrateMetadata(
                    games: games,
                    config: config,
                    libraryStore: libraryStore,
                    activeProfile: activeProfile,
                    allowOnline: config.onlineMetadataEnabled,
                    forceRefresh: forceMetadataRefresh,
                    launcherView: launcherView
                )

                if playFeedback {
                    Self.playScanFeedback(
                        gamesCount: games.count,
                        previousCount: previousCount,
                        launcherView: launcherView
                    )
                }

                if pendingRescan {
                    let queuedFeedback = pendingRescanFeedback
                    pendingRescan = false
                    pendingRescanFeedback = false
                    rescan(
                        config: config,
                        libraryStore: libraryStore,
                        activeProfile: activeProfile,
                        controllerStatusProvider: controllerStatusProvider,
                        launcherView: launcherView,
                        playFeedback: queuedFeedback,
                        deferUIUpdates: deferUIUpdates,
                        beforeScan: beforeScan,
                        onGamesUpdated: onGamesUpdated
                    )
                }
            }
        }
    }

    func applyDeferredMetadata(to launcherView: LauncherView) {
        guard !pendingDeferredMetadata.isEmpty else { return }
        launcherView.updateMetadata(pendingDeferredMetadata)
        pendingDeferredMetadata = [:]
    }

    func finishStartupHandoff(
        config: LauncherConfig,
        libraryStore: LibraryStore,
        activeProfile: PlayerProfile,
        launcherView: LauncherView,
        profileStartupView: ProfileStartupView,
        onComplete: @escaping () -> Void
    ) {
        applyDeferredMetadata(to: launcherView)
        launcherView.layoutSubtreeIfNeeded()
        Task { @MainActor [weak self] in
            await launcherView.prepareHomeShelfForReveal()
            launcherView.layoutSubtreeIfNeeded()
            launcherView.animateRevealFromProfile()
            profileStartupView.dismiss { [weak self] in
                onComplete()
                self?.startDeferredMetadataSync(
                    config: config,
                    libraryStore: libraryStore,
                    activeProfile: activeProfile,
                    launcherView: launcherView
                )
            }
        }
    }

    func startDeferredMetadataSync(
        config: LauncherConfig,
        libraryStore: LibraryStore,
        activeProfile: PlayerProfile,
        launcherView: LauncherView
    ) {
        guard hasDeferredHomeWork else { return }
        hasDeferredHomeWork = false
        let games = libraryStore.allGames
        hydrateMetadata(
            games: games,
            config: config,
            libraryStore: libraryStore,
            activeProfile: activeProfile,
            allowOnline: config.onlineMetadataEnabled,
            forceRefresh: false,
            launcherView: launcherView
        )
    }

    private func hydrateMetadata(
        games: [GameEntry],
        config: LauncherConfig,
        libraryStore: LibraryStore,
        activeProfile: PlayerProfile,
        allowOnline: Bool,
        forceRefresh: Bool,
        launcherView: LauncherView
    ) {
        let titleIDs = games.map(\.titleID).filter { !$0.isEmpty }
        guard !titleIDs.isEmpty else { return }

        Task {
            guard allowOnline else {
                await MainActor.run {
                    launcherView.resolveInitialHeroBackdropIfNeeded()
                }
                return
            }
            let synced = await MetadataService.shared.syncMissingMetadata(
                for: titleIDs,
                forceRefresh: forceRefresh
            )
            await MainActor.run {
                if !synced.isEmpty {
                    libraryStore.updateMinimumAges(from: synced)
                    if activeProfile.maxAge != nil {
                        let visible = libraryStore.visibleGames(for: activeProfile)
                        let state = libraryStore.state
                        launcherView.setGames(
                            visible,
                            config: config,
                            selectedKey: state.lastSelectedKey,
                            sortMode: state.sortMode,
                            gridLayout: state.gridLayout
                        )
                    }
                    if forceRefresh {
                        launcherView.applyRefreshedMetadata(synced)
                    } else {
                        launcherView.updateMetadata(synced)
                    }
                }
                launcherView.resolveInitialHeroBackdropIfNeeded()
            }
        }
    }

    private static func playScanFeedback(
        gamesCount: Int,
        previousCount: Int?,
        launcherView: LauncherView
    ) {
        SoundFX.stop(.loading)
        if let previousCount {
            let delta = gamesCount - previousCount
            if delta > 0 {
                SoundFX.play(.success)
                let noun = delta == 1 ? "new game" : "new games"
                launcherView.showToast("+\(delta) \(noun) found", symbol: "plus.circle.fill", style: .success)
            } else {
                SoundFX.play(.info)
                launcherView.showToast("No new games · \(gamesCount) total", symbol: "checkmark.circle", style: .info)
            }
        } else {
            SoundFX.play(gamesCount == 0 ? .info : .success)
        }
    }
}
