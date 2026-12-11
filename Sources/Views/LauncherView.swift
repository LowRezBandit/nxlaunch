import AppKit
import IOKit.ps
import Network
import QuartzCore

enum Theme {
    static let background = NSColor(srgbRed: 0.055, green: 0.055, blue: 0.063, alpha: 1.0)
    static let surface = NSColor(srgbRed: 0.105, green: 0.105, blue: 0.118, alpha: 1.0)
    static let cream = NSColor(srgbRed: 1.0, green: 0.94, blue: 0.84, alpha: 1.0)
    static let nxCyan = NSColor(srgbRed: 0x48 / 255.0, green: 0xBF / 255.0, blue: 0xE3 / 255.0, alpha: 1.0)
    static let nxWhite = NSColor(srgbRed: 0xF8 / 255.0, green: 0xF9 / 255.0, blue: 0xFA / 255.0, alpha: 1.0)
    static let mutedText = NSColor(white: 1.0, alpha: 0.55)
    static let subtleBorder = NSColor(white: 1.0, alpha: 0.10)
    static let lowBattery = NSColor(srgbRed: 1.0, green: 0.62, blue: 0.25, alpha: 1.0)
}

private extension NSColor {
    func withBrightnessFactor(_ factor: CGFloat) -> NSColor {
        let srgb = usingColorSpace(.sRGB) ?? self
        return NSColor(
            hue: srgb.hueComponent,
            saturation: srgb.saturationComponent,
            brightness: max(0, min(1, srgb.brightnessComponent * factor)),
            alpha: 1.0
        )
    }
}

extension NSImage {
    func averageColor() -> NSColor? {
        var rect = NSRect(origin: .zero, size: size)
        guard let cg = cgImage(forProposedRect: &rect, context: nil, hints: nil) else {
            return nil
        }
        var pixel = [UInt8](repeating: 0, count: 4)
        guard
            let ctx = CGContext(
                data: &pixel,
                width: 1,
                height: 1,
                bitsPerComponent: 8,
                bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return NSColor(
            red: CGFloat(pixel[0]) / 255.0,
            green: CGFloat(pixel[1]) / 255.0,
            blue: CGFloat(pixel[2]) / 255.0,
            alpha: 1.0
        )
    }

    /// Extracts a saturated, luminous accent color for selection borders and glows.
    func vibrantAccentColor() -> NSColor? {
        var rect = NSRect(origin: .zero, size: size)
        guard let cg = cgImage(forProposedRect: &rect, context: nil, hints: nil) else {
            return nil
        }
        let sampleSize = 16
        var pixels = [UInt8](repeating: 0, count: sampleSize * sampleSize * 4)
        guard
            let ctx = CGContext(
                data: &pixels,
                width: sampleSize,
                height: sampleSize,
                bitsPerComponent: 8,
                bytesPerRow: sampleSize * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { return averageColor() }
        ctx.interpolationQuality = .medium
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: sampleSize, height: sampleSize))

        var weightedR: CGFloat = 0
        var weightedG: CGFloat = 0
        var weightedB: CGFloat = 0
        var totalWeight: CGFloat = 0

        for i in stride(from: 0, to: pixels.count, by: 4) {
            let a = CGFloat(pixels[i + 3]) / 255.0
            guard a > 0.25 else { continue }
            let r = min(1.0, CGFloat(pixels[i]) / 255.0 / a)
            let g = min(1.0, CGFloat(pixels[i + 1]) / 255.0 / a)
            let b = min(1.0, CGFloat(pixels[i + 2]) / 255.0 / a)
            let color = NSColor(srgbRed: r, green: g, blue: b, alpha: 1.0)
            let sat = color.saturationComponent
            let bri = color.brightnessComponent
            // Skip near-black, near-white, and neutral grey pixels when vivid hues exist
            guard sat > 0.14, bri > 0.12, bri < 0.96 else { continue }
            let weight = pow(sat, 1.8) * (0.4 + 0.6 * bri)
            weightedR += r * weight
            weightedG += g * weight
            weightedB += b * weight
            totalWeight += weight
        }

        let base: NSColor
        if totalWeight > 0 {
            base = NSColor(
                srgbRed: weightedR / totalWeight,
                green: weightedG / totalWeight,
                blue: weightedB / totalWeight,
                alpha: 1.0
            )
        } else if let avg = averageColor()?.usingColorSpace(.sRGB) {
            base = avg
        } else {
            return nil
        }

        let srgb = base.usingColorSpace(.sRGB) ?? base
        let hue = srgb.hueComponent
        let sat = srgb.saturationComponent
        let bri = srgb.brightnessComponent

        if sat <= 0.08 {
            return NSColor(
                hue: hue,
                saturation: sat,
                brightness: min(0.92, max(0.68, bri)),
                alpha: 1.0
            )
        }
        let boostedSat = min(1.0, max(sat * 1.35, 0.58))
        let liftedBri = min(0.95, max(0.68, bri))
        return NSColor(hue: hue, saturation: boostedSat, brightness: liftedBri, alpha: 1.0)
    }

    /// Crops transparent outer margins so icon artwork fills its bounds edge-to-edge.
    func trimmedToOpaqueBounds() -> NSImage {
        var rect = NSRect(origin: .zero, size: size)
        guard let cg = cgImage(forProposedRect: &rect, context: nil, hints: nil) else {
            return self
        }
        let sampleSize = 256
        var pixels = [UInt8](repeating: 0, count: sampleSize * sampleSize * 4)
        guard
            let ctx = CGContext(
                data: &pixels,
                width: sampleSize,
                height: sampleSize,
                bitsPerComponent: 8,
                bytesPerRow: sampleSize * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { return self }
        ctx.interpolationQuality = .low
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: sampleSize, height: sampleSize))

        func scanBounds(threshold: UInt8) -> (minX: Int, maxX: Int, minY: Int, maxY: Int)? {
            var minX = sampleSize
            var maxX = -1
            var minY = sampleSize
            var maxY = -1
            for y in 0 ..< sampleSize {
                let rowOffset = y * sampleSize * 4
                for x in 0 ..< sampleSize {
                    if pixels[rowOffset + x * 4 + 3] > threshold {
                        if x < minX {
                            minX = x
                        }
                        if x > maxX {
                            maxX = x
                        }
                        if y < minY {
                            minY = y
                        }
                        if y > maxY {
                            maxY = y
                        }
                    }
                }
            }
            guard maxX >= minX, maxY >= minY else { return nil }
            return (minX, maxX, minY, maxY)
        }

        // Prefer opaque body (>180) to ignore soft drop shadows; fall back for translucent icons
        guard let bounds = scanBounds(threshold: 180) ?? scanBounds(threshold: 32) else {
            return self
        }
        if bounds.minX == 0 && bounds.minY == 0
            && bounds.maxX == sampleSize - 1 && bounds.maxY == sampleSize - 1
        {
            return self
        }

        let scaleX = CGFloat(cg.width) / CGFloat(sampleSize)
        let scaleY = CGFloat(cg.height) / CGFloat(sampleSize)
        let cropRect = CGRect(
            x: floor(CGFloat(bounds.minX) * scaleX),
            y: floor(CGFloat(bounds.minY) * scaleY),
            width: ceil(CGFloat(bounds.maxX - bounds.minX + 1) * scaleX),
            height: ceil(CGFloat(bounds.maxY - bounds.minY + 1) * scaleY)
        ).intersection(CGRect(x: 0, y: 0, width: cg.width, height: cg.height))

        guard !cropRect.isEmpty, let cropped = cg.cropping(to: cropRect) else {
            return self
        }
        return NSImage(cgImage: cropped, size: NSSize(width: cropped.width, height: cropped.height))
    }

    /// Center-crops near-square images to 1:1 for edge-to-edge fill; leaves wider/taller logos uncropped.
    func aspectFilledSquareIfNearSquare(
        maxRatio: CGFloat = 1.2
    ) -> (image: NSImage, isNearSquare: Bool) {
        var rect = NSRect(origin: .zero, size: size)
        guard let cg = cgImage(forProposedRect: &rect, context: nil, hints: nil) else {
            return (self, true)
        }
        let w = CGFloat(cg.width)
        let h = CGFloat(cg.height)
        guard w > 0, h > 0 else { return (self, true) }
        guard max(w / h, h / w) <= maxRatio else { return (self, false) }

        let side = min(cg.width, cg.height)
        guard side > 0, cg.width != cg.height else { return (self, true) }
        let cropRect = CGRect(
            x: floor(CGFloat(cg.width - side) / 2.0),
            y: floor(CGFloat(cg.height - side) / 2.0),
            width: CGFloat(side),
            height: CGFloat(side)
        )
        guard let cropped = cg.cropping(to: cropRect) else { return (self, true) }
        return (NSImage(cgImage: cropped, size: NSSize(width: side, height: side)), true)
    }
}

final class GameCardView: NSView {
    private static let highlightBorderWidth: CGFloat = 4.0

    let entry: GameEntry
    private let cardBox = NSView()
    private let borderContainerLayer = CALayer()
    private let borderMaskLayer = CALayer()
    private let borderGradientLayer = CAGradientLayer()
    private let imageView = NSImageView()
    private let titleClipView = NSView()
    private let titleLabel = NSTextField(labelWithString: "")
    private var isSelected = false
    private var isHovered = false
    private var shelfLift = false
    private var heroZoom = false
    private var useNeutralBorder = false
    private var trackingAreaRef: NSTrackingArea?
    private var cachedBorderColor: NSColor?
    private var cachedAverageColor: NSColor?
    private var iconLoadTask: Task<Void, Never>?
    var onSelect: (() -> Void)?
    var onActivate: (() -> Void)?
    var onOptions: (() -> Void)?
    var onIconLoaded: (() -> Void)?

    var currentImage: NSImage? {
        imageView.image
    }

    init(entry: GameEntry) {
        self.entry = entry
        super.init(frame: .zero)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    deinit {
        iconLoadTask?.cancel()
    }

    private func setup() {
        wantsLayer = true

        cardBox.wantsLayer = true
        cardBox.layer?.backgroundColor = NSColor.clear.cgColor
        cardBox.layer?.cornerCurve = .continuous
        cardBox.layer?.masksToBounds = true

        borderMaskLayer.backgroundColor = nil
        borderMaskLayer.borderWidth = Self.highlightBorderWidth
        borderMaskLayer.borderColor = NSColor.white.cgColor
        borderMaskLayer.cornerCurve = .continuous

        borderGradientLayer.type = .conic
        borderGradientLayer.startPoint = CGPoint(x: 0.5, y: 0.5)
        borderGradientLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        borderGradientLayer.locations = [0.0, 0.125, 0.25, 0.375, 0.5, 0.625, 0.75, 0.875, 1.0]

        borderContainerLayer.opacity = 0
        borderContainerLayer.mask = borderMaskLayer
        borderContainerLayer.addSublayer(borderGradientLayer)

        imageView.wantsLayer = true
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.layer?.cornerCurve = .continuous
        imageView.layer?.masksToBounds = true
        cardBox.addSubview(imageView)
        cardBox.layer?.addSublayer(borderContainerLayer)
        addSubview(cardBox)

        titleClipView.wantsLayer = true
        titleClipView.layer?.masksToBounds = true
        titleClipView.layer?.opacity = 0
        addSubview(titleClipView)

        titleLabel.wantsLayer = true
        titleLabel.stringValue = entry.title
        titleLabel.font = .systemFont(ofSize: 21, weight: .semibold)
        titleLabel.textColor = Theme.nxWhite
        titleLabel.alignment = .center
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1
        titleClipView.addSubview(titleLabel)

        loadIcon()
    }

    private var selectedScale: CGFloat {
        if heroZoom {
            return 1.50
        }
        return shelfLift ? 1.12 : 1.07
    }

    override func layout() {
        super.layout()
        let maxScale: CGFloat = heroZoom ? 1.12 : selectedScale
        let baseSize = max(48, min(bounds.width / maxScale, bounds.height / maxScale))
        let fontSize = min(24, max(15, round(baseSize * 0.115)))
        let titleH = ceil(fontSize * 1.35)
        let minGap = max(12, round(baseSize * 0.065))
        let iconSize = max(
            48, floor(min(bounds.width / maxScale, (bounds.height - titleH - minGap) / maxScale))
        )
        let scaleExpand = ceil(iconSize * (maxScale - 1) / 2)
        let boxX = floor((bounds.width - iconSize) / 2)
        let boxY = titleH + minGap + scaleExpand

        titleLabel.font = .systemFont(ofSize: fontSize, weight: .semibold)

        cardBox.frame = NSRect(x: boxX, y: boxY, width: iconSize, height: iconSize)

        // CALayer borders draw inward, so inset by border width + equal padding
        let borderWidth = min(5.0, max(2.5, round(iconSize * 0.022 * 2) / 2))
        let inset = borderWidth * 2
        let imageSize = max(0, iconSize - inset * 2)
        // Match nxCompile's 185.4 / 824 = 0.225 squircle ratio with concentric outer ring corners
        let imageRadius = imageSize * 0.225
        let outerRadius = imageRadius + inset
        cardBox.layer?.cornerRadius = outerRadius
        imageView.frame = cardBox.bounds.insetBy(dx: inset, dy: inset)
        imageView.layer?.cornerRadius = imageRadius

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        borderContainerLayer.frame = cardBox.bounds
        borderMaskLayer.frame = cardBox.bounds
        borderMaskLayer.borderWidth = borderWidth
        borderMaskLayer.cornerRadius = outerRadius
        // Oversize by sqrt(2) so 360-degree rotation never exposes corners
        let diag = ceil(iconSize * 1.45)
        borderGradientLayer.bounds = CGRect(x: 0, y: 0, width: diag, height: diag)
        borderGradientLayer.position = CGPoint(
            x: cardBox.bounds.midX,
            y: cardBox.bounds.midY
        )
        CATransaction.commit()

        titleClipView.isHidden = heroZoom
        titleClipView.frame = NSRect(x: 4, y: 0, width: max(0, bounds.width - 8), height: titleH)
        updateTitleMarquee()
        applySelectionTransform(animated: false)
    }

    func setSelected(_ selected: Bool, shelfLift: Bool = false, heroZoom: Bool = false, animated: Bool) {
        guard selected != isSelected || shelfLift != self.shelfLift || heroZoom != self.heroZoom else { return }
        let shelfChanged = shelfLift != self.shelfLift || heroZoom != self.heroZoom
        isSelected = selected
        self.shelfLift = shelfLift
        self.heroZoom = heroZoom
        layer?.zPosition = selected ? 10 : 0
        if selected, let parent = superview {
            parent.addSubview(self, positioned: .above, relativeTo: nil)
        }
        if shelfChanged {
            titleClipView.isHidden = heroZoom
            needsLayout = true
        }
        applySelectionTransform(animated: animated)
        updateTitleMarquee()
    }

    func setUseNeutralBorder(_ neutral: Bool, animated: Bool) {
        guard neutral != useNeutralBorder else { return }
        useNeutralBorder = neutral
        if isSelected {
            applySelectionTransform(animated: animated)
        }
    }

    func restoreSelectionTransform(animated: Bool) {
        applySelectionTransform(animated: animated)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        if !isSelected {
            applySelectionTransform(animated: true)
        }
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        if !isSelected {
            applySelectionTransform(animated: true)
        }
    }

    override func mouseDown(with event: NSEvent) {
        onSelect?()
        if event.clickCount >= 2 {
            onActivate?()
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        onSelect?()
        let menu = NSMenu()
        let launchItem = NSMenuItem(
            title: "Launch \(entry.title)", action: #selector(handleContextLaunch), keyEquivalent: ""
        )
        launchItem.target = self
        let optionsItem = NSMenuItem(
            title: "Game Options…", action: #selector(handleContextOptions), keyEquivalent: ""
        )
        optionsItem.target = self
        let revealItem = NSMenuItem(
            title: "Show in Finder", action: #selector(handleContextReveal), keyEquivalent: ""
        )
        revealItem.target = self
        menu.addItem(launchItem)
        menu.addItem(optionsItem)
        menu.addItem(revealItem)
        return menu
    }

    @objc private func handleContextLaunch() {
        onActivate?()
    }

    @objc private func handleContextOptions() {
        onOptions?()
    }

    @objc private func handleContextReveal() {
        NSWorkspace.shared.activateFileViewerSelecting([entry.appURL])
    }

    func pressIn() {
        let size = cardBox.bounds.size
        let scale: CGFloat = 0.97
        let liftY: CGFloat = (isSelected && shelfLift) ? 4 : 0
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.06
            ctx.allowsImplicitAnimation = true
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            cardBox.layer?.setAffineTransform(
                CGAffineTransform(
                    translationX: size.width * (1 - scale) / 2,
                    y: size.height * (1 - scale) / 2 + liftY
                )
                .scaledBy(x: scale, y: scale)
            )
        }
    }

    private func updateTitleMarquee() {
        titleLabel.layer?.removeAnimation(forKey: "marquee")
        let clipBounds = titleClipView.bounds
        guard clipBounds.width > 0 else { return }

        titleLabel.alignment = .left
        titleLabel.lineBreakMode = .byClipping
        let textWidth = ceil(titleLabel.fittingSize.width)
        let overflow = textWidth - clipBounds.width

        guard isSelected, overflow > 0 else {
            titleLabel.alignment = .center
            titleLabel.lineBreakMode = .byTruncatingTail
            titleLabel.frame = clipBounds
            titleClipView.layer?.mask = nil
            return
        }

        let edgePad = min(14, floor(clipBounds.width * 0.10))
        let scrollDistance = overflow + edgePad * 2
        titleLabel.alignment = .left
        titleLabel.lineBreakMode = .byClipping
        titleLabel.frame = NSRect(x: edgePad, y: 0, width: textWidth, height: clipBounds.height)

        // Soft horizontal edge fade so clipped characters don't hard-chop while scrolling
        let fadeMask = CAGradientLayer()
        fadeMask.frame = clipBounds
        fadeMask.startPoint = CGPoint(x: 0, y: 0.5)
        fadeMask.endPoint = CGPoint(x: 1, y: 0.5)
        let edge = edgePad / clipBounds.width
        fadeMask.colors = [
            NSColor.clear.cgColor,
            NSColor.white.cgColor,
            NSColor.white.cgColor,
            NSColor.clear.cgColor,
        ]
        fadeMask.locations = [0, NSNumber(value: edge), NSNumber(value: 1 - edge), 1]
        titleClipView.layer?.mask = fadeMask

        let pauseStart = 0.7
        let scrollOut = max(1.0, Double(scrollDistance) / 48.0)
        let pauseEnd = 1.0
        let scrollBack = max(0.7, scrollOut * 0.65)
        let total = pauseStart + scrollOut + pauseEnd + scrollBack

        let anim = CAKeyframeAnimation(keyPath: "transform.translation.x")
        anim.values = [0, 0, -scrollDistance, -scrollDistance, 0]
        anim.keyTimes = [
            0,
            NSNumber(value: pauseStart / total),
            NSNumber(value: (pauseStart + scrollOut) / total),
            NSNumber(value: (pauseStart + scrollOut + pauseEnd) / total),
            1,
        ]
        let ease = CAMediaTimingFunction(name: .easeInEaseOut)
        let linear = CAMediaTimingFunction(name: .linear)
        anim.timingFunctions = [linear, ease, linear, ease]
        anim.duration = total
        anim.repeatCount = .infinity
        titleLabel.layer?.add(anim, forKey: "marquee")
    }

    private func applySelectionTransform(animated: Bool) {
        let scale: CGFloat = isSelected ? selectedScale : (isHovered ? 1.02 : 1.0)
        let liftY: CGFloat = (isSelected && shelfLift) ? 4 : 0
        let highlight = useNeutralBorder ? Theme.nxWhite : (cachedBorderColor ?? Theme.cream)
        let midStep = highlight.withBrightnessFactor(0.74)
        let deepStep = highlight.withBrightnessFactor(0.48)
        let selectedBorder = highlight.cgColor
        titleLabel.textColor = Theme.nxWhite
        let size = cardBox.bounds.size

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        borderGradientLayer.colors = [
            highlight.cgColor,
            midStep.cgColor,
            deepStep.cgColor,
            midStep.cgColor,
            highlight.cgColor,
            midStep.cgColor,
            deepStep.cgColor,
            midStep.cgColor,
            highlight.cgColor,
        ]
        CATransaction.commit()

        let apply = {
            self.borderContainerLayer.opacity = self.isSelected ? 1.0 : 0.0
            self.titleClipView.layer?.opacity = self.isSelected ? 1.0 : 0.0
            self.cardBox.layer?.setAffineTransform(
                CGAffineTransform(
                    translationX: size.width * (1 - scale) / 2,
                    y: size.height * (1 - scale) / 2 + liftY
                )
                .scaledBy(x: scale, y: scale)
            )
            self.layer?.shadowColor = self.isSelected ? selectedBorder : NSColor.black.cgColor
            self.layer?.shadowRadius = self.isSelected ? 22 : (self.isHovered ? 13 : 10)
            self.layer?.shadowOffset = CGSize(width: 0, height: -4)
            self.layer?.shadowOpacity = self.isSelected ? 0.55 : (self.isHovered ? 0.55 : 0.45)
        }

        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.14
                ctx.allowsImplicitAnimation = true
                apply()
            }
        } else {
            apply()
        }

