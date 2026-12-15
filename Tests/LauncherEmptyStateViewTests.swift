import AppKit
@testable import nxLaunchCore
import Testing

@Suite("LauncherEmptyStateView")
struct LauncherEmptyStateViewTests {
    @MainActor
    @Test("Action hints remain compact and centered underneath a wide path pill")
    func actionHintsStayCenteredUnderWidePath() {
        let host = NSView(frame: NSRect(x: 0, y: 0, width: 1280, height: 800))
        host.translatesAutoresizingMaskIntoConstraints = false
        let emptyState = LauncherEmptyStateView()
        emptyState.isHidden = false
        host.addSubview(emptyState)
        NSLayoutConstraint.activate([
            host.widthAnchor.constraint(equalToConstant: 1280),
            host.heightAnchor.constraint(equalToConstant: 800),
            emptyState.centerXAnchor.constraint(equalTo: host.centerXAnchor),
            emptyState.centerYAnchor.constraint(equalTo: host.centerYAnchor),
            emptyState.widthAnchor.constraint(lessThanOrEqualToConstant: 900),
        ])

        var config = LauncherConfig.defaultConfig
        config.gamesDir = ["/Users/player/Documents/Nintendo/Games/Collection/LongFolderPath"]
        emptyState.configure(
            config: config,
            glyphs: ControllerGlyphs(),
            isControllerConnected: false
        )

        host.layoutSubtreeIfNeeded()
        emptyState.layoutSubtreeIfNeeded()
        host.layoutSubtreeIfNeeded()

        let hintsFrame = emptyState.hintsStackFrame
        let pillFrame = emptyState.pathPillFrame
        #expect(hintsFrame.width > 0)
        #expect(pillFrame.width > 0)
        #expect(
            abs(hintsFrame.midX - emptyState.bounds.midX) < 1.0,
            "hintsStack is not centered: hints.midX=\(hintsFrame.midX), bounds.midX=\(emptyState.bounds.midX)"
        )
        #expect(
            abs(pillFrame.midX - emptyState.bounds.midX) < 1.0,
            "pathPill is not centered: pill.midX=\(pillFrame.midX), bounds.midX=\(emptyState.bounds.midX)"
        )
    }
}
