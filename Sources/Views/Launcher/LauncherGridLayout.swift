import AppKit
import QuartzCore

struct LauncherGridMetrics {
    let containerSize: NSSize
    let cardFrames: [NSRect]
    let heroSidePad: CGFloat
    let heroItemGap: CGFloat
    let heroDetailsLeadingX: CGFloat?
    let heroDetailsRestingTop: CGFloat?
    let allGamesTitleLeadingX: CGFloat?
    let allGamesTitleCenterY: CGFloat?
}

enum LauncherGridLayout {
    static let peekHeight: CGFloat = 28
    static let gridPadX: CGFloat = 40
    static let gridPadY: CGFloat = 40
    static let shelfPadX: CGFloat = gridPadX + 20
    static let heroPadX: CGFloat = 48

    static func computeMetrics(
        area: NSSize,
        cardCount: Int,
        gridLayout: GridLayout,
        isPaginated: Bool,
        scale: CGFloat = 1.0
    ) -> LauncherGridMetrics {
        let hGap = round(20 * scale)
        let vGap = round(12 * scale)
        let scaledGridPadX = round(gridPadX * scale)
        let scaledGridPadY = round(gridPadY * scale)
        let scaledHeroPadX = round(heroPadX * scale)
        let columns = gridLayout.columns
        let visibleRows = gridLayout.visibleRows

        if gridLayout.isShelf {
            let visibleCount: CGFloat = 6
            let availW = max(480 * scale, area.width - scaledHeroPadX * 2)
            let cellW = floor(availW / (visibleCount + (visibleCount - 1) * 0.32))
            let itemGap = max(round(56 * scale), floor((availW - visibleCount * cellW) / (visibleCount - 1)))
            let usedW = visibleCount * cellW + (visibleCount - 1) * itemGap
            let heroSidePad = max(scaledHeroPadX, floor((area.width - usedW) / 2))
            let heroItemGap = itemGap
            let cellH = min(floor(area.height * 0.34), floor(cellW * 1.18))
            let y = max(round(48 * scale), floor(area.height * 0.30 - cellH * 0.5))
            let leadingOffset = heroSidePad + cellW + itemGap
            let trailingPad = max(heroSidePad, area.width - leadingOffset - cellW)

            // Align HeroDetailsView left edge & top directly below the 1.50x zoomed game icon
            let baseSize = max(48 * scale, min(cellW / 1.12, cellH / 1.12))
            let fontSize = min(round(24 * scale), max(round(15 * scale), round(baseSize * 0.115)))
            let titleH = ceil(fontSize * 1.35)
            let minGap = max(round(12 * scale), round(baseSize * 0.065))
            let iconSize = max(48 * scale, floor(min(cellW / 1.12, (cellH - titleH - minGap) / 1.12)))
            let scaleExpand = ceil(iconSize * (1.12 - 1) / 2)
            let boxX = floor((cellW - iconSize) / 2)
            let boxY = titleH + minGap + scaleExpand
            let heroLeadingX = max(heroSidePad, floor(leadingOffset + boxX - iconSize * 0.25)) + round(20 * scale)
            let zoomedIconBottomY = y + cellH - boxY + ceil(iconSize * 0.25)
            let heroTopY = zoomedIconBottomY + round(30 * scale)
            let allGamesLeadingX = floor(leadingOffset + boxX + iconSize + ceil(iconSize * 0.25)) + round(36 * scale)
            let allGamesCenterY = floor(y + cellH - boxY - iconSize * 0.5)

            let totalWidth =
                leadingOffset + CGFloat(cardCount) * cellW + CGFloat(max(0, cardCount - 1)) * itemGap + trailingPad
            let frames = (0 ..< cardCount).map { i in
                NSRect(x: leadingOffset + CGFloat(i) * (cellW + itemGap), y: y, width: cellW, height: cellH)
            }
            return LauncherGridMetrics(
                containerSize: NSSize(width: max(area.width, totalWidth), height: area.height),
                cardFrames: frames,
                heroSidePad: heroSidePad,
                heroItemGap: heroItemGap,
                heroDetailsLeadingX: heroLeadingX,
                heroDetailsRestingTop: heroTopY,
                allGamesTitleLeadingX: allGamesLeadingX,
                allGamesTitleCenterY: allGamesCenterY
            )
        }

        let peekH: CGFloat = isPaginated ? round(peekHeight * scale) : 0
        let availW = area.width - scaledGridPadX * 2 - hGap * CGFloat(columns - 1)
        let availH = area.height - scaledGridPadY * 2 - vGap * CGFloat(visibleRows - 1) - peekH
        let cellW = floor(availW / CGFloat(columns))
        let cellH = floor(availH / CGFloat(visibleRows))

        let totalRows = Int(ceil(Double(cardCount) / Double(columns)))
        let bottomPeekPad: CGFloat = totalRows > visibleRows ? peekH : 0
        let totalHeight =
            scaledGridPadY * 2 + CGFloat(totalRows) * cellH + CGFloat(max(0, totalRows - 1)) * vGap + bottomPeekPad
        let frames = (0 ..< cardCount).map { i in
            let row = i / columns
            let col = i % columns
            return NSRect(
                x: scaledGridPadX + CGFloat(col) * (cellW + hGap),
                y: scaledGridPadY + CGFloat(row) * (cellH + vGap),
                width: cellW,
                height: cellH
            )
        }
        return LauncherGridMetrics(
            containerSize: NSSize(width: area.width, height: max(area.height, totalHeight)),
            cardFrames: frames,
            heroSidePad: scaledHeroPadX,
            heroItemGap: round(76 * scale),
            heroDetailsLeadingX: nil,
            heroDetailsRestingTop: nil,
            allGamesTitleLeadingX: nil,
            allGamesTitleCenterY: nil
        )
    }

