import AppKit

/// Coordinates keyboard, controller, and scroll-wheel navigation across the Home shelf, Hero stage, and All Games grid.
@MainActor
final class LauncherNavigationController {
    struct Hooks {
        let isModalOpen: () -> Bool
        let isAllGamesOpen: () -> Bool
        let isAllGamesTransitioning: () -> Bool
        let isAllGamesTileSelected: () -> Bool
        let homeItemCount: () -> Int
        let selectedIndex: () -> Int
        let setSelectedIndex: (Int) -> Void
        let cards: () -> [GameCardView]
        let allGamesTile: () -> AllGamesCardView?
        let allGamesStage: () -> AllGamesStageView
        let homeShelf: () -> HomeShelfCoordinator
        let heroStage: () -> HeroStageCoordinator
        let topBarNavigator: () -> LauncherTopBarNavigator
        let selectedGame: () -> GameEntry?
        let lastControllerStatus: () -> ControllerStatus?
        let onEnterAllGames: (_ animated: Bool) -> Void
        let onExitAllGames: (_ animated: Bool) -> Void
        let onRefreshHeroStage: (_ animated: Bool) -> Void
        let onRefreshStatusLabel: () -> Void
        let onRebuildFooter: () -> Void
        let onUpdateAmbientColor: (_ color: NSColor?, _ animated: Bool) -> Void
        let isActiveGameSelected: () -> Bool
        let onSelectionChanged: (GameEntry) -> Void
        let onCardActivated: () -> Void
        let onGameOptions: () -> Void
        let onChooseFolder: () -> Void
    }

    private let hooks: Hooks

    init(hooks: Hooks) {
        self.hooks = hooks
    }

    func handlePrimaryConfirm() {
        guard !hooks.isModalOpen(), !hooks.isAllGamesTransitioning() else { return }
        if hooks.topBarNavigator().handleConfirm() {
            return
        }
        if hooks.isAllGamesOpen() {
            hooks.onCardActivated()
            return
        }
        if hooks.heroStage().handleExpandedConfirm(
            entry: hooks.selectedGame(),
            isHero: !hooks.isAllGamesTileSelected(),
            status: hooks.lastControllerStatus(),
            onPlay: hooks.onCardActivated,
            onOptions: hooks.onGameOptions
        ) {
            return
        }
        if hooks.isAllGamesTileSelected() {
            hooks.onEnterAllGames(true)
            return
        }
        if hooks.cards().isEmpty {
            hooks.onChooseFolder()
            return
        }
        hooks.onCardActivated()
    }

    func handleSecondaryBack() -> Bool {
        if hooks.topBarNavigator().handleBack() {
            return true
        }
        if hooks.isAllGamesOpen() {
            hooks.onExitAllGames(true)
            return true
        }
        return hooks.heroStage().handleSecondaryBack(
            cards: hooks.cards(),
            selectedIndex: hooks.selectedIndex(),
            isHero: !hooks.isAllGamesTileSelected()
        )
    }

    func moveSelection(_ dir: NavDirection, isRepeat: Bool = false) {
        guard !hooks.isAllGamesTransitioning() else { return }
        let cards = hooks.cards()
        let selectedIndex = hooks.selectedIndex()

        if hooks.isAllGamesOpen() {
            if hooks.topBarNavigator().handleNavigation(dir, isRepeat: isRepeat) {
                return
            }
            if hooks.allGamesStage().navigate(dir) {
                SoundFX.play(.hover)
                Haptics.play(.tick)
            } else if dir == .up, !isRepeat {
                hooks.topBarNavigator().focusFromGridUp()
            } else if !isRepeat {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
            }
            return
        }
        if hooks.heroStage().handleModalNavigation(dir) {
            return
        }
        guard hooks.homeItemCount() > 0 else { return }
        if hooks.topBarNavigator().handleNavigation(dir, isRepeat: isRepeat) {
            return
        }
        if !hooks.isAllGamesTileSelected(), hooks.heroStage().isExpanded {
            hooks.heroStage().handleExpandedNavigation(dir, cards: cards, selectedIndex: selectedIndex)
            return
        }
        if dir == .down, !hooks.isAllGamesTileSelected() {
            if hooks.heroStage().onlineMetadataEnabled {
                hooks.heroStage().expandDeepDive(cards: cards, selectedIndex: selectedIndex, animated: true)
                SoundFX.play(.hover)
                Haptics.play(.tick)
            } else if !isRepeat {
                if cards.indices.contains(selectedIndex) {
                    cards[selectedIndex].bump(.down)
                }
                SoundFX.play(.blocked)
                Haptics.play(.bump)
            }
            return
        }
        let next = hooks.homeShelf().nextIndex(for: dir, allGamesTile: hooks.allGamesTile())
        if dir == .up, next == selectedIndex, !isRepeat {
            hooks.topBarNavigator().focusFromGridUp()
            return
        }
        applyNewSelection(next, direction: dir, isRepeat: isRepeat)
    }

