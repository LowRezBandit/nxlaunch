import AppKit
import QuartzCore

/// Top-left pill displaying the active player's avatar and name, which morphs smoothly into notifications.
final class ProfileAvatarBadgeView: NSView, HoverResettable {
    var onActivate: (() -> Void)?
    var onNotificationExpandedChanged: ((Bool) -> Void)?
    var isPresentedOverModal: (() -> Bool)?

    private let chrome = ProfilePillChrome()
    private let animator = ProfilePillAnimator()
    private let clipView = NSView()
    private let avatarContainer = NSView()
    private let imageView = NSImageView()
    private let nameLabel = NSTextField(labelWithString: "")
    private let contentStack = NSStackView()
    private let notificationView = ProfileNotificationContentView()

    private var currentProfile: PlayerProfile
    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false
    private var isFocused = false
    private var currentScale: CGFloat = 1.0
    private var maxNotificationWidth: CGFloat = 560
    private var notificationQueue = ProfileNotificationQueue()
    private let dismissTimer = ProfileNotificationTimer()
    private var activeStyle: ProfileNotificationStyle?
    private var animationGeneration = 0
    private var showsProfileWhenIdle = true

    private var heightConstraint: NSLayoutConstraint?
    private var widthConstraint: NSLayoutConstraint?
    private var avatarWidthConstraint: NSLayoutConstraint?
    private var avatarHeightConstraint: NSLayoutConstraint?
    private var stackLeadingConstraint: NSLayoutConstraint?
    private var stackTrailingConstraint: NSLayoutConstraint?
    private var notifLeadingConstraint: NSLayoutConstraint?
    private var notifTrailingConstraint: NSLayoutConstraint?
    private var imageInsetConstraints: [NSLayoutConstraint] = []

    private static let pillHeight: CGFloat = 52
    private static let avatarSize: CGFloat = 38
    private static let imageInset: CGFloat = 4
    private static let baseStackLeading: CGFloat = 7
    private static let baseStackTrailing: CGFloat = 18
    private static let baseNotifLeading: CGFloat = 16
    private static let baseNotifTrailing: CGFloat = 20

    var isShowingNotification: Bool {
        notificationQueue.isExpanded
    }

    init(profile: PlayerProfile = .defaultProfile()) {
        currentProfile = profile
        super.init(frame: .zero)
        setup()
        applyProfile(profile)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        // Timer cancels itself in its own deinit.
    }