        layer?.removeAnimation(forKey: "glowPulse")
        borderGradientLayer.removeAnimation(forKey: "borderSpin")
        if isSelected {
            let pulse = CABasicAnimation(keyPath: "shadowOpacity")
            pulse.fromValue = Float(0.38)
            pulse.toValue = Float(0.70)
            pulse.duration = 1.6
            pulse.autoreverses = true
            pulse.repeatCount = .infinity
            pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer?.add(pulse, forKey: "glowPulse")

            // Negative Z rotation flows clockwise in AppKit's non-flipped coordinate system
            let spin = CABasicAnimation(keyPath: "transform.rotation.z")
            spin.fromValue = 0.0
            spin.toValue = -Double.pi * 2.0
            spin.duration = 3.5
            spin.repeatCount = .infinity
            spin.timingFunction = CAMediaTimingFunction(name: .linear)
            borderGradientLayer.add(spin, forKey: "borderSpin")
        }
    }

    /// Nudges the card briefly in the attempted direction when hitting a grid boundary.
    func bump(_ direction: NavDirection) {
        guard let layer else { return }
        let offset: CGFloat = 10
        let dx: CGFloat
        let dy: CGFloat
        switch direction {
        case .left:
            dx = -offset
            dy = 0
        case .right:
            dx = offset
            dy = 0
        case .up:
            dx = 0
            dy = offset
        case .down:
            dx = 0
            dy = -offset
        }
        let anim = CAKeyframeAnimation(keyPath: "transform")
        let rest = CATransform3DIdentity
        let nudged = CATransform3DMakeTranslation(dx, dy, 0)
        anim.values = [
            NSValue(caTransform3D: rest),
            NSValue(caTransform3D: nudged),
            NSValue(caTransform3D: rest),
        ]
        anim.keyTimes = [0, 0.35, 1]
        anim.duration = 0.20
        anim.timingFunctions = [
            CAMediaTimingFunction(name: .easeOut),
            CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0),
        ]
        layer.add(anim, forKey: "boundaryBump")
    }

    func releaseIcon() {
        iconLoadTask?.cancel()
        iconLoadTask = nil
        imageView.image = nil
        imageView.layer?.backgroundColor = nil
        cachedBorderColor = nil
        cachedAverageColor = nil
    }

    func loadIcon() {
        guard imageView.image == nil, iconLoadTask == nil else { return }
        let iconURL = entry.iconURL
        let fallbackIcon: NSImage? =
            iconURL == nil ? NSWorkspace.shared.icon(forFile: entry.appURL.path) : nil
        let appPath = entry.appURL.path

        iconLoadTask = Task.detached(priority: .userInitiated) {
            let rawIcon: NSImage = if let iconURL, let img = NSImage(contentsOf: iconURL) {
                img
            } else if let fallbackIcon {
                fallbackIcon
            } else {
                NSImage()
            }
            if Task.isCancelled {
                return
            }
            let normalized = rawIcon.trimmedToOpaqueBounds().aspectFilledSquareIfNearSquare()
            let avg = normalized.image.averageColor()
            let accent = normalized.image.vibrantAccentColor()
            if Task.isCancelled {
                return
            }
            await MainActor.run { [weak self] in
                guard let self, !Task.isCancelled else { return }
                iconLoadTask = nil
                imageView.image = normalized.image
                imageView.layer?.backgroundColor =
                    normalized.isNearSquare ? NSColor.clear.cgColor : Theme.surface.cgColor
                cachedAverageColor = avg
                cachedBorderColor = accent
                imageView.alphaValue = 0
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.15
                    ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    self.imageView.animator().alphaValue = 1
                }
                if isSelected {
                    applySelectionTransform(animated: false)
                }
                onIconLoaded?()
            }
        }
        _ = appPath
    }

    var currentAverageColor: NSColor? {
        loadIcon()
        return cachedAverageColor
    }

    var currentAccentColor: NSColor? {
        loadIcon()
        return cachedBorderColor
    }

    var currentAccentColorIfLoaded: NSColor? {
        cachedBorderColor
    }

    var currentIconImage: NSImage? {
        loadIcon()
        return imageView.image
    }
}

enum ToastStyle {
    case info
    case success
    case error
}

final class FlippedView: NSView {
    override var isFlipped: Bool {
        true
    }
}

private final class LauncherScrollView: NSScrollView {
    var onScrollWheel: ((NSEvent) -> Void)?

    override func scrollWheel(with event: NSEvent) {
        if let onScrollWheel {
            onScrollWheel(event)
        } else {
            super.scrollWheel(with: event)
        }
    }
}

private final class BackdropDismissView: NSView {
    var onBackdropClick: (() -> Void)?
    weak var contentCard: NSView?

    override func mouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        if let contentCard, contentCard.frame.contains(pt) {
            return
        }
        onBackdropClick?()
    }
}

private final class ClickableDotView: NSView {
    private let pageIndex: Int
    private let onTap: (Int) -> Void

    init(pageIndex: Int, onTap: @escaping (Int) -> Void) {
        self.pageIndex = pageIndex
        self.onTap = onTap
        super.init(frame: .zero)
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    override func mouseDown(with event: NSEvent) {
        onTap(pageIndex)
    }
}

private final class ClickableHintView: NSView {
    private let onTap: (() -> Void)?
    private let label: NSTextField
    private var suffixLabel: NSTextField?
    private var iconView: NSImageView?
    private var inlineIconView: NSImageView?
    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false

    init(
        symbol: String?,
        inlineIcon: NSImage? = nil,
        text: String,
        suffixText: String? = nil,
        fontSize: CGFloat,
        glyphSize: CGFloat,
        onTap: (() -> Void)?
    ) {
        self.onTap = onTap
        label = NSTextField(labelWithString: text)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous
        translatesAutoresizingMaskIntoConstraints = false

        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 8
        row.alignment = .centerY
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)

        if let symbol {
            let img =
                NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
                    ?? NSImage(systemSymbolName: "circle", accessibilityDescription: nil)
            let icon = NSImageView(image: img ?? NSImage())
            icon.contentTintColor = Theme.nxWhite.withAlphaComponent(0.90)
            icon.symbolConfiguration = .init(pointSize: glyphSize, weight: .medium)
            icon.setContentCompressionResistancePriority(.required, for: .vertical)
            icon.setContentHuggingPriority(.required, for: .vertical)
            row.addArrangedSubview(icon)
            iconView = icon
        }

        label.font = .systemFont(ofSize: fontSize, weight: .medium)
        label.textColor = Theme.nxWhite.withAlphaComponent(0.90)
        row.addArrangedSubview(label)

        if let inlineIcon {
            row.setCustomSpacing(6, after: label)
            let icon = NSImageView(image: inlineIcon)
            icon.contentTintColor = Theme.nxWhite.withAlphaComponent(0.90)
            icon.setContentCompressionResistancePriority(.required, for: .vertical)
            icon.setContentHuggingPriority(.required, for: .vertical)
            row.addArrangedSubview(icon)
            inlineIconView = icon

            if let suffixText {
                row.setCustomSpacing(6, after: icon)
                let suffix = NSTextField(labelWithString: suffixText)
                suffix.font = .systemFont(ofSize: fontSize, weight: .medium)
                suffix.textColor = Theme.nxWhite.withAlphaComponent(0.90)
                row.addArrangedSubview(suffix)
                suffixLabel = suffix
            }
        }

        let hPad: CGFloat = onTap != nil ? 8 : 0
        let vPad: CGFloat = 4
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: hPad),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -hPad),
            row.topAnchor.constraint(equalTo: topAnchor, constant: vPad),
            row.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -vPad),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard onTap != nil else { return }
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        guard onTap != nil else { return }
        isHovered = true
        layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.10).cgColor
        label.textColor = .white
        suffixLabel?.textColor = .white
        iconView?.contentTintColor = .white
        inlineIconView?.contentTintColor = .white
    }

    override func mouseExited(with event: NSEvent) {
        guard onTap != nil else { return }
        isHovered = false
        layer?.backgroundColor = nil
        label.textColor = Theme.nxWhite.withAlphaComponent(0.90)
        suffixLabel?.textColor = Theme.nxWhite.withAlphaComponent(0.90)
        iconView?.contentTintColor = Theme.nxWhite.withAlphaComponent(0.90)
        inlineIconView?.contentTintColor = Theme.nxWhite.withAlphaComponent(0.90)
    }

    override func mouseDown(with event: NSEvent) {
        setPressed(true)
        onTap?()
    }

    override func mouseUp(with event: NSEvent) {
        setPressed(false)
    }

    private func setPressed(_ pressed: Bool) {
        let scale: CGFloat = pressed ? 0.97 : 1.0
        let size = bounds.size
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.06
            ctx.allowsImplicitAnimation = true
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            layer?.setAffineTransform(
                CGAffineTransform(
                    translationX: size.width * (1 - scale) / 2,
                    y: size.height * (1 - scale) / 2
                )
                .scaledBy(x: scale, y: scale)
            )
        }
    }
}

private final class PageIndicatorView: NSView {
    private let stack = NSStackView()
    private var dots: [ClickableDotView] = []
    private var activeConstraints: [NSLayoutConstraint] = []
    private var currentPageCount = 0
    private var activePage = 0
    private var currentAxis: NSUserInterfaceLayoutOrientation = .vertical
    var onSelectPage: ((Int) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        stack.orientation = .vertical
        stack.spacing = 9
        stack.alignment = .centerX
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    func update(currentPage: Int, totalPages: Int, axis: NSUserInterfaceLayoutOrientation) {
        guard totalPages > 1 else {
            isHidden = true
            return
        }
        isHidden = false

        let clampedPage = max(0, min(totalPages - 1, currentPage))
        if totalPages != currentPageCount || axis != currentAxis {
            currentPageCount = totalPages
            currentAxis = axis
            stack.orientation = axis
            stack.alignment = axis == .vertical ? .centerX : .centerY
            for dot in dots {
                stack.removeArrangedSubview(dot)
                dot.removeFromSuperview()
            }
            dots.removeAll()
            activeConstraints.removeAll()

            for i in 0 ..< totalPages {
                let dot = ClickableDotView(pageIndex: i) { [weak self] page in
                    self?.onSelectPage?(page)
                }
                dot.layer?.cornerRadius = 4
                dot.translatesAutoresizingMaskIntoConstraints = false
                let isActive = i == clampedPage
                let primaryConstraint: NSLayoutConstraint
                if axis == .vertical {
                    primaryConstraint = dot.heightAnchor.constraint(equalToConstant: isActive ? 24 : 8)
                    NSLayoutConstraint.activate([
                        dot.widthAnchor.constraint(equalToConstant: 8),
                        primaryConstraint,
                    ])
                } else {
                    primaryConstraint = dot.widthAnchor.constraint(equalToConstant: isActive ? 24 : 8)
                    NSLayoutConstraint.activate([
                        primaryConstraint,
                        dot.heightAnchor.constraint(equalToConstant: 8),
                    ])
                }
                dot.layer?.backgroundColor =
                    (isActive ? Theme.nxWhite.withAlphaComponent(0.90) : NSColor(white: 1.0, alpha: 0.22)).cgColor
                stack.addArrangedSubview(dot)
                dots.append(dot)
                activeConstraints.append(primaryConstraint)
            }
            activePage = clampedPage
            return
        }

        guard clampedPage != activePage else { return }
        activePage = clampedPage
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            ctx.allowsImplicitAnimation = true
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            for (i, dot) in dots.enumerated() {
                let isActive = i == clampedPage
                activeConstraints[i].constant = isActive ? 24 : 8
                dot.layer?.backgroundColor =
                    (isActive ? Theme.nxWhite.withAlphaComponent(0.90) : NSColor(white: 1.0, alpha: 0.22)).cgColor
            }
            layoutSubtreeIfNeeded()
        }
    }
}

private final class HeroScreenshotTileView: NSView {
    private let imageView = NSImageView()
    private let moreScrim = NSView()
    private let moreLabel = NSTextField(labelWithString: "")
    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false
    private var isFocused = false
    var onActivate: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    private func setup() {
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.06).cgColor
        layer?.borderWidth = 1.25
        layer?.borderColor = NSColor(white: 1.0, alpha: 0.16).cgColor
        translatesAutoresizingMaskIntoConstraints = false

        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(imageView)

        moreScrim.wantsLayer = true
        moreScrim.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.58).cgColor
        moreScrim.translatesAutoresizingMaskIntoConstraints = false
        moreScrim.isHidden = true
        addSubview(moreScrim)

        moreLabel.font = .systemFont(ofSize: 24, weight: .bold)
        moreLabel.textColor = Theme.nxWhite
        moreLabel.alignment = .center
        moreLabel.translatesAutoresizingMaskIntoConstraints = false
        moreScrim.addSubview(moreLabel)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 180),
            heightAnchor.constraint(equalToConstant: 101),
            imageView.leadingAnchor.constraint(equalTo: leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: trailingAnchor),
            imageView.topAnchor.constraint(equalTo: topAnchor),
            imageView.bottomAnchor.constraint(equalTo: bottomAnchor),
            moreScrim.leadingAnchor.constraint(equalTo: leadingAnchor),
            moreScrim.trailingAnchor.constraint(equalTo: trailingAnchor),
            moreScrim.topAnchor.constraint(equalTo: topAnchor),
            moreScrim.bottomAnchor.constraint(equalTo: bottomAnchor),
            moreLabel.centerXAnchor.constraint(equalTo: moreScrim.centerXAnchor),
            moreLabel.centerYAnchor.constraint(equalTo: moreScrim.centerYAnchor),
        ])
    }

    func setImage(_ image: NSImage?) {
        imageView.image = image
    }

    func setExtraCount(_ extra: Int) {
        if extra > 0 {
            moreLabel.stringValue = "+\(extra)"
            moreScrim.isHidden = false
        } else {
            moreLabel.stringValue = ""
            moreScrim.isHidden = true
        }
    }

    func setFocused(_ focused: Bool) {
        guard isFocused != focused else { return }
        isFocused = focused
        applyVisualState(animated: true)
    }

    private func applyVisualState(animated: Bool) {
        let scale: CGFloat = isFocused ? 1.06 : (isHovered ? 1.03 : 1.0)
        let borderColor: CGColor = isFocused
            ? Theme.nxWhite.cgColor
            : (isHovered ? Theme.nxWhite.withAlphaComponent(0.55).cgColor : NSColor(white: 1.0, alpha: 0.16).cgColor)
        let borderWidth: CGFloat = isFocused ? 2.5 : 1.25

        let apply = {
            self.layer?.borderColor = borderColor
            self.layer?.borderWidth = borderWidth
            let size = self.bounds.size
            if size.width > 0, size.height > 0 {
                self.layer?.setAffineTransform(
                    CGAffineTransform(
                        translationX: size.width * (1 - scale) / 2,
                        y: size.height * (1 - scale) / 2
                    ).scaledBy(x: scale, y: scale)
                )
            }
        }

        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.14
                ctx.allowsImplicitAnimation = true
                apply()
            }
        } else {
            apply()
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        if !isFocused {
            applyVisualState(animated: true)
        }
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        if !isFocused {
            applyVisualState(animated: true)
        }
    }

    override func mouseDown(with event: NSEvent) {
        onActivate?()
    }
}

private final class HeroActionButton: NSView {
    private let stack = NSStackView()
    private let iconView = NSImageView()
    private let label = NSTextField(labelWithString: "")
    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false
    private var isFocused = false
    private let iconOnly: Bool
    var onActivate: (() -> Void)?

    init(title: String?, symbol: String) {
        iconOnly = (title == nil)
        super.init(frame: .zero)
        setup(title: title, symbol: symbol)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    private func setup(title: String?, symbol: String) {
        wantsLayer = true
        layer?.cornerRadius = 13
        layer?.cornerCurve = .continuous
        layer?.shadowColor = Theme.nxWhite.cgColor
        layer?.shadowOffset = .zero
        layer?.shadowRadius = 12
        translatesAutoresizingMaskIntoConstraints = false

        iconView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)?
            .withSymbolConfiguration(.init(pointSize: iconOnly ? 19 : 18, weight: .semibold))
        iconView.translatesAutoresizingMaskIntoConstraints = false

        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 10
        stack.setContentHuggingPriority(.required, for: .horizontal)
        stack.setContentCompressionResistancePriority(.required, for: .horizontal)
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(iconView)

        if let title {
            label.stringValue = title
            label.font = .systemFont(ofSize: 19, weight: .semibold)
            label.setContentHuggingPriority(.required, for: .horizontal)
            label.setContentCompressionResistancePriority(.required, for: .horizontal)
            label.translatesAutoresizingMaskIntoConstraints = false
            stack.addArrangedSubview(label)
        }
        addSubview(stack)

        setContentHuggingPriority(.required, for: .vertical)
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .vertical)
        setContentCompressionResistancePriority(.required, for: .horizontal)

        if iconOnly {
            NSLayoutConstraint.activate([
                widthAnchor.constraint(equalToConstant: 50),
                heightAnchor.constraint(equalToConstant: 50),
                stack.centerXAnchor.constraint(equalTo: centerXAnchor),
                stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            ])
        } else {
            let preferredWidth = widthAnchor.constraint(equalToConstant: 164)
            preferredWidth.priority = .defaultHigh
            NSLayoutConstraint.activate([
                heightAnchor.constraint(equalToConstant: 50),
                widthAnchor.constraint(greaterThanOrEqualToConstant: 164),
                widthAnchor.constraint(lessThanOrEqualToConstant: 260),
                preferredWidth,
                stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 28),
                stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -28),
                stack.centerXAnchor.constraint(equalTo: centerXAnchor),
                stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            ])
        }

        applyVisualState(animated: false)
    }

    func setFocused(_ focused: Bool) {
        guard isFocused != focused else { return }
        isFocused = focused
        applyVisualState(animated: true)
    }

    private func applyVisualState(animated: Bool) {
        let bgColor: CGColor
        let borderColor: CGColor
        let borderWidth: CGFloat
        let textColor: NSColor
        let shadowOpacity: Float

        if isFocused {
            bgColor = Theme.nxWhite.cgColor
            borderColor = Theme.nxWhite.cgColor
            borderWidth = 2.5
            textColor = .black
            shadowOpacity = 0.45
        } else if !iconOnly {
            // Primary Play CTA: inverted white pill at rest & hover
            bgColor = Theme.nxWhite.withAlphaComponent(isHovered ? 1.0 : 0.92).cgColor
            borderColor = Theme.nxWhite.withAlphaComponent(isHovered ? 1.0 : 0.92).cgColor
            borderWidth = 1.0
            textColor = .black
            shadowOpacity = 0
        } else if isHovered {
            bgColor = Theme.surface.withAlphaComponent(0.96).cgColor
            borderColor = Theme.nxWhite.withAlphaComponent(0.45).cgColor
            borderWidth = 1.25
            textColor = Theme.nxWhite
            shadowOpacity = 0
        } else {
            bgColor = Theme.surface.withAlphaComponent(0.82).cgColor
            borderColor = Theme.subtleBorder.cgColor
            borderWidth = 1.0
            textColor = Theme.nxWhite.withAlphaComponent(0.92)
            shadowOpacity = 0
        }

        let scale: CGFloat = isFocused ? 1.05 : (isHovered ? 1.02 : 1.0)
        let apply = {
            self.layer?.backgroundColor = bgColor
            self.layer?.borderColor = borderColor
            self.layer?.borderWidth = borderWidth
            self.layer?.shadowOpacity = shadowOpacity
            self.label.textColor = textColor
            self.iconView.contentTintColor = textColor
            let size = self.bounds.size
            if size.width > 0, size.height > 0 {
                self.layer?.setAffineTransform(
                    CGAffineTransform(
                        translationX: size.width * (1 - scale) / 2,
                        y: size.height * (1 - scale) / 2
                    ).scaledBy(x: scale, y: scale)
                )
            }
        }

        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.14
                ctx.allowsImplicitAnimation = true
                apply()
            }
        } else {
            apply()
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        if !isFocused {
            applyVisualState(animated: true)
        }
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        if !isFocused {
            applyVisualState(animated: true)
        }
    }

    override func mouseDown(with event: NSEvent) {
        onActivate?()
    }
}

private final class HeroTextLinkButton: NSView {
    private let label = NSTextField(labelWithString: "Read more ›")
    private var trackingAreaRef: NSTrackingArea?
    private var isHovered = false
    private var isFocused = false
    var onActivate: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    private func setup() {
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous
        translatesAutoresizingMaskIntoConstraints = false

        label.font = .systemFont(ofSize: 16, weight: .semibold)
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)

        setContentHuggingPriority(.required, for: .horizontal)
        setContentHuggingPriority(.required, for: .vertical)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            label.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
        ])
        applyVisualState(animated: false)
    }

    func setFocused(_ focused: Bool) {
        guard isFocused != focused else { return }
        isFocused = focused
        applyVisualState(animated: true)
    }

    private func applyVisualState(animated: Bool) {
        let bg: CGColor = isFocused ? Theme.nxWhite.cgColor : NSColor.clear.cgColor
        let color: NSColor = isFocused
            ? .black
            : (isHovered ? Theme.nxWhite : Theme.nxWhite.withAlphaComponent(0.70))
        let apply = {
            self.layer?.backgroundColor = bg
            self.label.textColor = color
        }
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.14
                ctx.allowsImplicitAnimation = true
                apply()
            }
        } else {
            apply()
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        if !isFocused {
            applyVisualState(animated: true)
        }
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        if !isFocused {
            applyVisualState(animated: true)
        }
    }

    override func mouseDown(with event: NSEvent) {
        onActivate?()
    }
}

private final class HeroDetailsView: NSView {
    private let mainStack = NSStackView()
    private let titleLabel = NSTextField(wrappingLabelWithString: "")
    private let chipsStack = NSStackView()
    private let actionsStack = NSStackView()
    private let playButton = HeroActionButton(title: "Play", symbol: "play.fill")
    private let optionsButton = HeroActionButton(title: nil, symbol: "slider.horizontal.3")
    private let statsStack = NSStackView()
    private let descriptionContainer = NSView()
    private let descriptionLabel = NSTextField(wrappingLabelWithString: "")
    private let moreButton = HeroTextLinkButton()
    private let screenshotsStack = NSStackView()
    private var screenshotTiles: [HeroScreenshotTileView] = []
    private var currentScreenshotCount = 0
    private var lastChipTexts: [String] = []
    private var lastStatItems: [(symbol: String, text: String)] = []
    private(set) var hasReadMore = false
    var onPlay: (() -> Void)?
    var onOptions: (() -> Void)?
    var onOpenDescription: (() -> Void)?
    var onOpenScreenshot: ((Int) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    private static func makeTextShadow() -> NSShadow {
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.78)
        shadow.shadowOffset = NSSize(width: 0, height: -1.5)
        shadow.shadowBlurRadius = 6
        return shadow
    }

