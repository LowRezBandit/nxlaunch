import AppKit
import QuartzCore

/// Manages loading and periodic crossfade cycling of the 2x2 collage icons on `AllGamesCardView`.
@MainActor
final class AllGamesCollageCycler {
    private var iconLoadTask: Task<Void, Never>?
    private var collageCycleTask: Task<Void, Never>?
    private var overflowPool: [GameEntry] = []
    private var sampledKeys: [String] = []
    private var lastSwappedSlot = -1
    private var isSelected = false
    private var isPaused = false

    deinit {
        iconLoadTask?.cancel()
        collageCycleTask?.cancel()
    }

    func cancelAll() {
        iconLoadTask?.cancel()
        iconLoadTask = nil
        stopCycle()
    }

    func configure(
        overflowGames: [GameEntry],
        fallbackGames: [GameEntry] = [],
        fallbackIconView: NSImageView,
        collageSlots: [NSImageView]
    ) {
        overflowPool = overflowGames
        let pool: [GameEntry]
        if overflowGames.count >= 4 || fallbackGames.isEmpty {
            pool = overflowGames
        } else {
            let overflowKeys = Set(overflowGames.map { LauncherState.key(for: $0) })
            let extra = fallbackGames.filter { !overflowKeys.contains(LauncherState.key(for: $0)) }.shuffled()
            pool = overflowGames + extra.prefix(max(0, 4 - overflowGames.count))
        }
        guard !pool.isEmpty else {
            sampledKeys = []
            iconLoadTask?.cancel()
            iconLoadTask = nil
            stopCycle()
            fallbackIconView.isHidden = false
            for slot in collageSlots {
                slot.image = nil
                slot.isHidden = true
            }
            return
        }

        let byKey = Dictionary(
            pool.map { (LauncherState.key(for: $0), $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let targetCount = min(4, pool.count)
        let existingMatches = sampledKeys.compactMap { byKey[$0] }
        let selectedGames: [GameEntry]
        if existingMatches.count == targetCount {
            selectedGames = existingMatches
        } else {
            selectedGames = Array(pool.shuffled().prefix(targetCount))
            sampledKeys = selectedGames.map { LauncherState.key(for: $0) }
        }

        fallbackIconView.isHidden = true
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
                    guard !Task.isCancelled, self != nil, collageSlots.indices.contains(index) else { return }
                    collageSlots[index].image = image
                }
            }
        }
        updateCycleState(collageSlots: collageSlots)
    }

    func setSelected(_ selected: Bool, collageSlots: [NSImageView]) {
        isSelected = selected
        updateCycleState(collageSlots: collageSlots)
    }

    func setPaused(_ paused: Bool, collageSlots: [NSImageView]) {
        guard paused != isPaused else { return }
        isPaused = paused
        updateCycleState(collageSlots: collageSlots)
    }

    private func updateCycleState(collageSlots: [NSImageView]) {
        let shouldRun = isSelected && !isPaused && overflowPool.count > 4
        if shouldRun {
            guard collageCycleTask == nil else { return }
            collageCycleTask = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 6_500_000_000)
                    guard let self, !Task.isCancelled, isSelected, !isPaused else { break }
                    await swapRandomSlot(in: collageSlots)
                }
            }
        } else {
            stopCycle()
        }
    }

    private func stopCycle() {
        collageCycleTask?.cancel()
        collageCycleTask = nil
    }

    private func swapRandomSlot(in collageSlots: [NSImageView]) async {
        let activeSet = Set(sampledKeys)
        let candidates = overflowPool.filter { !activeSet.contains(LauncherState.key(for: $0)) }
        guard !candidates.isEmpty, sampledKeys.count == 4 else { return }

        let slotOptions = (0 ..< 4).filter { $0 != lastSwappedSlot }
        guard let slotIndex = slotOptions.randomElement(),
              let nextGame = candidates.randomElement()
        else { return }

        let loaded = await GameAssetStore.shared.assets(for: nextGame.appURL, iconURL: nextGame.iconURL)
        guard !Task.isCancelled, isSelected, !isPaused,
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
}
