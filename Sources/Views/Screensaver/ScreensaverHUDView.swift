import AppKit

final class ScreensaverHUDView: NSView {
    private let container = NSStackView()
    private let clockLabel = NSTextField(labelWithString: "")
    private let attractInfoStack = NSStackView()
    private let gameTitleLabel = NSTextField(labelWithString: "")
    private let publisherYearLabel = NSTextField(labelWithString: "")
    private let playHintRow = NSStackView()
    private let playGlyphView = NSImageView()
    private let playHintLabel = NSTextField(labelWithString: "Play")

    private var offsetXConstraint: NSLayoutConstraint?
    private var offsetYConstraint: NSLayoutConstraint?
    private var clockTimer: DispatchSourceTimer?
    private lazy var clockFormatter: DateFormatter = {
        let fmt = DateFormatter()
        fmt.timeStyle = .short
        return fmt
    }()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        clockTimer?.cancel()
        clockTimer = nil
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false

        container.orientation = .vertical
        container.alignment = .leading
        container.spacing = 4
        container.translatesAutoresizingMaskIntoConstraints = false
        addSubview(container)

        clockLabel.font = .monospacedDigitSystemFont(ofSize: 68, weight: .bold)
        clockLabel.textColor = Theme.nxWhite

        attractInfoStack.orientation = .vertical
        attractInfoStack.alignment = .leading
        attractInfoStack.spacing = 6
        attractInfoStack.wantsLayer = true
        attractInfoStack.translatesAutoresizingMaskIntoConstraints = false

        gameTitleLabel.font = .systemFont(ofSize: 32, weight: .semibold)
        gameTitleLabel.textColor = Theme.nxWhite
        gameTitleLabel.lineBreakMode = .byTruncatingTail
        gameTitleLabel.maximumNumberOfLines = 1

        publisherYearLabel.font = .systemFont(ofSize: 20, weight: .medium)
        publisherYearLabel.textColor = Theme.nxWhite.withAlphaComponent(0.75)
        publisherYearLabel.alphaValue = 0

        attractInfoStack.addArrangedSubview(gameTitleLabel)
        attractInfoStack.addArrangedSubview(publisherYearLabel)

        playGlyphView.symbolConfiguration = .init(pointSize: 20, weight: .semibold)
        playGlyphView.contentTintColor = Theme.nxWhite

        playHintLabel.font = .systemFont(ofSize: 20, weight: .medium)
        playHintLabel.textColor = Theme.nxWhite

        playHintRow.orientation = .horizontal
        playHintRow.alignment = .centerY
        playHintRow.spacing = 8
        playHintRow.addArrangedSubview(playHintLabel)
        playHintRow.addArrangedSubview(playGlyphView)

        container.addArrangedSubview(clockLabel)
        container.addArrangedSubview(attractInfoStack)
        container.addArrangedSubview(playHintRow)
        container.setCustomSpacing(10, after: clockLabel)
        container.setCustomSpacing(14, after: attractInfoStack)

        let offsetX = container.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 56)
        let offsetY = container.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -48)
        offsetXConstraint = offsetX
        offsetYConstraint = offsetY

        NSLayoutConstraint.activate([
            offsetX,
            offsetY,
            container.widthAnchor.constraint(lessThanOrEqualToConstant: 760),
            gameTitleLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 760),
            publisherYearLabel.heightAnchor.constraint(equalToConstant: 26),
        ])
    }

    func startClock() {
        updateClock()
        let seconds = Calendar.current.component(.second, from: Date())
        let delay = TimeInterval(max(1, 60 - seconds))
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(wallDeadline: .now() + delay, repeating: 60.0, leeway: .seconds(1))
        timer.setEventHandler { [weak self] in
            self?.updateClock()
        }
        clockTimer = timer
        timer.resume()
    }

    func stopClock() {
        clockTimer?.cancel()
        clockTimer = nil
    }

    private func updateClock() {
        clockLabel.stringValue = clockFormatter.string(from: Date())
    }

    func updateControllerHint(status: ControllerStatus?) {
        let glyphs = status?.glyphs ?? ControllerGlyphs()
        let connected = status?.connected ?? false
        playGlyphView.image = NSImage(
            systemSymbolName: connected ? glyphs.a : "return",
            accessibilityDescription: "Play"
        )
        playHintLabel.stringValue = "Play"
    }

    func resetForStart() {
        offsetXConstraint?.constant = 56
        offsetYConstraint?.constant = -48
        attractInfoStack.alphaValue = 1
    }

    func setPlayHintVisible(_ visible: Bool) {
        playHintRow.isHidden = !visible
    }

    func setEmptyTitle() {
        gameTitleLabel.stringValue = "nxLaunch"
        playHintRow.isHidden = true
    }

    func setGameTitle(_ title: String, animated: Bool) {
        playHintRow.isHidden = false
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.22
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                self.attractInfoStack.animator().alphaValue = 0
            } completionHandler: { [weak self] in
                Task { @MainActor in
                    guard let self else { return }
                    self.gameTitleLabel.stringValue = title
                    NSAnimationContext.runAnimationGroup { ctx in
                        ctx.duration = 0.35
                        ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                        self.attractInfoStack.animator().alphaValue = 1
                    }
                }
            }
        } else {
            attractInfoStack.alphaValue = 1
            gameTitleLabel.stringValue = title
        }
    }

    func setSubtitle(_ text: String, animated: Bool) {
        publisherYearLabel.stringValue = text
        let targetAlpha: CGFloat = text.isEmpty ? 0 : 1
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.35
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                self.publisherYearLabel.animator().alphaValue = targetAlpha
            }
        } else {
            publisherYearLabel.alphaValue = targetAlpha
        }
    }

    func clearSubtitle() {
        publisherYearLabel.stringValue = ""
        publisherYearLabel.alphaValue = 0
    }

    func shiftForBurnIn(step: Int) {
        let dx = CGFloat((step % 5) - 2) * 14
        let dy = CGFloat(((step / 2) % 3) - 1) * 10
        offsetXConstraint?.constant = 56 + dx
        offsetYConstraint?.constant = -48 + dy
    }
}
