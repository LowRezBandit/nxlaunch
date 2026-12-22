import AppKit

@MainActor
protocol InputRouterDelegate: AnyObject {
    var launcherView: LauncherView! { get }
    var settingsView: SettingsView! { get }
    var gameOptionsView: GameOptionsView! { get }
    var onboardingView: OnboardingView! { get }
    var folderPickerView: FolderPickerView! { get }
    var profileModalView: ProfileModalView! { get }
    var profileStartupView: ProfileStartupView! { get }
    var screensaverView: ScreensaverView! { get }

    var isQuitPromptOpen: Bool { get }
    var isSettingsOpen: Bool { get }
    var isGameOptionsOpen: Bool { get }
    var isOnboardingOpen: Bool { get }
    var isFolderPickerOpen: Bool { get }
    var isProfileOpen: Bool { get }
    var isStartupProfileOpen: Bool { get }
    var isLaunchActive: Bool { get }
    var isGameRunning: Bool { get }

    func recordUserActivity()
    func dismissScreensaver()
    func presentScreensaver()
    func cancelActiveLaunch()
    func quitActiveGame()
    func setQuitPrompt(_ open: Bool)
    func confirmQuitPrompt()
    func setSettingsOpen(_ open: Bool)
    func setGameOptionsOpen(_ open: Bool)
    func setProfileOpen(_ open: Bool)
    func rescanGames(playFeedback: Bool)
    func toggleSortMode()
    func toggleAllGames()
    func handleControllerStatusChanged(_ status: ControllerStatus)
}

@MainActor
final class InputRouter {
    private weak var delegate: InputRouterDelegate?

    init(delegate: InputRouterDelegate) {
        self.delegate = delegate
    }

    func bind(controller: ControllerInput, window: LauncherWindow) {
        bindController(controller)
        bindKeyboard(window)
    }

    private func bindController(_ controller: ControllerInput) {
        controller.onNavigate = { [weak self] dir, isRepeat in
            self?.handleControllerNavigate(dir, isRepeat: isRepeat)
        }
        controller.onPlay = { [weak self] in
            self?.handleControllerPlay()
        }
        controller.onBack = { [weak self] in
            self?.handleControllerBack()
        }
        controller.onMenu = { [weak self] in
            guard let d = self?.delegate else { return }
            d.recordUserActivity()
            if d.screensaverView.isActive {
                d.dismissScreensaver()
                return
            }
            guard !d.isLaunchActive, !d.isFolderPickerOpen, !d.isOnboardingOpen, !d.isGameOptionsOpen,
                  !d.isProfileOpen, !d.isStartupProfileOpen, !d.launcherView.isModalOpen
            else { return }
            if d.isQuitPromptOpen {
                d.setQuitPrompt(false)
            }
            d.setSettingsOpen(!d.isSettingsOpen)
        }
        controller.onGameOptions = { [weak self] in
            guard let d = self?.delegate else { return }
            d.recordUserActivity()
            if d.screensaverView.isActive {
                d.dismissScreensaver()
                return
            }
            if d.isFolderPickerOpen {
                d.folderPickerView.goUp()
                return
            }
            if d.isGameOptionsOpen {
                d.gameOptionsView.triggerPlay()
                return
            }
            if d.isProfileOpen {
                d.profileModalView.triggerSecondaryAction()
                return
            }
            guard !d.isLaunchActive, !d.isFolderPickerOpen, !d.isOnboardingOpen, !d.isQuitPromptOpen,
                  !d.isSettingsOpen, !d.isProfileOpen, !d.isStartupProfileOpen, !d.launcherView.isModalOpen
            else { return }
            if d.isGameRunning, d.launcherView.isActiveGameSelected || d.launcherView.isAllGamesTileSelected {
                d.quitActiveGame()
            } else {
                d.setGameOptionsOpen(true)
            }
        }
        controller.onRescan = { [weak self] in
            guard let d = self?.delegate else { return }
            if d.isGameOptionsOpen {
                d.gameOptionsView.resetFocusedOrAll()
                return
            }
            if d.isProfileOpen {
                d.profileModalView.triggerDelete()
                return
            }
            guard !d.isLaunchActive, !d.isOnboardingOpen, !d.isQuitPromptOpen, !d.isSettingsOpen,
                  !d.isGameOptionsOpen, !d.isProfileOpen, !d.isStartupProfileOpen, !d.launcherView.isModalOpen
            else { return }
            d.rescanGames(playFeedback: true)
        }
        controller.onToggleSort = { [weak self] in
            guard let d = self?.delegate else { return }
            if d.isFolderPickerOpen {
                d.folderPickerView.selectCurrentFolder()
                return
            }
            if d.isProfileOpen {
                d.profileModalView.triggerQuickSave()
                return
            }
            guard !d.isLaunchActive, !d.isOnboardingOpen, !d.isQuitPromptOpen, !d.isSettingsOpen,
                  !d.isProfileOpen, !d.isStartupProfileOpen, !d.launcherView.isModalOpen
            else {
                return
            }
            d.toggleSortMode()
        }
        controller.onToggleGrid = { [weak self] in
            guard let d = self?.delegate,
                  !d.isLaunchActive, !d.isFolderPickerOpen, !d.isOnboardingOpen, !d.isQuitPromptOpen,
                  !d.isSettingsOpen, !d.isGameOptionsOpen, !d.isProfileOpen, !d.isStartupProfileOpen,
                  !d.launcherView.isModalOpen
            else { return }
            d.toggleAllGames()
        }
        controller.onPageUp = { [weak self] in
            self?.handleControllerPage(-1)
        }
        controller.onPageDown = { [weak self] in
            self?.handleControllerPage(1)
        }
        controller.onStatusChanged = { [weak self] status in
            self?.delegate?.handleControllerStatusChanged(status)
        }
        controller.onConnectionEvent = { [weak self] connected in
            guard let d = self?.delegate else { return }
            if connected {
                d.launcherView.showToast("Controller connected", symbol: "gamecontroller.fill", style: .success)
            } else {
                d.launcherView.showToast("Controller disconnected", symbol: "gamecontroller", style: .info)
            }
        }
    }