    @MainActor
    static func animateGridEntrance(cards: [GameCardView]) {
        let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
        let now = CACurrentMediaTime()
        for (i, card) in cards.enumerated() {
            let delay = min(Double(i) * 0.015, 0.24)
            guard let layer = card.layer else { continue }
            let opacityAnim = CABasicAnimation(keyPath: "opacity")
            opacityAnim.fromValue = Float(0)
            opacityAnim.toValue = Float(1)
            opacityAnim.duration = 0.22
            opacityAnim.beginTime = now + delay
            opacityAnim.timingFunction = timing
            opacityAnim.fillMode = .backwards

            let targetTransform = layer.transform
            let posAnim = CABasicAnimation(keyPath: "transform")
            posAnim.fromValue = NSValue(
                caTransform3D: CATransform3DConcat(targetTransform, CATransform3DMakeTranslation(0, -14, 0))
            )
            posAnim.toValue = NSValue(caTransform3D: targetTransform)
            posAnim.duration = 0.24
            posAnim.beginTime = now + delay
            posAnim.timingFunction = timing
            posAnim.fillMode = .backwards

            layer.add(opacityAnim, forKey: "entranceOpacity")
            layer.add(posAnim, forKey: "entranceTransform")
        }
    }

    @MainActor
    static func animateSortTransition(container: NSView) {
        guard let layer = container.layer else { return }
        let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)

        let opacityAnim = CABasicAnimation(keyPath: "opacity")
        opacityAnim.fromValue = Float(0.0)
        opacityAnim.toValue = Float(1.0)
        opacityAnim.duration = 0.28
        opacityAnim.timingFunction = timing

        let posAnim = CABasicAnimation(keyPath: "transform")
        posAnim.fromValue = NSValue(caTransform3D: CATransform3DMakeTranslation(0, -8, 0))
        posAnim.toValue = NSValue(caTransform3D: CATransform3DIdentity)
        posAnim.duration = 0.28
        posAnim.timingFunction = timing

        layer.add(opacityAnim, forKey: "sortOpacity")
        layer.add(posAnim, forKey: "sortTransform")
    }

    struct ShelfScrollContext {
        let selectedIndex: Int
        let cardFrames: [NSRect]
        let viewWidth: CGFloat
        let maxScrollX: CGFloat
        let currentX: CGFloat
        let gridLayout: GridLayout
        let heroSidePad: CGFloat
        let heroItemGap: CGFloat
    }

    static func nextIndex(
        for direction: NavDirection,
        selectedIndex: Int,
        count: Int,
        gridLayout: GridLayout
    ) -> Int {
        guard count > 0 else { return selectedIndex }
        if gridLayout.isShelf {
            switch direction {
            case .left where selectedIndex > 0: return selectedIndex - 1
            case .right where selectedIndex + 1 < count: return selectedIndex + 1
            default: return selectedIndex
            }
        }
        let columns = gridLayout.columns
        switch direction {
        case .left where selectedIndex % columns > 0:
            return selectedIndex - 1
        case .right where (selectedIndex % columns) < columns - 1 && selectedIndex + 1 < count:
            return selectedIndex + 1
        case .up where selectedIndex - columns >= 0:
            return selectedIndex - columns
        case .down:
            let lastRow = (count - 1) / columns
            if selectedIndex / columns < lastRow {
                return min(selectedIndex + columns, count - 1)
            }
            return selectedIndex
        default:
            return selectedIndex
        }
    }

    static func shelfTargetOriginX(_ context: ShelfScrollContext) -> CGFloat {
        guard context.maxScrollX > 1, context.cardFrames.indices.contains(context.selectedIndex) else {
            return 0
        }
        let cardFrame = context.cardFrames[context.selectedIndex]
        let targetX = cardFrame.minX - (context.heroSidePad + cardFrame.width + context.heroItemGap)
        return min(context.maxScrollX, max(0, targetX))
    }

    static func gridTargetOriginY(
        cardFrame: NSRect,
        viewHeight: CGFloat,
        maxScrollY: CGFloat,
        currentY: CGFloat,
        isPaginated: Bool,
        scale: CGFloat = 1.0
    ) -> CGFloat {
        let scaledGridPadY = round(gridPadY * scale)
        let bottomPeek: CGFloat = isPaginated ? round(peekHeight * scale) : 0
        var targetY = currentY
        if cardFrame.minY - scaledGridPadY < targetY {
            targetY = max(0, cardFrame.minY - scaledGridPadY)
        } else if cardFrame.maxY + scaledGridPadY > targetY + viewHeight - bottomPeek {
            targetY = min(maxScrollY, cardFrame.maxY + scaledGridPadY - (viewHeight - bottomPeek))
        }
        return min(maxScrollY, max(0, targetY))
    }
}