    private func setup() {
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = .systemFont(ofSize: 42, weight: .bold)
        titleLabel.textColor = Theme.nxWhite
        titleLabel.maximumNumberOfLines = 1
        titleLabel.usesSingleLineMode = true
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.shadow = Self.makeTextShadow()
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        chipsStack.orientation = .horizontal
        chipsStack.alignment = .centerY
        chipsStack.spacing = 10
        chipsStack.translatesAutoresizingMaskIntoConstraints = false

        playButton.onActivate = { [weak self] in
            self?.onPlay?()
        }
        optionsButton.onActivate = { [weak self] in
            self?.onOptions?()
        }
        moreButton.onActivate = { [weak self] in
            self?.onOpenDescription?()
        }
        moreButton.isHidden = true

        statsStack.orientation = .horizontal
        statsStack.alignment = .centerY
        statsStack.spacing = 10
        statsStack.setContentHuggingPriority(.required, for: .vertical)
        statsStack.setContentHuggingPriority(.required, for: .horizontal)
        statsStack.setContentCompressionResistancePriority(.required, for: .vertical)
        statsStack.setContentCompressionResistancePriority(.required, for: .horizontal)
        statsStack.translatesAutoresizingMaskIntoConstraints = false
        statsStack.isHidden = true

        actionsStack.orientation = .horizontal
        actionsStack.alignment = .centerY
        actionsStack.spacing = 12
        actionsStack.setContentHuggingPriority(.required, for: .vertical)
        actionsStack.setContentHuggingPriority(.required, for: .horizontal)
        actionsStack.setContentCompressionResistancePriority(.required, for: .vertical)
        actionsStack.setContentCompressionResistancePriority(.required, for: .horizontal)
        actionsStack.translatesAutoresizingMaskIntoConstraints = false
        actionsStack.addArrangedSubview(playButton)
        actionsStack.addArrangedSubview(optionsButton)
        actionsStack.addArrangedSubview(statsStack)
        actionsStack.setCustomSpacing(22, after: optionsButton)

        descriptionContainer.translatesAutoresizingMaskIntoConstraints = false

        descriptionLabel.font = .systemFont(ofSize: 22, weight: .regular)
        descriptionLabel.textColor = Theme.nxWhite.withAlphaComponent(0.92)
        descriptionLabel.maximumNumberOfLines = 4
        descriptionLabel.lineBreakMode = .byWordWrapping
        descriptionLabel.usesSingleLineMode = false
        descriptionLabel.cell?.wraps = true
        descriptionLabel.cell?.truncatesLastVisibleLine = true
        descriptionLabel.shadow = Self.makeTextShadow()
        descriptionLabel.translatesAutoresizingMaskIntoConstraints = false

        descriptionContainer.addSubview(descriptionLabel)
        descriptionContainer.addSubview(moreButton)

        let descHeight = descriptionContainer.heightAnchor.constraint(equalToConstant: 184)
        descHeight.priority = .defaultHigh

        NSLayoutConstraint.activate([
            descriptionContainer.widthAnchor.constraint(lessThanOrEqualToConstant: 1080),
            descriptionContainer.heightAnchor.constraint(greaterThanOrEqualToConstant: 88),
            descHeight,

            descriptionLabel.leadingAnchor.constraint(equalTo: descriptionContainer.leadingAnchor),
            descriptionLabel.trailingAnchor.constraint(equalTo: descriptionContainer.trailingAnchor),
            descriptionLabel.topAnchor.constraint(equalTo: descriptionContainer.topAnchor),
            descriptionLabel.bottomAnchor.constraint(lessThanOrEqualTo: descriptionContainer.bottomAnchor, constant: -36),

            moreButton.leadingAnchor.constraint(equalTo: descriptionContainer.leadingAnchor),
            moreButton.bottomAnchor.constraint(equalTo: descriptionContainer.bottomAnchor),
        ])

        screenshotsStack.orientation = .horizontal
        screenshotsStack.alignment = .centerY
        screenshotsStack.spacing = 12
        screenshotsStack.translatesAutoresizingMaskIntoConstraints = false

        for idx in 0 ..< 5 {
            let tile = HeroScreenshotTileView()
            tile.isHidden = true
            tile.onActivate = { [weak self] in
                self?.onOpenScreenshot?(idx)
            }
            screenshotTiles.append(tile)
            screenshotsStack.addArrangedSubview(tile)
        }

        mainStack.orientation = .vertical
        mainStack.alignment = .leading
        mainStack.spacing = 12
        mainStack.translatesAutoresizingMaskIntoConstraints = false
        mainStack.addArrangedSubview(titleLabel)
        mainStack.addArrangedSubview(chipsStack)
        mainStack.addArrangedSubview(actionsStack)
        mainStack.addArrangedSubview(descriptionContainer)
        mainStack.addArrangedSubview(screenshotsStack)
        mainStack.setCustomSpacing(14, after: chipsStack)
        mainStack.setCustomSpacing(16, after: actionsStack)
        mainStack.setCustomSpacing(18, after: descriptionContainer)

        addSubview(mainStack)

        let descPrefWidth = descriptionContainer.widthAnchor.constraint(equalToConstant: 1080)
        descPrefWidth.priority = .defaultHigh

        NSLayoutConstraint.activate([
            mainStack.leadingAnchor.constraint(equalTo: leadingAnchor),
            mainStack.topAnchor.constraint(equalTo: topAnchor),
            mainStack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            mainStack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),

            titleLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 1120),
            descPrefWidth,
        ])
    }

    func configure(
        title: String,
        metadata: GameMetadata?,
        fallbackSubtitle: String?,
        lastPlayedText: String?,
        playTimeText: String? = nil,
        transitionDirection: CGFloat = 0
    ) {
        let titleChanged = titleLabel.stringValue != title
        titleLabel.stringValue = title

        let chips = metadata?.metadataChips ?? (fallbackSubtitle.map { [$0] } ?? [])
        let filteredChips = chips.filter { !$0.isEmpty }
        if filteredChips != lastChipTexts {
            lastChipTexts = filteredChips
            for view in chipsStack.arrangedSubviews {
                chipsStack.removeArrangedSubview(view)
                view.removeFromSuperview()
            }
            for text in filteredChips {
                chipsStack.addArrangedSubview(makeChip(text))
            }
            chipsStack.isHidden = filteredChips.isEmpty
        }

        var statItems: [(symbol: String, text: String)] = []
        if let lastPlayedText, !lastPlayedText.isEmpty {
            statItems.append(("clock.arrow.circlepath", lastPlayedText))
        }
        if let playTimeText, !playTimeText.isEmpty {
            statItems.append(("hourglass", playTimeText))
        }
        let statsChanged = statItems.count != lastStatItems.count ||
            zip(statItems, lastStatItems).contains { $0.symbol != $1.symbol || $0.text != $1.text }
        if statsChanged {
            lastStatItems = statItems
            for view in statsStack.arrangedSubviews {
                statsStack.removeArrangedSubview(view)
                view.removeFromSuperview()
            }
            for item in statItems {
                statsStack.addArrangedSubview(makeStatChip(symbol: item.symbol, text: item.text))
            }
            statsStack.isHidden = statItems.isEmpty
        }

        let desc = metadata?.cleanDescription ?? ""
        if desc.isEmpty {
            descriptionLabel.stringValue = ""
            descriptionLabel.isHidden = true
            hasReadMore = false
            moreButton.isHidden = true
        } else {
            let style = NSMutableParagraphStyle()
            style.lineSpacing = 5
            style.paragraphSpacing = 10
            style.lineBreakMode = .byWordWrapping
            let font = NSFont.systemFont(ofSize: 22, weight: .regular)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: Theme.nxWhite.withAlphaComponent(0.92),
                .paragraphStyle: style,
                .shadow: Self.makeTextShadow(),
            ]
            let attrStr = NSAttributedString(string: desc, attributes: attrs)
            descriptionLabel.attributedStringValue = attrStr
            descriptionLabel.isHidden = false

            let maxWidth = max(480, min(1080, bounds.width > 0 ? bounds.width : 1040))
            let measuredHeight = attrStr.boundingRect(
                with: NSSize(width: maxWidth, height: 2000),
                options: [.usesLineFragmentOrigin, .usesFontLeading]
            ).height
            hasReadMore = measuredHeight > 136
            moreButton.isHidden = !hasReadMore
        }

        if titleChanged, transitionDirection != 0 {
            animateTextTransition(direction: transitionDirection)
        }
    }

    private func animateTextTransition(direction: CGFloat) {
        let offset = direction * 12
        let layers = [titleLabel.layer, chipsStack.layer, statsStack.layer, descriptionContainer.layer].compactMap { $0 }
        let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
        for layer in layers {
            let slide = CABasicAnimation(keyPath: "transform.translation.x")
            slide.fromValue = offset
            slide.toValue = 0
            slide.duration = 0.22
            slide.timingFunction = timing
            layer.add(slide, forKey: "heroSlide")

            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0.35
            fade.toValue = 1.0
            fade.duration = 0.22
            fade.timingFunction = timing
            layer.add(fade, forKey: "heroFade")
        }
    }

    private func makeChip(_ text: String) -> NSView {
        let pill = NSView()
        pill.wantsLayer = true
        pill.layer?.backgroundColor = Theme.surface.withAlphaComponent(0.82).cgColor
        pill.layer?.cornerRadius = 9
        pill.layer?.cornerCurve = .continuous
        pill.layer?.borderWidth = 1
        pill.layer?.borderColor = Theme.subtleBorder.cgColor
        pill.translatesAutoresizingMaskIntoConstraints = false

        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 15, weight: .semibold)
        label.textColor = Theme.nxWhite.withAlphaComponent(0.94)
        label.translatesAutoresizingMaskIntoConstraints = false
        pill.addSubview(label)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 13),
            label.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -13),
            label.topAnchor.constraint(equalTo: pill.topAnchor, constant: 6),
            label.bottomAnchor.constraint(equalTo: pill.bottomAnchor, constant: -6),
        ])
        return pill
    }

    private func makeStatChip(symbol: String, text: String) -> NSView {
        let pill = NSView()
        pill.wantsLayer = true
        pill.layer?.backgroundColor = Theme.surface.withAlphaComponent(0.76).cgColor
        pill.layer?.cornerRadius = 10
        pill.layer?.cornerCurve = .continuous
        pill.layer?.borderWidth = 1
        pill.layer?.borderColor = Theme.subtleBorder.cgColor
        pill.translatesAutoresizingMaskIntoConstraints = false

        let iconView = NSImageView()
        iconView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 13.5, weight: .semibold))
        iconView.contentTintColor = Theme.nxWhite.withAlphaComponent(0.78)
        iconView.setContentHuggingPriority(.required, for: .horizontal)
        iconView.setContentCompressionResistancePriority(.required, for: .horizontal)
        iconView.translatesAutoresizingMaskIntoConstraints = false

        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 15, weight: .semibold)
        label.textColor = Theme.nxWhite.withAlphaComponent(0.94)
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        label.translatesAutoresizingMaskIntoConstraints = false

        let row = NSStackView(views: [iconView, label])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 7
        row.translatesAutoresizingMaskIntoConstraints = false
        pill.addSubview(row)

        NSLayoutConstraint.activate([
            pill.heightAnchor.constraint(equalToConstant: 34),
            row.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 13),
            row.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -14),
            row.centerYAnchor.constraint(equalTo: pill.centerYAnchor),
        ])
        return pill
    }

    func setFocusedAction(_ index: Int?) {
        playButton.setFocused(index == 0)
        optionsButton.setFocused(index == 1)
    }

    func setFocusedReadMore(_ focused: Bool) {
        moreButton.setFocused(focused && hasReadMore)
    }

    func setFocusedScreenshot(_ index: Int?) {
        for (i, tile) in screenshotTiles.enumerated() {
            tile.setFocused(index == i && i < currentScreenshotCount)
        }
    }

    func setScreenshots(_ images: [NSImage], totalCount: Int) {
        currentScreenshotCount = min(images.count, screenshotTiles.count)
        var newlyRevealedTiles: [HeroScreenshotTileView] = []
        for (i, tile) in screenshotTiles.enumerated() {
            if i < currentScreenshotCount {
                let wasHidden = tile.isHidden
                tile.setImage(images[i])
                tile.setExtraCount(i == screenshotTiles.count - 1 ? max(0, totalCount - screenshotTiles.count) : 0)
                if wasHidden {
                    tile.alphaValue = 0
                    tile.isHidden = false
                    newlyRevealedTiles.append(tile)
                } else {
                    tile.alphaValue = 1
                }
            } else {
                tile.alphaValue = 0
                tile.setImage(nil)
                tile.setExtraCount(0)
                tile.setFocused(false)
                tile.isHidden = true
            }
        }
        screenshotsStack.isHidden = currentScreenshotCount == 0
        if !newlyRevealedTiles.isEmpty {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.18
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                for tile in newlyRevealedTiles {
                    tile.animator().alphaValue = 1
                }
            }
        }
    }

    func clearImages() {
        currentScreenshotCount = 0
        for tile in screenshotTiles {
            tile.alphaValue = 0
            tile.setImage(nil)
            tile.setExtraCount(0)
            tile.setFocused(false)
            tile.isHidden = true
        }
        screenshotsStack.isHidden = true
    }
}

private final class ScreenshotLightboxView: NSView {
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

    func present(
        images: [NSImage],
        totalCount: Int,
        index: Int,
        titleID: String,
        allowNetwork: Bool,
        status: ControllerStatus?
    ) {
        let resolvedTotal = max(images.count, totalCount)
        guard resolvedTotal > 0 else { return }
        self.images = images
        self.totalCount = resolvedTotal
        self.titleID = titleID
        self.allowNetwork = allowNetwork
        fullResCache.removeAll()
        currentIndex = max(0, min(resolvedTotal - 1, index))
        updateContent()
        updateHints(status: status)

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
        LauncherView.populateHintStack(hintsStack, hints: hints, isControllerConnected: isController)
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

private final class DescriptionModalView: NSView {
    private let card = NSView()
    private let titleLabel = NSTextField(wrappingLabelWithString: "")
    private let closeButton = NSButton()
    private let scrollView = NSScrollView()
    private let docView = FlippedView()
    private let bodyLabel = NSTextField(wrappingLabelWithString: "")
    private let hintsStack = NSStackView()
    var onClose: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.75).cgColor
        translatesAutoresizingMaskIntoConstraints = false
        isHidden = true

        card.wantsLayer = true
        card.layer?.backgroundColor = Theme.surface.cgColor
        card.layer?.cornerRadius = 24
        card.layer?.cornerCurve = .continuous
        card.layer?.borderWidth = 1
        card.layer?.borderColor = Theme.subtleBorder.cgColor
        card.translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)

        titleLabel.font = .systemFont(ofSize: 28, weight: .bold)
        titleLabel.textColor = Theme.nxWhite
        titleLabel.maximumNumberOfLines = 2
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(titleLabel)

        closeButton.bezelStyle = .regularSquare
        closeButton.isBordered = false
        closeButton.title = ""
        closeButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 24, weight: .medium))
        closeButton.contentTintColor = Theme.nxWhite.withAlphaComponent(0.75)
        closeButton.target = self
        closeButton.action = #selector(handleClose)
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(closeButton)

        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.borderType = .noBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        docView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = docView
        card.addSubview(scrollView)

        bodyLabel.lineBreakMode = .byWordWrapping
        bodyLabel.usesSingleLineMode = false
        bodyLabel.cell?.wraps = true
        bodyLabel.translatesAutoresizingMaskIntoConstraints = false
        docView.addSubview(bodyLabel)

        hintsStack.orientation = .horizontal
        hintsStack.spacing = 24
        hintsStack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(hintsStack)

        let prefW = card.widthAnchor.constraint(equalToConstant: 860)
        prefW.priority = .defaultHigh
        let prefH = card.heightAnchor.constraint(equalToConstant: 600)
        prefH.priority = .defaultHigh

        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.centerYAnchor.constraint(equalTo: centerYAnchor),
            card.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -96),
            card.heightAnchor.constraint(lessThanOrEqualTo: heightAnchor, constant: -96),
            prefW,
            prefH,

            titleLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 28),
            titleLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 34),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: closeButton.leadingAnchor, constant: -16),

            closeButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            closeButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -28),
            closeButton.widthAnchor.constraint(equalToConstant: 32),
            closeButton.heightAnchor.constraint(equalToConstant: 32),

            scrollView.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 20),
            scrollView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 34),
            scrollView.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -34),
            scrollView.bottomAnchor.constraint(equalTo: hintsStack.topAnchor, constant: -20),

            docView.leadingAnchor.constraint(equalTo: scrollView.contentView.leadingAnchor),
            docView.trailingAnchor.constraint(equalTo: scrollView.contentView.trailingAnchor),
            docView.topAnchor.constraint(equalTo: scrollView.contentView.topAnchor),
            docView.widthAnchor.constraint(equalTo: scrollView.contentView.widthAnchor),

            bodyLabel.topAnchor.constraint(equalTo: docView.topAnchor),
            bodyLabel.leadingAnchor.constraint(equalTo: docView.leadingAnchor),
            bodyLabel.trailingAnchor.constraint(equalTo: docView.trailingAnchor),
            bodyLabel.bottomAnchor.constraint(equalTo: docView.bottomAnchor, constant: -12),

            hintsStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -24),
            hintsStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),
        ])
    }

    func present(title: String, description: String, status: ControllerStatus?) {
        titleLabel.stringValue = title
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 6
        style.paragraphSpacing = 12
        style.lineBreakMode = .byWordWrapping
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 22, weight: .regular),
            .foregroundColor: Theme.nxWhite.withAlphaComponent(0.92),
            .paragraphStyle: style,
        ]
        bodyLabel.attributedStringValue = NSAttributedString(string: description, attributes: attrs)
        scrollView.contentView.scroll(to: .zero)
        scrollView.reflectScrolledClipView(scrollView.contentView)
        updateHints(status: status)

        alphaValue = 0
        isHidden = false
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            animator().alphaValue = 1
        }
    }

    func dismiss() {
        guard !isHidden else { return }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.15
            animator().alphaValue = 0
        } completionHandler: { [weak self] in
            Task { @MainActor in
                self?.isHidden = true
            }
        }
    }

    func scrollBy(_ deltaY: CGFloat) {
        let clip = scrollView.contentView
        let docH = docView.frame.height
        let maxY = max(0, docH - clip.bounds.height)
        let nextY = max(0, min(maxY, clip.bounds.origin.y + deltaY))
        clip.scroll(to: NSPoint(x: 0, y: nextY))
        scrollView.reflectScrolledClipView(clip)
    }

    func updateHints(status: ControllerStatus?) {
        let glyphs = status?.glyphs ?? ControllerGlyphs()
        let isController = status?.connected ?? false
        let hints: [(symbol: String, controllerText: String, keyboardText: String)] = [
            ("dpad", "Scroll", "Up / Down: Scroll"),
            (glyphs.b, "Close", "Esc: Close"),
        ]
        LauncherView.populateHintStack(hintsStack, hints: hints, isControllerConnected: isController)
    }

    override func mouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        if !card.frame.contains(pt) {
            onClose?()
        }
    }

    @objc private func handleClose() {
        onClose?()
    }
}

private final class LaunchSweepBarView: NSView {
    private let trackLayer = CALayer()
    private let sweepLayer = CAGradientLayer()
    private var accentColor: NSColor = Theme.nxWhite
    private var isAnimating = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true

        trackLayer.cornerRadius = 2
        trackLayer.cornerCurve = .continuous
        trackLayer.backgroundColor = NSColor(white: 1.0, alpha: 0.14).cgColor
        layer?.addSublayer(trackLayer)

        sweepLayer.startPoint = CGPoint(x: 0, y: 0.5)
        sweepLayer.endPoint = CGPoint(x: 1, y: 0.5)
        sweepLayer.locations = [0.0, 0.28, 0.72, 1.0]
        sweepLayer.cornerRadius = 2
        sweepLayer.cornerCurve = .continuous
        trackLayer.addSublayer(sweepLayer)
        trackLayer.masksToBounds = true
        applyAccentColor()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        sweepLayer.removeAllAnimations()
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: 220, height: 4)
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trackLayer.frame = bounds
        let sweepWidth = max(48, bounds.width * 0.42)
        sweepLayer.bounds = CGRect(x: 0, y: 0, width: sweepWidth, height: bounds.height)
        sweepLayer.position = CGPoint(x: -sweepWidth * 0.5, y: bounds.midY)
        CATransaction.commit()
        if isAnimating {
            restartSweepAnimation()
        }
    }

    func configure(accentColor: NSColor) {
        self.accentColor = accentColor
        applyAccentColor()
    }

    func startAnimation() {
        isAnimating = true
        layoutSubtreeIfNeeded()
        restartSweepAnimation()
    }

    func stopAnimation() {
        isAnimating = false
        sweepLayer.removeAllAnimations()
    }

    private func applyAccentColor() {
        let srgb = accentColor.usingColorSpace(.sRGB) ?? Theme.nxWhite
        let edge = srgb.withAlphaComponent(0.0).cgColor
        let core = srgb.withAlphaComponent(0.95).cgColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sweepLayer.colors = [edge, core, core, edge]
        CATransaction.commit()
    }

    private func restartSweepAnimation() {
        sweepLayer.removeAllAnimations()
        let width = bounds.width
        let sweepWidth = sweepLayer.bounds.width
        guard width > 0, sweepWidth > 0 else { return }

        let anim = CABasicAnimation(keyPath: "position.x")
        anim.fromValue = -sweepWidth * 0.5
        anim.toValue = width + sweepWidth * 0.5
        anim.duration = 1.15
        anim.repeatCount = .infinity
        anim.timingFunction = CAMediaTimingFunction(controlPoints: 0.45, 0.05, 0.55, 0.95)
        anim.isRemovedOnCompletion = false
        sweepLayer.add(anim, forKey: "sweep")
    }
}

private final class LaunchScrimView: NSView {
    private let tintLayer = CAGradientLayer()
    private let vignetteLayer = CAGradientLayer()
    private let glowLayer = CAGradientLayer()
    private let blackoutLayer = CALayer()
    private let contentContainer = CALayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true

        contentContainer.opacity = 1
        layer?.addSublayer(contentContainer)

        tintLayer.startPoint = CGPoint(x: 0.5, y: 1.0)
        tintLayer.endPoint = CGPoint(x: 0.5, y: 0.0)
        contentContainer.addSublayer(tintLayer)

        vignetteLayer.type = .radial
        vignetteLayer.locations = [0.0, 0.55, 1.0]
        contentContainer.addSublayer(vignetteLayer)

        glowLayer.type = .radial
        glowLayer.locations = [0.0, 0.45, 1.0]
        contentContainer.addSublayer(glowLayer)

        blackoutLayer.backgroundColor = NSColor.black.cgColor
        blackoutLayer.opacity = 0
        layer?.addSublayer(blackoutLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        contentContainer.frame = bounds
        tintLayer.frame = bounds
        vignetteLayer.frame = bounds
        glowLayer.frame = bounds
        blackoutLayer.frame = bounds

        let w = max(1, bounds.width)
        let h = max(1, bounds.height)
        // Center radial effects behind launchIconView (offset +48pt in AppKit coords).
        let centerY = 0.5 + (48.0 / h)
        vignetteLayer.startPoint = CGPoint(x: 0.5, y: centerY)
        vignetteLayer.endPoint = CGPoint(x: 1.08, y: centerY + 0.58)

        let glowRadiusX = 340.0 / w
        let glowRadiusY = 340.0 / h
        glowLayer.startPoint = CGPoint(x: 0.5, y: centerY)
        glowLayer.endPoint = CGPoint(x: 0.5 + glowRadiusX, y: centerY + glowRadiusY)
        CATransaction.commit()
    }

