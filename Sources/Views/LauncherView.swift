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

private extension NSImage {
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
        shelfLift ? 1.12 : 1.07
    }

    override func layout() {
        super.layout()
        let maxScale = selectedScale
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

        titleClipView.frame = NSRect(x: 4, y: 0, width: max(0, bounds.width - 8), height: titleH)
        updateTitleMarquee()
        applySelectionTransform(animated: false)
    }

    func setSelected(_ selected: Bool, shelfLift: Bool = false, animated: Bool) {
        guard selected != isSelected || shelfLift != self.shelfLift else { return }
        let shelfChanged = shelfLift != self.shelfLift
        isSelected = selected
        self.shelfLift = shelfLift
        if shelfChanged {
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
        onTap?()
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

final class LauncherView: NSView {
    private let ambientGradient = CAGradientLayer()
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
    private let modeIconView = NSImageView()
    private let modeBatteryLabel = NSTextField(labelWithString: "")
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
    private let launchScrim = NSView()
    private let launchIconView = NSImageView()
    private let launchTitleLabel = NSTextField(wrappingLabelWithString: "")
    private let launchStatusStack = NSStackView()
    private let launchSpinner = NSProgressIndicator()
    private let launchStatusLabel = NSTextField(labelWithString: "Launching")
    private var isReturningFromLaunch = false
    private let quitScrim = BackdropDismissView()
    private let quitCard = NSView()
    private let quitHintStack = NSStackView()

    private var cards: [GameCardView] = []
    private(set) var selectedIndex: Int = 0
    private var clockTimer: DispatchSourceTimer?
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
        startNetworkMonitor()
        updateMacBatteryStatus()
    }

    deinit {
        scrollDisplayLink?.invalidate()
        ambientDebounceTask?.cancel()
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

        ambientGradient.colors = [
            Theme.background.cgColor,
            Theme.background.cgColor,
        ]
        ambientGradient.startPoint = CGPoint(x: 0.5, y: 1.0)
        ambientGradient.endPoint = CGPoint(x: 0.5, y: 0.15)
        layer?.insertSublayer(ambientGradient, at: 0)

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

        modeIconView.contentTintColor = Theme.nxWhite.withAlphaComponent(0.90)
        modeIconView.symbolConfiguration = .init(pointSize: 22, weight: .medium)
        modeBatteryLabel.font = .monospacedDigitSystemFont(ofSize: 18, weight: .medium)
        modeBatteryLabel.textColor = Theme.nxWhite.withAlphaComponent(0.90)
        modeBatteryLabel.isHidden = true

        inputStatusStack.orientation = .horizontal
        inputStatusStack.spacing = 6
        inputStatusStack.alignment = .centerY
        inputStatusStack.addArrangedSubview(modeIconView)
        inputStatusStack.addArrangedSubview(modeBatteryLabel)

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

        let scrollLeading = scrollView.leadingAnchor.constraint(
            equalTo: leadingAnchor, constant: gridLayout.isShelf ? 0 : 20
        )
        let scrollTrailing = scrollView.trailingAnchor.constraint(
            equalTo: trailingAnchor, constant: gridLayout.isShelf ? 0 : -20
        )
        scrollLeadingConstraint = scrollLeading
        scrollTrailingConstraint = scrollTrailing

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

            toastStack.leadingAnchor.constraint(equalTo: toastContainer.leadingAnchor, constant: 18),
            toastStack.trailingAnchor.constraint(equalTo: toastContainer.trailingAnchor, constant: -18),
            toastStack.topAnchor.constraint(equalTo: toastContainer.topAnchor, constant: 9),
            toastStack.bottomAnchor.constraint(equalTo: toastContainer.bottomAnchor, constant: -9),

            toastContainer.centerXAnchor.constraint(equalTo: headerBar.centerXAnchor),
            toastContainer.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor, constant: 2),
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
        launchScrim.wantsLayer = true
        launchScrim.layer?.backgroundColor = NSColor(white: 0.03, alpha: 0.86).cgColor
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

        launchSpinner.style = .spinning
        launchSpinner.controlSize = .regular
        launchSpinner.isIndeterminate = true
        launchSpinner.appearance = NSAppearance(named: .darkAqua)
        launchSpinner.translatesAutoresizingMaskIntoConstraints = false

        launchStatusLabel.font = .systemFont(ofSize: 22, weight: .medium)
        launchStatusLabel.textColor = Theme.mutedText
        launchStatusLabel.translatesAutoresizingMaskIntoConstraints = false

        launchStatusStack.orientation = .horizontal
        launchStatusStack.spacing = 10
        launchStatusStack.alignment = .centerY
        launchStatusStack.translatesAutoresizingMaskIntoConstraints = false
        launchStatusStack.addArrangedSubview(launchSpinner)
        launchStatusStack.addArrangedSubview(launchStatusLabel)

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
            let availW = area.width - sPadX * 2 - hGap * CGFloat(columns - 1) - peekW
            let cellW = floor(availW / CGFloat(columns))
            let cellH = min(floor(area.height - padY * 2), floor(cellW * 1.18))
            let y = max(padY, floor((area.height - cellH) * 0.42))
            let totalWidth =
                sPadX * 2 + CGFloat(cards.count) * cellW + CGFloat(max(0, cards.count - 1)) * hGap
            gridContainer.frame = NSRect(
                x: 0, y: 0, width: max(area.width, totalWidth), height: area.height
            )

            for (i, card) in cards.enumerated() {
                let x = sPadX + CGFloat(i) * (cellW + hGap)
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

    func moveSelection(_ dir: NavDirection, isRepeat: Bool = false) {
        guard !cards.isEmpty else { return }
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
            case .up, .down:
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
        guard deltaPages != 0 else { return }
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
        guard !cards.isEmpty else { return }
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

    func playLaunchPressIn() {
        guard cards.indices.contains(selectedIndex) else { return }
        cards[selectedIndex].pressIn()
    }

    func jumpToEdge(top: Bool) {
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
                cards[prev].setSelected(false, shelfLift: gridLayout.isShelf, animated: animated)
            }
            if cards.indices.contains(selectedIndex) {
                cards[selectedIndex].setSelected(true, shelfLift: gridLayout.isShelf, animated: animated)
            }
        } else {
            for (i, card) in cards.enumerated() {
                card.setSelected(i == selectedIndex, shelfLift: gridLayout.isShelf, animated: animated)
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
            return
        }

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
        let connected = isControllerConnected
        let modeSymbol = connected ? "gamecontroller.fill" : "keyboard"
        modeIconView.image = NSImage(systemSymbolName: modeSymbol, accessibilityDescription: nil)
        if connected, showBatteryPercentage, let bat = lastControllerStatus?.batteryText {
            modeBatteryLabel.stringValue = bat
            modeBatteryLabel.isHidden = false
        } else {
            modeBatteryLabel.stringValue = ""
            modeBatteryLabel.isHidden = true
        }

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
            scrollView, headerBar, bottomLeftStack, footerStack, pageIndicator, pageStatusLabel,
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
        launchSpinner.stopAnimation(nil)
        launchScrim.isHidden = true
        launchScrim.alphaValue = 1
        launchScrim.layer?.removeAllAnimations()
        launchScrim.layer?.backgroundColor = NSColor(white: 0.03, alpha: 0.88).cgColor
        launchIconView.alphaValue = 1
        launchTitleLabel.alphaValue = 1
        launchStatusStack.alphaValue = 1
        launchIconView.layer?.removeAllAnimations()
        launchIconView.layer?.setAffineTransform(.identity)
        launchIconView.layer?.cornerRadius = 36
        launchIconView.layer?.shadowOpacity = 0
        launchIconView.image = nil
        setChromeReceded(false, duration: 0, timing: CAMediaTimingFunction(name: .linear))
    }

    func setLaunchingGame(_ game: GameEntry?) {
        if let game {
            isReturningFromLaunch = false
            let card = cards.indices.contains(selectedIndex) ? cards[selectedIndex] : nil

            launchTitleLabel.stringValue = game.title
            launchIconView.image = card?.currentIconImage
            launchSpinner.startAnimation(nil)

            launchScrim.alphaValue = 1
            launchScrim.layer?.removeAllAnimations()
            launchScrim.layer?.backgroundColor = NSColor.clear.cgColor
            launchScrim.isHidden = false
            launchScrim.layoutSubtreeIfNeeded()

            let scrimTargetColor = NSColor(white: 0.03, alpha: 0.88).cgColor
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
            launchIconView.layer?.shadowColor = (card?.currentAccentColor ?? Theme.nxWhite).cgColor
            launchIconView.layer?.shadowRadius = 26
            launchIconView.layer?.shadowOffset = CGSize(width: 0, height: -4)
            launchIconView.layer?.shadowOpacity = 0.55
            launchScrim.layer?.backgroundColor = scrimTargetColor

            animateLayer(
                launchScrim.layer,
                keyPath: "backgroundColor",
                from: NSColor.clear.cgColor,
                to: scrimTargetColor,
                duration: duration,
                timing: timing
            )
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
                let currentScrimColor = launchScrim.layer?.backgroundColor ?? NSColor.black.cgColor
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

                launchScrim.layer?.backgroundColor = NSColor.clear.cgColor
                launchIconView.alphaValue = 0
                launchIconView.layer?.setAffineTransform(endTransform)
                launchIconView.layer?.shadowOpacity = 0

                animateLayer(
                    launchScrim.layer,
                    keyPath: "backgroundColor",
                    from: currentScrimColor,
                    to: NSColor.clear.cgColor,
                    duration: duration,
                    timing: timing
                )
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

    /// Dissolves the launch icon, title, and spinner into solid black so the launcher grid stays hidden during game startup.
    func fadeLaunchContentToBlack() {
        guard !launchScrim.isHidden else { return }
        let endScale: CGFloat = 1.06
        let size = launchIconView.bounds.size
        let endTransform = CGAffineTransform(
            translationX: size.width * (1 - endScale) / 2,
            y: size.height * (1 - endScale) / 2
        ).scaledBy(x: endScale, y: endScale)

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.25
            ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            ctx.allowsImplicitAnimation = true
            launchScrim.layer?.backgroundColor = NSColor.black.cgColor
            launchIconView.animator().alphaValue = 0
            launchTitleLabel.animator().alphaValue = 0
            launchStatusStack.animator().alphaValue = 0
            launchIconView.layer?.setAffineTransform(endTransform)
        } completionHandler: {
            self.launchSpinner.stopAnimation(nil)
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
        let topColor: CGColor
        let bottomColor: CGColor
        switch backgroundStyle {
        case .dynamic:
            if let avg = avgColor {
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
            if let swatch = backgroundStyle.swatchColor {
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
    }

    func reloadIconCaches() {
        cards.forEach { $0.loadIcon() }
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
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 30, repeating: 30)
        timer.setEventHandler { [weak self] in
            self?.updateClock()
        }
        clockTimer = timer
        timer.resume()
    }

    private func updateClock() {
        let fmt = DateFormatter()
        fmt.timeStyle = .short
        clockLabel.stringValue = fmt.string(from: Date())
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

        var footerHints: [(symbol: String, controllerText: String, keyboardText: String, action: (() -> Void)?)] = [
            (currentGlyphs.a, "Play", "Play (Return)", { [weak self] in self?.onCardActivated?() }),
            (currentGlyphs.x, "Options", "Options (O)", { [weak self] in self?.onGameOptionsAction?() }),
        ]
        if isPaginated {
            footerHints.append((currentGlyphs.lb, "Page", "Page (PgUp/PgDn)", { [weak self] in self?.pageSelection(1) }))
        }
        footerHints.append((currentGlyphs.menu, "Settings", "Settings (,)", { [weak self] in self?.onOpenSettingsAction?() }))
        footerHints.append((currentGlyphs.b, "Quit", "Quit (Esc)", { [weak self] in self?.onQuitAction?() }))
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
