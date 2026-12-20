import AppKit
import QuartzCore

/// Full-bleed Ken Burns screenshot slideshow renderer for Attract Mode.
final class AttractModeRenderer: ScreensaverRenderer {
    let rootLayer = CALayer()
    private let layerA = CALayer()
    private let layerB = CALayer()
    private let scrimLayer = CAGradientLayer()

    private var screenshots: [NSImage] = []
    private var slideIndex = 0
    private var slideElapsed: CFTimeInterval = 0
    private var usingLayerA = true
    private var allowNetwork = true
    private var loadTask: Task<Void, Never>?
    private let slideDuration: CFTimeInterval = 5.0

    init() {
        rootLayer.masksToBounds = true

        for imgLayer in [layerA, layerB] {
            imgLayer.contentsGravity = .resizeAspectFill
            imgLayer.opacity = 0
            rootLayer.addSublayer(imgLayer)
        }

        scrimLayer.colors = [
            Theme.background.withAlphaComponent(0.92).cgColor,
            Theme.background.withAlphaComponent(0.35).cgColor,
            Theme.background.withAlphaComponent(0.28).cgColor,
        ]
        scrimLayer.locations = [0.0, 0.45, 1.0]
        scrimLayer.startPoint = CGPoint(x: 0.0, y: 0.0)
        scrimLayer.endPoint = CGPoint(x: 0.9, y: 0.85)
        rootLayer.addSublayer(scrimLayer)
    }

    deinit {
        loadTask?.cancel()
    }

    func build(in context: ScreensaverRenderContext) {
        allowNetwork = context.allowNetwork
        layout(in: context.bounds)
    }

    func layout(in bounds: CGRect) {
        rootLayer.frame = bounds
        layerA.frame = bounds
        layerB.frame = bounds
        scrimLayer.frame = bounds
    }

    func step(frame: ScreensaverFrameContext) {
        guard screenshots.count > 1 else { return }
        slideElapsed += frame.dt
        if slideElapsed >= slideDuration {
            slideElapsed = 0
            slideIndex = (slideIndex + 1) % screenshots.count
            showSlide(screenshots[slideIndex], animated: true)
        }
    }

    func transitionSpotlight(
        to item: ScreensaverGameItem,
        palette: ScreensaverPalette,
        bounds: CGRect,
        animated: Bool,
        isCurrentGame: @escaping (_ titleID: String) -> Bool
    ) {
        loadScreenshots(for: item, isCurrentGame: isCurrentGame)
    }

    func clear() {
        loadTask?.cancel()
        loadTask = nil
        screenshots.removeAll()
        slideIndex = 0
        slideElapsed = 0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for imgLayer in [layerA, layerB] {
            imgLayer.removeAllAnimations()
            imgLayer.contents = nil
            imgLayer.opacity = 0
        }
        CATransaction.commit()
    }

    private func loadScreenshots(
        for item: ScreensaverGameItem,
        isCurrentGame: @escaping (_ titleID: String) -> Bool
    ) {
        loadTask?.cancel()
        screenshots.removeAll()
        slideIndex = 0
        slideElapsed = 0

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for imgLayer in [layerA, layerB] {
            imgLayer.removeAllAnimations()
            imgLayer.contents = nil
            imgLayer.opacity = 0
        }
        CATransaction.commit()

        let titleID = item.entry.titleID
        guard !titleID.isEmpty else { return }

        let networkAllowed = allowNetwork
        loadTask = Task { [weak self] in
            let meta = await MetadataService.shared.cachedMetadata(for: titleID)
            if Task.isCancelled {
                return
            }

            var slides: [NSImage] = []
            if let meta, !meta.screenshotURLs.isEmpty {
                let maxSlides = min(meta.screenshotURLs.count, 4)
                for idx in 0 ..< maxSlides {
                    if Task.isCancelled {
                        return
                    }
                    if let img = await MetadataService.shared.loadFullResolutionScreenshot(
                        for: titleID, index: idx, allowNetwork: networkAllowed
                    ) {
                        slides.append(img)
                        if idx == 0 {
                            await MainActor.run { [weak self] in
                                guard let self, isCurrentGame(titleID) else { return }
                                screenshots = slides
                                showSlide(img, animated: true)
                            }
                        }
                    }
                }
            }

            if slides.isEmpty,
               let artwork = await MetadataService.shared.loadArtwork(
                   for: titleID, allowNetwork: networkAllowed
               ).banner
            {
                slides.append(artwork)
            }

            if Task.isCancelled {
                return
            }
            await MainActor.run { [weak self] in
                guard let self, isCurrentGame(titleID) else { return }
                if screenshots.isEmpty, let first = slides.first {
                    screenshots = slides
                    showSlide(first, animated: true)
                } else if !slides.isEmpty {
                    screenshots = slides
                }
            }
        }
    }

    private func showSlide(_ image: NSImage, animated: Bool) {
        let incoming = usingLayerA ? layerA : layerB
        let outgoing = usingLayerA ? layerB : layerA
        usingLayerA.toggle()

        incoming.removeAllAnimations()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        incoming.contents = image
        incoming.frame = rootLayer.bounds
        incoming.opacity = animated ? 0 : 1
        CATransaction.commit()

        let startScale: CGFloat = 1.04
        let endScale: CGFloat = 1.14
        let panX: CGFloat = Bool.random() ? 18 : -18
        let panY: CGFloat = Bool.random() ? 10 : -10

        let kenBurns = CABasicAnimation(keyPath: "transform")
        kenBurns.fromValue = CATransform3DMakeScale(startScale, startScale, 1)
        kenBurns.toValue = CATransform3DTranslate(
            CATransform3DMakeScale(endScale, endScale, 1), panX, panY, 0
        )
        kenBurns.duration = slideDuration + 1.0
        kenBurns.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        kenBurns.fillMode = .forwards
        kenBurns.isRemovedOnCompletion = false
        incoming.add(kenBurns, forKey: "kenBurns")

        if animated {
            let fadeIn = CABasicAnimation(keyPath: "opacity")
            fadeIn.fromValue = 0
            fadeIn.toValue = 1
            fadeIn.duration = 0.9
            incoming.opacity = 1
            incoming.add(fadeIn, forKey: "slideFade")

            let fadeOut = CABasicAnimation(keyPath: "opacity")
            fadeOut.fromValue = outgoing.opacity
            fadeOut.toValue = 0
            fadeOut.duration = 0.9
            outgoing.opacity = 0
            outgoing.add(fadeOut, forKey: "slideFade")
        } else {
            outgoing.opacity = 0
        }
    }
}