    func configure(style: LauncherBackgroundStyle, averageColor: NSColor?, accentColor: NSColor?) {
        let tintColors: [CGColor]
        let vignetteColors: [CGColor]
        let glowAlpha: CGFloat

        switch style {
        case .black:
            tintColors = [NSColor.black.cgColor, NSColor.black.cgColor]
            vignetteColors = [NSColor.black.cgColor, NSColor.black.cgColor, NSColor.black.cgColor]
            glowAlpha = 0.18
        case .dynamic:
            let base = averageColor?.blended(withFraction: 0.55, of: Theme.background) ?? Theme.background
            tintColors = [
                base.withAlphaComponent(0.62).cgColor,
                Theme.background.withAlphaComponent(0.78).cgColor,
            ]
            vignetteColors = [
                NSColor(white: 0.02, alpha: 0.18).cgColor,
                NSColor(white: 0.02, alpha: 0.68).cgColor,
                NSColor(white: 0.02, alpha: 0.90).cgColor,
            ]
            glowAlpha = 0.30
        case .slate, .red, .blue, .green, .orange, .yellow, .purple, .pink:
            let swatch = style.swatchColor ?? Theme.background
            let top = swatch.blended(withFraction: 0.52, of: Theme.background) ?? Theme.background
            tintColors = [
                top.withAlphaComponent(0.68).cgColor,
                Theme.background.withAlphaComponent(0.82).cgColor,
            ]
            vignetteColors = [
                NSColor(white: 0.02, alpha: 0.22).cgColor,
                NSColor(white: 0.02, alpha: 0.70).cgColor,
                NSColor(white: 0.02, alpha: 0.92).cgColor,
            ]
            glowAlpha = 0.26
        }

        let glowBase = (accentColor ?? Theme.nxWhite).usingColorSpace(.sRGB) ?? Theme.nxWhite
        let glowColors = [
            glowBase.withAlphaComponent(glowAlpha).cgColor,
            glowBase.withAlphaComponent(glowAlpha * 0.30).cgColor,
            NSColor.clear.cgColor,
        ]

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        tintLayer.colors = tintColors
        vignetteLayer.colors = vignetteColors
        glowLayer.colors = glowColors
        blackoutLayer.opacity = 0
        CATransaction.commit()
    }

    func animateIn(duration: CFTimeInterval, timing: CAMediaTimingFunction) {
        contentContainer.removeAllAnimations()
        blackoutLayer.removeAllAnimations()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        contentContainer.opacity = 1
        blackoutLayer.opacity = 0
        CATransaction.commit()

        let anim = CABasicAnimation(keyPath: "opacity")
        anim.fromValue = Float(0)
        anim.toValue = Float(1)
        anim.duration = duration
        anim.timingFunction = timing
        contentContainer.add(anim, forKey: "opacity")
    }

    func animateOut(duration: CFTimeInterval, timing: CAMediaTimingFunction) {
        let currentOpacity = contentContainer.presentation()?.opacity ?? contentContainer.opacity
        contentContainer.removeAllAnimations()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        contentContainer.opacity = 0
        CATransaction.commit()

        let anim = CABasicAnimation(keyPath: "opacity")
        anim.fromValue = currentOpacity
        anim.toValue = Float(0)
        anim.duration = duration
        anim.timingFunction = timing
        contentContainer.add(anim, forKey: "opacity")
    }

    func fadeToBlack(duration: CFTimeInterval, timing: CAMediaTimingFunction) {
        let currentOpacity = blackoutLayer.presentation()?.opacity ?? blackoutLayer.opacity
        blackoutLayer.removeAllAnimations()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        blackoutLayer.opacity = 1
        CATransaction.commit()

        let anim = CABasicAnimation(keyPath: "opacity")
        anim.fromValue = currentOpacity
        anim.toValue = Float(1)
        anim.duration = duration
        anim.timingFunction = timing
        blackoutLayer.add(anim, forKey: "opacity")
    }

    func resetState() {
        layer?.removeAllAnimations()
        contentContainer.removeAllAnimations()
        blackoutLayer.removeAllAnimations()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        contentContainer.opacity = 1
        blackoutLayer.opacity = 0
        CATransaction.commit()
    }
}

final class LauncherView: NSView {
    private let ambientGradient = CAGradientLayer()
    private let heroBackdropContainer = CALayer()
    private let heroBackdropA = CALayer()
    private let heroBackdropB = CALayer()
    private var activeBackdropIndex = 0
    private var lastHeroNavDirection: CGFloat = 0
    private let heroScrimLayer = CAGradientLayer()
    private let heroLeftScrimLayer = CAGradientLayer()
    private let heroDetailsView = HeroDetailsView()
    private var heroDetailsLeadingConstraint: NSLayoutConstraint?
    private var heroDetailsTopConstraint: NSLayoutConstraint?
    private var heroDetailsConstraints: [NSLayoutConstraint] = []
    private enum HeroFocusZone {
        case actions(Int)
        case readMore
        case screenshots(Int)
    }

    private var heroDetailsRestingTop: CGFloat = 260
    private var isHeroExpanded = false
    private var heroFocusZone: HeroFocusZone?
    private var activeHeroScreenshots: [NSImage] = []
    private var activeHeroTotalScreenshotCount = 0
    private let screenshotLightbox = ScreenshotLightboxView()
    private let descriptionModal = DescriptionModalView()
    private var metadataByTitleID: [String: GameMetadata] = [:]
    private var lastPlayedByKey: [String: Double] = [:]
    private var playTimeByKey: [String: Double] = [:]
    private var onlineMetadataEnabled = true
    private var heroBackdropEnabled = true
    private var awaitingInitialHeroBackdrop = true
    private var heroArtworkTask: Task<Void, Never>?
    private var activeHeroTitleID: String?
    private var backgroundStyle: LauncherBackgroundStyle = .dynamic
    private let headerBar = NSView()
    private let gameCountLabel = NSTextField(labelWithString: "")
    private let scanSpinner = NSProgressIndicator()
    private var isShowingScanToast = false
    private let clockLabel = NSTextField(labelWithString: "")
    private let scrollView = LauncherScrollView()
    private var scrollLeadingConstraint: NSLayoutConstraint?
    private var scrollTrailingConstraint: NSLayoutConstraint?
    private let gridContainer = FlippedView()
    private let scrollFadeMask = CAGradientLayer()
    private let scrollTrack = NSView()
    private let scrollThumb = NSView()
    private var scrollFadeTask: Task<Void, Never>?
    private let emptyStateStack = NSStackView()
    private let emptyIconView = NSImageView()
    private let emptyTitleLabel = NSTextField(labelWithString: "")
    private let emptyPathPill = NSView()
    private let emptyPathLabel = NSTextField(labelWithString: "")
    private let emptyHintsStack = NSStackView()
    private let headerStatusStack = NSStackView()
    private let inputStatusStack = NSStackView()
    private var lastInputStatusSignature: String?
    private let wifiIconView = NSImageView()
    private let macBatteryStack = NSStackView()
    private let macBatteryIconView = NSImageView()
    private let macBatteryLabel = NSTextField(labelWithString: "")
    private let bottomLeftStack = NSStackView()
    private let modeHintsStack = NSStackView()
    private let footerStack = NSStackView()
    private let pageIndicator = PageIndicatorView()
    private var pageIndicatorVerticalConstraints: [NSLayoutConstraint] = []
    private var pageIndicatorHorizontalConstraints: [NSLayoutConstraint] = []
    private let pageStatusLabel = NSTextField(labelWithString: "")
    private var showBatteryPercentage = true
    private var pathMonitor: NWPathMonitor?
    private let toastContainer = NSView()
    private let toastStack = NSStackView()
    private let toastIconView = NSImageView()
    private let toastLabel = NSTextField(labelWithString: "")
    private var toastDismissTask: Task<Void, Never>?
    private let launchScrim = LaunchScrimView()
    private let launchIconView = NSImageView()
    private let launchTitleLabel = NSTextField(wrappingLabelWithString: "")
    private let launchStatusStack = NSStackView()
    private let launchSweepBar = LaunchSweepBarView()
    private let launchStatusLabel = NSTextField(labelWithString: "Launching")
    private let launchCancelHintStack = NSStackView()
    private var isReturningFromLaunch = false
    private let quitScrim = BackdropDismissView()
    private let quitCard = NSView()
    private let quitHintStack = NSStackView()

    private var cards: [GameCardView] = []
    private(set) var selectedIndex: Int = 0
    private var clockTimer: DispatchSourceTimer?
    private let clockFormatter: DateFormatter = {
        let fmt = DateFormatter()
        fmt.timeStyle = .short
        return fmt
    }()

    private var currentGlyphs = ControllerGlyphs()
    private var lastControllerStatus: ControllerStatus?
    private var sortMode: SortMode = .recent
    private var gridLayout: GridLayout = .compact

    var onSelectionChanged: ((GameEntry) -> Void)?
    var onCardActivated: (() -> Void)?
    var onGameOptionsAction: (() -> Void)?
    var onRescanAction: (() -> Void)?
    var onToggleSortAction: (() -> Void)?
    var onToggleViewAction: (() -> Void)?
    var onOpenSettingsAction: (() -> Void)?
    var onQuitAction: (() -> Void)?
    var onConfirmQuitAction: (() -> Void)?
    var onCancelQuitAction: (() -> Void)?
    var onCancelLaunchAction: (() -> Void)?

    private var columns: Int {
        gridLayout.columns
    }

    private var visibleRows: Int {
        gridLayout.visibleRows
    }

    private let peekHeight: CGFloat = 28
    private let gridPadX: CGFloat = 40
    private let gridPadY: CGFloat = 40
    private var lastGridSize: CGSize = .zero
    private var lastGridCardCount: Int = -1
    private var lastGridLayout: GridLayout?
    private var scrollDisplayLink: CADisplayLink?
    private var targetScrollOrigin: NSPoint = .zero
    private var scrollMaxExtent: CGFloat = 0
    private var scrollSelectedCardEdge: CGFloat = 0
    private var ambientDebounceTask: Task<Void, Never>?

    private var isPaginated: Bool {
        cards.count > columns * visibleRows
    }

    private var isControllerConnected: Bool {
        lastControllerStatus?.connected ?? false
    }

    var isModalOpen: Bool {
        !screenshotLightbox.isHidden || !descriptionModal.isHidden
    }

    var selectedGame: GameEntry? {
        guard cards.indices.contains(selectedIndex) else { return nil }
        return cards[selectedIndex].entry
    }

    var selectedGameIcon: NSImage? {
        guard cards.indices.contains(selectedIndex) else { return nil }
        return cards[selectedIndex].currentImage
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
        startClock()
        startClockObservers()
        startNetworkMonitor()
        updateMacBatteryStatus()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        scrollDisplayLink?.invalidate()
        ambientDebounceTask?.cancel()
        heroArtworkTask?.cancel()
        pathMonitor?.cancel()
        clockTimer?.cancel()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    private func setupUI() {
        wantsLayer = true
        layer?.backgroundColor = Theme.background.cgColor
        layer?.masksToBounds = true

        ambientGradient.colors = [
            Theme.background.cgColor,
            Theme.background.cgColor,
        ]
        ambientGradient.startPoint = CGPoint(x: 0.5, y: 1.0)
        ambientGradient.endPoint = CGPoint(x: 0.5, y: 0.15)
        layer?.insertSublayer(ambientGradient, at: 0)

        heroBackdropContainer.masksToBounds = true
        heroBackdropContainer.allowsGroupOpacity = true
        heroBackdropContainer.opacity = 0
        layer?.insertSublayer(heroBackdropContainer, above: ambientGradient)

        for backdropLayer in [heroBackdropA, heroBackdropB] {
            backdropLayer.contentsGravity = .resizeAspectFill
            backdropLayer.masksToBounds = true
            backdropLayer.edgeAntialiasingMask = []
            backdropLayer.opacity = 0
            heroBackdropContainer.addSublayer(backdropLayer)
        }

        heroScrimLayer.colors = [
            Theme.background.withAlphaComponent(0.94).cgColor,
            Theme.background.withAlphaComponent(0.44).cgColor,
            Theme.background.withAlphaComponent(0.78).cgColor,
            Theme.background.withAlphaComponent(0.94).cgColor,
        ]
        heroScrimLayer.locations = [0.0, 0.48, 0.88, 1.0]
        heroScrimLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
        heroScrimLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        heroScrimLayer.opacity = 1
        heroBackdropContainer.addSublayer(heroScrimLayer)

        heroLeftScrimLayer.colors = [
            Theme.background.withAlphaComponent(0.84).cgColor,
            Theme.background.withAlphaComponent(0.56).cgColor,
            Theme.background.withAlphaComponent(0.10).cgColor,
        ]
        heroLeftScrimLayer.locations = [0.0, 0.45, 0.88]
        heroLeftScrimLayer.startPoint = CGPoint(x: 0.0, y: 0.5)
        heroLeftScrimLayer.endPoint = CGPoint(x: 1.0, y: 0.5)
        heroLeftScrimLayer.opacity = 1
        heroBackdropContainer.addSublayer(heroLeftScrimLayer)

        headerBar.translatesAutoresizingMaskIntoConstraints = false

        gameCountLabel.font = .systemFont(ofSize: 18, weight: .medium)
        gameCountLabel.textColor = Theme.nxWhite.withAlphaComponent(0.90)
        gameCountLabel.alignment = .left
        gameCountLabel.translatesAutoresizingMaskIntoConstraints = false

        scanSpinner.style = .spinning
        scanSpinner.controlSize = .small
        scanSpinner.isIndeterminate = true
        scanSpinner.appearance = NSAppearance(named: .darkAqua)
        scanSpinner.translatesAutoresizingMaskIntoConstraints = false
        scanSpinner.isHidden = true

        clockLabel.font = .monospacedDigitSystemFont(ofSize: 20, weight: .medium)
        clockLabel.textColor = Theme.nxWhite.withAlphaComponent(0.90)
        clockLabel.translatesAutoresizingMaskIntoConstraints = false

        inputStatusStack.orientation = .horizontal
        inputStatusStack.spacing = 10
        inputStatusStack.alignment = .centerY

        wifiIconView.image = NSImage(systemSymbolName: "wifi", accessibilityDescription: nil)
        wifiIconView.contentTintColor = Theme.nxWhite.withAlphaComponent(0.90)
        wifiIconView.symbolConfiguration = .init(pointSize: 19, weight: .medium)

        macBatteryIconView.contentTintColor = Theme.nxWhite.withAlphaComponent(0.90)
        macBatteryIconView.symbolConfiguration = .init(pointSize: 21, weight: .medium)
        macBatteryLabel.font = .monospacedDigitSystemFont(ofSize: 18, weight: .medium)
        macBatteryLabel.textColor = Theme.nxWhite.withAlphaComponent(0.90)
        macBatteryStack.orientation = .horizontal
        macBatteryStack.spacing = 6
        macBatteryStack.alignment = .centerY
        macBatteryStack.addArrangedSubview(macBatteryIconView)
        macBatteryStack.addArrangedSubview(macBatteryLabel)
        macBatteryStack.isHidden = true

        headerStatusStack.orientation = .horizontal
        headerStatusStack.spacing = 18
        headerStatusStack.alignment = .centerY
        headerStatusStack.translatesAutoresizingMaskIntoConstraints = false
        headerStatusStack.addArrangedSubview(inputStatusStack)
        headerStatusStack.addArrangedSubview(wifiIconView)
        headerStatusStack.addArrangedSubview(macBatteryStack)
        headerStatusStack.addArrangedSubview(clockLabel)

        headerBar.addSubview(headerStatusStack)

        scrollView.wantsLayer = true
        scrollView.contentView.wantsLayer = true
        scrollView.drawsBackground = false
        scrollView.hasHorizontalScroller = false
        scrollView.hasVerticalScroller = false
        scrollView.borderType = .noBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.onScrollWheel = { [weak self] event in
            self?.handleScrollWheel(event)
        }
        gridContainer.wantsLayer = true
        scrollView.documentView = gridContainer
        addSubview(scrollView)
        addSubview(headerBar)

        scrollTrack.wantsLayer = true
        scrollTrack.layer?.backgroundColor = nil
        scrollTrack.translatesAutoresizingMaskIntoConstraints = false
        scrollTrack.alphaValue = 0
        scrollTrack.isHidden = true
        addSubview(scrollTrack)

        scrollThumb.wantsLayer = true
        scrollThumb.layer?.backgroundColor = Theme.nxWhite.withAlphaComponent(0.55).cgColor
        scrollThumb.layer?.cornerRadius = 1.5
        scrollTrack.addSubview(scrollThumb)

        emptyIconView.image = NSImage(
            systemSymbolName: "folder.badge.questionmark", accessibilityDescription: nil
        )
        emptyIconView.contentTintColor = Theme.nxWhite.withAlphaComponent(0.75)
        emptyIconView.symbolConfiguration = .init(pointSize: 44, weight: .regular)
        emptyIconView.translatesAutoresizingMaskIntoConstraints = false

        emptyTitleLabel.font = .systemFont(ofSize: 28, weight: .semibold)
        emptyTitleLabel.textColor = Theme.nxWhite
        emptyTitleLabel.alignment = .center
        emptyTitleLabel.translatesAutoresizingMaskIntoConstraints = false

        emptyPathPill.wantsLayer = true
        emptyPathPill.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.06).cgColor
        emptyPathPill.layer?.cornerRadius = 10
        emptyPathPill.layer?.cornerCurve = .continuous
        emptyPathPill.layer?.borderWidth = 1
        emptyPathPill.layer?.borderColor = Theme.subtleBorder.cgColor
        emptyPathPill.translatesAutoresizingMaskIntoConstraints = false

        emptyPathLabel.font = .monospacedSystemFont(ofSize: 15, weight: .medium)
        emptyPathLabel.textColor = Theme.mutedText
        emptyPathLabel.alignment = .center
        emptyPathLabel.lineBreakMode = .byTruncatingMiddle
        emptyPathLabel.translatesAutoresizingMaskIntoConstraints = false
        emptyPathPill.addSubview(emptyPathLabel)
        NSLayoutConstraint.activate([
            emptyPathLabel.topAnchor.constraint(equalTo: emptyPathPill.topAnchor, constant: 7),
            emptyPathLabel.bottomAnchor.constraint(equalTo: emptyPathPill.bottomAnchor, constant: -7),
            emptyPathLabel.leadingAnchor.constraint(equalTo: emptyPathPill.leadingAnchor, constant: 14),
            emptyPathLabel.trailingAnchor.constraint(equalTo: emptyPathPill.trailingAnchor, constant: -14),
            emptyPathLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 720),
        ])

        emptyHintsStack.orientation = .horizontal
        emptyHintsStack.spacing = 28
        emptyHintsStack.alignment = .centerY
        emptyHintsStack.setHuggingPriority(.required, for: .horizontal)
        emptyHintsStack.translatesAutoresizingMaskIntoConstraints = false

        emptyStateStack.orientation = .vertical
        emptyStateStack.spacing = 14
        emptyStateStack.alignment = .centerX
        emptyStateStack.translatesAutoresizingMaskIntoConstraints = false
        emptyStateStack.isHidden = true
        emptyStateStack.addArrangedSubview(emptyIconView)
        emptyStateStack.addArrangedSubview(emptyTitleLabel)
        emptyStateStack.addArrangedSubview(emptyPathPill)
        emptyStateStack.addArrangedSubview(emptyHintsStack)
        emptyStateStack.setCustomSpacing(24, after: emptyPathPill)
        addSubview(emptyStateStack)

        modeHintsStack.orientation = .horizontal
        modeHintsStack.spacing = 18
        modeHintsStack.alignment = .centerY

        bottomLeftStack.orientation = .horizontal
        bottomLeftStack.spacing = 20
        bottomLeftStack.alignment = .centerY
        bottomLeftStack.translatesAutoresizingMaskIntoConstraints = false
        bottomLeftStack.addArrangedSubview(gameCountLabel)
        bottomLeftStack.addArrangedSubview(modeHintsStack)
        addSubview(bottomLeftStack)

        heroDetailsView.isHidden = true
        heroDetailsView.onPlay = { [weak self] in
            self?.onCardActivated?()
        }
        heroDetailsView.onOptions = { [weak self] in
            self?.onGameOptionsAction?()
        }
        heroDetailsView.onOpenDescription = { [weak self] in
            self?.openDescriptionModal()
        }
        heroDetailsView.onOpenScreenshot = { [weak self] index in
            self?.openScreenshotLightbox(at: index)
        }
        addSubview(heroDetailsView)

        screenshotLightbox.onClose = { [weak self] in
            self?.closeScreenshotLightbox()
        }

        footerStack.orientation = .horizontal
        footerStack.spacing = 20
        footerStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(footerStack)

        pageIndicator.translatesAutoresizingMaskIntoConstraints = false
        pageIndicator.isHidden = true
        pageIndicator.onSelectPage = { [weak self] page in
            self?.jumpToPage(page)
        }
        addSubview(pageIndicator)

        pageStatusLabel.font = .monospacedDigitSystemFont(ofSize: 18, weight: .medium)
        pageStatusLabel.textColor = Theme.nxWhite.withAlphaComponent(0.90)
        pageStatusLabel.alignment = .center
        pageStatusLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(pageStatusLabel)

        rebuildFooter()
        refreshStatusLabel()

        toastContainer.wantsLayer = true
        toastContainer.layer?.backgroundColor = NSColor(white: 0.08, alpha: 0.94).cgColor
        toastContainer.layer?.cornerRadius = 18
        toastContainer.layer?.cornerCurve = .continuous
        toastContainer.layer?.borderWidth = 1.25
        toastContainer.layer?.borderColor = NSColor(white: 1.0, alpha: 0.16).cgColor
        toastContainer.layer?.shadowColor = NSColor.black.cgColor
        toastContainer.layer?.shadowOpacity = 0.55
        toastContainer.layer?.shadowRadius = 14
        toastContainer.layer?.shadowOffset = CGSize(width: 0, height: -3)
        toastContainer.isHidden = true
        toastContainer.alphaValue = 0
        toastContainer.translatesAutoresizingMaskIntoConstraints = false

        toastIconView.symbolConfiguration = .init(pointSize: 18, weight: .semibold)
        toastIconView.contentTintColor = Theme.nxWhite
        toastIconView.translatesAutoresizingMaskIntoConstraints = false