    private func setup() {
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false

        clipView.wantsLayer = true
        clipView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(clipView)
        chrome.install(host: self, clipView: clipView)
        chrome.chromeLayer.borderWidth = 2
        chrome.chromeLayer.shadowOpacity = 0.45
        chrome.chromeLayer.shadowRadius = 8

        avatarContainer.wantsLayer = true
        avatarContainer.layer?.cornerRadius = Self.avatarSize / 2
        avatarContainer.layer?.cornerCurve = .continuous
        avatarContainer.layer?.borderWidth = 2
        avatarContainer.layer?.backgroundColor = Theme.background.cgColor
        avatarContainer.translatesAutoresizingMaskIntoConstraints = false

        imageView.imageAlignment = .alignCenter
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.translatesAutoresizingMaskIntoConstraints = false
        avatarContainer.addSubview(imageView)

        nameLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        nameLabel.textColor = Theme.nxWhite.withAlphaComponent(0.92)
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.maximumNumberOfLines = 1
        nameLabel.setContentHuggingPriority(.required, for: .horizontal)

        contentStack.wantsLayer = true
        contentStack.orientation = .horizontal
        contentStack.spacing = 10
        contentStack.alignment = .centerY
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        contentStack.addArrangedSubview(avatarContainer)
        contentStack.addArrangedSubview(nameLabel)
        clipView.addSubview(contentStack)
        clipView.addSubview(notificationView)

        let pillHeight = heightAnchor.constraint(equalToConstant: Self.pillHeight)
        let pillWidth = widthAnchor.constraint(equalToConstant: 140)
        let avatarW = avatarContainer.widthAnchor.constraint(equalToConstant: Self.avatarSize)
        let avatarH = avatarContainer.heightAnchor.constraint(equalToConstant: Self.avatarSize)
        let stackLeading = contentStack.leadingAnchor.constraint(equalTo: clipView.leadingAnchor, constant: Self.baseStackLeading)
        let stackTrailing = contentStack.trailingAnchor.constraint(lessThanOrEqualTo: clipView.trailingAnchor, constant: -Self.baseStackTrailing)
        let notifLeading = notificationView.leadingAnchor.constraint(equalTo: clipView.leadingAnchor, constant: Self.baseNotifLeading)
        let notifTrailing = notificationView.trailingAnchor.constraint(equalTo: clipView.trailingAnchor, constant: -Self.baseNotifTrailing)
        heightConstraint = pillHeight
        widthConstraint = pillWidth
        avatarWidthConstraint = avatarW
        avatarHeightConstraint = avatarH
        stackLeadingConstraint = stackLeading
        stackTrailingConstraint = stackTrailing
        notifLeadingConstraint = notifLeading
        notifTrailingConstraint = notifTrailing

        let imgLeading = imageView.leadingAnchor.constraint(equalTo: avatarContainer.leadingAnchor, constant: Self.imageInset)
        let imgTrailing = imageView.trailingAnchor.constraint(equalTo: avatarContainer.trailingAnchor, constant: -Self.imageInset)
        let imgTop = imageView.topAnchor.constraint(equalTo: avatarContainer.topAnchor, constant: Self.imageInset)
        let imgBottom = imageView.bottomAnchor.constraint(equalTo: avatarContainer.bottomAnchor, constant: -Self.imageInset)
        imageInsetConstraints = [imgLeading, imgTrailing, imgTop, imgBottom]

        NSLayoutConstraint.activate([
            pillHeight, pillWidth,
            clipView.leadingAnchor.constraint(equalTo: leadingAnchor),
            clipView.trailingAnchor.constraint(equalTo: trailingAnchor),
            clipView.topAnchor.constraint(equalTo: topAnchor),
            clipView.bottomAnchor.constraint(equalTo: bottomAnchor),
            avatarW, avatarH, imgLeading, imgTrailing, imgTop, imgBottom,
            stackLeading, stackTrailing,
            contentStack.centerYAnchor.constraint(equalTo: clipView.centerYAnchor),
            notifLeading, notifTrailing,
            notificationView.centerYAnchor.constraint(equalTo: clipView.centerYAnchor),
            notificationView.topAnchor.constraint(greaterThanOrEqualTo: clipView.topAnchor),
            notificationView.bottomAnchor.constraint(lessThanOrEqualTo: clipView.bottomAnchor),
        ])

        applyVisualState()
    }

    func updateLayout(for viewportSize: CGSize, maxNotificationWidth: CGFloat? = nil) {
        guard viewportSize.width > 0, viewportSize.height > 0 else { return }
        let scale = UIScale.factor(for: viewportSize)
        if let maxNotificationWidth {
            self.maxNotificationWidth = max(round(240 * scale), maxNotificationWidth)
        } else {
            self.maxNotificationWidth = floor(min(viewportSize.width * 0.56, 620 * scale))
        }
        guard abs(scale - currentScale) > 0.01 else {
            widthConstraint?.constant = notificationQueue.isExpanded ? notificationTargetWidth() : idleProfileWidth()
            return
        }
        currentScale = scale

        let height = round(Self.pillHeight * scale)
        let avatarSize = round(Self.avatarSize * scale)
        let borderWidth = max(1.5, round(2 * scale * 2) / 2)
        let inset = round(Self.imageInset * scale)
        heightConstraint?.constant = height
        chrome.chromeLayer.borderWidth = borderWidth
        chrome.chromeLayer.shadowRadius = round(8 * scale)
        avatarWidthConstraint?.constant = avatarSize
        avatarHeightConstraint?.constant = avatarSize
        avatarContainer.layer?.cornerRadius = avatarSize / 2
        avatarContainer.layer?.borderWidth = borderWidth
        if imageInsetConstraints.count == 4 {
            imageInsetConstraints[0].constant = inset
            imageInsetConstraints[1].constant = -inset
            imageInsetConstraints[2].constant = inset
            imageInsetConstraints[3].constant = -inset
        }
        nameLabel.font = .systemFont(ofSize: round(17 * scale), weight: .semibold)
        contentStack.spacing = round(10 * scale)
        stackLeadingConstraint?.constant = round(Self.baseStackLeading * scale)
        stackTrailingConstraint?.constant = -round(Self.baseStackTrailing * scale)
        notifLeadingConstraint?.constant = round(Self.baseNotifLeading * scale)
        notifTrailingConstraint?.constant = -round(Self.baseNotifTrailing * scale)
        notificationView.updateScale(scale)

        widthConstraint?.constant = notificationQueue.isExpanded ? notificationTargetWidth() : idleProfileWidth()
    }

    // MARK: - Profile State

    func setProfile(_ profile: PlayerProfile) {
        currentProfile = profile
        applyProfile(profile)
    }

