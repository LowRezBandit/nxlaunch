import AppKit
@testable import nxLaunchCore
import Testing

@Suite("LauncherFooterView")
struct LauncherFooterViewTests {
    @MainActor
    @Test("Bottom bar stacks maintain >= 16pt spacing across wide, standard, and minimum window widths")
    func bottomBarStacksDoNotCollide() {
        let widths: [CGFloat] = [1920, 1080, 1024, 800]
        for showDots in [false, true] {
            for isController in [false, true] {
                for width in widths {
                    let host = NSView(frame: NSRect(x: 0, y: 0, width: width, height: 120))
                    host.translatesAutoresizingMaskIntoConstraints = false
                    let footer = LauncherFooterView()
                    host.addSubview(footer)
                    NSLayoutConstraint.activate([
                        host.widthAnchor.constraint(equalToConstant: width),
                        host.heightAnchor.constraint(equalToConstant: 120),
                        footer.leadingAnchor.constraint(equalTo: host.leadingAnchor),
                        footer.trailingAnchor.constraint(equalTo: host.trailingAnchor),
                        footer.bottomAnchor.constraint(equalTo: host.bottomAnchor),
                    ])

                    footer.refreshInputStatus(status: ControllerStatus(connected: isController, glyphs: ControllerGlyphs()))
                    footer.setPageStatus(currentPage: 1, totalPages: showDots ? 8 : 12, showDots: showDots)
                    footer.rebuildHints(
                        LauncherFooterView.HintContext(
                            sortMode: .recent,
                            gridLayout: showDots ? .hero : .cozy,
                            isHeroExpanded: false,
                            focusZone: nil,
                            isPaginated: true,
                            hasGames: true,
                            isSettingsFocused: false,
                            isAllGamesOpen: !showDots,
                            glyphs: ControllerGlyphs(),
                            isControllerConnected: isController
                        )
                    )

                    host.layoutSubtreeIfNeeded()
                    footer.layoutSubtreeIfNeeded()
                    host.layoutSubtreeIfNeeded()

                    let left = footer.bottomLeftFrame
                    let center = footer.pageStatusFrame
                    let right = footer.footerStackFrame

                    #expect(footer.frame.width == width)
                    #expect(!footer.isPageStatusHidden)
                    #expect(
                        center.minX - left.maxX >= 15.5,
                        "Left stack collided at width \(width) (dots: \(showDots), controller: \(isController)): left.maxX=\(left.maxX), center.minX=\(center.minX)"
                    )
                    #expect(
                        right.minX - center.maxX >= 15.5,
                        "Center collided with footer at width \(width) (dots: \(showDots), controller: \(isController)): center.maxX=\(center.maxX), right.minX=\(right.minX)"
                    )
                }
            }
        }
    }
}
