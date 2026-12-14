import AppKit

final class LauncherWindow: NSWindow {
    var onKeyAction: ((UInt16, String?, Bool) -> Void)?

    override var canBecomeKey: Bool {
        true
    }

    override var canBecomeMain: Bool {
        true
    }

    override func keyDown(with event: NSEvent) {
        onKeyAction?(event.keyCode, event.charactersIgnoringModifiers?.lowercased(), event.isARepeat)
    }
}