    func setAvatar(_ avatar: ProfileAvatar) {
        currentProfile.avatarId = avatar.id
        applyProfile(currentProfile)
    }

    private func applyProfile(_ profile: PlayerProfile) {
        let avatar = profile.avatar
        nameLabel.stringValue = profile.name
        if !notificationQueue.isExpanded {
            toolTip = "\(profile.name) (Player \(profile.slot))"
            widthConstraint?.constant = idleProfileWidth()
        }
        imageView.setAccessibilityLabel("\(profile.name), \(avatar.displayName)")
        avatarContainer.layer?.borderColor = profile.accentColor.nsColor.withAlphaComponent(0.90).cgColor
        reloadImage()
        applyVisualState()
    }

    func setProfileVisible(_ visible: Bool) {
        guard showsProfileWhenIdle != visible else { return }
        showsProfileWhenIdle = visible
        guard !notificationQueue.isExpanded else { return }
        if visible {
            isHidden = false
            contentStack.isHidden = false
            contentStack.layer?.resetMorph(opacity: 1)
            notificationView.isHidden = true
            notificationView.layer?.resetMorph(opacity: 0)
            animator.resetPillOpacity(host: self, to: 1)
            widthConstraint?.constant = idleProfileWidth()
            applyVisualState()
        } else {
            isHidden = true
            animator.resetPillOpacity(host: self, to: 0)
        }
    }

    func setFocused(_ focused: Bool) {
        guard isFocused != focused else { return }
        isFocused = focused
        applyVisualState()
    }

    func pulseSelection() {
        guard let layer, !notificationQueue.isExpanded else { return }
        let midX = bounds.midX
        let midY = bounds.midY
        guard midX > 0, midY > 0 else { return }

        var popped = CATransform3DIdentity
        popped = CATransform3DTranslate(popped, midX, midY, 0)
        popped = CATransform3DScale(popped, 1.07, 1.07, 1)
        popped = CATransform3DTranslate(popped, -midX, -midY, 0)

        let anim = CAKeyframeAnimation(keyPath: "transform")
        anim.values = [CATransform3DIdentity, popped, CATransform3DIdentity]
        anim.keyTimes = [0, 0.35, 1.0]
        anim.duration = 0.28
        anim.timingFunctions = [
            CAMediaTimingFunction(name: .easeOut),
            CAMediaTimingFunction(name: .easeInEaseOut),
        ]
        layer.add(anim, forKey: "profilePulse")
    }

    func releaseCachedImage() {
        imageView.image = nil
    }

    func reloadImage() {
        imageView.image = NSImage(named: currentProfile.avatar.assetName)
    }

    // MARK: - Notifications

    func enqueueNotification(
        _ message: String,
        symbol: String? = nil,
        style: ToastStyle = .info,
        duration: TimeInterval = 2.6
    ) {
        let item = ProfilePillNotification(
            content: .message(text: message, symbol: symbol, style: style),
            duration: duration
        )
        handleEnqueue(item)
    }

    func enqueueProfileNotification(_ message: String, profile: PlayerProfile, duration: TimeInterval = 2.6) {
        let item = ProfilePillNotification(
            content: .profile(text: message, profile: profile),
            duration: duration
        )
        handleEnqueue(item)
    }

    private func handleEnqueue(_ item: ProfilePillNotification) {
        switch notificationQueue.enqueue(item) {
        case let .present(active):
            presentNotification(active, fromIdle: true)
        case let .resetTimer(active):
            if let duration = active.duration {
                scheduleDismiss(after: duration)
            }
            notificationView.animateIconArrival()
        case .queued, .ignored:
            break
        }
    }

    func setScanningNotification(_ scanning: Bool) {
        switch notificationQueue.setScanning(scanning) {
        case let .present(item):
            presentNotification(item, fromIdle: true)
        case let .advance(next):
            presentNotification(next, fromIdle: false)
        case .collapse:
            collapseToProfile()
        case .queued, .unchanged:
            break
        }
    }

    func dismissCurrentNotification() {
        guard notificationQueue.isExpanded else { return }
        cancelDismissTimer()
        if let next = notificationQueue.advance() {
            presentNotification(next, fromIdle: false)
        } else {
            collapseToProfile()
        }
    }

