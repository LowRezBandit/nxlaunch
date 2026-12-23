import AppKit
import QuartzCore

/// Perspective-tilted wall of pulsing game icon tiles with breathing 3D tilt,
/// true mid-flip reveals, spotlight-sync ripple waves, and neighbor-safe deck swaps.
final class MosaicWallRenderer: ScreensaverRenderer {
    private struct TileNode {
        let container: CALayer
        let iconLayer: CALayer
        let tintLayer: CALayer
        let borderLayer: CALayer
        let row: Int
        let col: Int
        var itemIndex: Int
        var pulseProgress: CGFloat
        var flipProgress: CGFloat
        var flipSwapped: Bool
        var pendingItemIndex: Int?
        var isActive: Bool = false
        var lastAccentCG: CGColor?
    }

    let rootLayer = CALayer()

    private let perspectiveLayer = CALayer()
    private let wallLayer = CALayer()
    private let scrimLayer = CAGradientLayer()
    private var tiles: [TileNode] = []
    private var gridCols = 0
    private var gridRows = 0
    private var swapDeck: [Int] = []
    private var pulseElapsed: CFTimeInterval = 0
    private var panTime: CFTimeInterval = 0
    private var rippleElapsed: CFTimeInterval?
    private var rippleColor: NSColor?

    private static let flipDuration: CGFloat = 0.70
    private static let restingTintOpacity: Float = 0.38

    init() {
        var perspective = CATransform3DIdentity
        perspective.m34 = -1.0 / 1200.0
        perspectiveLayer.sublayerTransform = perspective
        perspectiveLayer.addSublayer(wallLayer)

        scrimLayer.colors = [
            Theme.background.withAlphaComponent(0.88).cgColor,
            Theme.background.withAlphaComponent(0.38).cgColor,
            Theme.background.withAlphaComponent(0.18).cgColor,
        ]
        scrimLayer.locations = [0.0, 0.36, 1.0]
        scrimLayer.startPoint = CGPoint(x: 0.2, y: 0.0)
        scrimLayer.endPoint = CGPoint(x: 0.75, y: 0.85)

        rootLayer.addSublayer(perspectiveLayer)
        rootLayer.addSublayer(scrimLayer)
    }

    func layout(in bounds: CGRect) {
        let scale = UIScale.factor(for: bounds.size)
        var perspective = CATransform3DIdentity
        perspective.m34 = -1.0 / (1200.0 * scale)
        perspectiveLayer.sublayerTransform = perspective
        rootLayer.frame = bounds
        perspectiveLayer.frame = bounds
        scrimLayer.frame = bounds
        scrimLayer.shouldRasterize = true
        scrimLayer.rasterizationScale = NSScreen.main?.backingScaleFactor ?? 2.0
    }

    func build(in context: ScreensaverRenderContext) {
        layout(in: context.bounds)
        rippleColor = context.palette.primary
        build(bounds: context.bounds, items: context.items, resolvedIcons: context.resolvedIcons)
    }

    func build(
        bounds: CGRect,
        items: [ScreensaverGameItem],
        resolvedIcons: [Int: NSImage]
    ) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clear()

        let w = max(bounds.width, 1280)
        let h = max(bounds.height, 800)
        let scale = UIScale.factor(for: bounds.size)
        let tileSize = round(264 * scale)
        let gap = round(28 * scale)
        let step = tileSize + gap
        let cols = Int(ceil(w * 1.45 / step)) + 2
        let rows = Int(ceil(h * 1.45 / step)) + 2
        gridCols = cols
        gridRows = rows
        let wallW = CGFloat(cols) * step
        let wallH = CGFloat(rows) * step

        wallLayer.bounds = CGRect(x: 0, y: 0, width: wallW, height: wallH)
        wallLayer.position = CGPoint(x: w * 0.5, y: h * 0.5)

        let cornerRadius = tileSize * 0.225
        let shadowPath = CGPath(
            roundedRect: CGRect(x: 0, y: 0, width: tileSize, height: tileSize),
            cornerWidth: cornerRadius,
            cornerHeight: cornerRadius,
            transform: nil
        )

