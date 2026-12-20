import AppKit
import QuartzCore

/// Perspective-tilted wall of pulsing game icon tiles.
final class MosaicWallRenderer: ScreensaverRenderer {
    private struct TileNode {
        let container: CALayer
        let iconLayer: CALayer
        let tintLayer: CALayer
        var itemIndex: Int
        var pulseProgress: CGFloat
    }

    let rootLayer = CALayer()
    var showsSpotlightStage: Bool {
        false
    }

    private let perspectiveLayer = CALayer()
    private let wallLayer = CALayer()
    private let scrimLayer = CAGradientLayer()
    private var tiles: [TileNode] = []
    private var pulseElapsed: CFTimeInterval = 0
    private var panTime: CFTimeInterval = 0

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
        rootLayer.frame = bounds
        perspectiveLayer.frame = bounds
        scrimLayer.frame = bounds
    }

    func build(in context: ScreensaverRenderContext) {
        layout(in: context.bounds)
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
        let tileSize: CGFloat = 264
        let gap: CGFloat = 28
        let step = tileSize + gap
        let cols = Int(ceil(w * 1.45 / step)) + 2
        let rows = Int(ceil(h * 1.45 / step)) + 2
        let wallW = CGFloat(cols) * step
        let wallH = CGFloat(rows) * step

        wallLayer.bounds = CGRect(x: 0, y: 0, width: wallW, height: wallH)
        wallLayer.position = CGPoint(x: w * 0.5, y: h * 0.5)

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
                container.cornerRadius = tileSize * 0.225
                container.cornerCurve = .continuous
                container.shadowOffset = .zero
                container.shadowRadius = 18
                container.shadowOpacity = 0

                let iconLayer = CALayer()
                iconLayer.frame = container.bounds
                iconLayer.cornerRadius = tileSize * 0.225
                iconLayer.cornerCurve = .continuous
                iconLayer.masksToBounds = true
                iconLayer.contentsGravity = .resizeAspectFill
                iconLayer.backgroundColor = Theme.surface.cgColor
                iconLayer.borderWidth = 2
                iconLayer.borderColor = NSColor.clear.cgColor

                let itemIndex = nextRandomIndex(row: row, col: col)
                assignedIndices.append(itemIndex)
                if itemIndex >= 0, let icon = resolvedIcons[itemIndex] {
                    iconLayer.contents = icon
                } else if items.isEmpty {
                    iconLayer.contents = NSApplication.shared.applicationIconImage
                }

                let tintLayer = CALayer()
                tintLayer.frame = iconLayer.bounds
                tintLayer.backgroundColor = Theme.background.withAlphaComponent(0.38).cgColor
                iconLayer.addSublayer(tintLayer)

                container.addSublayer(iconLayer)
                wallLayer.addSublayer(container)

                tiles.append(
                    TileNode(
                        container: container,
                        iconLayer: iconLayer,
                        tintLayer: tintLayer,
                        itemIndex: itemIndex,
                        pulseProgress: 0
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

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        applyTransform(width: width, height: height)

        if pulseElapsed >= 1.15, !tiles.isEmpty {
            pulseElapsed = 0
            let pick = Int.random(in: 0 ..< tiles.count)
            tiles[pick].pulseProgress = 1.0
            if !items.isEmpty, Int.random(in: 0 ..< 3) == 0 {
                let nextItem = Int.random(in: 0 ..< items.count)
                tiles[pick].itemIndex = nextItem
                tiles[pick].iconLayer.contents = resolvedIcons[nextItem]
                let flip = CABasicAnimation(keyPath: "transform.rotation.y")
                flip.fromValue = 0.0
                flip.toValue = CGFloat.pi * 2
                flip.duration = 0.85
                flip.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                tiles[pick].container.add(flip, forKey: "tileFlip")
            }
        }

        for idx in tiles.indices where tiles[idx].pulseProgress > 0 {
            tiles[idx].pulseProgress = max(tiles[idx].pulseProgress - CGFloat(dt) * 0.35, 0)
            let progress = tiles[idx].pulseProgress
            let glow = sin(progress * .pi)
            let itemIdx = tiles[idx].itemIndex
            let primary = (itemIdx >= 0 ? resolvedPrimaries[itemIdx] : nil) ?? fallbackPrimary

            let scale = 1.0 + 0.09 * glow
            tiles[idx].container.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
            tiles[idx].container.zPosition = glow * 20
            tiles[idx].container.shadowColor = primary.cgColor
            tiles[idx].container.shadowOpacity = Float(0.75 * glow)
            tiles[idx].iconLayer.borderColor = primary.withAlphaComponent(0.95 * glow).cgColor
            let tintAlpha = 0.38 * (1.0 - glow)
            tiles[idx].tintLayer.backgroundColor =
                Theme.background.withAlphaComponent(tintAlpha).cgColor
        }
        CATransaction.commit()
    }

    func clear() {
        for tile in tiles {
            tile.container.removeFromSuperlayer()
        }
        tiles.removeAll()
        pulseElapsed = 0
        panTime = 0
    }

    private func applyTransform(width: CGFloat, height: CGFloat) {
        var transform = CATransform3DIdentity
        transform.m34 = -1.0 / 1200.0
        let panX = sin(CGFloat(panTime) * 0.12) * width * 0.08
        let panY = cos(CGFloat(panTime) * 0.09) * height * 0.08
        transform = CATransform3DTranslate(transform, panX, panY, -320)
        transform = CATransform3DRotate(transform, 0.26, 1, 0, 0)
        transform = CATransform3DRotate(transform, -0.18, 0, 1, 0)
        wallLayer.transform = transform
    }
}
