import AppKit
@testable import nxLaunchCore
import Testing

@Suite("ProfileAvatarBadgeView notifications")
struct ProfileAvatarBadgeViewTests {
    @MainActor
    @Test(
        "Notification label and icon are never clipped, even when posted before the first layout pass",
        arguments: [
            NSSize(width: 1920, height: 1080),
            NSSize(width: 2560, height: 1440),
            NSSize(width: 3840, height: 2160),
            NSSize(width: 1280, height: 800),
        ]
    )
    func notificationFitsContent(viewport: NSSize) async throws {
        let launcher = LauncherView(frame: NSRect(origin: .zero, size: viewport))
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: viewport),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = launcher
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        launcher.showToast("Controller connected", symbol: "gamecontroller.fill", style: .success, duration: 5)
        launcher.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 800_000_000)
        launcher.layoutSubtreeIfNeeded()

        let pill = try #require(launcher.subviews.first { $0 is ProfileAvatarBadgeView })
        let label = try #require(textField(in: pill, matching: "Controller connected"))
        let icon = try #require(symbolImageView(nextTo: label))

        #expect(
            label.frame.width >= label.intrinsicContentSize.width - 0.5,
            "Label clipped at \(viewport): \(label.frame.width) < \(label.intrinsicContentSize.width)"
        )
        #expect(icon.frame.width >= icon.intrinsicContentSize.width - 0.5, "Icon squeezed at \(viewport)")
        let labelRight = label.convert(label.bounds, to: pill).maxX
        #expect(labelRight <= pill.bounds.width, "Label overflows pill at \(viewport)")
    }

    @MainActor
    @Test("Back-to-back notifications resize the extended pill to the longer message")
    func backToBackResizes() async throws {
        let launcher = LauncherView(frame: NSRect(x: 0, y: 0, width: 1920, height: 1080))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1920, height: 1080),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = launcher
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        launcher.layoutSubtreeIfNeeded()
        launcher.showToast("Saved", symbol: "checkmark.circle.fill", style: .success, duration: 0.3)
        launcher.showToast(
            "Backed up Super Mario Odyssey for Player 1",
            symbol: "checkmark.circle.fill",
            style: .success,
            duration: 5
        )
        let pill = try #require(launcher.subviews.first { $0 is ProfileAvatarBadgeView })
        let targetText = "Backed up Super Mario Odyssey for Player 1"
        var foundLabel: NSTextField?
        for _ in 0 ..< 50 {
            if let match = textField(in: pill, matching: targetText) {
                foundLabel = match
                break
            }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        launcher.layoutSubtreeIfNeeded()
        let label = try #require(foundLabel)
        let icon = try #require(symbolImageView(nextTo: label))
        #expect(label.frame.width >= label.intrinsicContentSize.width - 0.5)
        #expect(icon.frame.width >= icon.intrinsicContentSize.width - 0.5)
        #expect(icon.image != nil)
    }

    @MainActor
    @Test("Expanding a profile switch notification over a modal hides the idle profile stack immediately")
    func profileSwitchOverModalHidesProfileStack() throws {
        let initial = PlayerProfile(id: "slot-1", slot: 1, name: "Player One", avatarId: "fox", colorToken: "cyan")
        let next = PlayerProfile(id: "slot-2", slot: 2, name: "Player Two", avatarId: "bear", colorToken: "green")
        let pill = ProfileAvatarBadgeView(profile: initial)
        pill.isPresentedOverModal = { true }
        pill.updateLayout(for: CGSize(width: 1920, height: 1080))
        pill.layoutSubtreeIfNeeded()

        pill.setProfile(next)
        pill.enqueueProfileNotification("Switched to \(next.name)", profile: next, duration: 5)

        let idleLabel = try #require(textField(in: pill, matching: next.name))
        let idleStack = try #require(idleLabel.superview as? NSStackView)
        #expect(idleStack.isHidden, "Idle profile stack must be hidden immediately when expanding over a modal")
        let notifLabel = try #require(textField(in: pill, matching: "Switched to \(next.name)"))
        #expect(notifLabel.superview?.superview?.isHidden == false)
    }

    @MainActor
    @Test("Welcome screen notification-only mode stays hidden when idle and shows only notification content")
    func notificationOnlyModeOnWelcomeScreen() throws {
        let profile = PlayerProfile(id: "slot-1", slot: 1, name: "Player One", avatarId: "fox", colorToken: "cyan")
        let pill = ProfileAvatarBadgeView(profile: profile)
        pill.updateLayout(for: CGSize(width: 1920, height: 1080))
        pill.layoutSubtreeIfNeeded()

        pill.setProfileVisible(false)
        #expect(pill.isHidden)

        pill.enqueueNotification("Controller connected", symbol: "gamecontroller.fill", style: .success, duration: 5)
        let idleLabel = try #require(textField(in: pill, matching: profile.name))
        let idleStack = try #require(idleLabel.superview as? NSStackView)
        let notifLabel = try #require(textField(in: pill, matching: "Controller connected"))
        #expect(!pill.isHidden)
        #expect(idleStack.isHidden)
        #expect(notifLabel.superview?.superview?.isHidden == false)

        pill.clearNotifications(animated: false)
        #expect(pill.isHidden)
    }

    @MainActor
    @Test("Modal closing mid-notification restores the idle profile stack cleanly on collapse")
    func modalCloseMidNotificationRestoresProfileStack() async throws {
        let initial = PlayerProfile(id: "slot-1", slot: 1, name: "Player One", avatarId: "fox", colorToken: "cyan")
        let next = PlayerProfile(id: "slot-2", slot: 2, name: "Player Two", avatarId: "bear", colorToken: "green")
        var modalOpen = true
        let pill = ProfileAvatarBadgeView(profile: initial)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1920, height: 1080),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = pill
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }

        pill.isPresentedOverModal = { modalOpen }
        pill.updateLayout(for: CGSize(width: 1920, height: 1080))
        pill.setProfile(next)
        pill.enqueueProfileNotification("Switched to \(next.name)", profile: next, duration: 0.25)

        let idleLabel = try #require(textField(in: pill, matching: next.name))
        let idleStack = try #require(idleLabel.superview as? NSStackView)
        #expect(idleStack.isHidden)

        modalOpen = false
        for _ in 0 ..< 40 {
            if !pill.isShowingNotification, !idleStack.isHidden {
                break
            }
            try await Task.sleep(nanoseconds: 50_000_000)
        }

        #expect(!pill.isHidden)
        #expect(!pill.isShowingNotification)
        #expect(!idleStack.isHidden)
    }

    @MainActor
    private func textField(in view: NSView, matching text: String) -> NSTextField? {
        if let field = view as? NSTextField, field.stringValue == text {
            return field
        }
        for sub in view.subviews {
            if let match = textField(in: sub, matching: text) {
                return match
            }
        }
        return nil
    }

    @MainActor
    private func symbolImageView(nextTo label: NSTextField) -> NSImageView? {
        (label.superview as? NSStackView)?.arrangedSubviews
            .compactMap { $0 as? NSImageView }
            .first { !$0.isHidden }
    }
}
