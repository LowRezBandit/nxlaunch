import AppKit
import QuartzCore

/// Coordinates GPU-backed expand, swap, and collapse animations for `ProfileAvatarBadgeView`.
@MainActor
final class ProfilePillAnimator {
    struct IdleAppearance {
        let backgroundColor: CGColor
        let borderColor: CGColor
        let textColor: NSColor
        let shadowColor: CGColor
        let shadowOpacity: Float
        let shadowRadius: CGFloat
    }

    struct Context {
        let host: NSView
        let chrome: ProfilePillChrome
        let contentStack: NSStackView
        let notificationView: ProfileNotificationContentView
        let nameLabel: NSTextField
        let currentScale: CGFloat
        let showsProfileWhenIdle: Bool
        let overModal: Bool
        let applyWidth: (CGFloat) -> Void
    }

    static let expandDuration: CFTimeInterval = 0.28
    static let transitionDuration: CFTimeInterval = 0.20
    static let swapOutDuration: CFTimeInterval = 0.10
    static let handoffOutDuration: CFTimeInterval = 0.09
    static let handoffInDelay: CFTimeInterval = 0.06
    static let collapseDuration: CFTimeInterval = 0.24

    private static var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    func expand(
        context: Context,
        style: ProfileNotificationStyle,
        fromWidth: CGFloat,
        targetWidth: CGFloat,
        isCurrent: @escaping () -> Bool
    ) {
        let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
        let notificationOnly = context.overModal || !context.showsProfileWhenIdle

        context.host.isHidden = false
        context.chrome.chromeLayer.transitionAppearance(
            backgroundColor: NSColor(white: 0.09, alpha: 0.96).cgColor,
            borderColor: style.borderColor,
            shadowColor: style.shadowColor,
            shadowOpacity: style.shadowOpacity,
            shadowRadius: round(14 * context.currentScale),
            duration: Self.expandDuration,
            animated: true
        )

        context.applyWidth(targetWidth)
        context.host.layoutSubtreeIfNeeded()
        context.host.superview?.layoutSubtreeIfNeeded()
        context.chrome.animateWidth(from: fromWidth, duration: Self.expandDuration, timing: timing)

        context.notificationView.isHidden = false
        let slideIn = Self.reduceMotion
            ? CATransform3DIdentity
            : CATransform3DMakeTranslation(10 * context.currentScale, 0, 0)

        if notificationOnly {
            context.contentStack.isHidden = true
            context.contentStack.layer?.resetMorph(opacity: 0)
            animatePillOpacity(host: context.host, from: 0, to: 1, duration: 0.20, timing: timing)
            context.notificationView.layer?.morph(
                opacity: 1,
                transform: CATransform3DIdentity,
                fromOpacity: 1,
                fromTransform: slideIn,
                duration: Self.expandDuration,
                timing: timing
            )
            context.notificationView.animateIconArrival(delay: 0.04)
            return
        }

        resetPillOpacity(host: context.host, to: 1)
        context.contentStack.isHidden = false
        let slideOut = Self.reduceMotion
            ? CATransform3DIdentity
            : CATransform3DMakeTranslation(-8 * context.currentScale, 0, 0)
        context.contentStack.layer?.morph(
            opacity: 0,
            transform: slideOut,
            duration: Self.handoffOutDuration,
            timing: CAMediaTimingFunction(name: .easeIn)
        )

        CATransaction.begin()
        CATransaction.setCompletionBlock {
            guard isCurrent() else { return }
            context.contentStack.isHidden = true
        }
        context.notificationView.layer?.morph(
            opacity: 1,
            transform: CATransform3DIdentity,
            fromOpacity: 0,
            fromTransform: Self.reduceMotion
                ? CATransform3DIdentity
                : CATransform3DMakeTranslation(12 * context.currentScale, 0, 0),
            duration: 0.20,
            delay: Self.handoffInDelay,
            timing: timing
        )
        context.notificationView.animateIconArrival(delay: Self.handoffInDelay + 0.02)
        CATransaction.commit()
    }

