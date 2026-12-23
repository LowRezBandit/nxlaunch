import AppKit
import OSLog

@MainActor
final class WindowPresentationCoordinator {
    private static let logger = Logger(subsystem: "com.nxnative.launch", category: "WindowPresentation")
    private var windowedFrame: NSRect?
    private let launcherWindowLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1)

    func defaultWindowedFrame(on screen: NSScreen?) -> NSRect {
        let visible = (screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let w = max(960, floor(visible.width * 0.82))
        let h = max(620, floor(visible.height * 0.82))
        return NSRect(
            x: floor(visible.minX + (visible.width - w) / 2),
            y: floor(visible.minY + (visible.height - h) / 2),
            width: w,
            height: h
        )
    }

    func applyWindowMode(window: NSWindow?, fullscreen: Bool, isGameActive: Bool) {
        guard let window else { return }
        let isBorderless = !window.styleMask.contains(.titled)
        guard isBorderless != fullscreen else { return }
        if fullscreen {
            windowedFrame = window.frame
            window.styleMask = [.borderless]
            window.title = "nxLaunch"
            applyLauncherPresentation(window: window, fullscreen: true, isGameActive: isGameActive)
        } else {
            window.level = .normal
            NSApp.presentationOptions = []
            CursorActivity.markMouseActive()
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.title = "nxLaunch"
            window.appearance = NSAppearance(named: .darkAqua)
            window.titlebarAppearsTransparent = true
            window.minSize = NSSize(width: 800, height: 540)
            let target = windowedFrame ?? defaultWindowedFrame(on: window.screen ?? NSScreen.main)
            window.setFrame(target, display: true)
            window.makeKeyAndOrderFront(nil)
        }
    }

    func applyLauncherPresentation(window: NSWindow, fullscreen: Bool, isGameActive: Bool) {
        if fullscreen {
            if !isGameActive {
                window.level = launcherWindowLevel
            }
            if NSApp.isActive, NSApp.presentationOptions != [.hideDock, .hideMenuBar] {
                NSApp.presentationOptions = [.hideDock, .hideMenuBar]
            }
            if let screen = window.screen ?? NSScreen.main {
                let targetFrame = screen.frame
                let needsFrameSync = abs(window.frame.origin.x - targetFrame.origin.x) > 0.5
                    || abs(window.frame.origin.y - targetFrame.origin.y) > 0.5
                    || abs(window.frame.width - targetFrame.width) > 0.5
                    || abs(window.frame.height - targetFrame.height) > 0.5
                if needsFrameSync {
                    Self.logger.info(
                        "Syncing fullscreen window frame from \(String(describing: window.frame), privacy: .public) to \(String(describing: targetFrame), privacy: .public)"
                    )
                    CATransaction.begin()
                    CATransaction.setDisableActions(true)
                    window.setFrame(targetFrame, display: true)
                    window.contentView?.needsLayout = true
                    window.contentView?.layoutSubtreeIfNeeded()
                    CATransaction.commit()
                    window.displayIfNeeded()
                }
            }
            window.orderFrontRegardless()
            window.makeKeyAndOrderFront(nil)
            CursorActivity.hideUntilMouseMoves()
        } else {
            window.level = .normal
            if NSApp.presentationOptions != [] {
                NSApp.presentationOptions = []
            }
            window.makeKeyAndOrderFront(nil)
        }
    }

    func setNormalLevel(window: NSWindow) {
        window.level = .normal
    }

    func sendToBack(window: NSWindow) {
        window.level = .normal
        window.orderBack(nil)
    }
}
