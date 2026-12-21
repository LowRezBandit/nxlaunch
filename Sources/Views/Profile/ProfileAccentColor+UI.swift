import AppKit

extension ProfileAccentColor {
    var nsColor: NSColor {
        switch self {
        case .cyan: NSColor(srgbRed: 0x48 / 255.0, green: 0xBF / 255.0, blue: 0xE3 / 255.0, alpha: 1.0)
        case .emerald: NSColor(srgbRed: 0.32, green: 0.86, blue: 0.50, alpha: 1.0)
        case .amber: NSColor(srgbRed: 1.0, green: 0.62, blue: 0.25, alpha: 1.0)
        case .coral: NSColor(srgbRed: 1.0, green: 0.42, blue: 0.42, alpha: 1.0)
        case .violet: NSColor(srgbRed: 0.65, green: 0.55, blue: 0.98, alpha: 1.0)
        case .rose: NSColor(srgbRed: 0.96, green: 0.45, blue: 0.71, alpha: 1.0)
        case .sky: NSColor(srgbRed: 0.38, green: 0.65, blue: 0.98, alpha: 1.0)
        case .cream: Theme.cream
        }
    }
}
