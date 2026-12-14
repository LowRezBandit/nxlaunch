import AppKit
import QuartzCore

final class ScreenshotLightboxView: NSView {
    private let imageView = NSImageView()
    private let loadingSpinner = NSProgressIndicator()
    private let counterPill = NSView()
    private let counterLabel = NSTextField(labelWithString: "")
    private let prevButton = NSButton()
    private let nextButton = NSButton()
    private let closeButton = NSButton()
    private let hintsStack = NSStackView()
    private var images: [NSImage] = []
    private var totalCount = 0
    private var titleID = ""
    private var allowNetwork = true
    private var fullResCache: [Int: NSImage] = [:]
    private var fullResTask: Task<Void, Never>?
    private var prefetchTask: Task<Void, Never>?
    private(set) var currentIndex = 0
    var onClose: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    deinit {
        fullResTask?.cancel()
        prefetchTask?.cancel()
    }

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.90).cgColor
        translatesAutoresizingMaskIntoConstraints = false
        isHidden = true

        imageView.wantsLayer = true
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.layer?.backgroundColor = Theme.surface.cgColor
        imageView.layer?.cornerRadius = 16
        imageView.layer?.cornerCurve = .continuous
        imageView.layer?.masksToBounds = true
        imageView.layer?.borderWidth = 1
        imageView.layer?.borderColor = Theme.subtleBorder.cgColor
        imageView.setContentHuggingPriority(.defaultLow, for: .horizontal)
        imageView.setContentHuggingPriority(.defaultLow, for: .vertical)
        imageView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        imageView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        imageView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(imageView)

        loadingSpinner.style = .spinning
        loadingSpinner.controlSize = .regular
        loadingSpinner.appearance = NSAppearance(named: .darkAqua)
        loadingSpinner.isDisplayedWhenStopped = false
        loadingSpinner.translatesAutoresizingMaskIntoConstraints = false
        addSubview(loadingSpinner)

        counterPill.wantsLayer = true
        counterPill.layer?.backgroundColor = Theme.surface.withAlphaComponent(0.88).cgColor
        counterPill.layer?.cornerRadius = 14
        counterPill.layer?.cornerCurve = .continuous
        counterPill.layer?.borderWidth = 1
        counterPill.layer?.borderColor = Theme.subtleBorder.cgColor
        counterPill.translatesAutoresizingMaskIntoConstraints = false

        counterLabel.font = .monospacedDigitSystemFont(ofSize: 15, weight: .semibold)
        counterLabel.textColor = Theme.nxWhite
        counterLabel.translatesAutoresizingMaskIntoConstraints = false
        counterPill.addSubview(counterLabel)
        addSubview(counterPill)

        configureNavButton(prevButton, symbol: "chevron.left.circle.fill", action: #selector(handlePrev))
        configureNavButton(nextButton, symbol: "chevron.right.circle.fill", action: #selector(handleNext))
        configureNavButton(closeButton, symbol: "xmark.circle.fill", action: #selector(handleClose))
        addSubview(prevButton)
        addSubview(nextButton)
        addSubview(closeButton)

        hintsStack.orientation = .horizontal
        hintsStack.spacing = 24
        hintsStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hintsStack)

        let prefW = imageView.widthAnchor.constraint(equalTo: widthAnchor, constant: -180)
        prefW.priority = .defaultLow

        NSLayoutConstraint.activate([
            imageView.centerXAnchor.constraint(equalTo: centerXAnchor),
            imageView.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -10),
            imageView.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -180),
            imageView.heightAnchor.constraint(lessThanOrEqualTo: heightAnchor, constant: -160),
            prefW,
            imageView.widthAnchor.constraint(equalTo: imageView.heightAnchor, multiplier: 16.0 / 9.0),

            loadingSpinner.centerXAnchor.constraint(equalTo: imageView.centerXAnchor),
            loadingSpinner.centerYAnchor.constraint(equalTo: imageView.centerYAnchor),

            prevButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 32),
            prevButton.centerYAnchor.constraint(equalTo: imageView.centerYAnchor),
            prevButton.widthAnchor.constraint(equalToConstant: 44),
            prevButton.heightAnchor.constraint(equalToConstant: 44),

            nextButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -32),
            nextButton.centerYAnchor.constraint(equalTo: imageView.centerYAnchor),
            nextButton.widthAnchor.constraint(equalToConstant: 44),
            nextButton.heightAnchor.constraint(equalToConstant: 44),

            closeButton.topAnchor.constraint(equalTo: topAnchor, constant: 28),
            closeButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -36),
            closeButton.widthAnchor.constraint(equalToConstant: 36),
            closeButton.heightAnchor.constraint(equalToConstant: 36),

            counterLabel.leadingAnchor.constraint(equalTo: counterPill.leadingAnchor, constant: 14),
            counterLabel.trailingAnchor.constraint(equalTo: counterPill.trailingAnchor, constant: -14),
            counterLabel.topAnchor.constraint(equalTo: counterPill.topAnchor, constant: 6),
            counterLabel.bottomAnchor.constraint(equalTo: counterPill.bottomAnchor, constant: -6),

            counterPill.topAnchor.constraint(equalTo: topAnchor, constant: 28),
            counterPill.centerXAnchor.constraint(equalTo: centerXAnchor),

            hintsStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -24),
            hintsStack.centerXAnchor.constraint(equalTo: centerXAnchor),
        ])
    }

    private func configureNavButton(_ button: NSButton, symbol: String, action: Selector) {
        button.bezelStyle = .regularSquare
        button.isBordered = false
        button.title = ""
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 28, weight: .medium))
        button.contentTintColor = Theme.nxWhite.withAlphaComponent(0.85)
        button.target = self
        button.action = action
        button.translatesAutoresizingMaskIntoConstraints = false
    }

    struct PresentationRequest {
        let images: [NSImage]
        let totalCount: Int
        let index: Int
        let titleID: String
        let allowNetwork: Bool
        let status: ControllerStatus?
    }

    func present(_ request: PresentationRequest) {
        let resolvedTotal = max(request.images.count, request.totalCount)
        guard resolvedTotal > 0 else { return }
        images = request.images
        totalCount = resolvedTotal
        titleID = request.titleID
        allowNetwork = request.allowNetwork
        fullResCache.removeAll()
        currentIndex = max(0, min(resolvedTotal - 1, request.index))
        updateContent()
        updateHints(status: request.status)

        alphaValue = 0
        isHidden = false
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            animator().alphaValue = 1
        }
    }

    func dismiss() {
        fullResTask?.cancel()
        fullResTask = nil
        prefetchTask?.cancel()
        prefetchTask = nil
        loadingSpinner.stopAnimation(nil)
        guard !isHidden else { return }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.15
            animator().alphaValue = 0
        } completionHandler: { [weak self] in
            Task { @MainActor in
                self?.isHidden = true
                self?.imageView.image = nil
                self?.images = []
                self?.fullResCache = [:]
                self?.totalCount = 0
                self?.titleID = ""
            }
        }
    }

    func step(_ delta: Int) {
        guard totalCount > 1 else { return }
        currentIndex = (currentIndex + delta + totalCount) % totalCount
        SoundFX.play(.focus)
        Haptics.play(.tick)
        updateContent()
    }

    func updateHints(status: ControllerStatus?) {
        let glyphs = status?.glyphs ?? ControllerGlyphs()
        let isController = status?.connected ?? false
        let hints: [(symbol: String, controllerText: String, keyboardText: String)] = [
            ("dpad", "Browse", "Left / Right: Browse"),
            (glyphs.b, "Close", "Esc: Close"),
        ]
        HintStackBuilder.populateHintStack(hintsStack, hints: hints, isControllerConnected: isController)
    }

    private func updateContent() {
        imageView.layer?.removeAnimation(forKey: "stepFade")
        imageView.layer?.removeAnimation(forKey: "hdFade")

        counterLabel.stringValue = "\(currentIndex + 1) / \(totalCount)"
        let multi = totalCount > 1
        prevButton.isHidden = !multi
        nextButton.isHidden = !multi

        fullResTask?.cancel()
        fullResTask = nil
        prefetchTask?.cancel()
        prefetchTask = nil

        if let cachedHD = fullResCache[currentIndex] {
            loadingSpinner.stopAnimation(nil)
            let transition = CATransition()
            transition.type = .fade
            transition.duration = 0.14
            transition.timingFunction = CAMediaTimingFunction(name: .easeOut)
            imageView.layer?.add(transition, forKey: "stepFade")
            imageView.image = cachedHD
            prefetchAdjacent(around: currentIndex)
            return
        }

        imageView.image = nil
        let targetTitleID = titleID
        let targetIndex = currentIndex
        let allowNet = allowNetwork
        guard !targetTitleID.isEmpty else {
            loadingSpinner.stopAnimation(nil)
            imageView.image = images.indices.contains(targetIndex) ? images[targetIndex] : nil
            return
        }
        loadingSpinner.startAnimation(nil)
        fullResTask = Task { [weak self] in
            let hd = await MetadataService.shared.loadFullResolutionScreenshot(
                for: targetTitleID,
                index: targetIndex,
                allowNetwork: allowNet
            )
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self, !self.isHidden, self.currentIndex == targetIndex, self.titleID == targetTitleID else {
                    return
                }
                self.loadingSpinner.stopAnimation(nil)
                if let hd {
                    self.fullResCache[targetIndex] = hd
                    let hdFade = CATransition()
                    hdFade.type = .fade
                    hdFade.duration = 0.14
                    hdFade.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    self.imageView.layer?.add(hdFade, forKey: "hdFade")
                    self.imageView.image = hd
                    self.prefetchAdjacent(around: targetIndex)
                } else if self.images.indices.contains(targetIndex) {
                    self.imageView.image = self.images[targetIndex]
                }
            }
        }
    }

    private func prefetchAdjacent(around index: Int) {
        guard totalCount > 1, !titleID.isEmpty else { return }
        let targetTitleID = titleID
        let allowNet = allowNetwork
        let candidates = [
            (index + 1) % totalCount,
            (index - 1 + totalCount) % totalCount,
        ].filter { $0 != index && fullResCache[$0] == nil }
        guard !candidates.isEmpty else { return }

        prefetchTask = Task { [weak self] in
            for idx in candidates {
                guard !Task.isCancelled else { return }
                let hd = await MetadataService.shared.loadFullResolutionScreenshot(
                    for: targetTitleID,
                    index: idx,
                    allowNetwork: allowNet
                )
                guard !Task.isCancelled, let hd else { continue }
                await MainActor.run {
                    guard let self, !self.isHidden, self.titleID == targetTitleID else { return }
                    self.fullResCache[idx] = hd
                }
            }
        }
    }

    override func mouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        if !imageView.frame.contains(pt) {
            onClose?()
        }
    }

    @objc private func handlePrev() {
        step(-1)
    }

    @objc private func handleNext() {
        step(1)
    }

    @objc private func handleClose() {
        onClose?()
    }
}
