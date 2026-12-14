import AppKit
import QuartzCore

@MainActor
final class AttractShowcaseController {
    let backdropContainer = CALayer()
    private let layerA = CALayer()
    private let layerB = CALayer()
    private let scrimLayer = CAGradientLayer()

    private var screenshots: [NSImage] = []
    private var slideIndex = 0
    private var slideElapsed: CFTimeInterval = 0
    private var usingLayerA = true
    private var loadTask: Task<Void, Never>?

    var onSubtitleChanged: ((_ subtitle: String, _ animated: Bool) -> Void)?
    var onClearSubtitle: (() -> Void)?

    init() {
        backdropContainer.masksToBounds = true
        backdropContainer.opacity = 0

        for imgLayer in [layerA, layerB] {
            imgLayer.contentsGravity = .resizeAspectFill
            imgLayer.opacity = 0
            backdropContainer.addSublayer(imgLayer)
        }

        scrimLayer.colors = [
            Theme.background.withAlphaComponent(0.92).cgColor,
            Theme.background.withAlphaComponent(0.35).cgColor,
            Theme.background.withAlphaComponent(0.28).cgColor,
        ]
        scrimLayer.locations = [0.0, 0.45, 1.0]
        scrimLayer.startPoint = CGPoint(x: 0.0, y: 0.0)
        scrimLayer.endPoint = CGPoint(x: 0.9, y: 0.85)
        backdropContainer.addSublayer(scrimLayer)
    }

    deinit {
        loadTask?.cancel()
    }

    func layout(in bounds: CGRect) {
        backdropContainer.frame = bounds
        layerA.frame = bounds
        layerB.frame = bounds
        scrimLayer.frame = bounds
    }

    func reset() {
        loadTask?.cancel()
        loadTask = nil
        screenshots.removeAll()
        slideIndex = 0
        slideElapsed = 0
        for imgLayer in [layerA, layerB] {
            imgLayer.removeAllAnimations()
            imgLayer.contents = nil
            imgLayer.opacity = 0
        }
        onClearSubtitle?()
    }

    func resetSlideTimer() {
        slideElapsed = 0
    }

    func stepSlide(dt: CFTimeInterval, slideDuration: CFTimeInterval) {
        guard screenshots.count > 1 else { return }
        slideElapsed += dt
        if slideElapsed >= slideDuration {
            slideElapsed = 0
            slideIndex = (slideIndex + 1) % screenshots.count
            showSlide(screenshots[slideIndex], animated: true, slideDuration: slideDuration)
        }
    }

    func loadShowcase(
        for item: ScreensaverGameItem,
        needsScreenshots: Bool,
        allowNetwork: Bool,
        slideDuration: CFTimeInterval,
        isCurrentGame: @escaping (_ titleID: String) -> Bool
    ) {
        loadTask?.cancel()
        screenshots.removeAll()
        slideIndex = 0
        slideElapsed = 0
        onClearSubtitle?()

        if needsScreenshots {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            for imgLayer in [layerA, layerB] {
                imgLayer.removeAllAnimations()
                imgLayer.contents = nil
                imgLayer.opacity = 0
            }
            CATransaction.commit()
        }

        let titleID = item.entry.titleID
        guard !titleID.isEmpty else { return }

        loadTask = Task { [weak self] in
            let meta = await MetadataService.shared.cachedMetadata(for: titleID)
            if Task.isCancelled {
                return
            }

            await MainActor.run { [weak self] in
                guard let self, isCurrentGame(titleID) else { return }
                applyMetadata(meta)
            }

            guard needsScreenshots else { return }

            var slides: [NSImage] = []
            if let meta, !meta.screenshotURLs.isEmpty {
                let maxSlides = min(meta.screenshotURLs.count, 4)
                for idx in 0 ..< maxSlides {
                    if Task.isCancelled {
                        return
                    }
                    if let img = await MetadataService.shared.loadFullResolutionScreenshot(
                        for: titleID, index: idx, allowNetwork: allowNetwork
                    ) {
                        slides.append(img)
                        if idx == 0 {
                            await MainActor.run { [weak self] in
                                guard let self, isCurrentGame(titleID) else { return }
                                screenshots = slides
                                showSlide(img, animated: true, slideDuration: slideDuration)
                            }
                        }
                    }
                }
            }

            if slides.isEmpty,
               let artwork = await MetadataService.shared.loadArtwork(
                   for: titleID, allowNetwork: allowNetwork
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
                    showSlide(first, animated: true, slideDuration: slideDuration)
                } else if !slides.isEmpty {
                    screenshots = slides
                }
            }
        }
    }

    private func applyMetadata(_ metadata: GameMetadata?) {
        guard let metadata else {
            onClearSubtitle?()
            return
        }
        var subParts: [String] = []
        if let publisher = metadata.publisher, !publisher.isEmpty {
            subParts.append(publisher)
        }
        if let year = metadata.releaseYear {
            subParts.append(year)
        }
        onSubtitleChanged?(subParts.joined(separator: " · "), true)
    }

    private func showSlide(_ image: NSImage, animated: Bool, slideDuration: CFTimeInterval) {
        let incoming = usingLayerA ? layerA : layerB
        let outgoing = usingLayerA ? layerB : layerA
        usingLayerA.toggle()

        incoming.removeAllAnimations()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        incoming.contents = image
        incoming.frame = backdropContainer.bounds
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