    private func handleControllerNavigate(_ dir: NavDirection, isRepeat: Bool) {
        guard let d = delegate else { return }
        d.recordUserActivity()
        if d.screensaverView.isActive {
            if !isRepeat {
                d.dismissScreensaver()
            }
            return
        }
        CursorActivity.hideUntilMouseMoves()
        if d.isStartupProfileOpen, !d.isProfileOpen {
            d.profileStartupView.moveSelection(dir)
        } else if d.isFolderPickerOpen {
            switch dir {
            case .up: d.folderPickerView.moveSelection(-1)
            case .down: d.folderPickerView.moveSelection(1)
            case .left: d.folderPickerView.moveHorizontal(-1)
            case .right: d.folderPickerView.moveHorizontal(1)
            }
        } else if d.isProfileOpen {
            d.profileModalView.moveSelection(dir)
        } else if d.isOnboardingOpen {
            switch dir {
            case .up: d.onboardingView.moveSelection(-1)
            case .down: d.onboardingView.moveSelection(1)
            case .left: d.onboardingView.cycleCurrentRow(step: -1)
            case .right: d.onboardingView.cycleCurrentRow(step: 1)
            }
        } else if d.isSettingsOpen {
            switch dir {
            case .up: d.settingsView.moveSelection(-1)
            case .down: d.settingsView.moveSelection(1)
            case .left: d.settingsView.cycleCurrentRow(step: -1, isRepeat: isRepeat)
            case .right: d.settingsView.cycleCurrentRow(step: 1, isRepeat: isRepeat)
            }
        } else if d.isGameOptionsOpen {
            switch dir {
            case .up: d.gameOptionsView.moveSelection(-1)
            case .down: d.gameOptionsView.moveSelection(1)
            case .left: d.gameOptionsView.cycleCurrentRow(step: -1, isRepeat: isRepeat)
            case .right: d.gameOptionsView.cycleCurrentRow(step: 1, isRepeat: isRepeat)
            }
        } else if !d.isQuitPromptOpen, !d.isLaunchActive {
            d.launcherView.moveSelection(dir, isRepeat: isRepeat)
        }
    }

    private func handleControllerPlay() {
        guard let d = delegate else { return }
        d.recordUserActivity()
        if d.screensaverView.isActive {
            d.screensaverView.handleConfirm()
        } else if d.isStartupProfileOpen, !d.isProfileOpen {
            d.profileStartupView.confirmCurrent()
        } else if d.isFolderPickerOpen {
            d.folderPickerView.confirmCurrentRow()
        } else if d.isProfileOpen {
            d.profileModalView.confirmCurrent()
        } else if d.isOnboardingOpen {
            d.onboardingView.confirmCurrentRow()
        } else if d.isSettingsOpen {
            d.settingsView.confirmCurrentRow()
        } else if d.isGameOptionsOpen {
            d.gameOptionsView.confirmCurrentRow()
        } else if d.isQuitPromptOpen {
            d.confirmQuitPrompt()
        } else if !d.isLaunchActive {
            d.launcherView.handlePrimaryConfirm()
        }
    }