        toastLabel.font = .systemFont(ofSize: 18, weight: .semibold)
        toastLabel.textColor = Theme.nxWhite
        toastLabel.lineBreakMode = .byTruncatingTail
        toastLabel.translatesAutoresizingMaskIntoConstraints = false

        toastStack.orientation = .horizontal
        toastStack.spacing = 10
        toastStack.alignment = .centerY
        toastStack.translatesAutoresizingMaskIntoConstraints = false
        toastStack.addArrangedSubview(scanSpinner)
        toastStack.addArrangedSubview(toastIconView)
        toastStack.addArrangedSubview(toastLabel)
        toastContainer.addSubview(toastStack)
        addSubview(toastContainer)
        descriptionModal.onClose = { [weak self] in
            self?.closeDescriptionModal()
        }
        addSubview(descriptionModal)
        addSubview(screenshotLightbox)

        let scrollLeading = scrollView.leadingAnchor.constraint(
            equalTo: leadingAnchor, constant: gridLayout.isShelf ? 0 : 20
        )
        let scrollTrailing = scrollView.trailingAnchor.constraint(
            equalTo: trailingAnchor, constant: gridLayout.isShelf ? 0 : -20
        )
        scrollLeadingConstraint = scrollLeading
        scrollTrailingConstraint = scrollTrailing

