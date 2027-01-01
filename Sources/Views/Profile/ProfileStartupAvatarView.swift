import AppKit
import QuartzCore

/// Pure floating borderless circular avatar (or `+` New Profile option) for `ProfileStartupView`.
final class ProfileStartupAvatarView: NSView, HoverResettable {
    static let baseDiameter: CGFloat = 144

    var onClick: (() -> Void)?
    var onHoverChanged: ((Bool) -> Void)?

    private let circleLayer = CALayer()
    private let imageView = NSImageView()
    private let plusIconView = NSImageView()
    private var accentColor: NSColor = ProfileAccentColor.cyan.nsColor
    private var isFocused = false
    private var distanceFromFocus = 0
    private var isHovered = false
    private var isAddOption = false
    private var currentScale: CGFloat = 1.0
    private var trackingAreaRef: NSTrackingArea?
    private var widthConstraint: NSLayoutConstraint?
    private var heightConstraint: NSLayoutConstraint?
    private var imageSizeConstraints: [NSLayoutConstraint] = []
    private var plusSizeConstraints: [NSLayoutConstraint] = []

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.masksToBounds = false
        layer?.opacity = 1.0

        circleLayer.backgroundColor = Theme.surface.withAlphaComponent(0.75).cgColor
        circleLayer.masksToBounds = true
        layer?.addSublayer(circleLayer)

        imageView.imageAlignment = .alignCenter
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(imageView)

