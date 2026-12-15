import AppKit
import QuartzCore

final class SpotlightStageView {
    private enum Transition: CaseIterable {
        case fade
        case fallingPainting
        case coinSpin
        case irisSquircleWipe
        case cubeRoll
        case cartridgePopUp
    }

    let container = CALayer()
    private let glowLayer = CALayer()
    private let iconLayer = CALayer()

    private var lastTransition: Transition?
    private var outgoingLayer: CALayer?
    private var transitionToken = UUID()

    init() {
        container.opacity = 0

        glowLayer.cornerCurve = .continuous
        glowLayer.shadowOffset = .zero
        glowLayer.shadowRadius = 48
        glowLayer.shadowOpacity = 0.65
        glowLayer.zPosition = -200
        container.addSublayer(glowLayer)

        iconLayer.cornerCurve = .continuous
        iconLayer.masksToBounds = true
        iconLayer.contentsGravity = .resizeAspectFill
        iconLayer.borderWidth = 2.5
        container.addSublayer(iconLayer)
    }

    func layout(in bounds: CGRect, style: ScreensaverStyle, auraLayer: CAGradientLayer) {
        let side: CGFloat =
            switch style {
            case .constellation, .iconBounce, .starfield, .mosaicWall, .random:
                min(max(bounds.width * 0.22, 180), 280)
            case .attractMode, .pixelDust, .colorAura, .waves, .kaleidoscope:
                min(max(bounds.width * 0.125, 148), 184)
            }
        container.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        switch style {
        case .constellation, .random:
            container.position = CGPoint(x: bounds.width * 0.64, y: bounds.height * 0.52)
            auraLayer.startPoint = CGPoint(x: 0.62, y: 0.48)
        case .starfield, .mosaicWall:
            auraLayer.startPoint = CGPoint(x: 0.55, y: 0.35)
        case .attractMode, .pixelDust, .colorAura, .waves, .kaleidoscope:
            container.position = CGPoint(
                x: max(bounds.width - 56 - side * 0.5, side),
                y: 48 + side * 0.5
            )
            auraLayer.startPoint = CGPoint(x: 0.5, y: 0.5)
        case .iconBounce:
            let half = side * 0.5
            let minX = min(half, bounds.width * 0.5)
            let maxX = max(minX, bounds.width - half)
            let minY = min(half, bounds.height * 0.5)
            let maxY = max(minY, bounds.height - half)
            container.position = CGPoint(
                x: min(max(container.position.x, minX), maxX),
                y: min(max(container.position.y, minY), maxY)
            )
        }
        glowLayer.frame = container.bounds
        glowLayer.cornerRadius = side * 0.225
        iconLayer.frame = container.bounds
        iconLayer.cornerRadius = side * 0.225
    }

    func setContents(icon: NSImage?, accent: NSColor) {
        iconLayer.contents = icon
        iconLayer.backgroundColor = icon == nil ? Theme.surface.cgColor : NSColor.clear.cgColor
        iconLayer.borderColor = accent.withAlphaComponent(0.9).cgColor
        glowLayer.backgroundColor = accent.withAlphaComponent(0.25).cgColor
        glowLayer.shadowColor = accent.cgColor
    }

    func present(icon: NSImage?, accent: NSColor, style: ScreensaverStyle, animated: Bool, isActive: @escaping () -> Bool) {
        if animated {
            let transition = nextTransition(for: style)
            runTransition(transition, icon: icon, accent: accent, isActive: isActive)
        } else {
            cleanupTransition()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            setContents(icon: icon, accent: accent)
            container.opacity = 1.0
            CATransaction.commit()
        }
    }

