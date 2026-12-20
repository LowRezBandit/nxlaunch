import AppKit

extension NSColor {
    /// Extracts HSB components for screensaver palettes, substituting a cool slate hue when monochrome.
    func screensaverHSB(
        minSaturation: CGFloat,
        minBrightness: CGFloat
    ) -> (hue: CGFloat, saturation: CGFloat, brightness: CGFloat) {
        let srgb = usingColorSpace(.sRGB) ?? self
        let rawSat = srgb.saturationComponent
        let hue = rawSat < 0.08 ? 0.60 : srgb.hueComponent
        let sat = rawSat < 0.08 ? 0.45 : max(rawSat, minSaturation)
        let bri = max(srgb.brightnessComponent, minBrightness)
        return (hue, sat, bri)
    }

    func normalizedScreensaverColor(
        minSaturation: CGFloat = 0.65,
        minBrightness: CGFloat = 0.62
    ) -> NSColor {
        let (h, s, b) = screensaverHSB(minSaturation: minSaturation, minBrightness: minBrightness)
        return NSColor(hue: h, saturation: s, brightness: b, alpha: 1)
    }
}