    private func handleControllerBack() {
        guard let d = delegate else { return }
        d.recordUserActivity()
        if d.screensaverView.isActive {
            d.dismissScreensaver()
            return
        }
        if d.isStartupProfileOpen, !d.isProfileOpen {
            d.profileStartupView.requestQuit()
        } else if d.isLaunchActive {
            d.cancelActiveLaunch()
        } else if d.isFolderPickerOpen {
            d.folderPickerView.handleCancel()
        } else if d.isProfileOpen {
            if !d.profileModalView.handleBack() {
                d.setProfileOpen(false)
            }
        } else if d.isOnboardingOpen {
            d.onboardingView.goBackOrSkip()
        } else if d.isSettingsOpen {
            if !d.settingsView.handleBack() {
                d.setSettingsOpen(false)
            }
        } else if d.isGameOptionsOpen {
            d.setGameOptionsOpen(false)
        } else if !d.isQuitPromptOpen, d.launcherView.handleSecondaryBack() {
            return
        } else {
            d.setQuitPrompt(!d.isQuitPromptOpen)
        }
    }

    private func handleControllerPage(_ delta: Int) {
        guard let d = delegate, !d.isLaunchActive else { return }
        if d.isFolderPickerOpen {
            d.folderPickerView.pageSelection(delta)
            return
        }
        if d.isSettingsOpen {
            d.recordUserActivity()
            d.settingsView.switchTab(delta)
            return
        }
        if d.isProfileOpen {
            d.recordUserActivity()
            d.profileModalView.switchTab(delta)
            return
        }
        if d.isStartupProfileOpen, !d.isProfileOpen {
            return
        }
        guard !d.isOnboardingOpen, !d.isQuitPromptOpen, !d.isGameOptionsOpen, !d.isProfileOpen,
              !d.launcherView.isModalOpen
        else { return }
        CursorActivity.hideUntilMouseMoves()
        d.launcherView.pageSelection(delta)
    }

    private func bindKeyboard(_ window: LauncherWindow) {
        window.onKeyAction = { [weak self] keyCode, chars, isRepeat in
            self?.handleKeyDown(keyCode: keyCode, chars: chars, isRepeat: isRepeat)
        }
    }

