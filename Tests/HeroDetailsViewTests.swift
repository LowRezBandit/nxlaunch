import AppKit
@testable import nxLaunchCore
import Testing

@Suite("HeroDetailsView")
struct HeroDetailsViewTests {
    @MainActor
    @Test("Last played stat chip stays compact when resizing from fullscreen to windowed")
    func statChipStaysCompactOnResize() {
        let host = NSView(frame: NSRect(x: 0, y: 0, width: 1920, height: 1080))
        host.translatesAutoresizingMaskIntoConstraints = false
        let widthConstraint = host.widthAnchor.constraint(equalToConstant: 1920)
        let heightConstraint = host.heightAnchor.constraint(equalToConstant: 1080)

        let details = HeroDetailsView()
        host.addSubview(details)
        NSLayoutConstraint.activate([
            widthConstraint,
            heightConstraint,
            details.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: 56),
            details.topAnchor.constraint(equalTo: host.topAnchor, constant: 260),
            details.trailingAnchor.constraint(equalTo: host.trailingAnchor, constant: -48),
        ])

        details.configure(
            title: "Super Mario Odyssey",
            metadata: nil,
            fallbackSubtitle: "Title ID 0100000000010000",
            lastPlayedText: "Last played 2d ago",
            playTimeText: nil
        )

        host.layoutSubtreeIfNeeded()
        let fullscreenWidth = details.statsStackFrame.width
        #expect(fullscreenWidth > 0)
        #expect(fullscreenWidth < 300)

        for windowedSize in [NSSize(width: 1280, height: 800), NSSize(width: 800, height: 540)] {
            widthConstraint.constant = windowedSize.width
            heightConstraint.constant = windowedSize.height
            host.layoutSubtreeIfNeeded()

            let windowedWidth = details.statsStackFrame.width
            #expect(
                abs(windowedWidth - fullscreenWidth) < 1.0,
                "statsStack stretched from \(fullscreenWidth) to \(windowedWidth) at \(windowedSize)"
            )
        }
    }
}
