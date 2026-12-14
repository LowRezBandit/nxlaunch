import AppKit

enum Theme {
    static let background = NSColor(srgbRed: 0.055, green: 0.055, blue: 0.063, alpha: 1.0)
    static let surface = NSColor(srgbRed: 0.105, green: 0.105, blue: 0.118, alpha: 1.0)
    static let cream = NSColor(srgbRed: 1.0, green: 0.94, blue: 0.84, alpha: 1.0)
    static let nxCyan = NSColor(srgbRed: 0x48 / 255.0, green: 0xBF / 255.0, blue: 0xE3 / 255.0, alpha: 1.0)
    static let nxWhite = NSColor(srgbRed: 0xF8 / 255.0, green: 0xF9 / 255.0, blue: 0xFA / 255.0, alpha: 1.0)
    static let mutedText = NSColor(white: 1.0, alpha: 0.55)
    static let subtleBorder = NSColor(white: 1.0, alpha: 0.10)
    static let lowBattery = NSColor(srgbRed: 1.0, green: 0.62, blue: 0.25, alpha: 1.0)
    static let chargingBattery = NSColor(srgbRed: 0.32, green: 0.86, blue: 0.50, alpha: 1.0)
}

extension NSColor {
    func withBrightnessFactor(_ factor: CGFloat) -> NSColor {
        let srgb = usingColorSpace(.sRGB) ?? self
        return NSColor(
            hue: srgb.hueComponent,
            saturation: srgb.saturationComponent,
            brightness: max(0, min(1, srgb.brightnessComponent * factor)),
            alpha: 1.0
        )
    }
}