    func clearNotifications(animated: Bool = true) {
        cancelDismissTimer()
        let wasExpanded = notificationQueue.clearAll()
        notificationView.stopSpinner()
        guard wasExpanded else { return }
        if animated {
            collapseToProfile()
            return
        }
        animationGeneration += 1
        activeStyle = nil
        toolTip = "\(currentProfile.name) (Player \(currentProfile.slot))"
        notificationView.isHidden = true
        notificationView.layer?.resetMorph(opacity: 0)
        if showsProfileWhenIdle {
            isHidden = false
            contentStack.isHidden = false
            contentStack.layer?.resetMorph(opacity: 1)
            animator.resetPillOpacity(host: self, to: 1)
        } else {
            isHidden = true
            contentStack.isHidden = true
            contentStack.layer?.resetMorph(opacity: 0)
            animator.resetPillOpacity(host: self, to: 0)
        }
        widthConstraint?.constant = idleProfileWidth()
        layoutSubtreeIfNeeded()
        superview?.layoutSubtreeIfNeeded()
        chrome.layout(bounds: bounds)
        applyVisualState()
        onNotificationExpandedChanged?(false)
    }

    private func makeAnimationContext() -> ProfilePillAnimator.Context {
        ProfilePillAnimator.Context(
            host: self, chrome: chrome, contentStack: contentStack,
            notificationView: notificationView, nameLabel: nameLabel,
            currentScale: currentScale, showsProfileWhenIdle: showsProfileWhenIdle,
            overModal: isPresentedOverModal?() ?? false,
            applyWidth: { [weak self] width in self?.widthConstraint?.constant = width }
        )
    }

    private func presentNotification(_ item: ProfilePillNotification, fromIdle: Bool) {
        cancelDismissTimer()
        animationGeneration += 1
        let token = animationGeneration
        let context = makeAnimationContext()

        if fromIdle {
            let style = notificationView.apply(item.content)
            activeStyle = style
            toolTip = "\(notificationView.currentToolTip) (click to dismiss)"
            onNotificationExpandedChanged?(true)
            let fromWidth: CGFloat = if !showsProfileWhenIdle {
                round(Self.pillHeight * currentScale)
            } else if chrome.presentedWidth > 0 {
                chrome.presentedWidth
            } else {
                idleProfileWidth()
            }
            animator.expand(
                context: context,
                style: style,
                fromWidth: fromWidth,
                targetWidth: notificationTargetWidth(),
                isCurrent: { [weak self] in self?.animationGeneration == token }
            )
        } else {
            animator.swap(
                context: context,
                applyNext: { [weak self] in
                    guard let self else {
                        return (
                            style: ProfileNotificationStyle(
                                borderColor: NSColor(white: 1.0, alpha: 0.24).cgColor,
                                shadowColor: NSColor.black.cgColor,
                                shadowOpacity: 0.60
                            ),
                            targetWidth: 0
                        )
                    }
                    let style = notificationView.apply(item.content)
                    activeStyle = style
                    toolTip = "\(notificationView.currentToolTip) (click to dismiss)"
                    return (style: style, targetWidth: notificationTargetWidth())
                },
                isCurrent: { [weak self] in self?.animationGeneration == token }
            )
        }

        announceForVoiceOver(item.content)
        if let duration = item.duration {
            scheduleDismiss(after: duration)
        }
    }

    private func collapseToProfile() {
        cancelDismissTimer()
        animationGeneration += 1
        let token = animationGeneration
        let fromWidth = chrome.presentedWidth > 0 ? chrome.presentedWidth : bounds.width
        activeStyle = nil
        toolTip = "\(currentProfile.name) (Player \(currentProfile.slot))"
        let context = makeAnimationContext()

        animator.collapse(
            context: context,
            idle: idleChromeAppearance(),
            fromWidth: fromWidth,
            targetWidth: idleProfileWidth(),
            isCurrent: { [weak self] in self?.animationGeneration == token },
            onComplete: { [weak self] in
                guard let self else { return }
                notificationView.stopSpinner()
                notificationView.isHidden = true
                if showsProfileWhenIdle {
                    isHidden = false
                    contentStack.isHidden = false
                    contentStack.layer?.resetMorph(opacity: 1)
                    animator.resetPillOpacity(host: self, to: 1)
                } else {
                    isHidden = true
                    contentStack.isHidden = true
                    contentStack.layer?.resetMorph(opacity: 0)
                    animator.resetPillOpacity(host: self, to: 0)
                }
                applyVisualState()
                onNotificationExpandedChanged?(false)
            }
        )
    }

    // MARK: - Dismiss Timer (with hover-to-pause)

    private func scheduleDismiss(after duration: TimeInterval) {
        dismissTimer.schedule(after: duration, isPaused: isHovered) { [weak self] in
            self?.dismissCurrentNotification()
        }
    }

