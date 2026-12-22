import AppKit
import QuartzCore

final class HeroBackdropView: NSView {
    private let containerLayer = CALayer()
    private let backdropA = CALayer()
    private let backdropB = CALayer()
    private let scrimLayer = CAGradientLayer()
    private let leftScrimLayer = CAGradientLayer()
    private let cgImageCache = NSCache<NSImage, CGImage>()
    private var activeIndex = 0

    var isBackdropVisibleAndLoaded: Bool {
        let activeLayer = activeIndex == 0 ? backdropA : backdropB
        return containerLayer.opacity > 0.01 &&
            activeLayer.contents != nil &&
            activeLayer.opacity > 0.01
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        wantsLayer = true
        autoresizingMask = [.width, .height]

        containerLayer.masksToBounds = true
        containerLayer.allowsGroupOpacity = false
        containerLayer.opacity = 0
        layer?.addSublayer(containerLayer)

        for backdropLayer in [backdropA, backdropB] {
            backdropLayer.contentsGravity = .resizeAspectFill
            backdropLayer.masksToBounds = true
            backdropLayer.edgeAntialiasingMask = []
            backdropLayer.opacity = 0
            containerLayer.addSublayer(backdropLayer)
        }

        scrimLayer.colors = [
            Theme.background.withAlphaComponent(0.94).cgColor,
            Theme.background.withAlphaComponent(0.44).cgColor,
            Theme.background.withAlphaComponent(0.78).cgColor,
            Theme.background.withAlphaComponent(0.94).cgColor,
        ]
        scrimLayer.locations = [0.0, 0.48, 0.88, 1.0]
        scrimLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        scrimLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        scrimLayer.opacity = 1
        containerLayer.addSublayer(scrimLayer)

        leftScrimLayer.colors = [
            Theme.background.withAlphaComponent(0.84).cgColor,
            Theme.background.withAlphaComponent(0.56).cgColor,
            Theme.background.withAlphaComponent(0.10).cgColor,
        ]
        leftScrimLayer.locations = [0.0, 0.45, 0.88]
        leftScrimLayer.startPoint = CGPoint(x: 0.0, y: 0.5)
        leftScrimLayer.endPoint = CGPoint(x: 1.0, y: 0.5)
        leftScrimLayer.opacity = 1
        containerLayer.addSublayer(leftScrimLayer)
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let overscanBounds = bounds.insetBy(dx: -2, dy: -2)
        containerLayer.frame = overscanBounds
        let containerBounds = containerLayer.bounds
        backdropA.frame = containerBounds
        backdropB.frame = containerBounds
        scrimLayer.frame = containerBounds
        leftScrimLayer.frame = containerBounds
        CATransaction.commit()
    }

