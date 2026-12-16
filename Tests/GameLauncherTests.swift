import AppKit
@testable import nxLaunchCore
import Testing

@MainActor
private final class MockRunningApplication: RunningApplicationHandle {
    let processIdentifier: pid_t
    var isTerminated: Bool
    var bundleIdentifier: String?
    var bundleURL: URL?
    var executableURL: URL?

    private(set) var activateCount = 0
    private(set) var terminateCount = 0
    private(set) var forceTerminateCount = 0
    var terminateImmediately = true

    init(
        pid: pid_t = -1,
        isTerminated: Bool = false,
        bundleIdentifier: String? = "org.nxnative.test",
        bundleURL: URL? = URL(fileURLWithPath: "/Applications/TestGame.app")
    ) {
        processIdentifier = pid
        self.isTerminated = isTerminated
        self.bundleIdentifier = bundleIdentifier
        self.bundleURL = bundleURL
        executableURL = bundleURL?.appendingPathComponent("Contents/MacOS/TestGame")
    }

    func activate(options: NSApplication.ActivationOptions) -> Bool {
        activateCount += 1
        return true
    }

    func terminate() -> Bool {
        terminateCount += 1
        if terminateImmediately {
            isTerminated = true
        }
        return true
    }

    func forceTerminate() -> Bool {
        forceTerminateCount += 1
        isTerminated = true
        return true
    }
}

@Suite("GameLauncher")
struct GameLauncherTests {
    private func makeGame(title: String = "Test Game") -> GameEntry {
        GameEntry(
            title: title,
            titleID: "0100000000010000",
            bundleID: "org.nxnative.0100000000010000",
            appURL: URL(fileURLWithPath: "/Applications/TestGame.app"),
            iconURL: nil
        )
    }

    @MainActor
    @Test("Cancelling while openApplication is in flight terminates the spawned app")
    func cancelDuringOpenApplicationAbortsSpawnedApp() async {
        let mockApp = MockRunningApplication()
        var openStartedContinuation: CheckedContinuation<Void, Never>?
        var openResultContinuation: CheckedContinuation<any RunningApplicationHandle, Error>?

        let launcher = GameLauncher(abortGraceSeconds: 0.01) { _, _ in
            openStartedContinuation?.resume()
            openStartedContinuation = nil
            return try await withCheckedThrowingContinuation { continuation in
                openResultContinuation = continuation
            }
        }

        var startedCount = 0
        var abortedCount = 0
        var abortedContinuation: CheckedContinuation<Void, Never>?

        launcher.onGameStarted = { startedCount += 1 }
        launcher.onCancelledLaunchAborted = {
            abortedCount += 1
            abortedContinuation?.resume()
            abortedContinuation = nil
        }

        await withCheckedContinuation { continuation in
            openStartedContinuation = continuation
            launcher.launch(makeGame(), fullscreenDirect: false)
        }

        #expect(launcher.isLaunchingProcess)
        launcher.cancelLaunch()
        #expect(!launcher.isLaunchingProcess)
        #expect(!launcher.isGameRunning)

        await withCheckedContinuation { continuation in
            abortedContinuation = continuation
            openResultContinuation?.resume(returning: mockApp)
            openResultContinuation = nil
        }

        #expect(mockApp.terminateCount == 1)
        #expect(mockApp.forceTerminateCount == 0)
        #expect(mockApp.isTerminated)
        #expect(startedCount == 0)
        #expect(abortedCount == 1)
        #expect(launcher.activeGame == nil)
        #expect(!launcher.isGameRunning)
    }

    @MainActor
    @Test("Late cancel falls back to forceTerminate if app does not exit gracefully")
    func cancelDuringOpenApplicationForceTerminatesUnresponsiveApp() async {
        let mockApp = MockRunningApplication()
        mockApp.terminateImmediately = false
        var openStartedContinuation: CheckedContinuation<Void, Never>?
        var openResultContinuation: CheckedContinuation<any RunningApplicationHandle, Error>?

        let launcher = GameLauncher(abortGraceSeconds: 0.01) { _, _ in
            openStartedContinuation?.resume()
            openStartedContinuation = nil
            return try await withCheckedThrowingContinuation { continuation in
                openResultContinuation = continuation
            }
        }

        var abortedContinuation: CheckedContinuation<Void, Never>?
        launcher.onCancelledLaunchAborted = {
            abortedContinuation?.resume()
            abortedContinuation = nil
        }

        await withCheckedContinuation { continuation in
            openStartedContinuation = continuation
            launcher.launch(makeGame(), fullscreenDirect: false)
        }

        launcher.cancelLaunch()

        await withCheckedContinuation { continuation in
            abortedContinuation = continuation
            openResultContinuation?.resume(returning: mockApp)
            openResultContinuation = nil
        }

        #expect(mockApp.terminateCount == 1)
        #expect(mockApp.forceTerminateCount == 1)
        #expect(mockApp.isTerminated)
    }

    @MainActor
    @Test("Normal non-cancelled launch starts game without terminating it")
    func normalLaunchStartsGame() async {
        let mockApp = MockRunningApplication()
        var startedCount = 0
        var abortedCount = 0
        var startedContinuation: CheckedContinuation<Void, Never>?

        let launcher = GameLauncher(abortGraceSeconds: 0.01) { _, _ in
            mockApp
        }
        launcher.onGameStarted = {
            startedCount += 1
            startedContinuation?.resume()
            startedContinuation = nil
        }
        launcher.onCancelledLaunchAborted = {
            abortedCount += 1
        }

        await withCheckedContinuation { continuation in
            startedContinuation = continuation
            launcher.launch(makeGame(), fullscreenDirect: false)
        }

        #expect(startedCount == 1)
        #expect(abortedCount == 0)
        #expect(mockApp.terminateCount == 0)
        #expect(mockApp.forceTerminateCount == 0)
        #expect(mockApp.activateCount == 1)
        #expect(launcher.isGameRunning)
        #expect(!launcher.isLaunchingProcess)
    }
}