    private func handleKeyDown(keyCode: UInt16, chars: String?, isRepeat: Bool) {
        guard let d = delegate else { return }
        d.recordUserActivity()
        if d.screensaverView.isActive {
            if !isRepeat {
                if keyCode == 36 || keyCode == 76 {
                    d.screensaverView.handleConfirm()
                } else {
                    d.dismissScreensaver()
                }
            }
            return
        }
        if d.isLaunchActive {
            if keyCode == 53 {
                d.cancelActiveLaunch()
            }
            return
        }
        if (123 ... 126).contains(keyCode) {
            CursorActivity.hideUntilMouseMoves()
        }
        if d.isStartupProfileOpen, !d.isProfileOpen {
            switch keyCode {
            case 126: d.profileStartupView.moveSelection(.up)
            case 125: d.profileStartupView.moveSelection(.down)
            case 123: d.profileStartupView.moveSelection(.left)
            case 124: d.profileStartupView.moveSelection(.right)
            case 36, 76: d.profileStartupView.confirmCurrent()
            case 53: d.profileStartupView.requestQuit()
            default: break
            }
            return
        }
        if d.isFolderPickerOpen {
            switch keyCode {
            case 126: d.folderPickerView.moveSelection(-1)
            case 125: d.folderPickerView.moveSelection(1)
            case 123: d.folderPickerView.moveHorizontal(-1)
            case 124: d.folderPickerView.moveHorizontal(1)
            case 51: d.folderPickerView.goUp()
            case 36, 76: d.folderPickerView.confirmCurrentRow()
            case 49: d.folderPickerView.selectCurrentFolder()
            case 53: d.folderPickerView.handleCancel()
            case 116: d.folderPickerView.pageSelection(-1)
            case 121: d.folderPickerView.pageSelection(1)
            default: break
            }
            return
        }
        if d.isProfileOpen {
            switch keyCode {
            case 126: d.profileModalView.moveSelection(.up)
            case 125: d.profileModalView.moveSelection(.down)
            case 123: d.profileModalView.moveSelection(.left)
            case 124: d.profileModalView.moveSelection(.right)
            case 36, 76: d.profileModalView.confirmCurrent()
            case 48:
                if !isRepeat {
                    d.profileModalView.switchTab(1)
                }
            case 51:
                if !isRepeat {
                    d.profileModalView.triggerDelete()
                }
            case 53:
                if !d.profileModalView.handleBack() {
                    d.setProfileOpen(false)
                }
            default:
                if chars == "e" {
                    d.profileModalView.triggerEditSelected()
                } else if chars == "r" {
                    d.profileModalView.triggerShuffle()
                } else if chars == "s", NSEvent.modifierFlags.contains(.command) {
                    d.profileModalView.triggerQuickSave()
                } else if chars == "[", !isRepeat {
                    d.profileModalView.switchTab(-1)
                } else if chars == "]", !isRepeat {
                    d.profileModalView.switchTab(1)
                }
            }
            return
        }
        if d.isOnboardingOpen {
            switch keyCode {
            case 126: d.onboardingView.moveSelection(-1)
            case 125: d.onboardingView.moveSelection(1)
            case 123: d.onboardingView.cycleCurrentRow(step: -1)
            case 124: d.onboardingView.cycleCurrentRow(step: 1)
            case 36, 76: d.onboardingView.confirmCurrentRow()
            case 53: d.onboardingView.goBackOrSkip()
            default: break
            }
            return
        }
        if d.isSettingsOpen {
            switch keyCode {
            case 126: d.settingsView.moveSelection(-1)
            case 125: d.settingsView.moveSelection(1)
            case 123: d.settingsView.cycleCurrentRow(step: -1, isRepeat: isRepeat)
            case 124: d.settingsView.cycleCurrentRow(step: 1, isRepeat: isRepeat)
            case 36, 76: d.settingsView.confirmCurrentRow()
            case 48:
                if !isRepeat {
                    d.settingsView.switchTab(1)
                }
            case 53:
                if !d.settingsView.handleBack() {
                    d.setSettingsOpen(false)
                }
            default:
                if chars == ",", !d.settingsView.isConfirmationActive {
                    d.setSettingsOpen(false)
                } else if chars == "[", !isRepeat {
                    d.settingsView.switchTab(-1)
                } else if chars == "]", !isRepeat {
                    d.settingsView.switchTab(1)
                }
            }
            return
        }
        if d.isGameOptionsOpen {
            switch keyCode {
            case 126: d.gameOptionsView.moveSelection(-1)
            case 125: d.gameOptionsView.moveSelection(1)
            case 123: d.gameOptionsView.cycleCurrentRow(step: -1, isRepeat: isRepeat)
            case 124: d.gameOptionsView.cycleCurrentRow(step: 1, isRepeat: isRepeat)
            case 36, 76:
                if NSEvent.modifierFlags.contains(.command) {
                    d.gameOptionsView.triggerPlay()
                } else {
                    d.gameOptionsView.confirmCurrentRow()
                }
            case 53: d.setGameOptionsOpen(false)
            default:
                if chars == "p" {
                    d.gameOptionsView.triggerPlay()
                } else if chars == "r" {
                    d.gameOptionsView.resetFocusedOrAll()
                } else if chars == "o" {
                    d.setGameOptionsOpen(false)
                }
            }
            return
        }
        if d.isQuitPromptOpen {
            if keyCode == 36 || keyCode == 76 {
                d.confirmQuitPrompt()
            } else if keyCode == 53 {
                d.setQuitPrompt(false)
            }
            return
        }
        handleLauncherKeyDown(keyCode: keyCode, chars: chars, isRepeat: isRepeat, delegate: d)
    }

    private func handleLauncherKeyDown(
        keyCode: UInt16,
        chars: String?,
        isRepeat: Bool,
        delegate d: InputRouterDelegate
    ) {
        switch keyCode {
        case 123: d.launcherView.moveSelection(.left, isRepeat: isRepeat)
        case 124: d.launcherView.moveSelection(.right, isRepeat: isRepeat)
        case 125: d.launcherView.moveSelection(.down, isRepeat: isRepeat)
        case 126: d.launcherView.moveSelection(.up, isRepeat: isRepeat)
        case 36, 76: d.launcherView.handlePrimaryConfirm()
        case 51:
            if d.launcherView.isAllGamesOpen {
                _ = d.launcherView.handleSecondaryBack()
            }
        case 53:
            if !d.launcherView.handleSecondaryBack() {
                d.setQuitPrompt(true)
            }
        default:
            guard !d.launcherView.isModalOpen else { return }
            switch keyCode {
            case 116: d.launcherView.pageSelection(-1)
            case 121: d.launcherView.pageSelection(1)
            case 115: d.launcherView.jumpToEdge(top: true)
            case 119: d.launcherView.jumpToEdge(top: false)
            case 48: d.toggleSortMode()
            case 49: d.setGameOptionsOpen(true)
            default:
                switch chars {
                case "r": d.rescanGames(playFeedback: true)
                case "o": d.setGameOptionsOpen(true)
                case "q":
                    if d.isGameRunning {
                        d.quitActiveGame()
                    }
                case "g": d.toggleAllGames()
                case "[": d.launcherView.pageSelection(-1)
                case "]": d.launcherView.pageSelection(1)
                case ",": d.setSettingsOpen(true)
                case "s": d.presentScreensaver()
                default: break
                }
            }
        }
    }
}
