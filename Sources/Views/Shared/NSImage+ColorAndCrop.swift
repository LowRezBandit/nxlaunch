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
        extractPaletteColors().primary
    }

    /// Extracts up to 2 distinct dominant colors (`secondary`, `tertiary`) from the icon, excluding `primary`.
    func secondaryPaletteColors(excluding _: NSColor?) -> (secondary: NSColor?, tertiary: NSColor?) {
        let palette = extractPaletteColors()
        return (palette.secondary, palette.tertiary)
    }

    /// Extracts perceptually distinct `primary`, `secondary`, and `tertiary` colors using OKLab clustering.
    func extractPaletteColors() -> (primary: NSColor?, secondary: NSColor?, tertiary: NSColor?) {
        guard let pixels = sampledRGBAPixels(size: 24) else {
            return (averageColor(), nil, nil)
        }

        var samples: [OKLabColor] = []
        samples.reserveCapacity(pixels.count / 4)
        for i in stride(from: 0, to: pixels.count, by: 4) {
            if let lab = Self.opaqueOKLabSample(pixels: pixels, offset: i) {
                samples.append(lab)
            }
        }
        guard !samples.isEmpty else {
            return (averageColor(), nil, nil)
        }

        let clusters = Self.clusterOKLab(samples: samples, maxClusters: 6, iterations: 8)
        let totalCount = Double(samples.count)
        let ranked = clusters
            .filter { Double($0.count) / totalCount >= 0.015 || clusters.count == 1 }
            .sorted { lhs, rhs in
                Self.clusterSaliency(lhs, totalCount: totalCount) > Self.clusterSaliency(rhs, totalCount: totalCount)
            }

        guard let topCluster = ranked.first else {
            let fallbackPrimary = averageColor().map(Self.normalizedAccentColor)
                ?? NSColor(srgbRed: 0.45, green: 0.55, blue: 0.85, alpha: 1.0)
            return (
                fallbackPrimary,
                Self.harmonicFallback(from: fallbackPrimary, slot: 1),
                Self.harmonicFallback(from: fallbackPrimary, slot: 2)
            )
        }

        var chosen: [OKLabColor] = [topCluster.centroid]

        // Pick real artwork clusters that are both perceptually distinct (ΔE) and hue-distinct
        Self.appendDistinctClusters(
            from: ranked.dropFirst(),
            into: &chosen,
            minDeltaE: 0.14,
            minHueSeparation: 0.11,
            minChroma: 0.035
        )

        let primary = Self.normalizedAccentColor(chosen[0].nsColor)
        let secondary = chosen.count >= 2
            ? Self.normalizedAccentColor(chosen[1].nsColor)
            : Self.harmonicFallback(from: primary, slot: 1)
        let tertiary = chosen.count >= 3
            ? Self.normalizedAccentColor(chosen[2].nsColor)
            : Self.harmonicFallback(from: primary, slot: 2)
        return (primary, secondary, tertiary)
    }

    private static func appendDistinctClusters(
        from candidates: ArraySlice<OKLabCluster>,
        into chosen: inout [OKLabColor],
        minDeltaE: Double,
        minHueSeparation: CGFloat,
        minChroma: Double
    ) {
        guard chosen.count < 3 else { return }
        var chosenHues = chosen.map { ($0.nsColor.usingColorSpace(.sRGB) ?? $0.nsColor).hueComponent }

        for cluster in candidates {
            let centroid = cluster.centroid
            guard centroid.chroma >= minChroma else { continue }
            let distinctLab = chosen.allSatisfy { oklabDistance(centroid, $0) >= minDeltaE }
            guard distinctLab else { continue }

            let hue = (centroid.nsColor.usingColorSpace(.sRGB) ?? centroid.nsColor).hueComponent
            let distinctHue = chosenHues.allSatisfy { circularHueDistance(hue, $0) >= minHueSeparation }
            guard distinctHue else { continue }

            chosen.append(centroid)
            chosenHues.append(hue)
            if chosen.count >= 3 {
                break
            }
        }
    }

    private static func circularHueDistance(_ first: CGFloat, _ second: CGFloat) -> CGFloat {
        let diff = abs(first - second)
        return min(diff, 1.0 - diff)
    }

    private static func harmonicFallback(from primary: NSColor, slot: Int) -> NSColor {
        let srgb = primary.usingColorSpace(.sRGB) ?? primary
        let rawHue = srgb.hueComponent
        let rawSat = srgb.saturationComponent
        let rawBri = srgb.brightnessComponent

        // Monochrome icons get a clean cool-slate / indigo-teal pair; chromatic icons get harmonic offsets.
        if rawSat <= 0.08 {
            let hue: CGFloat = slot == 1 ? 0.58 : 0.68
            let sat: CGFloat = slot == 1 ? 0.42 : 0.36
            let bri: CGFloat = slot == 1 ? 0.78 : 0.64
            return NSColor(hue: hue, saturation: sat, brightness: bri, alpha: 1.0)
        }

        let hueOffset: CGFloat = slot == 1 ? 0.07 : -0.09
        var shiftedHue = ((rawHue + hueOffset).truncatingRemainder(dividingBy: 1.0) + 1.0)
            .truncatingRemainder(dividingBy: 1.0)
        // Keep warm red/orange fallbacks from drifting into yellow-green/lime or wrapping into purple/magenta.
        if rawHue <= 0.12 || rawHue >= 0.90 {
            if slot == 1, shiftedHue > 0.14, shiftedHue < 0.45 {
                shiftedHue = 0.13
            } else if slot == 2, shiftedHue > 0.80, shiftedHue < 0.96 {
                shiftedHue = rawHue >= 0.90 ? 0.02 : min(rawHue + 0.035, 0.11)
            }
        }
        let sat = min(1.0, max(0.50, rawSat * (slot == 1 ? 0.94 : 0.90)))
        let bri = min(0.95, max(0.50, rawBri * (slot == 1 ? 1.08 : 0.78)))
        return NSColor(hue: shiftedHue, saturation: sat, brightness: bri, alpha: 1.0)
    }

    private struct OKLabColor {
        var lightness: Double
        var okA: Double
        var okB: Double

        var chroma: Double {
            hypot(okA, okB)
        }

        var nsColor: NSColor {
            let lRoot = lightness + 0.3963377774 * okA + 0.2158037573 * okB
            let mRoot = lightness - 0.1055613458 * okA - 0.0638541728 * okB
            let sRoot = lightness - 0.0894841775 * okA - 1.2914855480 * okB

            let l3 = lRoot * lRoot * lRoot
            let m3 = mRoot * mRoot * mRoot
            let s3 = sRoot * sRoot * sRoot

            let linR = +4.0767416621 * l3 - 3.3077115913 * m3 + 0.2309699292 * s3
            let linG = -1.2684380046 * l3 + 2.6097574011 * m3 - 0.3413193965 * s3
            let linB = -0.0041960863 * l3 - 0.7034186147 * m3 + 1.7076147010 * s3

            return NSColor(
                srgbRed: NSImage.linearToSRGB(linR),
                green: NSImage.linearToSRGB(linG),
                blue: NSImage.linearToSRGB(linB),
                alpha: 1.0
            )
        }
    }

    private struct OKLabCluster {
        var centroid: OKLabColor
        var count: Int
    }

    private func sampledRGBAPixels(size sampleSize: Int) -> [UInt8]? {
        var rect = NSRect(origin: .zero, size: size)
        guard let cg = cgImage(forProposedRect: &rect, context: nil, hints: nil) else {
            return nil
        }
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
        else { return nil }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: sampleSize, height: sampleSize))
        return pixels
    }

    private static func opaqueOKLabSample(pixels: [UInt8], offset: Int) -> OKLabColor? {
        let a = Double(pixels[offset + 3]) / 255.0
        guard a > 0.25 else { return nil }
        let r = min(1.0, Double(pixels[offset]) / 255.0 / a)
        let g = min(1.0, Double(pixels[offset + 1]) / 255.0 / a)
        let b = min(1.0, Double(pixels[offset + 2]) / 255.0 / a)
        return linearRGBToOKLab(r: srgbToLinear(r), g: srgbToLinear(g), b: srgbToLinear(b))
    }

    private static func clusterOKLab(
        samples: [OKLabColor],
        maxClusters: Int,
        iterations: Int
    ) -> [OKLabCluster] {
        guard !samples.isEmpty else { return [] }

        // Deterministic farthest-point seeding starting from the most chromatic pixel
        let firstSeed = samples.max(by: { $0.chroma < $1.chroma }) ?? samples[0]
        var centroids = [firstSeed]

        while centroids.count < maxClusters {
            var farthest = samples[0]
            var maxDist = -1.0
            for sample in samples {
                let nearest = centroids.map { oklabDistance(sample, $0) }.min() ?? 0
                if nearest > maxDist {
                    maxDist = nearest
                    farthest = sample
                }
            }
            if maxDist <= 0.01 {
                break
            }
            centroids.append(farthest)
        }

        var counts = [Int](repeating: 0, count: centroids.count)
        for _ in 0 ..< iterations {
            var sumL = [Double](repeating: 0, count: centroids.count)
            var sumA = [Double](repeating: 0, count: centroids.count)
            var sumB = [Double](repeating: 0, count: centroids.count)
            counts = [Int](repeating: 0, count: centroids.count)

            for sample in samples {
                var bestIdx = 0
                var bestDist = Double.greatestFiniteMagnitude
                for (idx, centroid) in centroids.enumerated() {
                    let dist = oklabDistance(sample, centroid)
                    if dist < bestDist {
                        bestDist = dist
                        bestIdx = idx
                    }
                }
                sumL[bestIdx] += sample.lightness
                sumA[bestIdx] += sample.okA
                sumB[bestIdx] += sample.okB
                counts[bestIdx] += 1
            }

            for idx in centroids.indices where counts[idx] > 0 {
                let clusterCount = Double(counts[idx])
                centroids[idx] = OKLabColor(
                    lightness: sumL[idx] / clusterCount,
                    okA: sumA[idx] / clusterCount,
                    okB: sumB[idx] / clusterCount
                )
            }
        }

        return zip(centroids, counts).compactMap { centroid, count in
            count > 0 ? OKLabCluster(centroid: centroid, count: count) : nil
        }
    }

    private static func clusterSaliency(_ cluster: OKLabCluster, totalCount: Double) -> Double {
        let area = Double(cluster.count) / max(1.0, totalCount)
        let chroma = cluster.centroid.chroma
        let lightness = cluster.centroid.lightness
        let lightnessWeight = if lightness < 0.18 {
            0.25
        } else if lightness > 0.93 {
            0.35
        } else {
            1.0
        }
        return pow(area, 0.65) * (0.18 + chroma * 3.2) * lightnessWeight
    }

    private static func oklabDistance(_ lhs: OKLabColor, _ rhs: OKLabColor) -> Double {
        let dl = lhs.lightness - rhs.lightness
        let da = lhs.okA - rhs.okA
        let db = lhs.okB - rhs.okB
        return sqrt(dl * dl + da * da + db * db)
    }

    private static func srgbToLinear(_ channel: Double) -> Double {
        channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
    }

    private static func linearToSRGB(_ channel: Double) -> CGFloat {
        let clamped = min(1.0, max(0.0, channel))
        let srgb = clamped <= 0.0031308 ? 12.92 * clamped : 1.055 * pow(clamped, 1.0 / 2.4) - 0.055
        return CGFloat(min(1.0, max(0.0, srgb)))
    }

    private static func linearRGBToOKLab(r: Double, g: Double, b: Double) -> OKLabColor {
        let lmsL = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b
        let lmsM = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b
        let lmsS = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b

        let lRoot = cbrt(max(0.0, lmsL))
        let mRoot = cbrt(max(0.0, lmsM))
        let sRoot = cbrt(max(0.0, lmsS))

        return OKLabColor(
            lightness: 0.2104542553 * lRoot + 0.7936177850 * mRoot - 0.0040720468 * sRoot,
            okA: 1.9779984951 * lRoot - 2.4285922050 * mRoot + 0.4505937099 * sRoot,
            okB: 0.0259040371 * lRoot + 0.7827717662 * mRoot - 0.8086757660 * sRoot
        )
    }

    private static func normalizedAccentColor(_ base: NSColor) -> NSColor {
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
