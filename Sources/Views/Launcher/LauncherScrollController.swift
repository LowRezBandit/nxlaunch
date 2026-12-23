import AppKit
import QuartzCore

final class LauncherScrollController: NSObject {
    let scrollView = LauncherScrollView()
    let gridContainer = FlippedView()
    let scrollTrack = NSView()
    private let scrollThumb = NSView()
    private let scrollFadeMask = CAGradientLayer()

    private var scrollFadeTask: Task<Void, Never>?
    private var scrollDisplayLink: CADisplayLink?
    private var targetScrollOrigin: NSPoint = .zero
    private var scrollMaxExtent: CGFloat = 0
    private var scrollSelectedCardEdge: CGFloat = 0
    private var isShelfMode = false
    private var gridPadY: CGFloat = 0
    private var shelfScrollAccumulator: CGFloat = 0

    override init() {
        super.init()
        setup()
    }

    deinit {
        scrollDisplayLink?.invalidate()
        scrollDisplayLink = nil
        scrollFadeTask?.cancel()
        scrollFadeTask = nil
    }

    private func setup() {
        scrollView.wantsLayer = true
        scrollView.contentView.wantsLayer = true
        scrollView.drawsBackground = false
        scrollView.hasHorizontalScroller = false
        scrollView.hasVerticalScroller = false
        scrollView.borderType = .noBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        gridContainer.wantsLayer = true
        scrollView.documentView = gridContainer

        scrollTrack.wantsLayer = true
        scrollTrack.layer?.backgroundColor = nil
        scrollTrack.translatesAutoresizingMaskIntoConstraints = false
        scrollTrack.alphaValue = 0
        scrollTrack.isHidden = true

        scrollThumb.wantsLayer = true
        scrollThumb.layer?.backgroundColor = Theme.nxWhite.withAlphaComponent(0.55).cgColor
        scrollThumb.layer?.cornerRadius = 1.5
        scrollTrack.addSubview(scrollThumb)
    }

    func updateTrackVisibility(isPaginated: Bool, isShelf: Bool, totalHeight: CGFloat, viewHeight: CGFloat) {
        scrollTrack.isHidden = isPaginated || isShelf || totalHeight <= viewHeight + 1
    }

    func hideTrack() {
        scrollFadeTask?.cancel()
        scrollFadeTask = nil
        scrollTrack.alphaValue = 0
        scrollTrack.isHidden = true
    }

    func setTrackVisible(_ visible: Bool) {
        scrollTrack.isHidden = !visible
        if !visible {
            scrollFadeTask?.cancel()
            scrollFadeTask = nil
            scrollTrack.alphaValue = 0
        }
    }

    func stopAnimation() {
        stopScrollDisplayLink()
    }

    struct ScrollRequest {
        let targetOrigin: NSPoint
        let maxExtent: CGFloat
        let selectedCardEdge: CGFloat
        let isShelf: Bool
        let gridPadY: CGFloat
        let animated: Bool
        let flashIndicator: Bool
    }

    func scrollTo(_ request: ScrollRequest) {
        isShelfMode = request.isShelf
        gridPadY = request.gridPadY
        targetScrollOrigin = request.targetOrigin
        scrollMaxExtent = request.maxExtent
        scrollSelectedCardEdge = request.selectedCardEdge

        if request.animated {
            if request.isShelf {
                animateShelfScroll(to: request.targetOrigin)
            } else {
                removeShelfScrollAnimation()
                startScrollDisplayLink()
            }
        } else {
            stopScrollDisplayLink()
            removeShelfScrollAnimation()
            scrollView.contentView.setBoundsOrigin(request.targetOrigin)
            if request.isShelf {
                scrollView.layer?.mask = nil
            } else {
                updateScrollThumb(for: request.targetOrigin.y, maxScrollY: request.maxExtent)
                updateScrollMask(
                    targetY: request.targetOrigin.y,
                    maxScrollY: request.maxExtent,
                    selectedCardMinY: request.selectedCardEdge
                )
            }
        }

        if request.flashIndicator, !request.isShelf, request.maxExtent > 1 {
            flashScrollIndicator()
        }
    }