    func swap(
        context: Context,
        applyNext: @escaping () -> (style: ProfileNotificationStyle, targetWidth: CGFloat),
        isCurrent: @escaping () -> Bool
    ) {
        let slideOut = Self.reduceMotion
            ? CATransform3DIdentity
            : CATransform3DMakeTranslation(-8 * context.currentScale, 0, 0)
        let slideIn = Self.reduceMotion
            ? CATransform3DIdentity
            : CATransform3DMakeTranslation(10 * context.currentScale, 0, 0)
        let outTiming = CAMediaTimingFunction(name: .easeIn)
        let inTiming = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, isCurrent() else { return }
            let next = applyNext()
            let fromWidth = context.chrome.presentedWidth > 0 ? context.chrome.presentedWidth : context.host.bounds.width
            context.chrome.chromeLayer.transitionAppearance(
                borderColor: next.style.borderColor,
                shadowColor: next.style.shadowColor,
                shadowOpacity: next.style.shadowOpacity,
                duration: Self.transitionDuration,
                animated: true
            )
            context.applyWidth(next.targetWidth)
            context.host.layoutSubtreeIfNeeded()
            context.host.superview?.layoutSubtreeIfNeeded()
            context.chrome.animateWidth(from: fromWidth, duration: Self.transitionDuration, timing: inTiming)
            context.notificationView.layer?.morph(
                opacity: 1,
                transform: CATransform3DIdentity,
                fromOpacity: 0,
                fromTransform: slideIn,
                duration: Self.transitionDuration,
                timing: inTiming
            )
            context.notificationView.animateIconArrival(delay: 0.02)
            _ = self
        }
        context.notificationView.layer?.morph(
            opacity: 0,
            transform: slideOut,
            duration: Self.swapOutDuration,
            timing: outTiming
        )
        CATransaction.commit()
    }

    func collapse(
        context: Context,
        idle: IdleAppearance,
        fromWidth: CGFloat,
        targetWidth: CGFloat,
        isCurrent: @escaping () -> Bool,
        onComplete: @escaping () -> Void
    ) {
        let fadeOutOnly = context.overModal || !context.showsProfileWhenIdle
        let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)

        context.chrome.chromeLayer.transitionAppearance(
            backgroundColor: idle.backgroundColor,
            borderColor: idle.borderColor,
            shadowColor: idle.shadowColor,
            shadowOpacity: idle.shadowOpacity,
            shadowRadius: idle.shadowRadius,
            duration: Self.collapseDuration,
            animated: true
        )

        CATransaction.begin()
        CATransaction.setCompletionBlock {
            guard isCurrent() else { return }
            onComplete()
        }

        let slideOut = Self.reduceMotion
            ? CATransform3DIdentity
            : CATransform3DMakeTranslation(8 * context.currentScale, 0, 0)

        if fadeOutOnly {
            context.contentStack.isHidden = true
            context.contentStack.layer?.resetMorph(opacity: 0)
            let fromOpacity = context.host.layer?.presentation()?.opacity ?? context.host.layer?.opacity ?? 1
            animatePillOpacity(host: context.host, from: fromOpacity, to: 0, duration: 0.20, timing: CAMediaTimingFunction(name: .easeOut))
            context.notificationView.layer?.morph(
                opacity: 0,
                transform: slideOut,
                duration: 0.20,
                timing: CAMediaTimingFunction(name: .easeOut)
            )
        } else {
            context.contentStack.isHidden = false
            context.nameLabel.textColor = idle.textColor
            context.notificationView.layer?.morph(
                opacity: 0,
                transform: slideOut,
                duration: Self.handoffOutDuration,
                timing: CAMediaTimingFunction(name: .easeIn)
            )
            context.contentStack.layer?.morph(
                opacity: 1,
                transform: CATransform3DIdentity,
                fromOpacity: 0,
                fromTransform: Self.reduceMotion
                    ? CATransform3DIdentity
                    : CATransform3DMakeTranslation(-8 * context.currentScale, 0, 0),
                duration: 0.19,
                delay: Self.handoffInDelay,
                timing: timing
            )
        }

        context.applyWidth(targetWidth)
        context.host.layoutSubtreeIfNeeded()
        context.host.superview?.layoutSubtreeIfNeeded()
        context.chrome.animateWidth(from: fromWidth, duration: Self.collapseDuration, timing: timing)
        CATransaction.commit()
    }

    func resetPillOpacity(host: NSView, to opacity: Float) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        host.layer?.removeAnimation(forKey: "pillOpacity")
        host.layer?.opacity = opacity
        host.alphaValue = CGFloat(opacity)
        CATransaction.commit()
    }

    func animatePillOpacity(
        host: NSView,
        from: Float,
        to: Float,
        duration: CFTimeInterval,
        timing: CAMediaTimingFunction
    ) {
        guard let layer = host.layer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.removeAnimation(forKey: "pillOpacity")
        layer.opacity = to
        CATransaction.commit()

        let anim = CABasicAnimation(keyPath: "opacity")
        anim.fromValue = from
        anim.toValue = to
        anim.duration = duration
        anim.timingFunction = timing
        layer.add(anim, forKey: "pillOpacity")
    }
}
