import AppKit
import QuartzCore

final class ScreenshotLightboxView: NSView {
    private let imageView = NSImageView()
    private let loadingSpinner = NSProgressIndicator()
    private let counterPill = NSView()
    private let counterLabel = NSTextField(labelWithString: "")
    private let prevButton = ModalIconButton(
        symbol: "chevron.left.circle.fill",
        accessibilityDescription: "Previous Screenshot",
        pointSize: 28,
        buttonSize: 44,
        restAlpha: 0.85,
        hoverAlpha: 1.0
    )
    private let nextButton = ModalIconButton(
        symbol: "chevron.right.circle.fill",
        accessibilityDescription: "Next Screenshot",
        pointSize: 28,
        buttonSize: 44,
        restAlpha: 0.85,
        hoverAlpha: 1.0
    )
    private let closeButton = ModalIconButton(
        symbol: "xmark.circle.fill",
        accessibilityDescription: "Close Gallery",
        pointSize: 28,
        buttonSize: 36,
        restAlpha: 0.85,
        hoverAlpha: 1.0,
        toolTip: "Close (Esc)"
    )
    private let hintsStack = NSStackView()
    private var images: [NSImage] = []
    private var totalCount = 0
    private var titleID = ""
    private var allowNetwork = true
    private var fullResCache: [Int: NSImage] = [:]
    private var fullResTask: Task<Void, Never>?
    private var prefetchTask: Task<Void, Never>?
    private var currentScale: CGFloat = 1.0
    private var lastStatus: ControllerStatus?
    private var imgPrefWConstraint: NSLayoutConstraint?
    private var imgMaxWConstraint: NSLayoutConstraint?
    private var imgMaxHConstraint: NSLayoutConstraint?
    private var prevLeadingConstraint: NSLayoutConstraint?
    private var nextTrailingConstraint: NSLayoutConstraint?
    private var closeTopConstraint: NSLayoutConstraint?
    private var closeTrailingConstraint: NSLayoutConstraint?
    private var counterTopConstraint: NSLayoutConstraint?
    private var counterPadConstraints: [NSLayoutConstraint] = []
    private var hintsBottomConstraint: NSLayoutConstraint?
    private(set) var currentIndex = 0
    var onClose: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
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
        imageView.setContentHuggingPriority(.init(1), for: .horizontal)
        imageView.setContentHuggingPriority(.init(1), for: .vertical)
        imageView.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        imageView.setContentCompressionResistancePriority(.init(1), for: .vertical)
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

        prevButton.onTap = { [weak self] in self?.step(-1) }
        nextButton.onTap = { [weak self] in self?.step(1) }
        closeButton.onTap = { [weak self] in self?.onClose?() }
        addSubview(prevButton)
        addSubview(nextButton)
        addSubview(closeButton)