        let heroLeading = heroDetailsView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 56)
        heroDetailsLeadingConstraint = heroLeading
        let heroTop = heroDetailsView.topAnchor.constraint(equalTo: scrollView.topAnchor, constant: 260)
        heroDetailsTopConstraint = heroTop
        let heroTrailing = heroDetailsView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -48)
        let heroBottom = heroDetailsView.bottomAnchor.constraint(lessThanOrEqualTo: footerStack.topAnchor, constant: -20)
        heroBottom.priority = .defaultHigh
        heroDetailsConstraints = [heroLeading, heroTop, heroTrailing, heroBottom]

        let toastCenterY = toastContainer.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor, constant: 2)
        toastCenterY.priority = .defaultHigh

        NSLayoutConstraint.activate([
            headerBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            headerBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            headerBar.topAnchor.constraint(equalTo: topAnchor),
            headerBar.heightAnchor.constraint(equalToConstant: 82),

            headerStatusStack.trailingAnchor.constraint(equalTo: headerBar.trailingAnchor, constant: -48),
            headerStatusStack.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor, constant: 2),

            scrollLeading,
            scrollTrailing,
            scrollView.topAnchor.constraint(equalTo: headerBar.bottomAnchor, constant: -28),
            scrollView.bottomAnchor.constraint(equalTo: footerStack.topAnchor, constant: -14),

            scrollTrack.leadingAnchor.constraint(equalTo: trailingAnchor, constant: -34),
            scrollTrack.widthAnchor.constraint(equalToConstant: 3),
            scrollTrack.topAnchor.constraint(equalTo: scrollView.topAnchor, constant: gridPadY),
            scrollTrack.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: -gridPadY),

            emptyStateStack.centerXAnchor.constraint(equalTo: centerXAnchor),
            emptyStateStack.centerYAnchor.constraint(equalTo: centerYAnchor),
            emptyStateStack.widthAnchor.constraint(lessThanOrEqualToConstant: 900),

            bottomLeftStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 48),
            bottomLeftStack.centerYAnchor.constraint(equalTo: footerStack.centerYAnchor),

            pageStatusLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            pageStatusLabel.centerYAnchor.constraint(equalTo: footerStack.centerYAnchor),

            footerStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -48),
            footerStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -22),

            screenshotLightbox.leadingAnchor.constraint(equalTo: leadingAnchor),
            screenshotLightbox.trailingAnchor.constraint(equalTo: trailingAnchor),
            screenshotLightbox.topAnchor.constraint(equalTo: topAnchor),
            screenshotLightbox.bottomAnchor.constraint(equalTo: bottomAnchor),

            descriptionModal.leadingAnchor.constraint(equalTo: leadingAnchor),
            descriptionModal.trailingAnchor.constraint(equalTo: trailingAnchor),
            descriptionModal.topAnchor.constraint(equalTo: topAnchor),
            descriptionModal.bottomAnchor.constraint(equalTo: bottomAnchor),

            toastStack.leadingAnchor.constraint(equalTo: toastContainer.leadingAnchor, constant: 18),
            toastStack.trailingAnchor.constraint(equalTo: toastContainer.trailingAnchor, constant: -18),
            toastStack.topAnchor.constraint(equalTo: toastContainer.topAnchor, constant: 9),
            toastStack.bottomAnchor.constraint(equalTo: toastContainer.bottomAnchor, constant: -9),

            toastContainer.centerXAnchor.constraint(equalTo: headerBar.centerXAnchor),
            toastCenterY,
            toastContainer.topAnchor.constraint(greaterThanOrEqualTo: safeAreaLayoutGuide.topAnchor, constant: 10),
            toastContainer.widthAnchor.constraint(lessThanOrEqualToConstant: 560),
        ])

        pageIndicatorVerticalConstraints = [
            pageIndicator.centerXAnchor.constraint(equalTo: scrollTrack.centerXAnchor),
            pageIndicator.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),
        ]
        pageIndicatorHorizontalConstraints = [
            pageIndicator.centerXAnchor.constraint(equalTo: centerXAnchor),
            pageIndicator.centerYAnchor.constraint(equalTo: footerStack.centerYAnchor),
        ]
        NSLayoutConstraint.activate(pageIndicatorVerticalConstraints)

        setupLaunchOverlay()
        setupQuitPrompt()
    }

    private func setupLaunchOverlay() {
        launchScrim.translatesAutoresizingMaskIntoConstraints = false
        launchScrim.isHidden = true
        addSubview(launchScrim)

        launchIconView.wantsLayer = true
        launchIconView.imageScaling = .scaleProportionallyUpOrDown
        launchIconView.layer?.cornerRadius = 36
        launchIconView.layer?.cornerCurve = .continuous
        launchIconView.layer?.masksToBounds = true
        launchIconView.translatesAutoresizingMaskIntoConstraints = false

        launchTitleLabel.font = .systemFont(ofSize: 34, weight: .bold)
        launchTitleLabel.textColor = Theme.nxWhite
        launchTitleLabel.alignment = .center
        launchTitleLabel.maximumNumberOfLines = 2
        launchTitleLabel.lineBreakMode = .byTruncatingTail
        launchTitleLabel.translatesAutoresizingMaskIntoConstraints = false

        launchStatusLabel.font = .systemFont(ofSize: 22, weight: .medium)
        launchStatusLabel.textColor = Theme.mutedText
        launchStatusLabel.translatesAutoresizingMaskIntoConstraints = false

        launchSweepBar.translatesAutoresizingMaskIntoConstraints = false

        launchCancelHintStack.orientation = .horizontal
        launchCancelHintStack.alignment = .centerY
        launchCancelHintStack.setHuggingPriority(.required, for: .horizontal)
        launchCancelHintStack.translatesAutoresizingMaskIntoConstraints = false

        launchStatusStack.orientation = .vertical
        launchStatusStack.spacing = 12
        launchStatusStack.alignment = .centerX
        launchStatusStack.translatesAutoresizingMaskIntoConstraints = false
        launchStatusStack.addArrangedSubview(launchStatusLabel)
        launchStatusStack.addArrangedSubview(launchSweepBar)
        launchStatusStack.addArrangedSubview(launchCancelHintStack)

        launchScrim.addSubview(launchIconView)
        launchScrim.addSubview(launchTitleLabel)
        launchScrim.addSubview(launchStatusStack)

        NSLayoutConstraint.activate([
            launchScrim.leadingAnchor.constraint(equalTo: leadingAnchor),
            launchScrim.trailingAnchor.constraint(equalTo: trailingAnchor),
            launchScrim.topAnchor.constraint(equalTo: topAnchor),
            launchScrim.bottomAnchor.constraint(equalTo: bottomAnchor),

            launchIconView.centerXAnchor.constraint(equalTo: launchScrim.centerXAnchor),
            launchIconView.centerYAnchor.constraint(equalTo: launchScrim.centerYAnchor, constant: -48),
            launchIconView.widthAnchor.constraint(equalToConstant: 440),
            launchIconView.heightAnchor.constraint(equalToConstant: 440),

            launchTitleLabel.topAnchor.constraint(equalTo: launchIconView.bottomAnchor, constant: 24),
            launchTitleLabel.centerXAnchor.constraint(equalTo: launchScrim.centerXAnchor),
            launchTitleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: launchScrim.leadingAnchor, constant: 80),
            launchTitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: launchScrim.trailingAnchor, constant: -80),
            launchTitleLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 960),

            launchSweepBar.widthAnchor.constraint(equalToConstant: 220),
            launchSweepBar.heightAnchor.constraint(equalToConstant: 4),

            launchStatusStack.topAnchor.constraint(equalTo: launchTitleLabel.bottomAnchor, constant: 14),
            launchStatusStack.centerXAnchor.constraint(equalTo: launchScrim.centerXAnchor),
        ])
    }

    private func setupQuitPrompt() {
        quitScrim.wantsLayer = true
        quitScrim.layer?.backgroundColor = NSColor(white: 0, alpha: 0.65).cgColor
        quitScrim.translatesAutoresizingMaskIntoConstraints = false
        quitScrim.isHidden = true
        addSubview(quitScrim)

        let card = quitCard
        card.wantsLayer = true
        card.layer?.backgroundColor = Theme.surface.cgColor
        card.layer?.cornerRadius = 24
        card.layer?.cornerCurve = .continuous
        card.layer?.borderWidth = 1
        card.layer?.borderColor = Theme.subtleBorder.cgColor
        card.translatesAutoresizingMaskIntoConstraints = false
        quitScrim.addSubview(card)
        quitScrim.contentCard = card
        quitScrim.onBackdropClick = { [weak self] in
            self?.onCancelQuitAction?()
        }

        let title = NSTextField(labelWithString: "Quit nxLaunch?")
        title.font = .systemFont(ofSize: 34, weight: .semibold)
        title.textColor = .white
        title.alignment = .center
        title.translatesAutoresizingMaskIntoConstraints = false

        quitHintStack.orientation = .horizontal
        quitHintStack.spacing = 32
        quitHintStack.translatesAutoresizingMaskIntoConstraints = false

        card.addSubview(title)
        card.addSubview(quitHintStack)

        NSLayoutConstraint.activate([
            quitScrim.leadingAnchor.constraint(equalTo: leadingAnchor),
            quitScrim.trailingAnchor.constraint(equalTo: trailingAnchor),
            quitScrim.topAnchor.constraint(equalTo: topAnchor),
            quitScrim.bottomAnchor.constraint(equalTo: bottomAnchor),

            card.centerXAnchor.constraint(equalTo: quitScrim.centerXAnchor),
            card.centerYAnchor.constraint(equalTo: quitScrim.centerYAnchor),
            card.widthAnchor.constraint(equalToConstant: 520),

            title.topAnchor.constraint(equalTo: card.topAnchor, constant: 32),
            title.centerXAnchor.constraint(equalTo: card.centerXAnchor),

            quitHintStack.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 24),
            quitHintStack.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            quitHintStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -28),
        ])
    }

    func setQuitPromptVisible(_ visible: Bool) {
        if visible {
            quitScrim.alphaValue = 0
            quitScrim.isHidden = false
            quitScrim.layoutSubtreeIfNeeded()

            let size = quitCard.bounds.size
            let startScale: CGFloat = 0.94
            let startTransform = CGAffineTransform(
                translationX: size.width * (1 - startScale) / 2,
                y: size.height * (1 - startScale) / 2
            ).scaledBy(x: startScale, y: startScale)
            quitCard.layer?.setAffineTransform(.identity)
            animateLayer(
                quitCard.layer,
                keyPath: "transform",
                from: NSValue(caTransform3D: CATransform3DMakeAffineTransform(startTransform)),
                to: NSValue(caTransform3D: CATransform3DIdentity),
                duration: 0.20,
                timing: CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            )

            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.18
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                quitScrim.animator().alphaValue = 1
            }
        } else {
            guard !quitScrim.isHidden else { return }
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.15
                ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
                quitScrim.animator().alphaValue = 0
            } completionHandler: { [weak self] in
                guard let self, quitScrim.alphaValue == 0 else { return }
                quitScrim.isHidden = true
            }
        }
    }

    private var shelfPadX: CGFloat {
        gridPadX + 20
    }

    private let heroPadX: CGFloat = 48
    private var heroSidePad: CGFloat = 48
    private var heroItemGap: CGFloat = 76

    private var shelfRightPeek: CGFloat {
        cards.count > columns ? 72 : 0
    }

    private func updateScrollViewInsets() {
        let inset: CGFloat = gridLayout.isShelf ? 0 : 20
        var changed = false
        if scrollLeadingConstraint?.constant != inset {
            scrollLeadingConstraint?.constant = inset
            changed = true
        }
        if scrollTrailingConstraint?.constant != -inset {
            scrollTrailingConstraint?.constant = -inset
            changed = true
        }
        if changed {
            layoutSubtreeIfNeeded()
        }
    }

    override func layout() {
        updateScrollViewInsets()
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ambientGradient.frame = bounds
        let overscanBounds = bounds.insetBy(dx: -2, dy: -2)
        heroBackdropContainer.frame = overscanBounds
        let containerBounds = heroBackdropContainer.bounds
        heroBackdropA.frame = containerBounds
        heroBackdropB.frame = containerBounds
        heroScrimLayer.frame = containerBounds
        heroLeftScrimLayer.frame = containerBounds
        CATransaction.commit()
        layoutGrid()
    }

    private func layoutGrid() {
        guard !cards.isEmpty else { return }
        updateScrollViewInsets()
        let area = scrollView.bounds.size
        guard area.width > 100, area.height > 100, area != lastGridSize || cards.count != lastGridCardCount || gridLayout != lastGridLayout
        else {
            return
        }
        lastGridSize = area
        lastGridCardCount = cards.count
        lastGridLayout = gridLayout

        let hGap: CGFloat = 20
        let vGap: CGFloat = 12
        let padY: CGFloat = gridPadY
        let padX: CGFloat = gridPadX

        if gridLayout.isShelf {
            let sPadX = shelfPadX
            let peekW = shelfRightPeek
            let cellW: CGFloat
            let cellH: CGFloat
            let y: CGFloat
            let itemGap: CGFloat
            let leadingOffset: CGFloat
            let trailingPad: CGFloat
            if gridLayout.isHero {
                let visibleCount: CGFloat = 6
                let availW = max(480, area.width - heroPadX * 2)
                cellW = floor(availW / (visibleCount + (visibleCount - 1) * 0.32))
                itemGap = max(56, floor((availW - visibleCount * cellW) / (visibleCount - 1)))
                let usedW = visibleCount * cellW + (visibleCount - 1) * itemGap
                heroSidePad = max(heroPadX, floor((area.width - usedW) / 2))
                heroItemGap = itemGap
                cellH = min(floor(area.height * 0.34), floor(cellW * 1.18))
                y = max(48, floor(area.height * 0.30 - cellH * 0.5))
                leadingOffset = heroSidePad + cellW + itemGap
                trailingPad = max(heroSidePad, area.width - leadingOffset - cellW)

                // Align HeroDetailsView left edge & top directly below the 1.50x zoomed game icon
                let baseSize = max(48, min(cellW / 1.12, cellH / 1.12))
                let fontSize = min(24, max(15, round(baseSize * 0.115)))
                let titleH = ceil(fontSize * 1.35)
                let minGap = max(12, round(baseSize * 0.065))
                let scaleExpand = ceil(
                    max(48, floor(min(cellW / 1.12, (cellH - titleH - minGap) / 1.12))) * (1.12 - 1) / 2
                )
                let iconSize = max(48, floor(min(cellW / 1.12, (cellH - titleH - minGap) / 1.12)))
                let boxX = floor((cellW - iconSize) / 2)
                let boxY = titleH + minGap + scaleExpand
                let zoomedIconLeftX = max(heroSidePad, floor(leadingOffset + boxX - iconSize * 0.25)) + 20
                let zoomedIconBottomY = y + cellH - boxY + ceil(iconSize * 0.25)
                heroDetailsRestingTop = zoomedIconBottomY + 30
                heroDetailsLeadingConstraint?.constant = zoomedIconLeftX
                heroDetailsTopConstraint?.constant = heroDetailsRestingTop
                NSLayoutConstraint.activate(heroDetailsConstraints)
            } else {
                let availW = area.width - sPadX * 2 - hGap * CGFloat(columns - 1) - peekW
                cellW = floor(availW / CGFloat(columns))
                itemGap = hGap
                cellH = min(floor(area.height - padY * 2), floor(cellW * 1.18))
                y = max(padY, floor((area.height - cellH) * 0.42))
                leadingOffset = sPadX
                trailingPad = sPadX
            }
            let totalWidth =
                leadingOffset + CGFloat(cards.count) * cellW + CGFloat(max(0, cards.count - 1)) * itemGap + trailingPad
            gridContainer.frame = NSRect(
                x: 0, y: 0, width: max(area.width, totalWidth), height: area.height
            )

            for (i, card) in cards.enumerated() {
                let x = leadingOffset + CGFloat(i) * (cellW + itemGap)
                card.frame = NSRect(x: x, y: y, width: cellW, height: cellH)
            }

            updateSelection(animated: false)
            return
        }

        let peekH: CGFloat = isPaginated ? peekHeight : 0

        let availW = area.width - padX * 2 - hGap * CGFloat(columns - 1)
        let availH = area.height - padY * 2 - vGap * CGFloat(visibleRows - 1) - peekH
        let cellW = floor(availW / CGFloat(columns))
        let cellH = floor(availH / CGFloat(visibleRows))

        let totalRows = Int(ceil(Double(cards.count) / Double(columns)))
        let bottomPeekPad: CGFloat = totalRows > visibleRows ? peekH : 0
        let totalHeight =
            padY * 2 + CGFloat(totalRows) * cellH + CGFloat(max(0, totalRows - 1)) * vGap + bottomPeekPad
        gridContainer.frame = NSRect(
            x: 0, y: 0, width: area.width, height: max(area.height, totalHeight)
        )

        for (i, card) in cards.enumerated() {
            let row = i / columns
            let col = i % columns
            let x = padX + CGFloat(col) * (cellW + hGap)
            let y = padY + CGFloat(row) * (cellH + vGap)
            card.frame = NSRect(x: x, y: y, width: cellW, height: cellH)
        }

        updateSelection(animated: false)
    }

    func setGames(
        _ games: [GameEntry], config: LauncherConfig, selectedKey: String?, sortMode: SortMode,
        gridLayout: GridLayout
    ) {
        let existingKeys = cards.map { LauncherState.key(for: $0.entry) }
        let incomingKeys = games.map { LauncherState.key(for: $0) }
        if !cards.isEmpty && existingKeys == incomingKeys {
            let layoutChanged = self.gridLayout != gridLayout
            self.sortMode = sortMode
            self.gridLayout = gridLayout
            if layoutChanged {
                layoutGrid()
            }
            rebuildFooter()
            refreshStatusLabel()
            return
        }

        if !cards.isEmpty && Set(existingKeys) == Set(incomingKeys) {
            let byKey = Dictionary(
                cards.map { (LauncherState.key(for: $0.entry), $0) },
                uniquingKeysWith: { first, _ in first }
            )
            let reordered = incomingKeys.compactMap { byKey[$0] }
            if reordered.count == cards.count {
                cards = reordered
                self.sortMode = sortMode
                self.gridLayout = gridLayout
                if let key = selectedKey,
                   let idx = games.firstIndex(where: { LauncherState.key(for: $0) == key })
                {
                    selectedIndex = idx
                } else {
                    selectedIndex = 0
                }
                lastGridCardCount = -1
                layoutGrid()
                rebuildFooter()
                refreshStatusLabel()
                updateAmbientColor(for: cards[selectedIndex].currentAverageColor, animated: true)
                onSelectionChanged?(cards[selectedIndex].entry)
                animateSortTransition()
                return
            }
        }

        let wasEmpty = cards.isEmpty
        self.sortMode = sortMode
        self.gridLayout = gridLayout
        if wasEmpty, !games.isEmpty, !gridLayout.isHero {
            awaitingInitialHeroBackdrop = false
        }
        lastGridSize = .zero
        cards.forEach { $0.removeFromSuperview() }
        cards.removeAll()

        if games.isEmpty {
            let dirs = config.gamesDir.map { raw -> String in
                if raw == LauncherConfig.compileSentinel {
                    let resolved = LauncherConfig.nxCompileGamesDir() ?? "/Applications"
                    return "nxCompile (\(resolved))"
                }
                return raw
            }.joined(separator: ", ")
            emptyTitleLabel.stringValue =
                config.onlyNxnative ? "No nxnative Games Found" : "No Games Found"
            emptyPathLabel.stringValue = dirs
            updateEmptyHints()
            emptyStateStack.isHidden = false
            scrollView.isHidden = true
            scrollTrack.isHidden = true
            updateAmbientColor(for: nil, animated: false)
            rebuildFooter()
            refreshStatusLabel()
            return
        }

        emptyStateStack.isHidden = true
        scrollView.isHidden = false

        for game in games {
            let card = GameCardView(entry: game)
            card.setUseNeutralBorder(backgroundStyle.usesNeutralBorder, animated: false)
            card.onSelect = { [weak self, weak card] in
                guard let self, let card, let idx = cards.firstIndex(where: { $0 === card }) else {
                    return
                }
                if idx != selectedIndex {
                    applyNewSelection(idx)
                }
            }
            card.onActivate = { [weak self] in
                self?.onCardActivated?()
            }
            card.onOptions = { [weak self] in
                self?.onGameOptionsAction?()
            }
            card.onIconLoaded = { [weak self, weak card] in
                guard let self, let card, cards.indices.contains(self.selectedIndex),
                      cards[selectedIndex] === card
                else { return }
                updateAmbientColor(for: card.currentAverageColor, animated: true)
            }
            gridContainer.addSubview(card)
            cards.append(card)
        }

        if let key = selectedKey,
           let idx = games.firstIndex(where: { LauncherState.key(for: $0) == key })
        {
            selectedIndex = idx
        } else {
            selectedIndex = min(selectedIndex, cards.count - 1)
        }
        layoutGrid()
        rebuildFooter()
        refreshStatusLabel()
        updateAmbientColor(for: cards[selectedIndex].currentAverageColor, animated: false)
        if wasEmpty {
            animateGridEntrance()
        }
    }

    private func animateGridEntrance() {
        let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
        let now = CACurrentMediaTime()
        for (i, card) in cards.enumerated() {
            let delay = min(Double(i) * 0.015, 0.24)
            guard let layer = card.layer else { continue }
            let opacityAnim = CABasicAnimation(keyPath: "opacity")
            opacityAnim.fromValue = Float(0)
            opacityAnim.toValue = Float(1)
            opacityAnim.duration = 0.22
            opacityAnim.beginTime = now + delay
            opacityAnim.timingFunction = timing
            opacityAnim.fillMode = .backwards

            let targetTransform = layer.transform
            let posAnim = CABasicAnimation(keyPath: "transform")
            posAnim.fromValue = NSValue(
                caTransform3D: CATransform3DConcat(targetTransform, CATransform3DMakeTranslation(0, -14, 0))
            )
            posAnim.toValue = NSValue(caTransform3D: targetTransform)
            posAnim.duration = 0.24
            posAnim.beginTime = now + delay
            posAnim.timingFunction = timing
            posAnim.fillMode = .backwards

            layer.add(opacityAnim, forKey: "entranceOpacity")
            layer.add(posAnim, forKey: "entranceTransform")
        }
    }

    private func animateSortTransition() {
        guard let layer = gridContainer.layer else { return }
        let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)

        let opacityAnim = CABasicAnimation(keyPath: "opacity")
        opacityAnim.fromValue = Float(0.0)
        opacityAnim.toValue = Float(1.0)
        opacityAnim.duration = 0.28
        opacityAnim.timingFunction = timing

        let posAnim = CABasicAnimation(keyPath: "transform")
        posAnim.fromValue = NSValue(caTransform3D: CATransform3DMakeTranslation(0, -8, 0))
        posAnim.toValue = NSValue(caTransform3D: CATransform3DIdentity)
        posAnim.duration = 0.28
        posAnim.timingFunction = timing

        layer.add(opacityAnim, forKey: "sortOpacity")
        layer.add(posAnim, forKey: "sortTransform")
    }

    func handlePrimaryConfirm() {
        if !screenshotLightbox.isHidden || !descriptionModal.isHidden {
            return
        }
        if gridLayout.isHero, isHeroExpanded, let zone = heroFocusZone {
            switch zone {
            case .actions(0):
                onCardActivated?()
            case .actions(1):
                onGameOptionsAction?()
            case .actions:
                break
            case .readMore:
                openDescriptionModal()
            case let .screenshots(idx):
                if activeHeroScreenshots.indices.contains(idx) {
                    openScreenshotLightbox(at: idx)
                }
            }
            return
        }
        onCardActivated?()
    }

    func handleSecondaryBack() -> Bool {
        if !screenshotLightbox.isHidden {
            closeScreenshotLightbox()
            return true
        }
        if !descriptionModal.isHidden {
            closeDescriptionModal()
            return true
        }
        if gridLayout.isHero, isHeroExpanded {
            collapseHeroDeepDive(animated: true)
            SoundFX.play(.cancel)
            Haptics.play(.tick)
            return true
        }
        return false
    }

    func moveSelection(_ dir: NavDirection, isRepeat: Bool = false) {
        if !screenshotLightbox.isHidden {
            switch dir {
            case .left: screenshotLightbox.step(-1)
            case .right: screenshotLightbox.step(1)
            case .up, .down: break
            }
            return
        }
        if !descriptionModal.isHidden {
            switch dir {
            case .up: descriptionModal.scrollBy(-64)
            case .down: descriptionModal.scrollBy(64)
            case .left, .right: break
            }
            return
        }
        guard !cards.isEmpty else { return }
        if gridLayout.isHero, isHeroExpanded {
            switch (heroFocusZone, dir) {
            case (.actions, .up), (nil, .up):
                collapseHeroDeepDive(animated: true)
                SoundFX.play(.focus)
                Haptics.play(.tick)
            case let (.actions(idx), .left):
                if idx > 0 {
                    setHeroFocusZone(.actions(idx - 1))
                    SoundFX.play(.focus)
                    Haptics.play(.tick)
                } else {
                    SoundFX.play(.blocked)
                    Haptics.play(.bump)
                }
            case let (.actions(idx), .right):
                if idx < 1 {
                    setHeroFocusZone(.actions(idx + 1))
                    SoundFX.play(.focus)
                    Haptics.play(.tick)
                } else {
                    SoundFX.play(.blocked)
                    Haptics.play(.bump)
                }
            case (.actions, .down):
                if heroDetailsView.hasReadMore {
                    setHeroFocusZone(.readMore)
                    SoundFX.play(.focus)
                    Haptics.play(.tick)
                } else if !activeHeroScreenshots.isEmpty {
                    setHeroFocusZone(.screenshots(0))
                    SoundFX.play(.focus)
                    Haptics.play(.tick)
                } else {
                    SoundFX.play(.blocked)
                    Haptics.play(.bump)
                }
            case (.readMore, .up):
                setHeroFocusZone(.actions(0))
                SoundFX.play(.focus)
                Haptics.play(.tick)
            case (.readMore, .down):
                if !activeHeroScreenshots.isEmpty {
                    setHeroFocusZone(.screenshots(0))
                    SoundFX.play(.focus)
                    Haptics.play(.tick)
                } else {
                    SoundFX.play(.blocked)
                    Haptics.play(.bump)
                }
            case (.readMore, .left), (.readMore, .right):
                break
            case (.screenshots, .up):
                setHeroFocusZone(heroDetailsView.hasReadMore ? .readMore : .actions(0))
                SoundFX.play(.focus)
                Haptics.play(.tick)
            case (.screenshots, .left):
                stepFocusedScreenshot(-1)
            case (.screenshots, .right):
                stepFocusedScreenshot(1)
            case (.screenshots, .down), (nil, .left), (nil, .right), (nil, .down):
                break
            }
            return
        }
        var next = selectedIndex
        if gridLayout.isShelf {
            switch dir {
            case .left:
                if selectedIndex > 0 {
                    next = selectedIndex - 1
                }
            case .right:
                if selectedIndex + 1 < cards.count {
                    next = selectedIndex + 1
                }
            case .down:
                if gridLayout.isHero {
                    expandHeroDeepDive(animated: true)
                    SoundFX.play(.focus)
                    Haptics.play(.tick)
                    return
                }
            case .up:
                break
            }
            applyNewSelection(next, direction: dir, isRepeat: isRepeat)
            return
        }
        switch dir {
        case .left:
            if selectedIndex % columns > 0 {
                next = selectedIndex - 1
            }
        case .right:
            if (selectedIndex % columns) < columns - 1, selectedIndex + 1 < cards.count {
                next = selectedIndex + 1
            }
        case .up:
            if selectedIndex - columns >= 0 {
                next = selectedIndex - columns
            }
        case .down:
            let lastRow = (cards.count - 1) / columns
            if selectedIndex / columns < lastRow {
                next = min(selectedIndex + columns, cards.count - 1)
            }
        }
        applyNewSelection(next, direction: dir, isRepeat: isRepeat)
    }

    func pageSelection(_ deltaPages: Int) {
        guard !isModalOpen, deltaPages != 0 else { return }
        guard !cards.isEmpty else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        let pageSize = columns * visibleRows
        let next = max(0, min(cards.count - 1, selectedIndex + deltaPages * pageSize))
        if next != selectedIndex {
            Haptics.play(.tick)
        }
        applyNewSelection(next, direction: deltaPages < 0 ? .up : .down)
    }

    private func jumpToPage(_ page: Int) {
        guard !cards.isEmpty else { return }
        let pageSize = max(1, columns * visibleRows)
        let next = max(0, min(cards.count - 1, page * pageSize))
        if next != selectedIndex {
            SoundFX.play(.focus)
            Haptics.play(.tick)
            applyNewSelection(next)
        }
    }

    private func handleScrollWheel(_ event: NSEvent) {
        guard !isModalOpen, !cards.isEmpty else { return }
        stopScrollDisplayLink()
        let multiplier: CGFloat = event.hasPreciseScrollingDeltas ? 1.0 : 28.0
        if gridLayout.isShelf {
            let rawDelta =
                abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)
                    ? event.scrollingDeltaX : event.scrollingDeltaY
            let viewW = scrollView.bounds.width
            let totalW = gridContainer.frame.width
            let maxScrollX = max(0, totalW - viewW)
            guard maxScrollX > 0 else { return }
            let curX = scrollView.contentView.bounds.origin.x
            let nextX = min(maxScrollX, max(0, curX - rawDelta * multiplier))
            targetScrollOrigin = NSPoint(x: nextX, y: 0)
            scrollView.contentView.setBoundsOrigin(targetScrollOrigin)
            let selectedMinX = cards.indices.contains(selectedIndex) ? cards[selectedIndex].frame.minX : 0
            updateShelfScrollMask(targetX: nextX, maxScrollX: maxScrollX, selectedCardMinX: selectedMinX)
        } else {
            let viewH = scrollView.bounds.height
            let totalH = gridContainer.frame.height
            let maxScrollY = max(0, totalH - viewH)
            guard maxScrollY > 0 else { return }
            let curY = scrollView.contentView.bounds.origin.y
            let nextY = min(maxScrollY, max(0, curY - event.scrollingDeltaY * multiplier))
            targetScrollOrigin = NSPoint(x: 0, y: nextY)
            scrollView.contentView.setBoundsOrigin(targetScrollOrigin)
            updateScrollThumb(for: nextY, maxScrollY: maxScrollY)
            let selectedMinY = cards.indices.contains(selectedIndex) ? cards[selectedIndex].frame.minY : 0
            updateScrollMask(targetY: nextY, maxScrollY: maxScrollY, selectedCardMinY: selectedMinY)
            let totalPages = Int(ceil(Double(cards.count) / Double(max(1, columns * visibleRows))))
            if totalPages > 8 {
                flashScrollIndicator()
            }
        }
    }

    func selectGame(_ game: GameEntry) {
        let key = LauncherState.key(for: game)
        guard let idx = cards.firstIndex(where: { LauncherState.key(for: $0.entry) == key }),
              idx != selectedIndex
        else { return }
        let previousIndex = selectedIndex
        selectedIndex = idx
        lastHeroNavDirection = idx > previousIndex ? 1 : -1
        updateSelection(animated: false, previousIndex: previousIndex)
        refreshStatusLabel()
        updateAmbientColor(for: cards[selectedIndex].currentAverageColor, animated: false)
        onSelectionChanged?(cards[selectedIndex].entry)
    }

    func playLaunchPressIn() {
        guard cards.indices.contains(selectedIndex) else { return }
        cards[selectedIndex].pressIn()
    }

    func jumpToEdge(top: Bool) {
        guard !isModalOpen else { return }
        guard !cards.isEmpty else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        applyNewSelection(top ? 0 : cards.count - 1, direction: top ? .up : .down)
    }

    private func applyNewSelection(_ next: Int, direction: NavDirection? = nil, isRepeat: Bool = false) {
        guard next != selectedIndex else {
            if !isRepeat {
                SoundFX.play(.blocked)
                Haptics.play(.bump)
                if let direction, cards.indices.contains(selectedIndex) {
                    cards[selectedIndex].bump(direction)
                }
            }
            return
        }
        let previousIndex = selectedIndex
        selectedIndex = next
        if direction == .left {
            lastHeroNavDirection = -1
        } else if direction == .right {
            lastHeroNavDirection = 1
        } else {
            lastHeroNavDirection = next > previousIndex ? 1 : (next < previousIndex ? -1 : 0)
        }
        SoundFX.play(.focus)
        Haptics.play(.tick)
        updateSelection(animated: true, previousIndex: previousIndex)
        refreshStatusLabel()

        ambientDebounceTask?.cancel()
        if isRepeat {
            ambientDebounceTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 95_000_000)
                guard let self, !Task.isCancelled, cards.indices.contains(self.selectedIndex) else {
                    return
                }
                updateAmbientColor(
                    for: cards[selectedIndex].currentAverageColor, animated: true
                )
            }
        } else {
            updateAmbientColor(for: cards[selectedIndex].currentAverageColor, animated: true)
        }
        onSelectionChanged?(cards[selectedIndex].entry)
    }

    private func updateSelection(animated: Bool, previousIndex: Int? = nil) {
        if let prev = previousIndex {
            if cards.indices.contains(prev), prev != selectedIndex {
                cards[prev].setSelected(false, shelfLift: gridLayout.isShelf, heroZoom: gridLayout.isHero, animated: animated)
            }
            if cards.indices.contains(selectedIndex) {
                cards[selectedIndex].setSelected(true, shelfLift: gridLayout.isShelf, heroZoom: gridLayout.isHero, animated: animated)
            }
        } else {
            for (i, card) in cards.enumerated() {
                card.setSelected(i == selectedIndex, shelfLift: gridLayout.isShelf, heroZoom: gridLayout.isHero, animated: animated)
            }
        }
        guard cards.indices.contains(selectedIndex) else { return }
        let cardFrame = cards[selectedIndex].frame
        let curOrigin = scrollView.contentView.bounds.origin

        if gridLayout.isShelf {
            let viewW = scrollView.bounds.width
            let totalW = gridContainer.frame.width
            let maxScrollX = max(0, totalW - viewW)
            let padX = shelfPadX
            let rightPeek = shelfRightPeek
            let hGap: CGFloat = 20
            var targetX = animated ? targetScrollOrigin.x : curOrigin.x
            if !animated {
                targetX = curOrigin.x
            }
            if maxScrollX <= 1 {
                targetX = 0
            } else if gridLayout.isHero {
                let anchorX = heroSidePad + cardFrame.width + heroItemGap
                targetX = cardFrame.minX - anchorX
            } else if selectedIndex == cards.count - 1 {
                targetX = maxScrollX
            } else if selectedIndex == 0 {
                targetX = 0
            } else if cardFrame.minX - hGap < targetX {
                targetX = max(0, cardFrame.minX - hGap)
            } else if cardFrame.maxX + padX > targetX + viewW - rightPeek {
                let leftIdx = max(0, selectedIndex - columns + 1)
                targetX = min(maxScrollX, max(0, cards[leftIdx].frame.minX - hGap))
            }
            targetX = min(maxScrollX, max(0, targetX))

            scrollTrack.isHidden = true
            scrollFadeTask?.cancel()
            scrollTrack.alphaValue = 0

            targetScrollOrigin = NSPoint(x: targetX, y: 0)
            scrollMaxExtent = maxScrollX
            scrollSelectedCardEdge = cardFrame.minX

            if animated, abs(targetX - curOrigin.x) > 0.5 || abs(curOrigin.y) > 0.5 {
                startScrollDisplayLink()
            } else {
                stopScrollDisplayLink()
                scrollView.contentView.setBoundsOrigin(targetScrollOrigin)
                updateShelfScrollMask(
                    targetX: targetX, maxScrollX: maxScrollX, selectedCardMinX: cardFrame.minX
                )
            }
            refreshHeroStage(animated: animated)
            return
        }
        refreshHeroStage(animated: animated)

        let viewH = scrollView.bounds.height
        let totalH = gridContainer.frame.height
        let maxScrollY = max(0, totalH - viewH)
        let bottomPeek: CGFloat = isPaginated ? peekHeight : 0
        var targetY = animated ? targetScrollOrigin.y : curOrigin.y
        if cardFrame.minY - gridPadY < targetY {
            targetY = max(0, cardFrame.minY - gridPadY)
        } else if cardFrame.maxY + gridPadY > targetY + viewH - bottomPeek {
            targetY = min(maxScrollY, cardFrame.maxY + gridPadY - (viewH - bottomPeek))
        }
        targetY = min(maxScrollY, max(0, targetY))

        let totalPages = Int(ceil(Double(cards.count) / Double(max(1, columns * visibleRows))))
        let showScrollTrack = maxScrollY > 1 && totalPages > 8
        scrollTrack.isHidden = !showScrollTrack
        if !showScrollTrack {
            scrollFadeTask?.cancel()
            scrollTrack.alphaValue = 0
        }

        targetScrollOrigin = NSPoint(x: 0, y: targetY)
        scrollMaxExtent = maxScrollY
        scrollSelectedCardEdge = cardFrame.minY

        if animated, abs(targetY - curOrigin.y) > 0.5 || abs(curOrigin.x) > 0.5 {
            startScrollDisplayLink()
            if showScrollTrack {
                flashScrollIndicator()
            }
        } else {
            stopScrollDisplayLink()
            scrollView.contentView.setBoundsOrigin(targetScrollOrigin)
            updateScrollThumb(for: targetY, maxScrollY: maxScrollY)
            updateScrollMask(targetY: targetY, maxScrollY: maxScrollY, selectedCardMinY: cardFrame.minY)
        }
    }

    private func updateScrollThumb(for offsetY: CGFloat, maxScrollY: CGFloat) {
        let viewH = scrollView.bounds.height
        let totalH = gridContainer.frame.height
        let trackH = scrollTrack.bounds.height
        let thumbH = max(28, trackH * (viewH / max(1, totalH)))
        let progress = maxScrollY > 0 ? (offsetY / maxScrollY) : 0
        let thumbY = (trackH - thumbH) * (1 - progress)
        scrollThumb.frame = NSRect(x: 0, y: thumbY, width: scrollTrack.bounds.width, height: thumbH)
    }

    private func startScrollDisplayLink() {
        guard scrollDisplayLink == nil else { return }
        let link = displayLink(target: self, selector: #selector(stepScroll(_:)))
        link.add(to: .main, forMode: .common)
        scrollDisplayLink = link
    }

    private func stopScrollDisplayLink() {
        scrollDisplayLink?.invalidate()
        scrollDisplayLink = nil
    }

    @objc private func stepScroll(_ link: CADisplayLink) {
        let cur = scrollView.contentView.bounds.origin
        let dx = targetScrollOrigin.x - cur.x
        let dy = targetScrollOrigin.y - cur.y
        if abs(dx) < 0.5, abs(dy) < 0.5 {
            scrollView.contentView.setBoundsOrigin(targetScrollOrigin)
            if gridLayout.isShelf {
                updateShelfScrollMask(
                    targetX: targetScrollOrigin.x,
                    maxScrollX: scrollMaxExtent,
                    selectedCardMinX: scrollSelectedCardEdge
                )
            } else {
                updateScrollThumb(for: targetScrollOrigin.y, maxScrollY: scrollMaxExtent)
                updateScrollMask(
                    targetY: targetScrollOrigin.y,
                    maxScrollY: scrollMaxExtent,
                    selectedCardMinY: scrollSelectedCardEdge
                )
            }
            stopScrollDisplayLink()
            return
        }

        let dt = min(1.0 / 30.0, max(1.0 / 240.0, link.targetTimestamp - link.timestamp))
        let alpha = CGFloat(1.0 - exp(-18.0 * dt))
        let nextOrigin = NSPoint(x: cur.x + dx * alpha, y: cur.y + dy * alpha)
        scrollView.contentView.setBoundsOrigin(nextOrigin)

        if gridLayout.isShelf {
            updateShelfScrollMask(
                targetX: nextOrigin.x,
                maxScrollX: scrollMaxExtent,
                selectedCardMinX: scrollSelectedCardEdge
            )
        } else {
            updateScrollThumb(for: nextOrigin.y, maxScrollY: scrollMaxExtent)
            updateScrollMask(
                targetY: nextOrigin.y,
                maxScrollY: scrollMaxExtent,
                selectedCardMinY: scrollSelectedCardEdge
            )
        }
    }

    private func flashScrollIndicator() {
        scrollFadeTask?.cancel()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.12
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            scrollTrack.animator().alphaValue = 1.0
        }
        scrollFadeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard let self, !Task.isCancelled else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.35
                ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                self.scrollTrack.animator().alphaValue = 0.0
            }, completionHandler: nil)
        }
    }

    private func updateScrollMask(targetY: CGFloat, maxScrollY: CGFloat, selectedCardMinY: CGFloat) {
        let bounds = scrollView.bounds
        guard maxScrollY > 1, bounds.height > 0 else {
            scrollView.layer?.mask = nil
            return
        }
        let topVisibleRowSelected = (selectedCardMinY - targetY) <= gridPadY + 4
        let hasMoreAbove = targetY > 2
        let hasMoreBelow = targetY < maxScrollY - 2
        guard hasMoreAbove || hasMoreBelow else {
            scrollView.layer?.mask = nil
            return
        }

        let topFadePt: CGFloat = topVisibleRowSelected ? (gridPadY - 2) : 48.0
        let topFrac = min(0.10, topFadePt / bounds.height)
        let bottomFrac = min(0.09, 36.0 / bounds.height)
        let topMidFrac = topFrac * 0.45
        let topMidColor =
            (hasMoreAbove ? NSColor(white: 1.0, alpha: 0.7) : NSColor.white).cgColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        scrollFadeMask.frame = bounds
        scrollFadeMask.startPoint = CGPoint(x: 0.5, y: 0.0)
        scrollFadeMask.endPoint = CGPoint(x: 0.5, y: 1.0)
        scrollFadeMask.colors = [
            (hasMoreAbove ? NSColor.clear : NSColor.white).cgColor,
            topMidColor,
            NSColor.white.cgColor,
            NSColor.white.cgColor,
            (hasMoreBelow ? NSColor.clear : NSColor.white).cgColor,
        ]
        scrollFadeMask.locations = [
            0,
            NSNumber(value: topMidFrac),
            NSNumber(value: topFrac),
            NSNumber(value: 1 - bottomFrac),
            1,
        ]
        if scrollView.layer?.mask !== scrollFadeMask {
            scrollView.layer?.mask = scrollFadeMask
        }
        CATransaction.commit()
    }

    private func updateShelfScrollMask(targetX: CGFloat, maxScrollX: CGFloat, selectedCardMinX: CGFloat) {
        scrollView.layer?.mask = nil
    }

    func setGridLayout(_ layout: GridLayout) {
        guard layout != gridLayout else { return }
        gridLayout = layout
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.22
            ctx.allowsImplicitAnimation = true
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            layoutGrid()
        }
        rebuildFooter()
        refreshStatusLabel()
        pulseStatusBadge()
        refreshHeroStage(animated: true)
    }

    func setOnlineMetadataEnabled(_ enabled: Bool) {
        onlineMetadataEnabled = enabled
        refreshHeroStage(animated: true)
    }

    func setHeroBackdropEnabled(_ enabled: Bool) {
        guard heroBackdropEnabled != enabled else { return }
        heroBackdropEnabled = enabled
        if !enabled {
            if awaitingInitialHeroBackdrop {
                awaitingInitialHeroBackdrop = false
                let avgColor = cards.indices.contains(selectedIndex) ? cards[selectedIndex].currentAverageColor : nil
                updateAmbientColor(for: avgColor, animated: true)
            }
            setHeroBackdropVisible(false, image: nil, animated: true)
        } else {
            refreshHeroStage(animated: true)
        }
    }

    func resolveInitialHeroBackdropIfNeeded() {
        guard awaitingInitialHeroBackdrop, heroArtworkTask == nil else { return }
        awaitingInitialHeroBackdrop = false
        let avgColor = cards.indices.contains(selectedIndex) ? cards[selectedIndex].currentAverageColor : nil
        updateAmbientColor(for: avgColor, animated: true)
    }

    func updateMetadata(_ metadata: [String: GameMetadata]) {
        for (key, value) in metadata {
            metadataByTitleID[key.uppercased()] = value
        }
        refreshHeroStage(animated: true)
    }

    func applyRefreshedMetadata(_ metadata: [String: GameMetadata]) {
        for (key, value) in metadata {
            metadataByTitleID[key.uppercased()] = value
        }
        activeHeroTitleID = nil
        refreshHeroStage(animated: true)
    }

    func updateLastPlayed(_ lastPlayed: [String: Double], playTime: [String: Double]? = nil) {
        lastPlayedByKey = lastPlayed
        if let playTime {
            playTimeByKey = playTime
        }
        refreshHeroStage(animated: false)
    }

    func clearMetadata() {
        metadataByTitleID.removeAll()
        activeHeroTitleID = nil
        heroDetailsView.clearImages()
        setHeroBackdropVisible(false, image: nil, animated: false)
        refreshHeroStage(animated: false)
    }

    private func refreshHeroStage(animated: Bool) {
        guard gridLayout.isHero, let entry = selectedGame else {
            if !cards.isEmpty, !gridLayout.isHero, awaitingInitialHeroBackdrop {
                awaitingInitialHeroBackdrop = false
                let avgColor = cards.indices.contains(selectedIndex) ? cards[selectedIndex].currentAverageColor : nil
                updateAmbientColor(for: avgColor, animated: animated)
            }
            heroArtworkTask?.cancel()
            heroArtworkTask = nil
            activeHeroTitleID = nil
            activeHeroScreenshots = []
            activeHeroTotalScreenshotCount = 0
            collapseHeroDeepDive(animated: false)
            NSLayoutConstraint.deactivate(heroDetailsConstraints)
            heroDetailsView.isHidden = true
            heroDetailsView.clearImages()
            setHeroBackdropVisible(false, image: nil, animated: animated)
            return
        }
        heroDetailsTopConstraint?.constant = heroDetailsRestingTop
        NSLayoutConstraint.activate(heroDetailsConstraints)

        let titleID = entry.titleID.uppercased()
        let meta = titleID.isEmpty ? nil : metadataByTitleID[titleID]
        let fallbackSub = titleID.isEmpty ? entry.bundleID : "Title ID \(titleID)"
        let key = LauncherState.key(for: entry)
        let lastPlayedText = LauncherState.formattedLastPlayed(timestamp: lastPlayedByKey[key])
        let playTimeText = LauncherState.formattedPlayTime(seconds: playTimeByKey[key])
        let navDir = lastHeroNavDirection
        lastHeroNavDirection = 0
        heroDetailsView.configure(
            title: entry.title,
            metadata: meta,
            fallbackSubtitle: fallbackSub,
            lastPlayedText: lastPlayedText,
            playTimeText: playTimeText,
            transitionDirection: animated ? navDir : 0
        )
        heroDetailsView.isHidden = false

        guard !titleID.isEmpty else {
            if awaitingInitialHeroBackdrop {
                awaitingInitialHeroBackdrop = false
                let avgColor = cards.indices.contains(selectedIndex) ? cards[selectedIndex].currentAverageColor : nil
                updateAmbientColor(for: avgColor, animated: animated)
            }
            heroArtworkTask?.cancel()
            activeHeroTitleID = nil
            activeHeroScreenshots = []
            activeHeroTotalScreenshotCount = 0
            collapseHeroDeepDive(animated: false)
            heroDetailsView.clearImages()
            setHeroBackdropVisible(false, image: nil, animated: animated)
            return
        }

        if awaitingInitialHeroBackdrop, meta == nil {
            return
        }

        let currentBackdropLayer = activeBackdropIndex == 0 ? heroBackdropA : heroBackdropB
        if activeHeroTitleID == titleID,
           !heroBackdropEnabled || (
               heroBackdropContainer.opacity > 0.01 &&
                   currentBackdropLayer.contents != nil &&
                   currentBackdropLayer.opacity > 0.01
           )
        {
            return
        }

        collapseHeroDeepDive(animated: false)
        activeHeroScreenshots = []
        activeHeroTotalScreenshotCount = 0
        heroArtworkTask?.cancel()
        let allowNet = onlineMetadataEnabled
        heroArtworkTask = Task { [weak self] in
            let artwork: (banner: NSImage?, screenshots: [NSImage])
            if let cached = await MetadataService.shared.cachedArtwork(for: titleID) {
                artwork = cached
            } else {
                if animated {
                    try? await Task.sleep(nanoseconds: 35_000_000)
                }
                guard !Task.isCancelled else { return }
                artwork = await MetadataService.shared.loadArtwork(for: titleID, allowNetwork: allowNet)
            }
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self,
                      self.gridLayout.isHero,
                      self.selectedGame?.titleID.uppercased() == titleID
                else { return }
                self.activeHeroTitleID = titleID
                self.activeHeroScreenshots = artwork.screenshots
                let totalCount = max(artwork.screenshots.count, meta?.screenshotURLs.count ?? 0)
                self.activeHeroTotalScreenshotCount = totalCount
                self.heroDetailsView.setScreenshots(artwork.screenshots, totalCount: totalCount)
                let wasAwaitingInitial = self.awaitingInitialHeroBackdrop
                self.awaitingInitialHeroBackdrop = false
                let showBackdrop = self.heroBackdropEnabled && artwork.banner != nil
                self.setHeroBackdropVisible(showBackdrop, image: showBackdrop ? artwork.banner : nil, animated: true, direction: navDir)
                if wasAwaitingInitial, !showBackdrop {
                    let avgColor = self.cards.indices.contains(self.selectedIndex)
                        ? self.cards[self.selectedIndex].currentAverageColor
                        : nil
                    self.updateAmbientColor(for: avgColor, animated: true)
                }
            }
        }
    }

    private func setHeroFocusZone(_ zone: HeroFocusZone?) {
        heroFocusZone = zone
        switch zone {
        case let .actions(idx):
            heroDetailsView.setFocusedAction(idx)
            heroDetailsView.setFocusedReadMore(false)
            heroDetailsView.setFocusedScreenshot(nil)
        case .readMore:
            heroDetailsView.setFocusedAction(nil)
            heroDetailsView.setFocusedReadMore(true)
            heroDetailsView.setFocusedScreenshot(nil)
        case let .screenshots(idx):
            heroDetailsView.setFocusedAction(nil)
            heroDetailsView.setFocusedReadMore(false)
            heroDetailsView.setFocusedScreenshot(idx)
        case nil:
            heroDetailsView.setFocusedAction(nil)
            heroDetailsView.setFocusedReadMore(false)
            heroDetailsView.setFocusedScreenshot(nil)
        }
        if isHeroExpanded {
            rebuildFooter()
        }
    }

    private func openDescriptionModal() {
        guard let entry = selectedGame else { return }
        let titleID = entry.titleID.uppercased()
        guard let desc = metadataByTitleID[titleID]?.cleanDescription, !desc.isEmpty else { return }
        if gridLayout.isHero, isHeroExpanded {
            setHeroFocusZone(.readMore)
        }
        SoundFX.play(.check)
        Haptics.play(.tick)
        descriptionModal.present(title: entry.title, description: desc, status: lastControllerStatus)
    }

    private func closeDescriptionModal() {
        SoundFX.play(.cancel)
        Haptics.play(.tick)
        descriptionModal.dismiss()
    }

    private func expandHeroDeepDive(animated: Bool) {
        guard !isHeroExpanded else { return }
        isHeroExpanded = true
        setHeroFocusZone(.actions(0))
        heroDetailsTopConstraint?.constant = heroDetailsRestingTop

        let apply = {
            for (i, card) in self.cards.enumerated() {
                card.alphaValue = (i == self.selectedIndex) ? 1.0 : 0.22
            }
        }
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.22
                ctx.allowsImplicitAnimation = true
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                apply()
            }
        } else {
            apply()
        }
        rebuildFooter()
    }

    private func collapseHeroDeepDive(animated: Bool) {
        let hasDimmedCards = cards.contains { $0.alphaValue < 0.99 }
        guard isHeroExpanded || heroFocusZone != nil || hasDimmedCards else { return }
        isHeroExpanded = false
        setHeroFocusZone(nil)
        heroDetailsTopConstraint?.constant = heroDetailsRestingTop

        let apply = {
            for card in self.cards {
                card.alphaValue = 1.0
            }
        }
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.20
                ctx.allowsImplicitAnimation = true
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                apply()
            }
        } else {
            apply()
        }
        rebuildFooter()
    }

    private func stepFocusedScreenshot(_ delta: Int) {
        guard !activeHeroScreenshots.isEmpty else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        let current: Int = if case let .screenshots(idx) = heroFocusZone {
            idx
        } else {
            0
        }
        let next = current + delta
        guard next >= 0, next < activeHeroScreenshots.count else {
            SoundFX.play(.blocked)
            Haptics.play(.bump)
            return
        }
        setHeroFocusZone(.screenshots(next))
        SoundFX.play(.focus)
        Haptics.play(.tick)
    }

    private func openScreenshotLightbox(at index: Int) {
        guard activeHeroScreenshots.indices.contains(index) else { return }
        if gridLayout.isHero, isHeroExpanded {
            setHeroFocusZone(.screenshots(index))
        }
        SoundFX.play(.check)
        Haptics.play(.tick)
        screenshotLightbox.present(
            images: activeHeroScreenshots,
            totalCount: activeHeroTotalScreenshotCount,
            index: index,
            titleID: activeHeroTitleID ?? "",
            allowNetwork: onlineMetadataEnabled,
            status: lastControllerStatus
        )
    }

    private func closeScreenshotLightbox() {
        SoundFX.play(.cancel)
        Haptics.play(.tick)
        screenshotLightbox.dismiss()
    }

    private func setHeroBackdropVisible(
        _ visible: Bool,
        image: NSImage?,
        animated: Bool,
        direction: CGFloat = 0
    ) {
        let layers = [heroBackdropA, heroBackdropB]
        let prevLayer = layers[activeBackdropIndex]

        if visible, let image {
            let nextIndex = 1 - activeBackdropIndex
            let nextLayer = layers[nextIndex]
            activeBackdropIndex = nextIndex
            let containerWasHidden = heroBackdropContainer.opacity <= 0.01

            CATransaction.begin()
            CATransaction.setDisableActions(true)
            nextLayer.contents = image.cgImage(forProposedRect: nil, context: nil, hints: nil) ?? image
            if containerWasHidden {
                // Fade the container as a single group so the scrims are already at full strength
                nextLayer.opacity = 1.0
                prevLayer.opacity = 0.0
                prevLayer.removeAnimation(forKey: "heroDrift")
                prevLayer.contents = nil
            } else {
                nextLayer.opacity = animated ? 0.0 : 1.0
            }
            CATransaction.commit()

            // Ensure incoming layer sits above outgoing layer for clean dissolve
            heroBackdropContainer.insertSublayer(nextLayer, below: heroScrimLayer)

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

            let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            let duration: CFTimeInterval = 0.26

            if animated, direction != 0 {
                let parallax = CABasicAnimation(keyPath: "transform.translation.x")
                parallax.fromValue = direction * 6.0
                parallax.toValue = 0.0
                parallax.duration = duration
                parallax.timingFunction = timing
                nextLayer.add(parallax, forKey: "heroParallax")
            }

            let apply = {
                self.heroBackdropContainer.opacity = 1.0
                nextLayer.opacity = 1.0
                prevLayer.opacity = 0.0
            }
            if animated {
                CATransaction.begin()
                CATransaction.setAnimationDuration(duration)
                CATransaction.setAnimationTimingFunction(timing)
                CATransaction.setCompletionBlock { [weak self, weak prevLayer] in
                    guard let self, let prevLayer else { return }
                    let activeLayer = activeBackdropIndex == 0 ? heroBackdropA : heroBackdropB
                    if prevLayer !== activeLayer, prevLayer.opacity == 0 {
                        prevLayer.removeAnimation(forKey: "heroDrift")
                        prevLayer.contents = nil
                    }
                }
                apply()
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
                self.heroBackdropA.opacity = 0.0
                self.heroBackdropB.opacity = 0.0
                self.heroBackdropA.contents = nil
                self.heroBackdropB.contents = nil
                self.heroBackdropA.removeAnimation(forKey: "heroDrift")
                self.heroBackdropB.removeAnimation(forKey: "heroDrift")
            }
            if animated {
                CATransaction.begin()
                CATransaction.setAnimationDuration(0.26)
                CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0))
                CATransaction.setCompletionBlock { [weak self] in
                    guard let self, heroBackdropContainer.opacity == 0 else { return }
                    CATransaction.begin()
                    CATransaction.setDisableActions(true)
                    clearBackdropLayers()
                    CATransaction.commit()
                }
                heroBackdropContainer.opacity = 0.0
                CATransaction.commit()
            } else {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                heroBackdropContainer.opacity = 0.0
                clearBackdropLayers()
                CATransaction.commit()
            }
        }
    }

    /// Briefly pulses the top-right status badge to confirm sort or layout changes.
    func pulseStatusBadge() {
        guard let layer = bottomLeftStack.layer else { return }
        let anim = CAKeyframeAnimation(keyPath: "transform.scale")
        anim.values = [1.0, 1.08, 1.0]
        anim.keyTimes = [0, 0.4, 1]
        anim.duration = 0.22
        anim.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(anim, forKey: "statusPulse")
    }

    func updateControllerStatus(
        _ status: ControllerStatus, sortMode: SortMode, gridLayout: GridLayout
    ) {
        self.sortMode = sortMode
        self.gridLayout = gridLayout
        lastControllerStatus = status
        currentGlyphs = status.glyphs
        rebuildFooter()
        if !emptyStateStack.isHidden {
            updateEmptyHints()
        }
        if !launchScrim.isHidden {
            updateLaunchCancelHint()
        }
        refreshStatusLabel()
    }

    private func updateEmptyHints() {
        let hints: [(symbol: String, controllerText: String, keyboardText: String, action: (() -> Void)?)] = [
            (currentGlyphs.menu, "Settings", "Settings (,)", { [weak self] in self?.onOpenSettingsAction?() }),
            (currentGlyphs.l3, "Rescan", "Rescan (R)", { [weak self] in self?.onRescanAction?() }),
        ]
        Self.populateHintStack(
            emptyHintsStack, hints: hints, isControllerConnected: isControllerConnected
        )
    }

    func setShowBatteryPercentage(_ show: Bool) {
        showBatteryPercentage = show
        refreshStatusLabel()
        updateMacBatteryStatus()
    }

    private func refreshStatusLabel() {
        refreshInputStatus()

        gameCountLabel.stringValue = "\(cards.count) \(cards.count == 1 ? "game" : "games")"

        if isPaginated {
            let pageSize = columns * visibleRows
            let zeroBasedPage = selectedIndex / pageSize
            let currentPage = zeroBasedPage + 1
            let totalPages = Int(ceil(Double(cards.count) / Double(pageSize)))
            if totalPages <= 8 {
                if gridLayout.isShelf {
                    NSLayoutConstraint.deactivate(pageIndicatorVerticalConstraints)
                    NSLayoutConstraint.activate(pageIndicatorHorizontalConstraints)
                    pageIndicator.update(currentPage: zeroBasedPage, totalPages: totalPages, axis: .horizontal)
                } else {
                    NSLayoutConstraint.deactivate(pageIndicatorHorizontalConstraints)
                    NSLayoutConstraint.activate(pageIndicatorVerticalConstraints)
                    pageIndicator.update(currentPage: zeroBasedPage, totalPages: totalPages, axis: .vertical)
                }
                pageStatusLabel.stringValue = ""
                pageStatusLabel.isHidden = true
            } else {
                pageIndicator.isHidden = true
                let font = NSFont.monospacedDigitSystemFont(ofSize: 18, weight: .semibold)
                let mutedFont = NSFont.monospacedDigitSystemFont(ofSize: 18, weight: .medium)
                let attr = NSMutableAttributedString(
                    string: "\(currentPage)",
                    attributes: [.font: font, .foregroundColor: Theme.nxWhite]
                )
                attr.append(
                    NSAttributedString(
                        string: " / \(totalPages)",
                        attributes: [.font: mutedFont, .foregroundColor: Theme.nxWhite.withAlphaComponent(0.55)]
                    )
                )
                pageStatusLabel.attributedStringValue = attr
                pageStatusLabel.isHidden = false
            }
        } else {
            pageIndicator.isHidden = true
            pageStatusLabel.stringValue = ""
            pageStatusLabel.isHidden = true
        }
    }

    private func animateLayer(
        _ layer: CALayer?,
        keyPath: String,
        from fromValue: Any,
        to toValue: Any,
        duration: CFTimeInterval,
        timing: CAMediaTimingFunction
    ) {
        guard let layer else { return }
        let anim = CABasicAnimation(keyPath: keyPath)
        anim.fromValue = fromValue
        anim.toValue = toValue
        anim.duration = duration
        anim.timingFunction = timing
        anim.fillMode = .backwards
        layer.add(anim, forKey: keyPath)
    }

    private func setChromeReceded(
        _ receded: Bool,
        duration: CFTimeInterval,
        timing: CAMediaTimingFunction
    ) {
        let chromeViews: [NSView] = [
            scrollView, heroDetailsView, headerBar, bottomLeftStack, footerStack, pageIndicator, pageStatusLabel,
        ]
        let targetAlpha: CGFloat = receded ? 0.0 : 1.0
        let scale: CGFloat = receded ? 1.04 : 1.0
        let applyInstant = duration <= 0

        let applyTransforms = {
            for view in chromeViews {
                view.wantsLayer = true
                if receded {
                    let size = view.bounds.size
                    let t = CGAffineTransform(
                        translationX: size.width * (1 - scale) / 2,
                        y: size.height * (1 - scale) / 2
                    ).scaledBy(x: scale, y: scale)
                    view.layer?.setAffineTransform(t)
                } else {
                    view.layer?.setAffineTransform(.identity)
                }
            }
        }

        if applyInstant {
            for view in chromeViews {
                view.alphaValue = targetAlpha
            }
            applyTransforms()
            return
        }

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = duration
            ctx.allowsImplicitAnimation = true
            ctx.timingFunction = timing
            for view in chromeViews {
                view.animator().alphaValue = targetAlpha
            }
            applyTransforms()
        }
    }

    private func resetLaunchOverlayState() {
        isReturningFromLaunch = false
        launchSweepBar.stopAnimation()
        launchScrim.isHidden = true
        launchScrim.alphaValue = 1
        launchScrim.resetState()
        launchIconView.alphaValue = 1
        launchTitleLabel.alphaValue = 1
        launchStatusStack.alphaValue = 1
        launchIconView.layer?.removeAllAnimations()
        launchIconView.layer?.setAffineTransform(.identity)
        launchIconView.layer?.cornerRadius = 36
        launchIconView.layer?.shadowOpacity = 0
        launchIconView.image = nil
        setChromeReceded(false, duration: 0, timing: CAMediaTimingFunction(name: .linear))
        if cards.indices.contains(selectedIndex) {
            cards[selectedIndex].restoreSelectionTransform(animated: true)
        }
    }

    private func updateLaunchCancelHint() {
        Self.populateHintStack(
            launchCancelHintStack,
            hints: [(currentGlyphs.b, "Cancel", "Cancel (Esc)", { [weak self] in self?.onCancelLaunchAction?() })],
            isControllerConnected: isControllerConnected,
            fontSize: 16,
            glyphSize: 19
        )
    }

    func setLaunchingGame(_ game: GameEntry?) {
        if let game {
            updateLaunchCancelHint()
            isReturningFromLaunch = false
            let card = cards.first { LauncherState.key(for: $0.entry) == LauncherState.key(for: game) }
                ?? (cards.indices.contains(selectedIndex) ? cards[selectedIndex] : nil)
            let accentColor = card?.currentAccentColor ?? Theme.nxWhite

            launchTitleLabel.stringValue = game.title
            launchIconView.image = card?.currentIconImage
            launchScrim.configure(
                style: backgroundStyle,
                averageColor: card?.currentAverageColor,
                accentColor: accentColor
            )
            launchSweepBar.configure(accentColor: accentColor)

            launchScrim.alphaValue = 1
            launchScrim.isHidden = false
            launchScrim.layoutSubtreeIfNeeded()
            launchSweepBar.startAnimation()

            let timing = CAMediaTimingFunction(controlPoints: 0.16, 1.0, 0.30, 1.0)
            let duration: CFTimeInterval = 0.28
            let startScale: CGFloat = 0.92
            let iconSize = launchIconView.bounds.size
            let startTransform = CGAffineTransform(
                translationX: iconSize.width * (1 - startScale) / 2,
                y: iconSize.height * (1 - startScale) / 2
            ).scaledBy(x: startScale, y: startScale)

            launchIconView.alphaValue = 1
            launchIconView.layer?.removeAllAnimations()
            launchIconView.layer?.setAffineTransform(.identity)
            launchIconView.layer?.cornerRadius = iconSize.width * 0.225
            launchIconView.layer?.shadowColor = accentColor.cgColor
            launchIconView.layer?.shadowRadius = 26
            launchIconView.layer?.shadowOffset = CGSize(width: 0, height: -4)
            launchIconView.layer?.shadowOpacity = 0.55

            launchScrim.animateIn(duration: duration, timing: timing)
            animateLayer(
                launchIconView.layer,
                keyPath: "transform",
                from: NSValue(caTransform3D: CATransform3DMakeAffineTransform(startTransform)),
                to: NSValue(caTransform3D: CATransform3DIdentity),
                duration: duration,
                timing: timing
            )
            animateLayer(
                launchIconView.layer,
                keyPath: "opacity",
                from: Float(0),
                to: Float(1),
                duration: duration,
                timing: timing
            )

            launchTitleLabel.alphaValue = 0
            launchStatusStack.alphaValue = 0
            setChromeReceded(true, duration: duration, timing: timing)

            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = duration
                ctx.timingFunction = timing
                launchTitleLabel.animator().alphaValue = 1
                launchStatusStack.animator().alphaValue = 1
            }
        } else {
            guard !launchScrim.isHidden, !isReturningFromLaunch else { return }
            isReturningFromLaunch = true

            if launchIconView.image != nil {
                let timing = CAMediaTimingFunction(controlPoints: 0.16, 1.0, 0.30, 1.0)
                let duration: CFTimeInterval = 0.26
                let currentIconAlpha = Float(launchIconView.alphaValue)
                let endScale: CGFloat = 0.94
                let iconSize = launchIconView.bounds.size
                let endTransform = CGAffineTransform(
                    translationX: iconSize.width * (1 - endScale) / 2,
                    y: iconSize.height * (1 - endScale) / 2
                ).scaledBy(x: endScale, y: endScale)

                CATransaction.begin()
                CATransaction.setCompletionBlock { [weak self] in
                    guard let self, isReturningFromLaunch else { return }
                    resetLaunchOverlayState()
                }

                launchIconView.alphaValue = 0
                launchIconView.layer?.setAffineTransform(endTransform)
                launchIconView.layer?.shadowOpacity = 0

                launchScrim.animateOut(duration: duration, timing: timing)
                animateLayer(
                    launchIconView.layer,
                    keyPath: "transform",
                    from: NSValue(caTransform3D: CATransform3DIdentity),
                    to: NSValue(caTransform3D: CATransform3DMakeAffineTransform(endTransform)),
                    duration: duration,
                    timing: timing
                )
                animateLayer(
                    launchIconView.layer,
                    keyPath: "opacity",
                    from: currentIconAlpha,
                    to: Float(0),
                    duration: duration,
                    timing: timing
                )
                CATransaction.commit()

                setChromeReceded(false, duration: duration, timing: timing)
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.16
                    ctx.timingFunction = timing
                    launchTitleLabel.animator().alphaValue = 0
                    launchStatusStack.animator().alphaValue = 0
                }
            } else {
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.28
                    ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    launchScrim.animator().alphaValue = 0
                } completionHandler: {
                    self.resetLaunchOverlayState()
                }
            }
        }
    }

    /// Dissolves the launch icon, title, and progress bar into solid black so the launcher grid stays hidden during game startup.
    func fadeLaunchContentToBlack() {
        guard !launchScrim.isHidden else { return }
        let endScale: CGFloat = 1.06
        let size = launchIconView.bounds.size
        let endTransform = CGAffineTransform(
            translationX: size.width * (1 - endScale) / 2,
            y: size.height * (1 - endScale) / 2
        ).scaledBy(x: endScale, y: endScale)
        let timing = CAMediaTimingFunction(name: .easeInEaseOut)

        launchScrim.fadeToBlack(duration: 0.25, timing: timing)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.25
            ctx.timingFunction = timing
            ctx.allowsImplicitAnimation = true
            launchIconView.animator().alphaValue = 0
            launchTitleLabel.animator().alphaValue = 0
            launchStatusStack.animator().alphaValue = 0
            launchIconView.layer?.setAffineTransform(endTransform)
        } completionHandler: {
            self.launchSweepBar.stopAnimation()
        }
    }

    func setScanning(_ scanning: Bool) {
        if scanning {
            toastDismissTask?.cancel()
            toastDismissTask = nil
            isShowingScanToast = true
            toastLabel.stringValue = "Scanning…"
            toastIconView.image = nil
            toastIconView.isHidden = true
            scanSpinner.isHidden = false
            scanSpinner.startAnimation(nil)
            toastContainer.layer?.borderColor = NSColor(white: 1.0, alpha: 0.16).cgColor
            presentToastContainer()
        } else {
            scanSpinner.stopAnimation(nil)
            scanSpinner.isHidden = true
            if isShowingScanToast {
                isShowingScanToast = false
                hideToast()
            }
        }
    }

    func showToast(
        _ message: String,
        symbol: String? = nil,
        style: ToastStyle = .info,
        duration: TimeInterval = 2.6
    ) {
        toastDismissTask?.cancel()
        isShowingScanToast = false
        scanSpinner.stopAnimation(nil)
        scanSpinner.isHidden = true

        toastLabel.stringValue = message
        if let symbol, let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) {
            toastIconView.image = image
            toastIconView.isHidden = false
        } else {
            toastIconView.image = nil
            toastIconView.isHidden = true
        }

        switch style {
        case .info:
            toastIconView.contentTintColor = Theme.nxWhite
            toastContainer.layer?.borderColor = NSColor(white: 1.0, alpha: 0.16).cgColor
        case .success:
            toastIconView.contentTintColor = NSColor(srgbRed: 0.44, green: 0.88, blue: 0.60, alpha: 1.0)
            toastContainer.layer?.borderColor = NSColor(srgbRed: 0.44, green: 0.88, blue: 0.60, alpha: 0.35).cgColor
        case .error:
            toastIconView.contentTintColor = NSColor(srgbRed: 1.0, green: 0.44, blue: 0.44, alpha: 1.0)
            toastContainer.layer?.borderColor = NSColor(srgbRed: 1.0, green: 0.44, blue: 0.44, alpha: 0.45).cgColor
        }

        presentToastContainer()

        toastDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
            guard let self, !Task.isCancelled else { return }
            hideToast()
        }
    }

    private func presentToastContainer() {
        let wasHidden = toastContainer.isHidden || toastContainer.alphaValue < 0.05
        toastContainer.isHidden = false
        toastContainer.layoutSubtreeIfNeeded()
        let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
        toastContainer.layer?.setAffineTransform(.identity)
        if wasHidden {
            toastContainer.alphaValue = 0
            animateLayer(
                toastContainer.layer,
                keyPath: "transform",
                from: NSValue(caTransform3D: CATransform3DMakeTranslation(0, 8, 0)),
                to: NSValue(caTransform3D: CATransform3DIdentity),
                duration: 0.20,
                timing: timing
            )
        }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            ctx.timingFunction = timing
            toastContainer.animator().alphaValue = 1
        }
    }

    private func hideToast() {
        toastDismissTask?.cancel()
        toastDismissTask = nil
        guard !toastContainer.isHidden else { return }
        let timing = CAMediaTimingFunction(name: .easeIn)
        animateLayer(
            toastContainer.layer,
            keyPath: "transform",
            from: NSValue(caTransform3D: CATransform3DIdentity),
            to: NSValue(caTransform3D: CATransform3DMakeTranslation(0, 6, 0)),
            duration: 0.16,
            timing: timing
        )
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.22
            ctx.timingFunction = timing
            toastContainer.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            guard let self, toastContainer.alphaValue == 0 else { return }
            toastContainer.layer?.setAffineTransform(.identity)
            toastContainer.isHidden = true
        }
    }

    func setStatusMessage(_ msg: String?) {
        if let msg, !msg.isEmpty {
            showToast(msg, symbol: "exclamationmark.triangle.fill", style: .error, duration: 3.4)
        } else {
            hideToast()
        }
    }

    func setBackgroundStyle(_ style: LauncherBackgroundStyle, animated: Bool) {
        backgroundStyle = style
        let neutral = style.usesNeutralBorder
        cards.forEach { $0.setUseNeutralBorder(neutral, animated: animated) }
        let avgColor = cards.indices.contains(selectedIndex) ? cards[selectedIndex].currentAverageColor : nil
        updateAmbientColor(for: avgColor, animated: animated)
    }

    private func updateAmbientColor(for avgColor: NSColor?, animated: Bool) {
        let suppressForInitialHeroLoad = awaitingInitialHeroBackdrop && gridLayout.isHero && heroBackdropEnabled
        let topColor: CGColor
        let bottomColor: CGColor
        switch backgroundStyle {
        case .dynamic:
            if !suppressForInitialHeroLoad, let avg = avgColor {
                topColor =
                    avg.blended(withFraction: 0.5, of: Theme.background)?.cgColor ?? Theme.background.cgColor
            } else {
                topColor = Theme.background.cgColor
            }
            bottomColor = Theme.background.cgColor
        case .black:
            topColor = NSColor.black.cgColor
            bottomColor = NSColor.black.cgColor
        case .slate, .red, .blue, .green, .orange, .yellow, .purple, .pink:
            if !suppressForInitialHeroLoad, let swatch = backgroundStyle.swatchColor {
                topColor =
                    swatch.blended(withFraction: 0.5, of: Theme.background)?.cgColor ?? Theme.background.cgColor
            } else {
                topColor = Theme.background.cgColor
            }
            bottomColor = Theme.background.cgColor
        }
        let apply = {
            self.ambientGradient.colors = [topColor, bottomColor]
        }
        if animated {
            let anim = CABasicAnimation(keyPath: "colors")
            anim.duration = 0.35
            ambientGradient.add(anim, forKey: "colors")
            apply()
        } else {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            apply()
            CATransaction.commit()
        }
    }

    func releaseIconCaches() {
        cards.forEach { $0.releaseIcon() }
        heroArtworkTask?.cancel()
        heroArtworkTask = nil
        activeHeroTitleID = nil
        activeHeroScreenshots = []
        activeHeroTotalScreenshotCount = 0
        collapseHeroDeepDive(animated: false)
        if !screenshotLightbox.isHidden {
            screenshotLightbox.dismiss()
        }
        if !descriptionModal.isHidden {
            descriptionModal.dismiss()
        }
        heroDetailsView.clearImages()
        setHeroBackdropVisible(false, image: nil, animated: false)
        Task {
            await MetadataService.shared.releaseImageCaches()
        }
    }

    func reloadIconCaches() {
        cards.forEach { $0.loadIcon() }
        refreshHeroStage(animated: false)
    }

    func screensaverItems(state: LauncherState) -> [ScreensaverGameItem] {
        cards.map { card in
            let key = LauncherState.key(for: card.entry)
            return ScreensaverGameItem(
                entry: card.entry,
                icon: card.currentImage,
                accentColor: card.currentAccentColorIfLoaded,
                playTimeSeconds: state.playTimeSeconds[key]
            )
        }
    }

    func pauseClock() {
        clockTimer?.cancel()
        clockTimer = nil
    }

    func resumeClock() {
        updateClock()
        guard clockTimer == nil else { return }
        startClock()
    }

    private func startClock() {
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

    private func startClockObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleSystemClockOrWake),
            name: .NSSystemClockDidChange,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(handleSystemClockOrWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
    }

    @objc private func handleSystemClockOrWake() {
        if clockTimer != nil {
            clockTimer?.cancel()
            clockTimer = nil
            startClock()
        } else {
            updateClock()
        }
    }

    private func updateClock() {
        clockLabel.stringValue = clockFormatter.string(from: Date())
        updateMacBatteryStatus()
    }

    private func startNetworkMonitor() {
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let connected = path.status == .satisfied
            let isWifi = path.usesInterfaceType(.wifi)
            let isWired = path.usesInterfaceType(.wiredEthernet)
            Task { @MainActor [weak self] in
                guard let self else { return }
                let symbol = if !connected {
                    "wifi.slash"
                } else if isWired, !isWifi {
                    "network"
                } else {
                    "wifi"
                }
                wifiIconView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
                wifiIconView.contentTintColor =
                    connected ? Theme.nxWhite.withAlphaComponent(0.85) : Theme.mutedText
            }
        }
        monitor.start(queue: DispatchQueue.global(qos: .utility))
        pathMonitor = monitor
    }

    private func updateMacBatteryStatus() {
        guard
            let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
            let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef]
        else {
            macBatteryStack.isHidden = true
            return
        }
        for source in sources {
            guard
                let desc = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue()
                as? [String: Any],
                let type = desc[kIOPSTypeKey] as? String,
                type == kIOPSInternalBatteryType,
                let current = desc[kIOPSCurrentCapacityKey] as? Int,
                let maxCap = desc[kIOPSMaxCapacityKey] as? Int,
                maxCap > 0
            else { continue }

            let pct = max(0, min(100, Int(round(Double(current) / Double(maxCap) * 100.0))))
            let isCharging = (desc[kIOPSIsChargingKey] as? Bool) ?? false
            let symbol = if isCharging {
                "battery.100.bolt"
            } else if pct >= 85 {
                "battery.100"
            } else if pct >= 60 {
                "battery.75"
            } else if pct >= 35 {
                "battery.50"
            } else if pct >= 15 {
                "battery.25"
            } else {
                "battery.0"
            }
            macBatteryIconView.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            macBatteryLabel.stringValue = "\(pct)%"
            macBatteryLabel.isHidden = !showBatteryPercentage
            macBatteryStack.isHidden = false
            return
        }
        macBatteryStack.isHidden = true
    }

    private func refreshInputStatus() {
        let connected = isControllerConnected
        let controllers = lastControllerStatus?.controllers ?? []
        let signature = "\(connected)|\(showBatteryPercentage)|\(controllers.map { "\($0.playerNumber):\($0.batteryText ?? ""):\($0.isLowBattery)" }.joined(separator: ","))"
        guard signature != lastInputStatusSignature else { return }
        lastInputStatusSignature = signature

        for view in inputStatusStack.arrangedSubviews {
            inputStatusStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        let normalTint = Theme.nxWhite.withAlphaComponent(0.90)
        guard connected, !controllers.isEmpty else {
            inputStatusStack.addArrangedSubview(
                makeInputStatusItem(symbolName: "keyboard", text: nil, tint: normalTint)
            )
            return
        }

        if controllers.count == 1 {
            let controller = controllers[0]
            let text = showBatteryPercentage ? controller.batteryText : nil
            let tint = controller.isLowBattery ? Theme.lowBattery : normalTint
            inputStatusStack.addArrangedSubview(
                makeInputStatusItem(symbolName: "gamecontroller.fill", text: text, tint: tint)
            )
            return
        }

        let anyLow = controllers.contains(where: \.isLowBattery)
        if controllers.count <= 4, showBatteryPercentage {
            for controller in controllers {
                let text = if let bat = controller.batteryText {
                    "P\(controller.playerNumber) \(bat)"
                } else {
                    "P\(controller.playerNumber)"
                }
                let tint = controller.isLowBattery ? Theme.lowBattery : normalTint
                inputStatusStack.addArrangedSubview(
                    makeInputStatusItem(symbolName: "gamecontroller.fill", text: text, tint: tint)
                )
            }
            return
        }

        let summaryText = if controllers.count > 4, showBatteryPercentage,
                             let minPct = controllers.compactMap(\.batteryPercent).min()
        {
            "×\(controllers.count) · min \(minPct)%"
        } else {
            "×\(controllers.count)"
        }
        inputStatusStack.addArrangedSubview(
            makeInputStatusItem(
                symbolName: "gamecontroller.fill",
                text: summaryText,
                tint: anyLow ? Theme.lowBattery : normalTint
            )
        )
    }

    private func makeInputStatusItem(symbolName: String, text: String?, tint: NSColor) -> NSView {
        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.spacing = 5
        stack.alignment = .centerY

        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
        icon.contentTintColor = tint
        icon.symbolConfiguration = .init(pointSize: 21, weight: .medium)
        stack.addArrangedSubview(icon)

        if let text, !text.isEmpty {
            let label = NSTextField(labelWithString: text)
            label.font = .monospacedDigitSystemFont(ofSize: 18, weight: .medium)
            label.textColor = tint
            stack.addArrangedSubview(label)
        }
        return stack
    }

    private static func viewModeIcon(for layout: GridLayout) -> NSImage {
        let cols: Int
        let rows: Int
        let square: CGFloat
        let gap: CGFloat
        let radius: CGFloat
        let lineWidth: CGFloat

        switch layout {
        case .compact:
            cols = 4; rows = 3; square = 4.2; gap = 1.6; radius = 1.0; lineWidth = 1.25
        case .cozy:
            cols = 3; rows = 2; square = 6.4; gap = 2.2; radius = 1.5; lineWidth = 1.4
        case .showcase:
            cols = 2; rows = 2; square = 7.2; gap = 2.6; radius = 1.8; lineWidth = 1.5
        case .shelfMedium:
            cols = 4; rows = 1; square = 5.6; gap = 1.8; radius = 1.4; lineWidth = 1.35
        case .shelf:
            cols = 3; rows = 1; square = 8.0; gap = 2.2; radius = 1.8; lineWidth = 1.5
        case .hero:
            let size = NSSize(width: 30, height: 18)
            let image = NSImage(size: size, flipped: false) { _ in
                NSColor.black.setStroke()
                let sq: CGFloat = 3.8
                let gap: CGFloat = 1.8
                let startX: CGFloat = 6.0
                for col in 0 ..< 3 {
                    let topRect = NSRect(x: startX + CGFloat(col) * (sq + gap), y: 11.8, width: sq, height: sq)
                    let topPath = NSBezierPath(roundedRect: topRect, xRadius: 1.0, yRadius: 1.0)
                    topPath.lineWidth = 1.25
                    topPath.stroke()
                }
                let heroRect = NSRect(x: 6.0, y: 2.2, width: 18.0, height: 7.4)
                let heroPath = NSBezierPath(roundedRect: heroRect, xRadius: 1.8, yRadius: 1.8)
                heroPath.lineWidth = 1.35
                heroPath.stroke()
                return true
            }
            image.isTemplate = true
            return image
        }

        let size = NSSize(width: 30, height: 18)
        let contentW = CGFloat(cols) * square + CGFloat(cols - 1) * gap
        let contentH = CGFloat(rows) * square + CGFloat(rows - 1) * gap
        let startX = (size.width - contentW) / 2
        let startY = (size.height - contentH) / 2

        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.black.setStroke()
            for row in 0 ..< rows {
                for col in 0 ..< cols {
                    let rect = NSRect(
                        x: startX + CGFloat(col) * (square + gap),
                        y: startY + CGFloat(row) * (square + gap),
                        width: square,
                        height: square
                    )
                    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
                    path.lineWidth = lineWidth
                    path.stroke()
                }
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    private func rebuildFooter() {
        let modeHints: [(symbol: String, inlineIcon: NSImage?, controllerText: String, keyboardText: String, suffixText: String?, action: (() -> Void)?)] = [
            (currentGlyphs.y, nil, "Sort: \(sortMode.label)", "Sort: \(sortMode.label) (Tab)", nil, { [weak self] in self?.onToggleSortAction?() }),
            (currentGlyphs.grid, Self.viewModeIcon(for: gridLayout), "View:", "View:", "(G)", { [weak self] in self?.onToggleViewAction?() }),
        ]
        Self.populateHintStack(
            modeHintsStack,
            hints: modeHints,
            isControllerConnected: isControllerConnected,
            fontSize: 18,
            glyphSize: 22
        )

        var footerHints: [(symbol: String, controllerText: String, keyboardText: String, action: (() -> Void)?)]
        if gridLayout.isHero, isHeroExpanded {
            let primaryLabel = switch heroFocusZone {
            case .actions(1): "Options"
            case .readMore: "Read"
            case .screenshots: "View"
            default: "Play"
            }
            footerHints = [
                (currentGlyphs.a, primaryLabel, "\(primaryLabel) (Return)", { [weak self] in self?.handlePrimaryConfirm() }),
                (currentGlyphs.x, "Options", "Options (O)", { [weak self] in self?.onGameOptionsAction?() }),
                (currentGlyphs.b, "Back", "Back (Esc)", { [weak self] in _ = self?.handleSecondaryBack() }),
            ]
        } else {
            footerHints = [
                (currentGlyphs.a, "Play", "Play (Return)", { [weak self] in self?.onCardActivated?() }),
                (currentGlyphs.x, "Options", "Options (O)", { [weak self] in self?.onGameOptionsAction?() }),
            ]
            if isPaginated {
                footerHints.append((currentGlyphs.lb, "Page", "Page (PgUp/PgDn)", { [weak self] in self?.pageSelection(1) }))
            }
            footerHints.append((currentGlyphs.menu, "Settings", "Settings (,)", { [weak self] in self?.onOpenSettingsAction?() }))
            footerHints.append((currentGlyphs.b, "Quit", "Quit (Esc)", { [weak self] in self?.onQuitAction?() }))
        }
        Self.populateHintStack(
            footerStack,
            hints: footerHints,
            isControllerConnected: isControllerConnected,
            fontSize: 18,
            glyphSize: 22
        )

        let quitHints: [(symbol: String, controllerText: String, keyboardText: String, action: (() -> Void)?)] = [
            (currentGlyphs.a, "Quit", "Quit (Return)", { [weak self] in self?.onConfirmQuitAction?() }),
            (currentGlyphs.b, "Cancel", "Cancel (Esc)", { [weak self] in self?.onCancelQuitAction?() }),
        ]
        Self.populateHintStack(quitHintStack, hints: quitHints, isControllerConnected: isControllerConnected)
    }

    static func populateHintStack(
        _ stack: NSStackView,
        hints: [(symbol: String, controllerText: String, keyboardText: String)],
        isControllerConnected: Bool,
        fontSize: CGFloat = 18,
        glyphSize: CGFloat = 24
    ) {
        let mapped = hints.map { ($0.symbol, $0.controllerText, $0.keyboardText, (() -> Void)?.none) }
        populateHintStack(
            stack,
            hints: mapped,
            isControllerConnected: isControllerConnected,
            fontSize: fontSize,
            glyphSize: glyphSize
        )
    }

    static func populateHintStack(
        _ stack: NSStackView,
        hints: [(symbol: String, controllerText: String, keyboardText: String, action: (() -> Void)?)],
        isControllerConnected: Bool,
        fontSize: CGFloat = 18,
        glyphSize: CGFloat = 24
    ) {
        let mapped = hints.map {
            ($0.symbol, NSImage?.none, $0.controllerText, $0.keyboardText, String?.none, $0.action)
        }
        populateHintStack(
            stack,
            hints: mapped,
            isControllerConnected: isControllerConnected,
            fontSize: fontSize,
            glyphSize: glyphSize
        )
    }

    static func populateHintStack(
        _ stack: NSStackView,
        hints: [(symbol: String, inlineIcon: NSImage?, controllerText: String, keyboardText: String, suffixText: String?, action: (() -> Void)?)],
        isControllerConnected: Bool,
        fontSize: CGFloat = 18,
        glyphSize: CGFloat = 24
    ) {
        for arrangedSubview in stack.arrangedSubviews {
            stack.removeArrangedSubview(arrangedSubview)
            arrangedSubview.removeFromSuperview()
        }
        for hint in hints {
            let symbol = isControllerConnected ? hint.symbol : nil
            let text = isControllerConnected ? hint.controllerText : hint.keyboardText
            let suffixText = isControllerConnected ? nil : hint.suffixText
            stack.addArrangedSubview(
                ClickableHintView(
                    symbol: symbol,
                    inlineIcon: hint.inlineIcon,
                    text: text,
                    suffixText: suffixText,
                    fontSize: fontSize,
                    glyphSize: glyphSize,
                    onTap: hint.action
                )
            )
        }
    }
}