        var deck: [Int] = []
        var assignedIndices: [Int] = []
        assignedIndices.reserveCapacity(rows * cols)
        func nextRandomIndex(row: Int, col: Int) -> Int {
            guard !items.isEmpty else { return -1 }
            if items.count == 1 {
                return 0
            }
            if deck.isEmpty {
                deck = Array(0 ..< items.count).shuffled()
            }
            let left = col > 0 ? assignedIndices[row * cols + (col - 1)] : -1
            let above = row > 0 ? assignedIndices[(row - 1) * cols + col] : -1
            if let safePos = deck.firstIndex(where: { $0 != left && $0 != above }) {
                return deck.remove(at: safePos)
            }
            return deck.removeFirst()
        }

        for row in 0 ..< rows {
            for col in 0 ..< cols {
                let container = CALayer()
                container.bounds = CGRect(x: 0, y: 0, width: tileSize, height: tileSize)
                container.position = CGPoint(
                    x: CGFloat(col) * step + tileSize * 0.5,
                    y: CGFloat(row) * step + tileSize * 0.5
                )
                container.cornerRadius = cornerRadius
                container.cornerCurve = .continuous
                container.shadowOffset = .zero
                container.shadowRadius = round(18 * scale)
                container.shadowOpacity = 0
                container.shadowPath = shadowPath

                let iconLayer = CALayer()
                iconLayer.frame = container.bounds
                iconLayer.cornerRadius = cornerRadius
                iconLayer.cornerCurve = .continuous
                iconLayer.masksToBounds = true
                iconLayer.contentsGravity = .resizeAspectFill
                iconLayer.backgroundColor = Theme.surface.cgColor

                let itemIndex = nextRandomIndex(row: row, col: col)
                assignedIndices.append(itemIndex)
                if itemIndex >= 0, let icon = resolvedIcons[itemIndex] {
                    iconLayer.contents = icon
                } else if items.isEmpty {
                    iconLayer.contents = NSApplication.shared.applicationIconImage
                }

                let tintLayer = CALayer()
                tintLayer.frame = iconLayer.bounds
                tintLayer.backgroundColor = Theme.background.cgColor
                tintLayer.opacity = Self.restingTintOpacity
                iconLayer.addSublayer(tintLayer)

                let borderLayer = CALayer()
                borderLayer.frame = iconLayer.bounds
                borderLayer.cornerRadius = cornerRadius
                borderLayer.cornerCurve = .continuous
                borderLayer.borderWidth = max(1.5, round(2 * scale))
                borderLayer.opacity = 0
                iconLayer.addSublayer(borderLayer)

                container.addSublayer(iconLayer)
                wallLayer.addSublayer(container)

                tiles.append(
                    TileNode(
                        container: container,
                        iconLayer: iconLayer,
                        tintLayer: tintLayer,
                        borderLayer: borderLayer,
                        row: row,
                        col: col,
                        itemIndex: itemIndex,
                        pulseProgress: 0,
                        flipProgress: 0,
                        flipSwapped: false,
                        pendingItemIndex: nil
                    )
                )
            }
        }
        applyTransform(width: w, height: h)
        CATransaction.commit()
    }

    func updateIcon(index: Int, image: NSImage) {
        let fade = CATransition()
        fade.type = .fade
        fade.duration = 0.25
        for tile in tiles where tile.itemIndex == index {
            tile.iconLayer.add(fade, forKey: "iconFade")
            tile.iconLayer.contents = image
        }
    }

    func transitionSpotlight(
        to item: ScreensaverGameItem,
        palette: ScreensaverPalette,
        bounds: CGRect,
        animated: Bool,
        isCurrentGame: @escaping (_ titleID: String) -> Bool
    ) {
        guard animated else { return }
        rippleColor = palette.primary
        rippleElapsed = 0
    }

    struct StepContext {
        let dt: CFTimeInterval
        let width: CGFloat
        let height: CGFloat
        let items: [ScreensaverGameItem]
        let resolvedIcons: [Int: NSImage]
        let resolvedPrimaries: [Int: NSColor]
        let fallbackPrimary: NSColor
    }

    func step(frame: ScreensaverFrameContext) {
        step(
            StepContext(
                dt: frame.dt,
                width: frame.width,
                height: frame.height,
                items: frame.items,
                resolvedIcons: frame.resolvedIcons,
                resolvedPrimaries: frame.resolvedPrimaries,
                fallbackPrimary: frame.currentPalette.primary
            )
        )
    }

    func step(_ context: StepContext) {
        let dt = context.dt
        let width = context.width
        let height = context.height
        let items = context.items
        let resolvedIcons = context.resolvedIcons
        let resolvedPrimaries = context.resolvedPrimaries
        let fallbackPrimary = context.fallbackPrimary
        panTime += dt
        pulseElapsed += dt
        if let currentRipple = rippleElapsed {
            let nextRipple = currentRipple + dt
            rippleElapsed = nextRipple > 2.4 ? nil : nextRipple
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        applyTransform(width: width, height: height)

        if pulseElapsed >= 1.15, !tiles.isEmpty {
            pulseElapsed = 0
            let pick = Int.random(in: 0 ..< tiles.count)
            tiles[pick].pulseProgress = 1.0
            if !items.isEmpty, tiles[pick].flipProgress == 0, Int.random(in: 0 ..< 3) == 0 {
                let nextItem = nextSafeSwapIndex(forTileAt: pick, itemCount: items.count)
                tiles[pick].pendingItemIndex = nextItem
                tiles[pick].flipProgress = 0.001
                tiles[pick].flipSwapped = false
            }
        }

        let rippleActive = rippleElapsed
        let activeRippleColor = rippleColor ?? fallbackPrimary
        let maxDiag = CGFloat(max(1, gridCols + gridRows - 2))

        for idx in tiles.indices {
            var pulseGlow: CGFloat = 0
            if tiles[idx].pulseProgress > 0 {
                tiles[idx].pulseProgress = max(tiles[idx].pulseProgress - CGFloat(dt) * 0.35, 0)
                pulseGlow = sin(tiles[idx].pulseProgress * .pi)
            }

            var rippleGlow: CGFloat = 0
            if let rippleActive {
                let diagNorm = CGFloat(tiles[idx].row + tiles[idx].col) / maxDiag
                let waveCenter = CGFloat(rippleActive / 1.8)
                let dist = abs(diagNorm - waveCenter)
                if dist < 0.16 {
                    rippleGlow = cos((dist / 0.16) * (.pi * 0.5)) * 0.65
                }
            }

            var flipAngle: CGFloat = 0
            if tiles[idx].flipProgress > 0 {
                tiles[idx].flipProgress += CGFloat(dt) / Self.flipDuration
                let progress = tiles[idx].flipProgress
                if progress >= 1.0 {
                    tiles[idx].flipProgress = 0
                    tiles[idx].flipSwapped = false
                    tiles[idx].pendingItemIndex = nil
                } else {
                    if progress >= 0.5, !tiles[idx].flipSwapped {
                        tiles[idx].flipSwapped = true
                        if let nextItem = tiles[idx].pendingItemIndex {
                            tiles[idx].itemIndex = nextItem
                            tiles[idx].iconLayer.contents = resolvedIcons[nextItem]
                        }
                    }
                    // Smooth ease-in to 90 deg, swap face while edge-on, ease-out from -90 deg back to 0.
                    if progress < 0.5 {
                        let tNorm = progress * 2.0
                        flipAngle = (tNorm * tNorm) * (.pi * 0.5)
                    } else {
                        let tNorm = (progress - 0.5) * 2.0
                        let eased = 1.0 - (1.0 - tNorm) * (1.0 - tNorm)
                        flipAngle = (-1.0 + eased) * (.pi * 0.5)
                    }
                }
            }

            let combinedGlow = max(pulseGlow, rippleGlow)
            if combinedGlow > 0 || flipAngle != 0 {
                let itemIdx = tiles[idx].itemIndex
                let accent = rippleGlow > pulseGlow
                    ? activeRippleColor
                    : ((itemIdx >= 0 ? resolvedPrimaries[itemIdx] : nil) ?? fallbackPrimary)

                let scale = 1.0 + 0.09 * combinedGlow
                var transform = CATransform3DMakeScale(scale, scale, 1)
                if flipAngle != 0 {
                    transform = CATransform3DRotate(transform, flipAngle, 0, 1, 0)
                }
                tiles[idx].container.transform = transform
                tiles[idx].container.zPosition = combinedGlow * 20
                let accentCG = accent.cgColor
                if tiles[idx].lastAccentCG !== accentCG {
                    tiles[idx].lastAccentCG = accentCG
                    tiles[idx].container.shadowColor = accentCG
                    tiles[idx].borderLayer.borderColor = accentCG
                }
                tiles[idx].container.shadowOpacity = Float(0.68 * combinedGlow)
                tiles[idx].borderLayer.opacity = Float(0.90 * combinedGlow)
                tiles[idx].tintLayer.opacity = Self.restingTintOpacity * Float(1.0 - combinedGlow)
                tiles[idx].isActive = true
            } else if tiles[idx].isActive {
                tiles[idx].isActive = false
                tiles[idx].lastAccentCG = nil
                tiles[idx].container.transform = CATransform3DIdentity
                tiles[idx].container.zPosition = 0
                tiles[idx].container.shadowOpacity = 0
                tiles[idx].borderLayer.opacity = 0
                tiles[idx].tintLayer.opacity = Self.restingTintOpacity
            }
        }
        CATransaction.commit()
    }

    func clear() {
        for tile in tiles {
            tile.container.removeFromSuperlayer()
        }
        tiles.removeAll()
        swapDeck.removeAll()
        gridCols = 0
        gridRows = 0
        pulseElapsed = 0
        panTime = 0
        rippleElapsed = nil
    }

    private func nextSafeSwapIndex(forTileAt index: Int, itemCount: Int) -> Int {
        guard itemCount > 0 else { return -1 }
        if itemCount == 1 {
            return 0
        }
        if swapDeck.isEmpty {
            swapDeck = Array(0 ..< itemCount).shuffled()
        }
        let tile = tiles[index]
        var forbidden: Set<Int> = [tile.itemIndex]
        if tile.col > 0, let leftIdx = tileIndex(row: tile.row, col: tile.col - 1) {
            forbidden.insert(tiles[leftIdx].itemIndex)
        }
        if tile.col + 1 < gridCols, let rightIdx = tileIndex(row: tile.row, col: tile.col + 1) {
            forbidden.insert(tiles[rightIdx].itemIndex)
        }
        if tile.row > 0, let upIdx = tileIndex(row: tile.row - 1, col: tile.col) {
            forbidden.insert(tiles[upIdx].itemIndex)
        }
        if tile.row + 1 < gridRows, let downIdx = tileIndex(row: tile.row + 1, col: tile.col) {
            forbidden.insert(tiles[downIdx].itemIndex)
        }
        if let safePos = swapDeck.firstIndex(where: { !forbidden.contains($0) }) {
            return swapDeck.remove(at: safePos)
        }
        return swapDeck.removeFirst()
    }

    private func tileIndex(row: Int, col: Int) -> Int? {
        let idx = row * gridCols + col
        return tiles.indices.contains(idx) ? idx : nil
    }

    private func applyTransform(width: CGFloat, height: CGFloat) {
        let scale = UIScale.factor(for: CGSize(width: width, height: height))
        var transform = CATransform3DIdentity
        transform.m34 = -1.0 / (1200.0 * scale)
        let t = CGFloat(panTime)
        let panX = sin(t * 0.12) * width * 0.08
        let panY = cos(t * 0.09) * height * 0.08
        let tiltX = 0.26 + sin(t * 0.16) * 0.045
        let tiltY = -0.18 + cos(t * 0.13) * 0.04
        transform = CATransform3DTranslate(transform, panX, panY, -320 * scale)
        transform = CATransform3DRotate(transform, tiltX, 1, 0, 0)
        transform = CATransform3DRotate(transform, tiltY, 0, 1, 0)
        wallLayer.transform = transform
    }
}
