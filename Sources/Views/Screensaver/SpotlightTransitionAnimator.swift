import AppKit
import QuartzCore

/// Coordinates CoreAnimation transitions between spotlighted game icons on `SpotlightStageLayer`.
@MainActor
final class SpotlightTransitionAnimator {
    enum Transition: CaseIterable {
        case fade
        case fallingPainting
        case coinSpin
        case irisSquircleWipe
        case cubeRoll
        case cartridgePopUp
    }

    private var lastTransition: Transition?
    private var outgoingLayer: CALayer?
    private var transitionToken = UUID()

    func nextTransition(for style: ScreensaverStyle) -> Transition {
        let usesBottomRightIcon =
            switch style {
            case .attractMode, .constellation, .pixelDust, .colorAura, .starfield, .mosaicWall, .waves, .kaleidoscope,
                 .fireworks:
                true
            case .iconBounce, .random:
                false
            }
        guard usesBottomRightIcon else { return .fade }

        let candidates = Transition.allCases.filter { $0 != lastTransition }
        let chosen = candidates.randomElement() ?? .fade
        lastTransition = chosen
        return chosen
    }

    func run(
        _ transition: Transition,
        on stage: SpotlightStageLayer,
        icon: NSImage?,
        accent: NSColor,
        isActive: @escaping () -> Bool
    ) {
        cleanup(stage: stage)
        let token = UUID()
        transitionToken = token

        switch transition {
        case .fade:
            runFade(on: stage, icon: icon, accent: accent, token: token, isActive: isActive)
        case .fallingPainting:
            runFallingPainting(on: stage, icon: icon, accent: accent, token: token)
        case .coinSpin:
            runCoinSpin(on: stage, icon: icon, accent: accent, token: token, isActive: isActive)
        case .irisSquircleWipe:
            runIrisWipe(on: stage, icon: icon, accent: accent, token: token)
        case .cubeRoll:
            runCubeRoll(on: stage, icon: icon, accent: accent, token: token)
        case .cartridgePopUp:
            runCartridgePopUp(on: stage, icon: icon, accent: accent, token: token)
        }
    }

    func cleanup(stage: SpotlightStageLayer) {
        transitionToken = UUID()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        outgoingLayer?.removeAllAnimations()
        outgoingLayer?.removeFromSuperlayer()
        outgoingLayer = nil
        stage.container.removeAllAnimations()
        stage.container.masksToBounds = false
        stage.container.mask = nil
        stage.container.sublayerTransform = CATransform3DIdentity
        stage.iconSlotLayer.removeAllAnimations()
        stage.iconSlotLayer.mask = nil
        stage.iconSlotLayer.sublayerTransform = CATransform3DIdentity
        stage.iconLayer.removeAllAnimations()
        stage.iconLayer.transform = CATransform3DIdentity
        stage.iconLayer.mask = nil
        stage.iconLayer.opacity = 1.0
        stage.iconLayer.position = CGPoint(x: stage.container.bounds.midX, y: stage.container.bounds.midY)
        stage.glowLayer.removeAllAnimations()
        stage.glowLayer.transform = CATransform3DIdentity
        CATransaction.commit()
    }