    private func pauseDismissTimerIfNeeded() {
        guard notificationQueue.isExpanded else { return }
        dismissTimer.pauseIfRunning()
    }

    private func resumeDismissTimerIfNeeded() {
        guard notificationQueue.isExpanded else { return }
        dismissTimer.resumeIfPaused { [weak self] in
            self?.dismissCurrentNotification()
        }
    }

    private func cancelDismissTimer() {
        dismissTimer.cancel()
    }

    private func announceForVoiceOver(_ content: ProfilePillNotification.Content) {
        let priority: NSAccessibilityPriorityLevel = content.isError ? .high : .medium
        NSAccessibility.post(
            element: self,
            notification: .announcementRequested,
            userInfo: [
                .announcement: content.accessibilityMessage,
                .priority: priority.rawValue,
            ]
        )
    }

    // MARK: - Sizing & Chrome

    func idleProfileWidth() -> CGFloat {
        let lead = round(Self.baseStackLeading * currentScale)
        let trail = round(Self.baseStackTrailing * currentScale)
        let avatar = round(Self.avatarSize * currentScale)
        let spacing = round(10 * currentScale)
        let font = nameLabel.font ?? .systemFont(ofSize: round(17 * currentScale), weight: .semibold)
        let text = ceil((nameLabel.stringValue as NSString).size(withAttributes: [.font: font]).width)
        return ceil(lead + avatar + spacing + text + trail + ceil(4 * currentScale))
    }

    private func notificationTargetWidth() -> CGFloat {
        notificationView.layoutSubtreeIfNeeded()
        let lead = round(Self.baseNotifLeading * currentScale)
        let trail = round(Self.baseNotifTrailing * currentScale)
        let contentWidth = ceil(notificationView.fittingSize.width)
        let raw = ceil(lead + contentWidth + trail + ceil(2 * currentScale))
        return min(max(raw, idleProfileWidth()), maxNotificationWidth)
    }

    private func idleChromeAppearance() -> ProfilePillAnimator.IdleAppearance {
        let highlighted = isFocused || isHovered
        let accent = currentProfile.accentColor.nsColor
        let borderColor = if isFocused {
            accent.withAlphaComponent(0.95).cgColor
        } else if isHovered {
            Theme.nxWhite.withAlphaComponent(0.35).cgColor
        } else {
            Theme.subtleBorder.cgColor
        }
        return ProfilePillAnimator.IdleAppearance(
            backgroundColor: Theme.surface.withAlphaComponent(highlighted ? 0.98 : 0.85).cgColor,
            borderColor: borderColor,
            textColor: highlighted ? .white : Theme.nxWhite.withAlphaComponent(0.90),
            shadowColor: NSColor.black.cgColor,
            shadowOpacity: isFocused ? 0.65 : (isHovered ? 0.55 : 0.45),
            shadowRadius: round((isFocused ? 14 : (isHovered ? 10 : 8)) * currentScale)
        )
    }

    private func applyVisualState() {
        guard !notificationQueue.isExpanded else {
            let baseBorder = activeStyle?.borderColor ?? NSColor(white: 1.0, alpha: 0.24).cgColor
            chrome.chromeLayer.borderColor = isHovered
                ? Theme.nxWhite.withAlphaComponent(0.55).cgColor
                : baseBorder
            return
        }
        let idle = idleChromeAppearance()
        chrome.chromeLayer.backgroundColor = idle.backgroundColor
        chrome.chromeLayer.borderColor = idle.borderColor
        nameLabel.textColor = idle.textColor
        chrome.chromeLayer.shadowColor = idle.shadowColor
        chrome.chromeLayer.shadowOpacity = idle.shadowOpacity
        chrome.chromeLayer.shadowRadius = idle.shadowRadius
    }

    override func layout() {
        super.layout()
        chrome.layout(bounds: bounds)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds, options: [.mouseEnteredAndExited, .cursorUpdate, .activeInKeyWindow, .inVisibleRect],
            owner: self, userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        isHovered = true
        pauseDismissTimerIfNeeded()
        applyVisualState()
    }

    override func mouseExited(with event: NSEvent) {
        clearHoverState()
    }

    func clearHoverState() {
        guard isHovered else { return }
        isHovered = false
        resumeDismissTimerIfNeeded()
        applyVisualState()
    }

    override func cursorUpdate(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        NSCursor.pointingHand.set()
    }

    override func mouseDown(with event: NSEvent) {
        if notificationQueue.isExpanded {
            dismissCurrentNotification()
            return
        }
        onActivate?()
    }
}
