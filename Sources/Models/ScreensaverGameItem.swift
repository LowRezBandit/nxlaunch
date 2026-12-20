import AppKit

/// Lightweight snapshot of a game entry and its cached icon/accent for the screensaver.
struct ScreensaverGameItem: Sendable {
    let entry: GameEntry
    let icon: NSImage?
    let primaryColor: NSColor?
    let secondaryColor: NSColor?
    let tertiaryColor: NSColor?
    let playTimeSeconds: Double?

    init(
        entry: GameEntry,
        icon: NSImage?,
        primaryColor: NSColor?,
        secondaryColor: NSColor? = nil,
        tertiaryColor: NSColor? = nil,
        playTimeSeconds: Double?
    ) {
        self.entry = entry
        self.icon = icon
        self.primaryColor = primaryColor
        self.secondaryColor = secondaryColor
        self.tertiaryColor = tertiaryColor
        self.playTimeSeconds = playTimeSeconds
    }
}
