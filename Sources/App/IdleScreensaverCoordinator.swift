import AppKit
import IOKit.pwr_mgt

@MainActor
final class IdleScreensaverCoordinator {
    private var sleepAssertionID: IOPMAssertionID = 0
    private var lastActivityAt = Date()
    private var idleCheckTimer: DispatchSourceTimer?
    private var activityMonitor: Any?

    var canStartIdleScreensaver: (() -> Bool)?
    var onIdleTimeout: (() -> Void)?

    deinit {
        idleCheckTimer?.cancel()
        idleCheckTimer = nil
        if let activityMonitor {
            NSEvent.removeMonitor(activityMonitor)
        }
        if sleepAssertionID != 0 {
            IOPMAssertionRelease(sleepAssertionID)
        }
    }

    func installActivityMonitor() {
        guard activityMonitor == nil else { return }
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDown, .rightMouseDown, .scrollWheel, .keyDown]
        activityMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            if event.type == .mouseMoved || event.type == .leftMouseDown || event.type == .rightMouseDown {
                CursorActivity.markMouseActive()
            }
            self?.recordUserActivity()
            return event
        }
    }

    func recordUserActivity() {
        lastActivityAt = Date()
    }

    func startIdleTimer(timeoutSeconds: TimeInterval?) {
        guard idleCheckTimer == nil, timeoutSeconds != nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 5, repeating: 5.0, leeway: .seconds(1))
        timer.setEventHandler { [weak self] in
            self?.evaluateIdleTimeout(timeoutSeconds: timeoutSeconds)
        }
        idleCheckTimer = timer
        timer.resume()
    }

    func pauseIdleTimer() {
        idleCheckTimer?.cancel()
        idleCheckTimer = nil
    }

    func restartIdleTimer(timeoutSeconds: TimeInterval?) {
        pauseIdleTimer()
        recordUserActivity()
        startIdleTimer(timeoutSeconds: timeoutSeconds)
    }

    func stopAll() {
        pauseIdleTimer()
        if let activityMonitor {
            NSEvent.removeMonitor(activityMonitor)
            self.activityMonitor = nil
        }
        releaseSleepAssertion()
    }

    func updateSleepAssertion(keepScreenAwake: Bool) {
        if keepScreenAwake {
            acquireSleepAssertion()
        } else {
            releaseSleepAssertion()
        }
    }

    private func evaluateIdleTimeout(timeoutSeconds: TimeInterval?) {
        guard let timeout = timeoutSeconds, canStartIdleScreensaver?() == true else { return }
        if Date().timeIntervalSince(lastActivityAt) >= timeout {
            onIdleTimeout?()
        }
    }

    private func acquireSleepAssertion() {
        guard sleepAssertionID == 0 else { return }
        IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "nxLaunch TV mode active" as CFString,
            &sleepAssertionID
        )
    }

    private func releaseSleepAssertion() {
        guard sleepAssertionID != 0 else { return }
        IOPMAssertionRelease(sleepAssertionID)
        sleepAssertionID = 0
    }
}