    func pageSelection(_ deltaPages: Int) {
        guard !hooks.isModalOpen(), !hooks.isAllGamesTransitioning(), deltaPages != 0 else { return }
        if hooks.isAllGamesOpen() {
            if hooks.allGamesStage().page(deltaPages: deltaPages) {
                SoundFX.play(.hover)
                Haptics.play(.tick)
            } else {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
            }
            return
        }
        guard let next = hooks.homeShelf().pageTarget(deltaPages: deltaPages, allGamesTile: hooks.allGamesTile()) else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        if next != hooks.selectedIndex() {
            Haptics.play(.tick)
        }
        applyNewSelection(next, direction: deltaPages < 0 ? .up : .down)
    }

    func jumpToPage(_ page: Int) {
        if hooks.isAllGamesOpen() {
            hooks.allGamesStage().jumpToPage(page)
            SoundFX.play(.hover)
            Haptics.play(.tick)
            hooks.onRefreshStatusLabel()
            return
        }
        guard let next = hooks.homeShelf().jumpToPageTarget(page, allGamesTile: hooks.allGamesTile()) else { return }
        SoundFX.play(.hover)
        Haptics.play(.tick)
        applyNewSelection(next)
    }

    func handleScrollWheel(_ event: NSEvent) {
        guard !hooks.isModalOpen(), !hooks.isAllGamesOpen(),
              let next = hooks.homeShelf().shelfScrollStep(for: event, allGamesTile: hooks.allGamesTile())
        else { return }
        applyNewSelection(next, direction: next > hooks.selectedIndex() ? .right : .left, isRepeat: true)
    }

    func selectGame(_ game: GameEntry) {
        let cards = hooks.cards()
        guard let idx = hooks.homeShelf().index(for: game), idx != hooks.selectedIndex() else { return }
        let previousIndex = hooks.selectedIndex()
        hooks.setSelectedIndex(idx)
        hooks.heroStage().lastNavDirection = idx > previousIndex ? 1 : -1
        updateSelection(animated: false, previousIndex: previousIndex)
        hooks.onRefreshStatusLabel()
        hooks.onUpdateAmbientColor(cards[idx].currentAverageColor, false)
        hooks.onSelectionChanged(cards[idx].entry)
    }

    func playLaunchPressIn() {
        let cards = hooks.cards()
        let selectedIndex = hooks.selectedIndex()
        if hooks.isAllGamesOpen() {
            hooks.allGamesStage().selectedCard?.pressIn()
        } else if hooks.isAllGamesTileSelected() {
            hooks.allGamesTile()?.pressIn()
        } else if cards.indices.contains(selectedIndex) {
            cards[selectedIndex].pressIn()
        }
    }

    func jumpToEdge(top: Bool) {
        guard !hooks.isModalOpen(), !hooks.isAllGamesOpen() else { return }
        guard let target = hooks.homeShelf().jumpToEdge(top: top, allGamesTile: hooks.allGamesTile()) else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        applyNewSelection(target, direction: top ? .up : .down)
    }

    func applyNewSelection(_ next: Int, direction: NavDirection? = nil, isRepeat: Bool = false) {
        let cards = hooks.cards()
        let selectedIndex = hooks.selectedIndex()
        guard next != selectedIndex else {
            if !isRepeat {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
                if let direction {
                    if hooks.isAllGamesTileSelected() {
                        hooks.allGamesTile()?.bump(direction)
                    } else if cards.indices.contains(selectedIndex) {
                        cards[selectedIndex].bump(direction)
                    }
                }
            }
            return
        }
        let previousIndex = selectedIndex
        hooks.setSelectedIndex(next)
        if direction == .left {
            hooks.heroStage().lastNavDirection = -1
        } else if direction == .right {
            hooks.heroStage().lastNavDirection = 1
        } else {
            hooks.heroStage().lastNavDirection = next > previousIndex ? 1 : (next < previousIndex ? -1 : 0)
        }
        SoundFX.play(.hover)
        Haptics.play(.tick)
        updateSelection(animated: true, previousIndex: previousIndex)
        hooks.onRefreshStatusLabel()

        hooks.homeShelf().scheduleAmbientColor(isRepeat: isRepeat) { [weak self] color, animated in
            self?.hooks.onUpdateAmbientColor(color, animated)
        }
        if cards.indices.contains(next) {
            hooks.onSelectionChanged(cards[next].entry)
        }
    }

    func updateSelection(animated: Bool, previousIndex: Int? = nil) {
        hooks.homeShelf().updateSelectionVisuals(
            allGamesTile: hooks.allGamesTile(),
            animated: animated,
            previousIndex: previousIndex
        )
        hooks.onRefreshHeroStage(animated)
        if !hooks.isAllGamesTileSelected() {
            hooks.heroStage().detailsView.setIsActiveGame(hooks.isActiveGameSelected())
        }
        hooks.onRebuildFooter()
    }
}
