import AppKit

final class LauncherScrollView: NSScrollView {
    var onScrollWheel: ((NSEvent) -> Void)?

    override func scrollWheel(with event: NSEvent) {
        if let onScrollWheel {
            onScrollWheel(event)
        } else {
            super.scrollWheel(with: event)
        }
    }
}
