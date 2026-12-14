import AppKit

extension NSImage {
    func averageColor() -> NSColor? {
        var rect = NSRect(origin: .zero, size: size)
        guard let cg = cgImage(forProposedRect: &rect, context: nil, hints: nil) else {
            return nil
        }
        var pixel = [UInt8](repeating: 0, count: 4)
        guard
            let ctx = CGContext(
                data: &pixel,
                width: 1,
                height: 1,
                bitsPerComponent: 8,
                bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return NSColor(
            red: CGFloat(pixel[0]) / 255.0,
            green: CGFloat(pixel[1]) / 255.0,
            blue: CGFloat(pixel[2]) / 255.0,
            alpha: 1.0
        )
    }

    /// Extracts a saturated, luminous accent color for selection borders and glows.
    func vibrantAccentColor() -> NSColor? {
        var rect = NSRect(origin: .zero, size: size)
        guard let cg = cgImage(forProposedRect: &rect, context: nil, hints: nil) else {
            return nil
        }
        let sampleSize = 16
        var pixels = [UInt8](repeating: 0, count: sampleSize * sampleSize * 4)
        guard
            let ctx = CGContext(
                data: &pixels,
                width: sampleSize,
                height: sampleSize,
                bitsPerComponent: 8,
                bytesPerRow: sampleSize * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { return averageColor() }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: sampleSize, height: sampleSize))

        var weightedR: CGFloat = 0
        var weightedG: CGFloat = 0
        var weightedB: CGFloat = 0
        var totalWeight: CGFloat = 0

        for i in stride(from: 0, to: pixels.count, by: 4) {
            let a = CGFloat(pixels[i + 3]) / 255.0
            guard a > 0.25 else { continue }
            let r = min(1.0, CGFloat(pixels[i]) / 255.0 / a)
            let g = min(1.0, CGFloat(pixels[i + 1]) / 255.0 / a)
            let b = min(1.0, CGFloat(pixels[i + 2]) / 255.0 / a)
            let color = NSColor(srgbRed: r, green: g, blue: b, alpha: 1.0)
            let sat = color.saturationComponent
            let bri = color.brightnessComponent
            // Skip near-black, near-white, and neutral grey pixels when vivid hues exist
            guard sat > 0.14, bri > 0.12, bri < 0.96 else { continue }
            let weight = pow(sat, 1.8) * (0.4 + 0.6 * bri)
            weightedR += r * weight
            weightedG += g * weight
            weightedB += b * weight
            totalWeight += weight
        }

        let base: NSColor
        if totalWeight > 0 {
            base = NSColor(
                srgbRed: weightedR / totalWeight,
                green: weightedG / totalWeight,
                blue: weightedB / totalWeight,
                alpha: 1.0
            )
        } else if let avg = averageColor()?.usingColorSpace(.sRGB) {
            base = avg
        } else {
            return nil
        }

        let srgb = base.usingColorSpace(.sRGB) ?? base
        let hue = srgb.hueComponent
        let sat = srgb.saturationComponent
        let bri = srgb.brightnessComponent

        if sat <= 0.08 {
            return NSColor(
                hue: hue,
                saturation: sat,
                brightness: min(0.92, max(0.68, bri)),
                alpha: 1.0
            )
        }
        let boostedSat = min(1.0, max(sat * 1.35, 0.58))
        let liftedBri = min(0.95, max(0.68, bri))
        return NSColor(hue: hue, saturation: boostedSat, brightness: liftedBri, alpha: 1.0)
    }

    /// Crops transparent outer margins so icon artwork fills its bounds edge-to-edge.
    func trimmedToOpaqueBounds() -> NSImage {
        var rect = NSRect(origin: .zero, size: size)
        guard let cg = cgImage(forProposedRect: &rect, context: nil, hints: nil) else {
            return self
        }
        let sampleSize = 256
        var pixels = [UInt8](repeating: 0, count: sampleSize * sampleSize * 4)
        guard
            let ctx = CGContext(
                data: &pixels,
                width: sampleSize,
                height: sampleSize,
                bitsPerComponent: 8,
                bytesPerRow: sampleSize * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { return self }
        ctx.interpolationQuality = .low
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: sampleSize, height: sampleSize))

        func scanBounds(threshold: UInt8) -> (minX: Int, maxX: Int, minY: Int, maxY: Int)? {
            var minX = sampleSize
            var maxX = -1
            var minY = sampleSize
            var maxY = -1
            for y in 0 ..< sampleSize {
                let rowOffset = y * sampleSize * 4
                for x in 0 ..< sampleSize where pixels[rowOffset + x * 4 + 3] > threshold {
                    if x < minX {
                        minX = x
                    }
                    if x > maxX {
                        maxX = x
                    }
                    if y < minY {
                        minY = y
                    }
                    if y > maxY {
                        maxY = y
                    }
                }
            }
            guard maxX >= minX, maxY >= minY else { return nil }
            return (minX, maxX, minY, maxY)
        }

        // Prefer opaque body (>180) to ignore soft drop shadows; fall back for translucent icons
        guard let bounds = scanBounds(threshold: 180) ?? scanBounds(threshold: 32) else {
            return self
        }
        if bounds.minX == 0 && bounds.minY == 0
            && bounds.maxX == sampleSize - 1 && bounds.maxY == sampleSize - 1
        {
            return self
        }

        let scaleX = CGFloat(cg.width) / CGFloat(sampleSize)
        let scaleY = CGFloat(cg.height) / CGFloat(sampleSize)
        let cropRect = CGRect(
            x: floor(CGFloat(bounds.minX) * scaleX),
            y: floor(CGFloat(bounds.minY) * scaleY),
            width: ceil(CGFloat(bounds.maxX - bounds.minX + 1) * scaleX),
            height: ceil(CGFloat(bounds.maxY - bounds.minY + 1) * scaleY)
        ).intersection(CGRect(x: 0, y: 0, width: cg.width, height: cg.height))

        guard !cropRect.isEmpty, let cropped = cg.cropping(to: cropRect) else {
            return self
        }
        return NSImage(cgImage: cropped, size: NSSize(width: cropped.width, height: cropped.height))
    }

    /// Center-crops near-square images to 1:1 for edge-to-edge fill; leaves wider/taller logos uncropped.
    func aspectFilledSquareIfNearSquare(
        maxRatio: CGFloat = 1.2
    ) -> (image: NSImage, isNearSquare: Bool) {
        var rect = NSRect(origin: .zero, size: size)
        guard let cg = cgImage(forProposedRect: &rect, context: nil, hints: nil) else {
            return (self, true)
        }
        let w = CGFloat(cg.width)
        let h = CGFloat(cg.height)
        guard w > 0, h > 0 else { return (self, true) }
        guard max(w / h, h / w) <= maxRatio else { return (self, false) }

        let side = min(cg.width, cg.height)
        guard side > 0, cg.width != cg.height else { return (self, true) }
        let cropRect = CGRect(
            x: floor(CGFloat(cg.width - side) / 2.0),
            y: floor(CGFloat(cg.height - side) / 2.0),
            width: CGFloat(side),
            height: CGFloat(side)
        )
        guard let cropped = cg.cropping(to: cropRect) else { return (self, true) }
        return (NSImage(cgImage: cropped, size: NSSize(width: side, height: side)), true)
    }
}
