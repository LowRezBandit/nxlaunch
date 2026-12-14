import AppKit

@MainActor
final class LibraryScanCoordinator {
    private var isScanning = false
    private var pendingRescan = false
    private var pendingRescanFeedback = false
    private var knownGameCount: Int?

    func rescan(
        config: LauncherConfig,
        state: LauncherState,
        controllerStatusProvider: @escaping () -> ControllerStatus,
        launcherView: LauncherView,
        playFeedback: Bool = false,
        forceMetadataRefresh: Bool = false,
        beforeScan: @escaping () -> Void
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

            if playFeedback {
                let elapsed = Date().timeIntervalSince(scanStartedAt)
                let minDisplay: TimeInterval = 0.45
                if elapsed < minDisplay {
                    try? await Task.sleep(nanoseconds: UInt64((minDisplay - elapsed) * 1_000_000_000))
                }
            }

            await MainActor.run {
                let games = Self.sorted(scannedGames, state: state)
                knownGameCount = games.count
                isScanning = false
                launcherView.setScanning(false)
                launcherView.setGames(
                    games,
                    config: config,
                    selectedKey: state.lastSelectedKey,
                    sortMode: state.sortMode,
                    gridLayout: state.gridLayout
                )
                launcherView.updateLastPlayed(state.lastPlayed, playTime: state.playTimeSeconds)
                launcherView.updateControllerStatus(
                    controllerStatusProvider(),
                    sortMode: state.sortMode,
                    gridLayout: state.gridLayout
                )

                hydrateMetadata(
                    games: games,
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
                        state: state,
                        controllerStatusProvider: controllerStatusProvider,
                        launcherView: launcherView,
                        playFeedback: queuedFeedback,
                        beforeScan: beforeScan
                    )
                }
            }
        }
    }

    private static func sorted(_ games: [GameEntry], state: LauncherState) -> [GameEntry] {
        switch state.sortMode {
        case .recent:
            games.sorted { a, b in
                let ta = state.lastPlayed[LauncherState.key(for: a)] ?? 0
                let tb = state.lastPlayed[LauncherState.key(for: b)] ?? 0
                if ta != tb {
                    return ta > tb
                }
                return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
            }
        case .alphabetical:
            games
        case .reverseAlphabetical:
            games.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedDescending }
        }
    }

    private func hydrateMetadata(
        games: [GameEntry],
        allowOnline: Bool,
        forceRefresh: Bool,
        launcherView: LauncherView
    ) {
        let titleIDs = games.map(\.titleID).filter { !$0.isEmpty }
        guard !titleIDs.isEmpty else { return }

        Task {
            if !forceRefresh {
                let cached = await MetadataService.shared.loadCachedMetadata(for: titleIDs)
                if !cached.isEmpty {
                    await MainActor.run {
                        launcherView.updateMetadata(cached)
                    }
                }
            }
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
