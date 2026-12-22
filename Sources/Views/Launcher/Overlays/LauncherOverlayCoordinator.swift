import AppKit
import QuartzCore

/// Coordinates `ToastOverlayView`, `LaunchOverlayView`, and `QuitPromptView` inside `LauncherView`.
@MainActor
final class LauncherOverlayCoordinator {
    let toastOverlay = ToastOverlayView()
    let launchOverlay = LaunchOverlayView()
    let quitPrompt = QuitPromptView()

    var onCancelLaunch: (() -> Void)? {
        didSet { launchOverlay.onCancelLaunch = onCancelLaunch }
    }

    var onConfirmQuit: (() -> Void)? {
        didSet { quitPrompt.onConfirmQuit = onConfirmQuit }
    }

    var onCancelQuit: (() -> Void)? {
        didSet { quitPrompt.onCancelQuit = onCancelQuit }
    }

    func install(in host: NSView, footerView: NSView) {
        host.addSubview(launchOverlay)
        host.addSubview(quitPrompt)
        host.addSubview(toastOverlay)

        NSLayoutConstraint.activate([
            toastOverlay.centerXAnchor.constraint(equalTo: host.centerXAnchor),
            toastOverlay.bottomAnchor.constraint(equalTo: footerView.topAnchor, constant: -18),
        ])

        for overlay in [launchOverlay, quitPrompt] {
            NSLayoutConstraint.activate([
                overlay.leadingAnchor.constraint(equalTo: host.leadingAnchor),
                overlay.trailingAnchor.constraint(equalTo: host.trailingAnchor),
                overlay.topAnchor.constraint(equalTo: host.topAnchor),
                overlay.bottomAnchor.constraint(equalTo: host.bottomAnchor),
            ])
        }
    }

    func updateLayout(for viewportSize: CGSize) {
        toastOverlay.updateLayout(for: viewportSize)
    }

    func setQuitPromptVisible(
        _ visible: Bool,
        title: String = "Quit nxLaunch?",
        subtitle: String? = nil,
        confirmTitle: String = "Quit",
        cancelTitle: String = "Cancel",
        glyphs: ControllerGlyphs? = nil,
        isControllerConnected: Bool = false
    ) {
        if visible {
            CursorActivity.clearAllHoverStates()
            quitPrompt.configure(
                title: title,
                subtitle: subtitle,
                confirmTitle: confirmTitle,
                cancelTitle: cancelTitle
            )
            if let glyphs {
                quitPrompt.updateHints(glyphs: glyphs, isControllerConnected: isControllerConnected)
            }
        }
        quitPrompt.setVisible(visible)
    }

    func updateHints(glyphs: ControllerGlyphs, isControllerConnected: Bool) {
        if !launchOverlay.isHidden {
            launchOverlay.updateCancelHint(glyphs: glyphs, isControllerConnected: isControllerConnected)
        }
        quitPrompt.updateHints(glyphs: glyphs, isControllerConnected: isControllerConnected)
    }

    struct LaunchContext {
        let selectedCard: GameCardView?
        let backgroundStyle: LauncherBackgroundStyle
        let glyphs: ControllerGlyphs
        let isControllerConnected: Bool
        var profile: PlayerProfile?
        let chromeViews: [NSView]
        let onDismissed: () -> Void
    }

    func setLaunchingGame(_ game: GameEntry?, context: LaunchContext) {
        let timing = CAMediaTimingFunction(controlPoints: 0.16, 1.0, 0.30, 1.0)
        if let game {
            launchOverlay.present(
                LaunchOverlayView.PresentationRequest(
                    game: game,
                    icon: context.selectedCard?.currentIconImage,
                    backgroundStyle: context.backgroundStyle,
                    averageColor: context.selectedCard?.currentAverageColor,
                    accentColor: context.selectedCard?.currentAccentColor ?? Theme.nxWhite,
                    glyphs: context.glyphs,
                    isControllerConnected: context.isControllerConnected,
                    profile: context.profile
                )
            )
            LauncherAmbientBackground.setChromeReceded(context.chromeViews, receded: true, duration: 0.28, timing: timing)
        } else {
            launchOverlay.dismiss {
                LauncherAmbientBackground.setChromeReceded(
                    context.chromeViews, receded: false, duration: 0, timing: CAMediaTimingFunction(name: .linear)
                )
                context.onDismissed()
            }
            LauncherAmbientBackground.setChromeReceded(context.chromeViews, receded: false, duration: 0.26, timing: timing)
        }
    }

    func fadeLaunchContentToBlack() {
        launchOverlay.fadeContentToBlack()
    }

    func setScanning(_ scanning: Bool) {
        toastOverlay.setScanning(scanning)
    }

    func showToast(_ message: String, symbol: String? = nil, style: ToastStyle = .info, duration: TimeInterval = 2.6) {
        toastOverlay.show(message, symbol: symbol, style: style, duration: duration)
    }

    /// Brings the toast overlay above all modal scrims while keeping its `footerView` constraints intact.
    func elevateToastOverlay(in host: NSView) {
        host.addSubview(toastOverlay, positioned: .above, relativeTo: nil)
    }

    func showProfileToast(_ message: String, profile: PlayerProfile, duration: TimeInterval = 2.6) {
        toastOverlay.showProfile(message, profile: profile, duration: duration)
    }

    func setStatusMessage(_ msg: String?) {
        if let msg, !msg.isEmpty {
            toastOverlay.show(msg, symbol: "exclamationmark.triangle.fill", style: .error, duration: 3.4)
        } else {
            toastOverlay.hide()
        }
    }
}
