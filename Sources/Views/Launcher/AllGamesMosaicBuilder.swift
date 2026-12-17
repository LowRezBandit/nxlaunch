import AppKit
import CoreGraphics

/// Builds a static Mosaic Wall-style collage image of game icons for the All Games backdrop.
enum AllGamesMosaicBuilder {
    static func build(from games: [GameEntry]) async -> NSImage? {
        guard !games.isEmpty else { return nil }
        let samplePool = Array(games.shuffled().prefix(36))
        var loadedCGImages: [CGImage] = []
        loadedCGImages.reserveCapacity(samplePool.count)

        await withTaskGroup(of: CGImage?.self) { group in
            for entry in samplePool {
                group.addTask {
                    guard let loaded = await GameAssetStore.shared.assets(for: entry.appURL, iconURL: entry.iconURL) else {
                        return nil
                    }
                    return loaded.image.cgImage(forProposedRect: nil, context: nil, hints: nil)
                }
            }
            for await cgImg in group {
                if Task.isCancelled {
                    return
                }
                if let cgImg {
                    loadedCGImages.append(cgImg)
                }
            }
        }

        guard !Task.isCancelled, !loadedCGImages.isEmpty else { return nil }
        return await Task.detached(priority: .userInitiated) {
            renderMosaic(icons: loadedCGImages)
        }.value
    }

    static func buildSquirclePattern() async -> NSImage? {
        await Task.detached(priority: .userInitiated) {
            renderSquirclePattern()
        }.value
    }

    private static func renderMosaic(icons: [CGImage]) -> NSImage? {
        let width = 1600
        let height = 900
        var deck: [Int] = []
        var assigned: [Int] = []

        return renderTiltedGrid(width: width, height: height, background: Theme.background.cgColor) { ctx, rect, row, col, cols in
            let iconIndex = nextRandomIndex(
                row: row,
                col: col,
                cols: cols,
                iconCount: icons.count,
                deck: &deck,
                assigned: assigned
            )
            assigned.append(iconIndex)

            let radius = rect.width * 0.225
            let clipPath = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
            ctx.saveGState()
            ctx.addPath(clipPath)
            ctx.clip()
            ctx.draw(icons[iconIndex], in: rect)
            ctx.setFillColor(Theme.background.withAlphaComponent(0.32).cgColor)
            ctx.fill(rect)
            ctx.restoreGState()
        }
    }

    private static func renderSquirclePattern() -> NSImage? {
        let width = 1600
        let height = 900
        return renderTiltedGrid(width: width, height: height, background: nil) { ctx, rect, row, col, _ in
            let radius = rect.width * 0.225
            let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
            let alphaStep = CGFloat((row * 3 + col * 5) % 4)
            let fillAlpha = 0.04 + alphaStep * 0.015
            ctx.saveGState()
            ctx.addPath(path)
            ctx.setFillColor(NSColor.white.withAlphaComponent(fillAlpha).cgColor)
            ctx.fillPath()
            ctx.addPath(path)
            ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.08).cgColor)
            ctx.setLineWidth(1.5)
            ctx.strokePath()
            ctx.restoreGState()
        }
    }

    private static func renderTiltedGrid(
        width: Int,
        height: Int,
        background: CGColor?,
        drawTile: (CGContext, CGRect, Int, Int, Int) -> Void
    ) -> NSImage? {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        if let background {
            ctx.setFillColor(background)
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }

        let tileSize: CGFloat = 216
        let gap: CGFloat = 24
        let step = tileSize + gap
        let cols = Int(ceil(CGFloat(width) * 1.4 / step)) + 2
        let rows = Int(ceil(CGFloat(height) * 1.4 / step)) + 2
        let wallW = CGFloat(cols) * step
        let wallH = CGFloat(rows) * step

        ctx.saveGState()
        ctx.translateBy(x: CGFloat(width) * 0.5, y: CGFloat(height) * 0.5)
        ctx.rotate(by: -0.12)
        ctx.translateBy(x: -wallW * 0.5, y: -wallH * 0.5)

        for row in 0 ..< rows {
            for col in 0 ..< cols {
                let rect = CGRect(
                    x: CGFloat(col) * step,
                    y: CGFloat(row) * step,
                    width: tileSize,
                    height: tileSize
                )
                drawTile(ctx, rect, row, col, cols)
            }
        }
        ctx.restoreGState()

        guard let outputImage = ctx.makeImage() else { return nil }
        return NSImage(cgImage: outputImage, size: NSSize(width: width, height: height))
    }

    private static func nextRandomIndex(
        row: Int,
        col: Int,
        cols: Int,
        iconCount: Int,
        deck: inout [Int],
        assigned: [Int]
    ) -> Int {
        if iconCount <= 1 {
            return 0
        }
        if deck.isEmpty {
            deck = Array(0 ..< iconCount).shuffled()
        }
        let left = col > 0 ? assigned[row * cols + (col - 1)] : -1
        let above = row > 0 ? assigned[(row - 1) * cols + col] : -1
        if let safePos = deck.firstIndex(where: { $0 != left && $0 != above }) {
            return deck.remove(at: safePos)
        }
        return deck.removeFirst()
    }
}