    func setVisible(
        _ visible: Bool,
        image: NSImage?,
        animated: Bool,
        direction: CGFloat = 0,
        useScrim: Bool = true
    ) {
        let layers = [backdropA, backdropB]
        let prevLayer = layers[activeIndex]

        if visible, let image {
            let nextIndex = 1 - activeIndex
            let nextLayer = layers[nextIndex]
            activeIndex = nextIndex
            let containerWasHidden = containerLayer.opacity <= 0.01

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            let resolvedCGImage: CGImage?
            if let cached = cgImageCache.object(forKey: image) {
                resolvedCGImage = cached
            } else if let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                cgImageCache.setObject(cg, forKey: image)
                resolvedCGImage = cg
            } else {
                resolvedCGImage = nil
            }
            nextLayer.contents = resolvedCGImage ?? image
            if containerWasHidden {
                // Fade the container as a single group so the scrims are already at full strength
                containerLayer.allowsGroupOpacity = animated
                nextLayer.opacity = 1.0
                prevLayer.opacity = 0.0
                prevLayer.removeAnimation(forKey: "heroDrift")
                prevLayer.contents = nil
            } else {
                nextLayer.opacity = animated ? 0.0 : 1.0
            }
            CATransaction.commit()

            // Ensure incoming layer sits above outgoing layer for clean dissolve
            containerLayer.insertSublayer(nextLayer, below: scrimLayer)

            if nextLayer.animation(forKey: "heroDrift") == nil {
                let drift = CABasicAnimation(keyPath: "transform.scale")
                drift.fromValue = 1.0
                drift.toValue = 1.045
                drift.duration = 18.0
                drift.autoreverses = true
                drift.repeatCount = .infinity
                drift.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                nextLayer.add(drift, forKey: "heroDrift")
            }

            let timing = CAMediaTimingFunction(controlPoints: 0.25, 0.90, 0.35, 1.0)
            let duration: CFTimeInterval = 0.32

            if animated, direction != 0 {
                let parallax = CABasicAnimation(keyPath: "transform.translation.x")
                parallax.fromValue = direction * 6.0
                parallax.toValue = 0.0
                parallax.duration = duration
                parallax.timingFunction = timing
                nextLayer.add(parallax, forKey: "heroParallax")
            }

            let scrimOpacity: Float = useScrim ? 1.0 : 0.0
            if containerWasHidden {
                scrimLayer.opacity = scrimOpacity
                leftScrimLayer.opacity = scrimOpacity
            }
            let fromContainerOpacity = containerLayer.presentation()?.opacity ?? containerLayer.opacity
            let fromNextOpacity = nextLayer.presentation()?.opacity ?? nextLayer.opacity
            let fromPrevOpacity = prevLayer.presentation()?.opacity ?? prevLayer.opacity
            let fromScrimOpacity = scrimLayer.presentation()?.opacity ?? scrimLayer.opacity
            let fromLeftScrimOpacity = leftScrimLayer.presentation()?.opacity ?? leftScrimLayer.opacity
            let apply = {
                self.containerLayer.opacity = 1.0
                nextLayer.opacity = 1.0
                prevLayer.opacity = 0.0
                self.scrimLayer.opacity = scrimOpacity
                self.leftScrimLayer.opacity = scrimOpacity
            }
            if animated {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                apply()
                CATransaction.commit()

                containerLayer.animateKeyPath("opacity", from: fromContainerOpacity, to: Float(1.0), duration: duration, timing: timing)
                nextLayer.animateKeyPath("opacity", from: fromNextOpacity, to: Float(1.0), duration: duration, timing: timing)
                prevLayer.animateKeyPath("opacity", from: fromPrevOpacity, to: Float(0.0), duration: duration, timing: timing)
                scrimLayer.animateKeyPath("opacity", from: fromScrimOpacity, to: scrimOpacity, duration: duration, timing: timing)
                leftScrimLayer.animateKeyPath("opacity", from: fromLeftScrimOpacity, to: scrimOpacity, duration: duration, timing: timing)

                CATransaction.begin()
                CATransaction.setAnimationDuration(duration)
                CATransaction.setAnimationTimingFunction(timing)
                CATransaction.setCompletionBlock { [weak self, weak prevLayer] in
                    guard let self else { return }
                    containerLayer.allowsGroupOpacity = false
                    guard let prevLayer else { return }
                    let activeLayer = activeIndex == 0 ? backdropA : backdropB
                    if prevLayer !== activeLayer, prevLayer.opacity == 0 {
                        prevLayer.removeAnimation(forKey: "heroDrift")
                        prevLayer.contents = nil
                    }
                }
                CATransaction.commit()
            } else {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                apply()
                CATransaction.commit()
                prevLayer.removeAnimation(forKey: "heroDrift")
                prevLayer.contents = nil
            }
        } else {
            let clearBackdropLayers = {
                self.backdropA.opacity = 0.0
                self.backdropB.opacity = 0.0
                self.backdropA.contents = nil
                self.backdropB.contents = nil
                self.backdropA.removeAnimation(forKey: "heroDrift")
                self.backdropB.removeAnimation(forKey: "heroDrift")
                self.containerLayer.allowsGroupOpacity = false
            }
            if animated {
                containerLayer.allowsGroupOpacity = true
                CATransaction.begin()
                CATransaction.setAnimationDuration(0.26)
                CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0))
                CATransaction.setCompletionBlock { [weak self] in
                    guard let self, containerLayer.opacity == 0 else { return }
                    CATransaction.begin()
                    CATransaction.setDisableActions(true)
                    clearBackdropLayers()
                    CATransaction.commit()
                }
                containerLayer.opacity = 0.0
                CATransaction.commit()
            } else {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                containerLayer.opacity = 0.0
                clearBackdropLayers()
                CATransaction.commit()
            }
        }
    }
}