    struct SelectionScrollContext {
        let selectedIndex: Int
        let cardFrames: [NSRect]
        let gridLayout: GridLayout
        let heroSidePad: CGFloat
        let heroItemGap: CGFloat
        let isPaginated: Bool
        let animated: Bool
    }

    /// Converts a scroll-wheel or trackpad gesture in Hero shelf mode into a discrete `-1`/`0`/`+1` selection step.
    func shelfScrollStep(for event: NSEvent) -> Int {
        if event.phase == .began || event.phase == .mayBegin {
            shelfScrollAccumulator = 0
        }
        if event.phase == .ended || event.phase == .cancelled {
            shelfScrollAccumulator = 0
            return 0
        }
        let rawDelta = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)
            ? event.scrollingDeltaX : event.scrollingDeltaY
        guard rawDelta != 0 else { return 0 }

        if !event.hasPreciseScrollingDeltas {
            shelfScrollAccumulator = 0
            return rawDelta < 0 ? 1 : -1
        }
        guard event.momentumPhase.isEmpty else { return 0 }

        shelfScrollAccumulator += rawDelta
        let threshold: CGFloat = 30
        if shelfScrollAccumulator <= -threshold {
            shelfScrollAccumulator += threshold
            return 1
        }
        if shelfScrollAccumulator >= threshold {
            shelfScrollAccumulator -= threshold
            return -1
        }
        return 0
    }

    func handleScrollWheel(
        _ event: NSEvent,
        isShelf: Bool,
        selectedMinY: CGFloat,
        totalPages: Int
    ) {
        stopAnimation()
        let multiplier: CGFloat = event.hasPreciseScrollingDeltas ? 1.0 : 28.0
        let curOrigin = scrollView.contentView.bounds.origin
        if isShelf {
            let rawDelta = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)
                ? event.scrollingDeltaX : event.scrollingDeltaY
            let maxScrollX = max(0, gridContainer.frame.width - scrollView.bounds.width)
            guard maxScrollX > 0 else { return }
            let nextX = min(maxScrollX, max(0, curOrigin.x - rawDelta * multiplier))
            scrollTo(
                ScrollRequest(
                    targetOrigin: NSPoint(x: nextX, y: 0), maxExtent: maxScrollX, selectedCardEdge: 0,
                    isShelf: true, gridPadY: LauncherGridLayout.gridPadY, animated: false, flashIndicator: false
                )
            )
        } else {
            let maxScrollY = max(0, gridContainer.frame.height - scrollView.bounds.height)
            guard maxScrollY > 0 else { return }
            let nextY = min(maxScrollY, max(0, curOrigin.y - event.scrollingDeltaY * multiplier))
            scrollTo(
                ScrollRequest(
                    targetOrigin: NSPoint(x: 0, y: nextY), maxExtent: maxScrollY, selectedCardEdge: selectedMinY,
                    isShelf: false, gridPadY: LauncherGridLayout.gridPadY, animated: false, flashIndicator: totalPages > 8
                )
            )
        }
    }

    func scrollToSelection(_ context: SelectionScrollContext) {
        guard context.cardFrames.indices.contains(context.selectedIndex) else { return }
        let cardFrame = context.cardFrames[context.selectedIndex]
        let curOrigin = scrollView.contentView.bounds.origin

        if context.gridLayout.isShelf {
            let maxScrollX = max(0, gridContainer.frame.width - scrollView.bounds.width)
            let targetX = LauncherGridLayout.shelfTargetOriginX(
                LauncherGridLayout.ShelfScrollContext(
                    selectedIndex: context.selectedIndex,
                    cardFrames: context.cardFrames,
                    viewWidth: scrollView.bounds.width,
                    maxScrollX: maxScrollX,
                    currentX: curOrigin.x,
                    gridLayout: context.gridLayout,
                    heroSidePad: context.heroSidePad,
                    heroItemGap: context.heroItemGap
                )
            )
            hideTrack()
            let shouldAnimate = context.animated && (abs(targetX - curOrigin.x) > 0.5 || abs(curOrigin.y) > 0.5)
            scrollTo(
                ScrollRequest(
                    targetOrigin: NSPoint(x: targetX, y: 0), maxExtent: maxScrollX, selectedCardEdge: cardFrame.minX,
                    isShelf: true, gridPadY: LauncherGridLayout.gridPadY, animated: shouldAnimate, flashIndicator: false
                )
            )
            return
        }

        let viewH = scrollView.bounds.height
        let maxScrollY = max(0, gridContainer.frame.height - viewH)
        let padY = LauncherGridLayout.gridPadY
        let targetY = LauncherGridLayout.gridTargetOriginY(
            cardFrame: cardFrame,
            viewHeight: viewH,
            maxScrollY: maxScrollY,
            currentY: curOrigin.y,
            isPaginated: context.isPaginated
        )
        let pageSize = max(1, context.gridLayout.columns * context.gridLayout.visibleRows)
        let totalPages = Int(ceil(Double(context.cardFrames.count) / Double(pageSize)))
        let showScrollTrack = maxScrollY > 1 && totalPages > 8
        setTrackVisible(showScrollTrack)
        let shouldAnimate = context.animated && (abs(targetY - curOrigin.y) > 0.5 || abs(curOrigin.x) > 0.5)
        scrollTo(
            ScrollRequest(
                targetOrigin: NSPoint(x: 0, y: targetY), maxExtent: maxScrollY, selectedCardEdge: cardFrame.minY,
                isShelf: false, gridPadY: padY, animated: shouldAnimate, flashIndicator: shouldAnimate && showScrollTrack
            )
        )
    }

    func updateThumbAndMask(
        targetY: CGFloat,
        maxScrollY: CGFloat,
        selectedCardMinY: CGFloat,
        gridPadY: CGFloat
    ) {
        self.gridPadY = gridPadY
        updateScrollThumb(for: targetY, maxScrollY: maxScrollY)
        updateScrollMask(targetY: targetY, maxScrollY: maxScrollY, selectedCardMinY: selectedCardMinY)
    }

    func clearMask() {
        scrollView.layer?.mask = nil
    }

    private func updateScrollThumb(for offsetY: CGFloat, maxScrollY: CGFloat) {
        let viewH = scrollView.bounds.height
        let totalH = gridContainer.frame.height
        let trackH = scrollTrack.bounds.height
        let thumbH = max(28, trackH * (viewH / max(1, totalH)))
        let progress = maxScrollY > 0 ? (offsetY / maxScrollY) : 0
        let thumbY = (trackH - thumbH) * (1 - progress)
        scrollThumb.frame = NSRect(x: 0, y: thumbY, width: scrollTrack.bounds.width, height: thumbH)
    }

    private func animateShelfScroll(to targetOrigin: NSPoint) {
        stopScrollDisplayLink()
        scrollView.layer?.mask = nil
        let clipView = scrollView.contentView
        guard let clipLayer = clipView.layer else {
            clipView.setBoundsOrigin(targetOrigin)
            return
        }
        let fromBounds = clipLayer.presentation()?.bounds ?? clipLayer.bounds
        let targetBounds = NSRect(origin: targetOrigin, size: clipLayer.bounds.size)
        if abs(targetBounds.origin.x - fromBounds.origin.x) < 0.5,
           abs(targetBounds.origin.y - fromBounds.origin.y) < 0.5
        {
            removeShelfScrollAnimation()
            clipView.setBoundsOrigin(targetOrigin)
            return
        }

        clipLayer.removeAnimation(forKey: "nxShelfScrollBounds")
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clipView.setBoundsOrigin(targetOrigin)
        CATransaction.commit()

        let anim = CABasicAnimation(keyPath: "bounds.origin")
        anim.fromValue = NSValue(point: fromBounds.origin)
        anim.toValue = NSValue(point: targetOrigin)
        anim.duration = 0.28
        anim.timingFunction = CAMediaTimingFunction(controlPoints: 0.25, 0.90, 0.35, 1.0)
        anim.fillMode = .backwards
        clipLayer.add(anim, forKey: "nxShelfScrollBounds")
    }

    private func removeShelfScrollAnimation() {
        scrollView.contentView.layer?.removeAnimation(forKey: "nxShelfScrollBounds")
    }

    private func startScrollDisplayLink() {
        guard scrollDisplayLink == nil else { return }
        let link = scrollView.displayLink(target: self, selector: #selector(stepScroll(_:)))
        link.add(to: .main, forMode: .common)
        scrollDisplayLink = link
    }

    private func stopScrollDisplayLink() {
        scrollDisplayLink?.invalidate()
        scrollDisplayLink = nil
        removeShelfScrollAnimation()
    }

    @objc private func stepScroll(_ link: CADisplayLink) {
        let cur = scrollView.contentView.bounds.origin
        let dx = targetScrollOrigin.x - cur.x
        let dy = targetScrollOrigin.y - cur.y
        if abs(dx) < 0.5, abs(dy) < 0.5 {
            scrollView.contentView.setBoundsOrigin(targetScrollOrigin)
            if isShelfMode {
                scrollView.layer?.mask = nil
            } else {
                updateScrollThumb(for: targetScrollOrigin.y, maxScrollY: scrollMaxExtent)
                updateScrollMask(
                    targetY: targetScrollOrigin.y,
                    maxScrollY: scrollMaxExtent,
                    selectedCardMinY: scrollSelectedCardEdge
                )
            }
            stopScrollDisplayLink()
            return
        }

        let dt = min(1.0 / 30.0, max(1.0 / 240.0, link.targetTimestamp - link.timestamp))
        let alpha = CGFloat(1.0 - exp(-24.0 * dt))
        let nextOrigin = NSPoint(x: cur.x + dx * alpha, y: cur.y + dy * alpha)
        scrollView.contentView.setBoundsOrigin(nextOrigin)

        if isShelfMode {
            scrollView.layer?.mask = nil
        } else {
            updateScrollThumb(for: nextOrigin.y, maxScrollY: scrollMaxExtent)
            updateScrollMask(
                targetY: nextOrigin.y,
                maxScrollY: scrollMaxExtent,
                selectedCardMinY: scrollSelectedCardEdge
            )
        }
    }

    private func flashScrollIndicator() {
        scrollFadeTask?.cancel()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.12
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            scrollTrack.animator().alphaValue = 1.0
        }
        scrollFadeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard let self, !Task.isCancelled else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.35
                ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                self.scrollTrack.animator().alphaValue = 0.0
            }, completionHandler: nil)
        }
    }

    private func updateScrollMask(targetY: CGFloat, maxScrollY: CGFloat, selectedCardMinY: CGFloat) {
        let bounds = scrollView.bounds
        guard maxScrollY > 1, bounds.height > 0 else {
            scrollView.layer?.mask = nil
            return
        }
        let topVisibleRowSelected = (selectedCardMinY - targetY) <= gridPadY + 4
        let hasMoreAbove = targetY > 2
        let hasMoreBelow = targetY < maxScrollY - 2
        guard hasMoreAbove || hasMoreBelow else {
            scrollView.layer?.mask = nil
            return
        }

        let scale = UIScale.factor(for: bounds.size)
        let topFadePt: CGFloat = topVisibleRowSelected ? (gridPadY - 2) : (48.0 * scale)
        let topFrac = min(0.10, topFadePt / bounds.height)
        let bottomFrac = min(0.09, (36.0 * scale) / bounds.height)
        let topMidFrac = topFrac * 0.45
        let topMidColor =
            (hasMoreAbove ? NSColor(white: 1.0, alpha: 0.7) : NSColor.white).cgColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        scrollFadeMask.frame = bounds
        scrollFadeMask.startPoint = CGPoint(x: 0.5, y: 0.0)
        scrollFadeMask.endPoint = CGPoint(x: 0.5, y: 1.0)
        scrollFadeMask.colors = [
            (hasMoreAbove ? NSColor.clear : NSColor.white).cgColor,
            topMidColor,
            NSColor.white.cgColor,
            NSColor.white.cgColor,
            (hasMoreBelow ? NSColor.clear : NSColor.white).cgColor,
        ]
        scrollFadeMask.locations = [
            0,
            NSNumber(value: topMidFrac),
            NSNumber(value: topFrac),
            NSNumber(value: 1 - bottomFrac),
            1,
        ]
        if scrollView.layer?.mask !== scrollFadeMask {
            scrollView.layer?.mask = scrollFadeMask
        }
        CATransaction.commit()
    }
}