        plusIconView.image = NSImage(systemSymbolName: "plus", accessibilityDescription: "New Profile")
        plusIconView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 44, weight: .light)
        plusIconView.contentTintColor = Theme.nxWhite
        plusIconView.imageAlignment = .alignCenter
        plusIconView.imageScaling = .scaleProportionallyUpOrDown
        plusIconView.isHidden = true
        plusIconView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(plusIconView)

        let wC = widthAnchor.constraint(equalToConstant: Self.baseDiameter)
        let hC = heightAnchor.constraint(equalToConstant: Self.baseDiameter)
        let imgSize = Self.baseDiameter - 36
        let imgW = imageView.widthAnchor.constraint(equalToConstant: imgSize)
        let imgH = imageView.heightAnchor.constraint(equalToConstant: imgSize)
        let pW = plusIconView.widthAnchor.constraint(equalToConstant: 48)
        let pH = plusIconView.heightAnchor.constraint(equalToConstant: 48)

        widthConstraint = wC
        heightConstraint = hC
        imageSizeConstraints = [imgW, imgH]
        plusSizeConstraints = [pW, pH]

        NSLayoutConstraint.activate([
            wC, hC,
            imgW, imgH,
            imageView.centerXAnchor.constraint(equalTo: centerXAnchor),
            imageView.centerYAnchor.constraint(equalTo: centerYAnchor),
            pW, pH,
            plusIconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            plusIconView.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil, bounds.width > 0 else { return }
        applyVisualState(animated: false)
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        circleLayer.frame = bounds
        circleLayer.cornerRadius = bounds.height / 2
        if let layer {
            layer.shadowPath = CGPath(ellipseIn: bounds, transform: nil)
            if bounds.width > 0, layer.animation(forKey: "avatarScale") == nil {
                layer.transform = centeredScaleTransform(isFocused ? 1.22 : 0.92)
            }
        }
        if bounds.width > 0, circleLayer.animation(forKey: "avatarBorderColor") == nil {
            circleLayer.borderWidth = max(2, round(3 * currentScale))
            circleLayer.borderColor = (isFocused ? accentColor : accentColor.withAlphaComponent(0)).cgColor
        }
        CATransaction.commit()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingAreaRef {
            removeTrackingArea(trackingAreaRef)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .cursorUpdate, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func cursorUpdate(with event: NSEvent) {
        if CursorActivity.canHover(self, with: event) {
            NSCursor.pointingHand.set()
        }
    }

    override func mouseEntered(with event: NSEvent) {
        guard CursorActivity.canHover(self, with: event) else { return }
        isHovered = true
        onHoverChanged?(true)
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        onHoverChanged?(false)
    }

    override func mouseDown(with event: NSEvent) {
        guard !CursorActivity.isHidden else { return }
        onClick?()
    }

    func clearHoverState() {
        isHovered = false
    }

    func configure(profile: PlayerProfile) {
        isAddOption = false
        accentColor = profile.accentColor.nsColor
        let avatar = ProfileAvatar.avatar(for: profile.avatarId) ?? .defaultAvatar
        imageView.image = NSImage(named: avatar.assetName)
        imageView.isHidden = false
        plusIconView.isHidden = true
        circleLayer.backgroundColor = Theme.background.withAlphaComponent(0.86).cgColor
        applyVisualState(animated: false)
    }

    func configureAsAdd() {
        isAddOption = true
        accentColor = Theme.nxWhite
        imageView.image = nil
        imageView.isHidden = true
        plusIconView.isHidden = false
        circleLayer.backgroundColor = Theme.nxWhite.withAlphaComponent(0.10).cgColor
        applyVisualState(animated: false)
    }

    func releaseCachedImage() {
        imageView.image = nil
    }

    func updateScale(_ scale: CGFloat) {
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale
        let diameter = round(Self.baseDiameter * scale)
        widthConstraint?.constant = diameter
        heightConstraint?.constant = diameter
        let imgSize = round((Self.baseDiameter - 36) * scale)
        if imageSizeConstraints.count == 2 {
            imageSizeConstraints[0].constant = imgSize
            imageSizeConstraints[1].constant = imgSize
        }
        let plusSize = round(48 * scale)
        if plusSizeConstraints.count == 2 {
            plusSizeConstraints[0].constant = plusSize
            plusSizeConstraints[1].constant = plusSize
        }
        plusIconView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: round(44 * scale), weight: .light)
        applyVisualState(animated: false)
    }

    func setFocused(_ focused: Bool, distance: Int = 0, animated: Bool = true) {
        guard focused != isFocused || distance != distanceFromFocus || !animated else { return }
        isFocused = focused
        distanceFromFocus = distance
        applyVisualState(animated: animated)
    }

    func animateSelectPop() {
        guard let layer, bounds.width > 0 else { return }
        let targetTransform = centeredScaleTransform(1.28)
        let pop = CABasicAnimation(keyPath: "transform")
        pop.fromValue = layer.presentation()?.transform ?? layer.transform
        pop.toValue = targetTransform
        pop.duration = 0.26
        pop.timingFunction = CAMediaTimingFunction(controlPoints: 0.25, 0.90, 0.35, 1.0)
        layer.add(pop, forKey: "avatarScale")
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.transform = targetTransform
        CATransaction.commit()
    }

    func fadeOutAsUnselected(duration: CFTimeInterval = 0.12) {
        guard let layer else { return }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = layer.presentation()?.opacity ?? layer.opacity
        fade.toValue = Float(0.0)
        fade.duration = duration
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(fade, forKey: "avatarUnselectedFade")
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.opacity = 0.0
        CATransaction.commit()
    }

    private func centeredScaleTransform(_ scale: CGFloat) -> CATransform3D {
        guard scale != 1.0, bounds.width > 0, bounds.height > 0 else {
            return CATransform3DIdentity
        }
        var transform = CATransform3DMakeTranslation(bounds.midX, bounds.midY, 0)
        transform = CATransform3DScale(transform, scale, scale, 1.0)
        transform = CATransform3DTranslate(transform, -bounds.midX, -bounds.midY, 0)
        return transform
    }

    private func targetOpacity(for distance: Int) -> Float {
        switch distance {
        case ...0: 1.0
        case 1: 0.78
        default: 0.50
        }
    }

    private func applyVisualState(animated: Bool) {
        guard let layer else { return }
        let targetScale: CGFloat = isFocused ? 1.22 : 0.92
        let targetTransform = centeredScaleTransform(targetScale)
        let targetAlpha = targetOpacity(for: distanceFromFocus)
        let targetBorderWidth = max(2, round(3 * currentScale))
        let targetBorderColor = (isFocused ? accentColor : accentColor.withAlphaComponent(0)).cgColor

        if animated, bounds.width > 0 {
            let scaleAnim = CABasicAnimation(keyPath: "transform")
            scaleAnim.fromValue = layer.presentation()?.transform ?? layer.transform
            scaleAnim.toValue = targetTransform
            scaleAnim.duration = ProfileStartupAnimator.selectionDuration
            scaleAnim.timingFunction = ProfileStartupAnimator.selectionCurve
            layer.add(scaleAnim, forKey: "avatarScale")

            let opacityAnim = CABasicAnimation(keyPath: "opacity")
            opacityAnim.fromValue = layer.presentation()?.opacity ?? layer.opacity
            opacityAnim.toValue = targetAlpha
            opacityAnim.duration = ProfileStartupAnimator.selectionDuration
            opacityAnim.timingFunction = ProfileStartupAnimator.selectionCurve
            layer.add(opacityAnim, forKey: "avatarOpacity")

            if isFocused {
                let borderAnim = CABasicAnimation(keyPath: "borderColor")
                borderAnim.fromValue = circleLayer.presentation()?.borderColor ?? circleLayer.borderColor
                borderAnim.toValue = targetBorderColor
                borderAnim.duration = 0.22
                borderAnim.timingFunction = CAMediaTimingFunction(name: .easeOut)
                circleLayer.add(borderAnim, forKey: "avatarBorderColor")
            } else {
                circleLayer.removeAnimation(forKey: "avatarBorderColor")
            }
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.transform = targetTransform
        layer.opacity = targetAlpha
        layer.shadowColor = NSColor.black.cgColor
        layer.shadowOpacity = 0.38
        layer.shadowRadius = round(14 * currentScale)
        layer.shadowOffset = CGSize(width: 0, height: -round(6 * currentScale))
        circleLayer.borderWidth = targetBorderWidth
        circleLayer.borderColor = targetBorderColor
        CATransaction.commit()
    }
}