        hintsStack.orientation = .horizontal
        hintsStack.spacing = 24
        hintsStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hintsStack)

        let prefW = imageView.widthAnchor.constraint(equalTo: widthAnchor, constant: -180)
        prefW.priority = NSLayoutConstraint.Priority(499)
        let maxW = imageView.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -180)
        let maxH = imageView.heightAnchor.constraint(lessThanOrEqualTo: heightAnchor, constant: -160)
        let prevLead = prevButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 32)
        let nextTrail = nextButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -32)
        let closeTop = closeButton.topAnchor.constraint(equalTo: topAnchor, constant: 28)
        let closeTrail = closeButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -36)
        let cLead = counterLabel.leadingAnchor.constraint(equalTo: counterPill.leadingAnchor, constant: 14)
        let cTrail = counterLabel.trailingAnchor.constraint(equalTo: counterPill.trailingAnchor, constant: -14)
        let cTop = counterLabel.topAnchor.constraint(equalTo: counterPill.topAnchor, constant: 6)
        let cBot = counterLabel.bottomAnchor.constraint(equalTo: counterPill.bottomAnchor, constant: -6)
        let counterTop = counterPill.topAnchor.constraint(equalTo: topAnchor, constant: 28)
        let hintsBot = hintsStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -24)

        imgPrefWConstraint = prefW
        imgMaxWConstraint = maxW
        imgMaxHConstraint = maxH
        prevLeadingConstraint = prevLead
        nextTrailingConstraint = nextTrail
        closeTopConstraint = closeTop
        closeTrailingConstraint = closeTrail
        counterTopConstraint = counterTop
        counterPadConstraints = [cLead, cTrail, cTop, cBot]
        hintsBottomConstraint = hintsBot

        NSLayoutConstraint.activate([
            imageView.centerXAnchor.constraint(equalTo: centerXAnchor),
            imageView.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -10),
            maxW,
            maxH,
            prefW,
            imageView.widthAnchor.constraint(equalTo: imageView.heightAnchor, multiplier: 16.0 / 9.0),

            loadingSpinner.centerXAnchor.constraint(equalTo: imageView.centerXAnchor),
            loadingSpinner.centerYAnchor.constraint(equalTo: imageView.centerYAnchor),

            prevLead,
            prevButton.centerYAnchor.constraint(equalTo: imageView.centerYAnchor),

            nextTrail,
            nextButton.centerYAnchor.constraint(equalTo: imageView.centerYAnchor),

            closeTop,
            closeTrail,

            cLead,
            cTrail,
            cTop,
            cBot,

            counterTop,
            counterPill.centerXAnchor.constraint(equalTo: centerXAnchor),

            hintsBot,
            hintsStack.centerXAnchor.constraint(equalTo: centerXAnchor),
        ])
    }

    override func layout() {
        super.layout()
        let scale = UIScale.factor(for: bounds.size)
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale

        imageView.layer?.cornerRadius = round(16 * scale)
        imageView.layer?.borderWidth = max(1, round(scale))
        imgPrefWConstraint?.constant = -round(180 * scale)
        imgMaxWConstraint?.constant = -round(180 * scale)
        imgMaxHConstraint?.constant = -round(160 * scale)

        counterPill.layer?.cornerRadius = round(14 * scale)
        counterPill.layer?.borderWidth = max(1, round(scale))
        counterLabel.font = .monospacedDigitSystemFont(ofSize: round(15 * scale), weight: .semibold)
        if counterPadConstraints.count == 4 {
            counterPadConstraints[0].constant = round(14 * scale)
            counterPadConstraints[1].constant = -round(14 * scale)
            counterPadConstraints[2].constant = round(6 * scale)
            counterPadConstraints[3].constant = -round(6 * scale)
        }
        counterTopConstraint?.constant = round(28 * scale)

        prevButton.updateScale(scale)
        nextButton.updateScale(scale)
        closeButton.updateScale(scale)
        prevLeadingConstraint?.constant = round(32 * scale)
        nextTrailingConstraint?.constant = -round(32 * scale)
        closeTopConstraint?.constant = round(28 * scale)
        closeTrailingConstraint?.constant = -round(36 * scale)

        hintsStack.spacing = round(24 * scale)
        hintsBottomConstraint?.constant = -round(24 * scale)
        updateHints(status: lastStatus)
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
        CursorActivity.clearAllHoverStates()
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
        SoundFX.play(.hover)
        Haptics.play(.tick)
        updateContent()
    }

    func updateHints(status: ControllerStatus?) {
        lastStatus = status
        let glyphs = status?.glyphs ?? ControllerGlyphs()
        let isController = status?.connected ?? false
        let hints: [(symbol: String, controllerText: String, keyboardText: String, action: (() -> Void)?)] = [
            HintStackBuilder.item(symbol: "dpad", label: "Browse", key: "Left / Right"),
            HintStackBuilder.item(symbol: glyphs.b, label: "Close", key: "Esc") { [weak self] in
                self?.onClose?()
            },
        ]
        HintStackBuilder.populateHintStack(
            hintsStack,
            hints: hints,
            isControllerConnected: isController,
            fontSize: round(18 * currentScale),
            glyphSize: round(24 * currentScale)
        )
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
}