    func cleanupTransition() {
        transitionToken = UUID()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        outgoingLayer?.removeAllAnimations()
        outgoingLayer?.removeFromSuperlayer()
        outgoingLayer = nil
        container.removeAllAnimations()
        container.masksToBounds = false
        container.mask = nil
        container.sublayerTransform = CATransform3DIdentity
        iconLayer.removeAllAnimations()
        iconLayer.transform = CATransform3DIdentity
        iconLayer.mask = nil
        iconLayer.opacity = 1.0
        iconLayer.position = CGPoint(x: container.bounds.midX, y: container.bounds.midY)
        glowLayer.removeAllAnimations()
        glowLayer.transform = CATransform3DIdentity
        CATransaction.commit()
    }

    private func nextTransition(for style: ScreensaverStyle) -> Transition {
        let usesBottomRightIcon =
            switch style {
            case .attractMode, .pixelDust, .colorAura, .waves, .kaleidoscope:
                true
            case .constellation, .iconBounce, .starfield, .mosaicWall, .random:
                false
            }
        guard usesBottomRightIcon else { return .fade }

        let candidates = Transition.allCases.filter { $0 != lastTransition }
        let chosen = candidates.randomElement() ?? .fade
        lastTransition = chosen
        return chosen
    }

    private func makeOutgoingLayer() -> CALayer {
        let clone = CALayer()
        clone.frame = iconLayer.frame
        clone.contents = iconLayer.contents
        clone.contentsGravity = iconLayer.contentsGravity
        clone.backgroundColor = iconLayer.backgroundColor
        clone.borderColor = iconLayer.borderColor
        clone.borderWidth = iconLayer.borderWidth
        clone.cornerRadius = iconLayer.cornerRadius
        clone.cornerCurve = iconLayer.cornerCurve
        clone.masksToBounds = iconLayer.masksToBounds
        return clone
    }

    private func runTransition(
        _ transition: Transition,
        icon: NSImage?,
        accent: NSColor,
        isActive: @escaping () -> Bool
    ) {
        cleanupTransition()
        let token = UUID()
        transitionToken = token

        switch transition {
        case .fade:
            runFade(icon: icon, accent: accent, token: token, isActive: isActive)
        case .fallingPainting:
            runFallingPainting(icon: icon, accent: accent, token: token)
        case .coinSpin:
            runCoinSpin(icon: icon, accent: accent, token: token, isActive: isActive)
        case .irisSquircleWipe:
            runIrisWipe(icon: icon, accent: accent, token: token)
        case .cubeRoll:
            runCubeRoll(icon: icon, accent: accent, token: token)
        case .cartridgePopUp:
            runCartridgePopUp(icon: icon, accent: accent, token: token)
        }
    }

