import Foundation

/// Manages controller/keyboard focus across the top bar (`ActiveGameBarView` and the Settings gear).
@MainActor
final class LauncherTopBarNavigator {
    private let activeGameBar: ActiveGameBarView
    private let setSettingsFocused: (Bool) -> Void
    private let isSettingsFocused: () -> Bool
    private let onOpenSettings: () -> Void

    init(
        activeGameBar: ActiveGameBarView,
        isSettingsFocused: @escaping () -> Bool,
        setSettingsFocused: @escaping (Bool) -> Void,
        onOpenSettings: @escaping () -> Void
    ) {
        self.activeGameBar = activeGameBar
        self.isSettingsFocused = isSettingsFocused
        self.setSettingsFocused = setSettingsFocused
        self.onOpenSettings = onOpenSettings
    }

    var isFocused: Bool {
        activeGameBar.focusedTarget != .none || isSettingsFocused()
    }

    func focusFromGridUp() {
        if activeGameBar.isActiveVisible {
            activeGameBar.setFocusedTarget(.resume)
        } else {
            setSettingsFocused(true)
        }
        SoundFX.play(.hover)
        Haptics.play(.tick)
    }

    func handleConfirm() -> Bool {
        if isSettingsFocused() {
            onOpenSettings()
            return true
        }
        return activeGameBar.confirmFocused()
    }

    func handleBack() -> Bool {
        if activeGameBar.focusedTarget != .none {
            activeGameBar.setFocusedTarget(.none)
            SoundFX.play(.hover)
            Haptics.play(.tick)
            return true
        }
        if isSettingsFocused() {
            setSettingsFocused(false)
            SoundFX.play(.hover)
            Haptics.play(.tick)
            return true
        }
        return false
    }

    func handleNavigation(_ dir: NavDirection, isRepeat: Bool) -> Bool {
        if activeGameBar.focusedTarget != .none {
            navigateActiveGameBar(dir, isRepeat: isRepeat)
            return true
        }
        if isSettingsFocused() {
            navigateSettings(dir, isRepeat: isRepeat)
            return true
        }
        return false
    }

    private func navigateSettings(_ dir: NavDirection, isRepeat: Bool) {
        if dir == .down {
            setSettingsFocused(false)
            SoundFX.play(.hover)
            Haptics.play(.tick)
        } else if dir == .left, activeGameBar.isActiveVisible, !isRepeat {
            setSettingsFocused(false)
            activeGameBar.setFocusedTarget(.quit)
            SoundFX.play(.hover)
            Haptics.play(.tick)
        } else if !isRepeat {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
        }
    }

    private func navigateActiveGameBar(_ dir: NavDirection, isRepeat: Bool) {
        switch dir {
        case .down:
            activeGameBar.setFocusedTarget(.none)
            SoundFX.play(.hover)
            Haptics.play(.tick)
        case .right:
            guard !isRepeat else { return }
            if activeGameBar.focusedTarget == .resume {
                activeGameBar.setFocusedTarget(.quit)
                SoundFX.play(.hover)
                Haptics.play(.tick)
            } else if activeGameBar.focusedTarget == .quit {
                activeGameBar.setFocusedTarget(.none)
                setSettingsFocused(true)
                SoundFX.play(.hover)
                Haptics.play(.tick)
            }
        case .left:
            guard !isRepeat else { return }
            if activeGameBar.focusedTarget == .quit {
                activeGameBar.setFocusedTarget(.resume)
                SoundFX.play(.hover)
                Haptics.play(.tick)
            } else {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
            }
        case .up:
            if !isRepeat {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
            }
        }
    }
}
