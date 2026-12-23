import AppKit

@MainActor
protocol HoverResettable: AnyObject {
    func clearHoverState()
    var wantsPointingHandCursor: Bool { get }
}

extension HoverResettable {
    var wantsPointingHandCursor: Bool {
        true
    }
}

@MainActor
enum CursorActivity {
    private(set) static var isHidden = false
    private static var isSystemCursorHidden = false
    private static var accumulatedMovement: CGFloat = 0
    private static var hiddenAt: Date = .distantPast

    /// Deliberate pointer distance (in points) required to reveal the cursor after suppression.
    private static let revealDistanceThreshold: CGFloat = 28
    /// Brief window after hiding during which macOS may emit synthetic activation/focus `mouseMoved` events.
    private static let syntheticGracePeriod: TimeInterval = 0.20

    static func hideUntilMouseMoves() {
        isHidden = true
        accumulatedMovement = 0
        hiddenAt = Date()
        clearAllHoverStates()
        if !isSystemCursorHidden {
            NSCursor.hide()
            isSystemCursorHidden = true
        }
    }

    static func handleMouseEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown, .rightMouseDown:
            markMouseActive()
        case .mouseMoved:
            guard isHidden, Date().timeIntervalSince(hiddenAt) >= syntheticGracePeriod else { return }
            accumulatedMovement += hypot(event.deltaX, event.deltaY)
            if accumulatedMovement >= revealDistanceThreshold {
                markMouseActive()
            }
        default:
            break
        }
    }

    static func clearAllHoverStates() {
        for window in NSApp.windows {
            window.contentView?.clearHoverStatesRecursively()
        }
        if !isHidden {
            refreshCursorUnderMouse()
        }
    }

    static func canHover(_ view: NSView, with event: NSEvent) -> Bool {
        guard !isHidden, let contentView = view.window?.contentView else { return false }
        let pt = contentView.convert(event.locationInWindow, from: nil)
        guard let hit = contentView.hitTest(pt) else { return false }
        return hit.isDescendant(of: view)
    }

    static func markMouseActive() {
        accumulatedMovement = 0
        isHidden = false
        if isSystemCursorHidden {
            NSCursor.unhide()
            isSystemCursorHidden = false
        }
        refreshCursorUnderMouse()
    }

    /// Re-evaluates the cursor shape for whatever view currently sits beneath the pointer.
    static func refreshCursorUnderMouse() {
        guard !isHidden else { return }
        guard let window = NSApp.keyWindow ?? NSApp.windows.first(where: { $0.isVisible }),
              let contentView = window.contentView
        else {
            NSCursor.arrow.set()
            return
        }
        let windowPoint = window.mouseLocationOutsideOfEventStream
        let pt = contentView.convert(windowPoint, from: nil)
        guard contentView.bounds.contains(pt),
              let hit = contentView.hitTest(pt)
        else {
            NSCursor.arrow.set()
            return
        }
        if hit.hasPointingHandCursorTarget(stoppingAt: contentView) {
            NSCursor.pointingHand.set()
        } else {
            NSCursor.arrow.set()
        }
    }
}

private extension NSView {
    func clearHoverStatesRecursively() {
        if let resettable = self as? HoverResettable {
            resettable.clearHoverState()
        }
        for subview in subviews {
            subview.clearHoverStatesRecursively()
        }
    }

    func hasPointingHandCursorTarget(stoppingAt root: NSView) -> Bool {
        var current: NSView? = self
        while let view = current {
            if let target = view as? HoverResettable {
                return target.wantsPointingHandCursor
            }
            if view === root {
                break
            }
            current = view.superview
        }
        return false
    }
}