    private func makeOutgoingLayer(from iconLayer: CALayer) -> CALayer {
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

    private func runFade(
        on stage: SpotlightStageLayer,
        icon: NSImage?,
        accent: NSColor,
        token: UUID,
        isActive: @escaping () -> Bool
    ) {
        let outgoing = makeOutgoingLayer(from: stage.iconLayer)
        outgoingLayer = outgoing

        let fromBorderColor = stage.iconLayer.presentation()?.borderColor ?? stage.iconLayer.borderColor
        let fromGlowBG = stage.glowLayer.presentation()?.backgroundColor ?? stage.glowLayer.backgroundColor
        let fromGlowShadow = stage.glowLayer.presentation()?.shadowColor ?? stage.glowLayer.shadowColor

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stage.container.opacity = 1.0
        stage.iconSlotLayer.insertSublayer(outgoing, below: stage.iconLayer)
        stage.setContents(icon: icon, accent: accent)
        stage.iconLayer.opacity = 0.0
        CATransaction.commit()

        let duration: CFTimeInterval = 0.65
        let timing = CAMediaTimingFunction(name: .easeInEaseOut)

        if let fromBorderColor, let toBorderColor = stage.iconLayer.borderColor {
            stage.iconLayer.animateKeyPath("borderColor", from: fromBorderColor, to: toBorderColor, duration: duration, timing: timing)
        }
        if let fromGlowBG, let toGlowBG = stage.glowLayer.backgroundColor {
            stage.glowLayer.animateKeyPath("backgroundColor", from: fromGlowBG, to: toGlowBG, duration: duration, timing: timing)
        }
        if let fromGlowShadow, let toGlowShadow = stage.glowLayer.shadowColor {
            stage.glowLayer.animateKeyPath("shadowColor", from: fromGlowShadow, to: toGlowShadow, duration: duration, timing: timing)
        }

        let fadeOut = CABasicAnimation(keyPath: "opacity")
        fadeOut.fromValue = Float(1.0)
        fadeOut.toValue = Float(0.0)
        fadeOut.duration = duration
        fadeOut.timingFunction = timing
        fadeOut.fillMode = .forwards
        fadeOut.isRemovedOnCompletion = false

        let fadeIn = CABasicAnimation(keyPath: "opacity")
        fadeIn.fromValue = Float(0.0)
        fadeIn.toValue = Float(1.0)
        fadeIn.duration = duration
        fadeIn.timingFunction = timing
        fadeIn.fillMode = .forwards
        fadeIn.isRemovedOnCompletion = false

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self, weak stage] in
            guard let self, let stage, isActive(), transitionToken == token else { return }
            cleanup(stage: stage)
        }
        outgoing.add(fadeOut, forKey: "spotlightCrossfadeOut")
        stage.iconLayer.add(fadeIn, forKey: "spotlightCrossfadeIn")
        CATransaction.commit()
    }

    private func runFallingPainting(
        on stage: SpotlightStageLayer,
        icon: NSImage?,
        accent: NSColor,
        token: UUID
    ) {
        let outgoing = makeOutgoingLayer(from: stage.iconLayer)
        outgoingLayer = outgoing

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stage.setContents(icon: icon, accent: accent)
        stage.container.opacity = 1.0
        stage.iconSlotLayer.addSublayer(outgoing)
        CATransaction.commit()

        let side = stage.container.bounds.height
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
        CATransaction.setCompletionBlock { [weak self, weak stage] in
            guard let self, let stage, transitionToken == token else { return }
            cleanup(stage: stage)
        }
        outgoing.add(group, forKey: "fallingPainting")
        CATransaction.commit()
    }

    private func runCoinSpin(
        on stage: SpotlightStageLayer,
        icon: NSImage?,
        accent: NSColor,
        token: UUID,
        isActive: @escaping () -> Bool
    ) {
        let scale = UIScale.factor(for: stage.container.superlayer?.bounds.size ?? .zero)
        var perspective = CATransform3DIdentity
        perspective.m34 = -1.0 / (700.0 * scale)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stage.container.opacity = 1.0
        stage.container.sublayerTransform = perspective
        CATransaction.commit()

        let spinOut = CABasicAnimation(keyPath: "transform.rotation.y")
        spinOut.fromValue = 0.0
        spinOut.toValue = CGFloat.pi * 0.5
        spinOut.duration = 0.30
        spinOut.timingFunction = CAMediaTimingFunction(name: .easeIn)
        spinOut.fillMode = .forwards
        spinOut.isRemovedOnCompletion = false

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self, weak stage] in
            guard let self, let stage, isActive(), transitionToken == token else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            stage.iconLayer.removeAnimation(forKey: "coinSpinOut")
            stage.glowLayer.removeAnimation(forKey: "coinSpinOut")
            stage.setContents(icon: icon, accent: accent)
            CATransaction.commit()

            let spinIn = CABasicAnimation(keyPath: "transform.rotation.y")
            spinIn.fromValue = -CGFloat.pi * 0.5
            spinIn.toValue = 0.0
            spinIn.duration = 0.42
            spinIn.timingFunction = CAMediaTimingFunction(name: .easeOut)
            spinIn.fillMode = .forwards
            spinIn.isRemovedOnCompletion = false

            CATransaction.begin()
            CATransaction.setCompletionBlock { [weak self, weak stage] in
                guard let self, let stage, transitionToken == token else { return }
                cleanup(stage: stage)
            }
            stage.iconLayer.add(spinIn, forKey: "coinSpinIn")
            stage.glowLayer.add(spinIn, forKey: "coinSpinIn")
            CATransaction.commit()
        }
        stage.iconLayer.add(spinOut, forKey: "coinSpinOut")
        stage.glowLayer.add(spinOut, forKey: "coinSpinOut")
        CATransaction.commit()
    }

    private func runIrisWipe(
        on stage: SpotlightStageLayer,
        icon: NSImage?,
        accent: NSColor,
        token: UUID
    ) {
        let outgoing = makeOutgoingLayer(from: stage.iconLayer)
        outgoingLayer = outgoing

        let bounds = stage.iconLayer.bounds
        let startRect = CGRect(x: bounds.midX - 2, y: bounds.midY - 2, width: 4, height: 4)
        let startPath = CGPath(roundedRect: startRect, cornerWidth: 1, cornerHeight: 1, transform: nil)
        let endPath = CGPath(
            roundedRect: bounds,
            cornerWidth: stage.iconLayer.cornerRadius,
            cornerHeight: stage.iconLayer.cornerRadius,
            transform: nil
        )

        let maskLayer = CAShapeLayer()
        maskLayer.frame = bounds
        maskLayer.path = endPath

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stage.container.opacity = 1.0
        stage.iconSlotLayer.insertSublayer(outgoing, below: stage.iconLayer)
        stage.setContents(icon: icon, accent: accent)
        stage.iconLayer.mask = maskLayer
        CATransaction.commit()

        let wipe = CABasicAnimation(keyPath: "path")
        wipe.fromValue = startPath
        wipe.toValue = endPath
        wipe.duration = 0.62
        wipe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        wipe.fillMode = .forwards
        wipe.isRemovedOnCompletion = false

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self, weak stage] in
            guard let self, let stage, transitionToken == token else { return }
            cleanup(stage: stage)
        }
        maskLayer.add(wipe, forKey: "irisWipe")
        CATransaction.commit()
    }

    private func runCubeRoll(
        on stage: SpotlightStageLayer,
        icon: NSImage?,
        accent: NSColor,
        token: UUID
    ) {
        let outgoing = makeOutgoingLayer(from: stage.iconLayer)
        outgoingLayer = outgoing

        let scale = UIScale.factor(for: stage.container.superlayer?.bounds.size ?? .zero)
        var perspective = CATransform3DIdentity
        perspective.m34 = -1.0 / (700.0 * scale)
        let halfSide = stage.container.bounds.height * 0.5

        var outEnd = CATransform3DIdentity
        outEnd = CATransform3DTranslate(outEnd, 0, halfSide, -halfSide)
        outEnd = CATransform3DRotate(outEnd, -.pi * 0.5, 1, 0, 0)

        var inStart = CATransform3DIdentity
        inStart = CATransform3DTranslate(inStart, 0, -halfSide, -halfSide)
        inStart = CATransform3DRotate(inStart, .pi * 0.5, 1, 0, 0)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stage.container.opacity = 1.0
        stage.iconSlotLayer.sublayerTransform = perspective
        stage.iconSlotLayer.addSublayer(outgoing)
        stage.setContents(icon: icon, accent: accent)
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
        CATransaction.setCompletionBlock { [weak self, weak stage] in
            guard let self, let stage, transitionToken == token else { return }
            cleanup(stage: stage)
        }
        outgoing.add(outGroup, forKey: "cubeRollOut")
        stage.iconLayer.add(inRot, forKey: "cubeRollIn")
        CATransaction.commit()
    }

    private func runCartridgePopUp(
        on stage: SpotlightStageLayer,
        icon: NSImage?,
        accent: NSColor,
        token: UUID
    ) {
        let outgoing = makeOutgoingLayer(from: stage.iconLayer)
        outgoingLayer = outgoing

        let midY = stage.container.bounds.midY
        let travel = stage.container.bounds.height + 18

        let slotMask = CALayer()
        slotMask.backgroundColor = NSColor.white.cgColor
        slotMask.frame = CGRect(
            x: -80,
            y: 0,
            width: stage.container.bounds.width + 160,
            height: stage.container.bounds.height + 120
        )

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stage.container.opacity = 1.0
        stage.iconSlotLayer.mask = slotMask
        stage.iconSlotLayer.addSublayer(outgoing)
        stage.setContents(icon: icon, accent: accent)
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
        CATransaction.setCompletionBlock { [weak self, weak stage] in
            guard let self, let stage, transitionToken == token else { return }
            cleanup(stage: stage)
        }
        outgoing.add(slideOut, forKey: "cartSlideOut")
        stage.iconLayer.add(popIn, forKey: "cartPopIn")
        CATransaction.commit()
    }
}
