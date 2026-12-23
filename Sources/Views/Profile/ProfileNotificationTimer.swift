import Foundation

/// Auto-dismiss timer for `ProfileAvatarBadgeView` that supports accurate hover-to-pause/resume.
@MainActor
final class ProfileNotificationTimer {
    private var task: Task<Void, Never>?
    private var deadline: Date?
    private var pausedRemaining: TimeInterval?

    deinit {
        task?.cancel()
    }

    func schedule(after duration: TimeInterval, isPaused: Bool, onFire: @escaping () -> Void) {
        task?.cancel()
        if isPaused {
            deadline = nil
            pausedRemaining = max(0.25, duration)
            return
        }
        pausedRemaining = nil
        deadline = Date().addingTimeInterval(duration)
        task = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(max(0.05, duration) * 1_000_000_000))
            guard !Task.isCancelled else { return }
            onFire()
        }
    }

    func pauseIfRunning() {
        guard let currentDeadline = deadline else { return }
        pausedRemaining = max(0.6, currentDeadline.timeIntervalSinceNow)
        deadline = nil
        task?.cancel()
        task = nil
    }

    func resumeIfPaused(onFire: @escaping () -> Void) {
        guard let remaining = pausedRemaining else { return }
        pausedRemaining = nil
        schedule(after: remaining, isPaused: false, onFire: onFire)
    }

    func cancel() {
        task?.cancel()
        task = nil
        deadline = nil
        pausedRemaining = nil
    }
}