    private func runFade(
        icon: NSImage?,
        accent: NSColor,
        token: UUID,
        isActive: @escaping () -> Bool
    ) {
        let fadeOut = CABasicAnimation(keyPath: "opacity")
        fadeOut.fromValue = container.opacity
        fadeOut.toValue = 0.0
        fadeOut.duration = 0.35
        fadeOut.fillMode = .forwards
        fadeOut.isRemovedOnCompletion = false

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, isActive(), transitionToken == token else { return }
            let fadeIn = CABasicAnimation(keyPath: "opacity")
            fadeIn.fromValue = 0.0
            fadeIn.toValue = 1.0
            fadeIn.duration = 0.55

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            setContents(icon: icon, accent: accent)
            container.opacity = 1.0
            container.add(fadeIn, forKey: "spotlightFade")
            CATransaction.commit()
        }
        container.opacity = 0.0
        container.add(fadeOut, forKey: "spotlightFade")
        CATransaction.commit()
    }

    private func runFallingPainting(icon: NSImage?, accent: NSColor, token: UUID) {
        let outgoing = makeOutgoingLayer()
        outgoingLayer = outgoing

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        setContents(icon: icon, accent: accent)
        container.opacity = 1.0
        container.addSublayer(outgoing)
        CATransaction.commit()

        let side = container.bounds.height
        let startY = outgoing.position.y

        let drop = CAKeyframeAnimation(keyPath: "position.y")
        drop.values = [startY, startY - 6, startY - side - 140]
        drop.keyTimes = [0.0, 0.22, 1.0]
        drop.timingFunctions = [
            CAMediaTimingFunction(name: .easeOut),
            CAMediaTimingFunction(controlPoints: 0.55, 0.0, 1.0, 0.45),
        ]

        let tilt = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        tilt.values = [0.0, -0.18, -0.45]
        tilt.keyTimes = [0.0, 0.24, 1.0]

        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [1.0, 1.0, 0.0]
        fade.keyTimes = [0.0, 0.55, 1.0]

        let group = CAAnimationGroup()
        group.animations = [drop, tilt, fade]
        group.duration = 0.78
        group.fillMode = .forwards
        group.isRemovedOnCompletion = false

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, transitionToken == token else { return }
            cleanupTransition()
        }
        outgoing.add(group, forKey: "fallingPainting")
        CATransaction.commit()
    }

    private func runCoinSpin(
        icon: NSImage?,
        accent: NSColor,
        token: UUID,
        isActive: @escaping () -> Bool
    ) {
        var perspective = CATransform3DIdentity
        perspective.m34 = -1.0 / 700.0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        container.opacity = 1.0
        container.sublayerTransform = perspective
        CATransaction.commit()

        let spinOut = CABasicAnimation(keyPath: "transform.rotation.y")
        spinOut.fromValue = 0.0
        spinOut.toValue = CGFloat.pi * 0.5
        spinOut.duration = 0.30
        spinOut.timingFunction = CAMediaTimingFunction(name: .easeIn)
        spinOut.fillMode = .forwards
        spinOut.isRemovedOnCompletion = false

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, isActive(), transitionToken == token else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            iconLayer.removeAnimation(forKey: "coinSpinOut")
            glowLayer.removeAnimation(forKey: "coinSpinOut")
            setContents(icon: icon, accent: accent)
            CATransaction.commit()

            let spinIn = CABasicAnimation(keyPath: "transform.rotation.y")
            spinIn.fromValue = -CGFloat.pi * 0.5
            spinIn.toValue = 0.0
            spinIn.duration = 0.42
            spinIn.timingFunction = CAMediaTimingFunction(name: .easeOut)
            spinIn.fillMode = .forwards
            spinIn.isRemovedOnCompletion = false

            CATransaction.begin()
            CATransaction.setCompletionBlock { [weak self] in
                guard let self, transitionToken == token else { return }
                cleanupTransition()
            }
            iconLayer.add(spinIn, forKey: "coinSpinIn")
            glowLayer.add(spinIn, forKey: "coinSpinIn")
            CATransaction.commit()
        }
        iconLayer.add(spinOut, forKey: "coinSpinOut")
        glowLayer.add(spinOut, forKey: "coinSpinOut")
        CATransaction.commit()
    }

    private func runIrisWipe(icon: NSImage?, accent: NSColor, token: UUID) {
        let outgoing = makeOutgoingLayer()
        outgoingLayer = outgoing

        let bounds = iconLayer.bounds
        let startRect = CGRect(x: bounds.midX - 2, y: bounds.midY - 2, width: 4, height: 4)
        let startPath = CGPath(roundedRect: startRect, cornerWidth: 1, cornerHeight: 1, transform: nil)
        let endPath = CGPath(
            roundedRect: bounds,
            cornerWidth: iconLayer.cornerRadius,
            cornerHeight: iconLayer.cornerRadius,
            transform: nil
        )

        let maskLayer = CAShapeLayer()
        maskLayer.frame = bounds
        maskLayer.path = endPath

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        container.opacity = 1.0
        container.insertSublayer(outgoing, below: iconLayer)
        setContents(icon: icon, accent: accent)
        iconLayer.mask = maskLayer
        CATransaction.commit()

        let wipe = CABasicAnimation(keyPath: "path")
        wipe.fromValue = startPath
        wipe.toValue = endPath
        wipe.duration = 0.62
        wipe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        wipe.fillMode = .forwards
        wipe.isRemovedOnCompletion = false

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, transitionToken == token else { return }
            cleanupTransition()
        }
        maskLayer.add(wipe, forKey: "irisWipe")
        CATransaction.commit()
    }

    private func runCubeRoll(icon: NSImage?, accent: NSColor, token: UUID) {
        let outgoing = makeOutgoingLayer()
        outgoingLayer = outgoing

        var perspective = CATransform3DIdentity
        perspective.m34 = -1.0 / 700.0
        let halfSide = container.bounds.height * 0.5

        var outEnd = CATransform3DIdentity
        outEnd = CATransform3DTranslate(outEnd, 0, halfSide, -halfSide)
        outEnd = CATransform3DRotate(outEnd, -.pi * 0.5, 1, 0, 0)

        var inStart = CATransform3DIdentity
        inStart = CATransform3DTranslate(inStart, 0, -halfSide, -halfSide)
        inStart = CATransform3DRotate(inStart, .pi * 0.5, 1, 0, 0)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        container.opacity = 1.0
        container.sublayerTransform = perspective
        container.addSublayer(outgoing)
        setContents(icon: icon, accent: accent)
        CATransaction.commit()

        let outRot = CABasicAnimation(keyPath: "transform")
        outRot.fromValue = CATransform3DIdentity
        outRot.toValue = outEnd

        let outFade = CABasicAnimation(keyPath: "opacity")
        outFade.fromValue = 1.0
        outFade.toValue = 0.0

        let outGroup = CAAnimationGroup()
        outGroup.animations = [outRot, outFade]
        outGroup.duration = 0.64
        outGroup.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        outGroup.fillMode = .forwards
        outGroup.isRemovedOnCompletion = false

        let inRot = CABasicAnimation(keyPath: "transform")
        inRot.fromValue = inStart
        inRot.toValue = CATransform3DIdentity
        inRot.duration = 0.64
        inRot.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        inRot.fillMode = .forwards
        inRot.isRemovedOnCompletion = false

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, transitionToken == token else { return }
            cleanupTransition()
        }
        outgoing.add(outGroup, forKey: "cubeRollOut")
        iconLayer.add(inRot, forKey: "cubeRollIn")
        CATransaction.commit()
    }

    private func runCartridgePopUp(icon: NSImage?, accent: NSColor, token: UUID) {
        let outgoing = makeOutgoingLayer()
        outgoingLayer = outgoing

        let midY = container.bounds.midY
        let travel = container.bounds.height + 18

        let slotMask = CALayer()
        slotMask.backgroundColor = NSColor.white.cgColor
        slotMask.frame = CGRect(
            x: -80,
            y: 0,
            width: container.bounds.width + 160,
            height: container.bounds.height + 120
        )

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        container.opacity = 1.0
        container.mask = slotMask
        container.addSublayer(outgoing)
        setContents(icon: icon, accent: accent)
        CATransaction.commit()

        let slideOut = CABasicAnimation(keyPath: "position.y")
        slideOut.fromValue = midY
        slideOut.toValue = midY - travel
        slideOut.duration = 0.34
        slideOut.timingFunction = CAMediaTimingFunction(name: .easeIn)
        slideOut.fillMode = .forwards
        slideOut.isRemovedOnCompletion = false

        let popIn = CASpringAnimation(keyPath: "position.y")
        popIn.fromValue = midY - travel
        popIn.toValue = midY
        popIn.damping = 14
        popIn.stiffness = 185
        popIn.mass = 0.9
        popIn.duration = popIn.settlingDuration
        popIn.fillMode = .forwards
        popIn.isRemovedOnCompletion = false

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, transitionToken == token else { return }
            cleanupTransition()
        }
        outgoing.add(slideOut, forKey: "cartSlideOut")
        iconLayer.add(popIn, forKey: "cartPopIn")
        CATransaction.commit()
    }
}
