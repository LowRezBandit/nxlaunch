import AppKit
import QuartzCore

private enum Theme {
  static let background = NSColor(srgbRed: 0.055, green: 0.055, blue: 0.063, alpha: 1.0)
  static let surface = NSColor(srgbRed: 0.105, green: 0.105, blue: 0.118, alpha: 1.0)
  static let cream = NSColor(srgbRed: 1.0, green: 0.94, blue: 0.84, alpha: 1.0)
  static let nxCyan = NSColor(srgbRed: 0x48 / 255.0, green: 0xBF / 255.0, blue: 0xE3 / 255.0, alpha: 1.0)
  static let nxWhite = NSColor(srgbRed: 0xF8 / 255.0, green: 0xF9 / 255.0, blue: 0xFA / 255.0, alpha: 1.0)
  static let mutedText = NSColor(white: 1.0, alpha: 0.55)
  static let subtleBorder = NSColor(white: 1.0, alpha: 0.10)
}

extension NSImage {
  fileprivate func averageColor() -> NSColor? {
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
  fileprivate func vibrantAccentColor() -> NSColor? {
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
}

final class GameCardView: NSView {
  let entry: GameEntry
  private let cardBox = NSView()
  private let imageView = NSImageView()
  private let titleClipView = NSView()
  private let titleLabel = NSTextField(labelWithString: "")
  private var isSelected = false
  private var shelfLift = false
  private var cachedBorderColor: NSColor?
  private var cachedAverageColor: NSColor?
  var onSelect: (() -> Void)?
  var onActivate: (() -> Void)?

  init(entry: GameEntry) {
    self.entry = entry
    super.init(frame: .zero)
    setup()
  }

  required init?(coder: NSCoder) { fatalError() }

  private func setup() {
    wantsLayer = true

    cardBox.wantsLayer = true
    cardBox.layer?.backgroundColor = Theme.surface.cgColor
    cardBox.layer?.cornerCurve = .continuous
    cardBox.layer?.borderWidth = 1.5
    cardBox.layer?.borderColor = Theme.subtleBorder.cgColor
    cardBox.layer?.masksToBounds = true

    imageView.wantsLayer = true
    imageView.imageScaling = .scaleProportionallyUpOrDown
    imageView.layer?.cornerCurve = .continuous
    imageView.layer?.masksToBounds = true
    cardBox.addSubview(imageView)
    addSubview(cardBox)

    titleClipView.wantsLayer = true
    titleClipView.layer?.masksToBounds = true
    addSubview(titleClipView)

    titleLabel.wantsLayer = true
    titleLabel.stringValue = entry.title
    titleLabel.font = .systemFont(ofSize: 21, weight: .semibold)
    titleLabel.textColor = Theme.mutedText
    titleLabel.alignment = .center
    titleLabel.lineBreakMode = .byTruncatingTail
    titleLabel.maximumNumberOfLines = 1
    titleClipView.addSubview(titleLabel)

    loadIcon()
  }

  override func layout() {
    super.layout()
    let titleH: CGFloat = 26
    let minGap: CGFloat = 8
    let maxScale: CGFloat = 1.07
    let iconSize = max(
      48, floor(min(bounds.width / maxScale, (bounds.height - titleH - minGap) / maxScale)))
    let scaleExpand = ceil(iconSize * (maxScale - 1) / 2)
    let boxX = floor((bounds.width - iconSize) / 2)
    let boxY = titleH + minGap + scaleExpand

    cardBox.frame = NSRect(x: boxX, y: boxY, width: iconSize, height: iconSize)
    cardBox.layer?.cornerRadius = iconSize * 0.22

    let inset = max(2, floor(iconSize * 0.015))
    imageView.frame = cardBox.bounds.insetBy(dx: inset, dy: inset)
    imageView.layer?.cornerRadius = (iconSize - inset * 2) * 0.20

    titleClipView.frame = NSRect(x: 4, y: 0, width: max(0, bounds.width - 8), height: titleH)
    updateTitleMarquee()
    applySelectionTransform(animated: false)
  }

  func setSelected(_ selected: Bool, shelfLift: Bool = false, animated: Bool) {
    guard selected != isSelected || shelfLift != self.shelfLift else { return }
    isSelected = selected
    self.shelfLift = shelfLift
    applySelectionTransform(animated: animated)
    updateTitleMarquee()
  }

  override func mouseDown(with event: NSEvent) {
    onSelect?()
    if event.clickCount >= 2 {
      onActivate?()
    }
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

    let textWidth = ceil(titleLabel.attributedStringValue.size().width)
    let overflow = textWidth - clipBounds.width

    guard isSelected, overflow > 2 else {
      titleLabel.alignment = .center
      titleLabel.lineBreakMode = .byTruncatingTail
      titleLabel.frame = clipBounds
      titleClipView.layer?.mask = nil
      return
    }

    let scrollDistance = overflow + 10
    titleLabel.alignment = .left
    titleLabel.lineBreakMode = .byClipping
    titleLabel.frame = NSRect(x: 0, y: 0, width: textWidth + 10, height: clipBounds.height)

    // Soft horizontal edge fade so clipped characters don't hard-chop while scrolling
    let fadeMask = CAGradientLayer()
    fadeMask.frame = clipBounds
    fadeMask.startPoint = CGPoint(x: 0, y: 0.5)
    fadeMask.endPoint = CGPoint(x: 1, y: 0.5)
    let edge = min(0.12, 16.0 / clipBounds.width)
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
    let scale: CGFloat = isSelected ? 1.07 : 1.0
    let liftY: CGFloat = (isSelected && shelfLift) ? 4 : 0
    let selectedBorder = (cachedBorderColor ?? Theme.cream).cgColor
    let borderColor = isSelected ? selectedBorder : Theme.subtleBorder.cgColor
    let borderWidth: CGFloat = isSelected ? 4.0 : 1.5
    titleLabel.textColor = isSelected ? Theme.cream : Theme.mutedText
    let size = cardBox.bounds.size

    let apply = {
      self.cardBox.layer?.borderColor = borderColor
      self.cardBox.layer?.borderWidth = borderWidth
      self.cardBox.layer?.setAffineTransform(
        CGAffineTransform(
          translationX: size.width * (1 - scale) / 2,
          y: size.height * (1 - scale) / 2 + liftY
        )
        .scaledBy(x: scale, y: scale)
      )
      self.layer?.shadowColor = selectedBorder
      self.layer?.shadowRadius = self.isSelected ? 22 : 0
      self.layer?.shadowOffset = CGSize(width: 0, height: -4)
      self.layer?.shadowOpacity = self.isSelected ? 0.55 : 0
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
    if isSelected {
      let pulse = CABasicAnimation(keyPath: "shadowOpacity")
      pulse.fromValue = Float(0.38)
      pulse.toValue = Float(0.70)
      pulse.duration = 1.6
      pulse.autoreverses = true
      pulse.repeatCount = .infinity
      pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
      layer?.add(pulse, forKey: "glowPulse")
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
      NSValue(caTransform3D: rest)
    ]
    anim.keyTimes = [0, 0.35, 1]
    anim.duration = 0.20
    anim.timingFunctions = [
      CAMediaTimingFunction(name: .easeOut),
      CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
    ]
    layer.add(anim, forKey: "boundaryBump")
  }

  func releaseIcon() {
    imageView.image = nil
    cachedBorderColor = nil
    cachedAverageColor = nil
  }

  func loadIcon() {
    guard imageView.image == nil else { return }
    if let iconURL = entry.iconURL, let img = NSImage(contentsOf: iconURL) {
      imageView.image = img
    } else {
      imageView.image = NSWorkspace.shared.icon(forFile: entry.appURL.path)
    }
    cachedAverageColor = imageView.image?.averageColor()
    if let accent = imageView.image?.vibrantAccentColor() {
      cachedBorderColor = accent
      if isSelected {
        applySelectionTransform(animated: false)
      }
    }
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
  override var isFlipped: Bool { true }
}

private final class PageIndicatorView: NSView {
  private let stack = NSStackView()
  private var dots: [NSView] = []
  private var activeConstraints: [NSLayoutConstraint] = []
  private var currentPageCount = 0
  private var activePage = 0
  private var currentAxis: NSUserInterfaceLayoutOrientation = .vertical

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    stack.orientation = .vertical
    stack.spacing = 7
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

  required init?(coder: NSCoder) { fatalError() }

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
      dots.forEach {
        stack.removeArrangedSubview($0)
        $0.removeFromSuperview()
      }
      dots.removeAll()
      activeConstraints.removeAll()

      for i in 0..<totalPages {
        let dot = NSView()
        dot.wantsLayer = true
        dot.layer?.cornerRadius = 3
        dot.translatesAutoresizingMaskIntoConstraints = false
        let isActive = i == clampedPage
        let primaryConstraint: NSLayoutConstraint
        if axis == .vertical {
          primaryConstraint = dot.heightAnchor.constraint(equalToConstant: isActive ? 18 : 6)
          NSLayoutConstraint.activate([
            dot.widthAnchor.constraint(equalToConstant: 6),
            primaryConstraint,
          ])
        } else {
          primaryConstraint = dot.widthAnchor.constraint(equalToConstant: isActive ? 18 : 6)
          NSLayoutConstraint.activate([
            primaryConstraint,
            dot.heightAnchor.constraint(equalToConstant: 6),
          ])
        }
        dot.layer?.backgroundColor =
          (isActive ? Theme.nxCyan : NSColor(white: 1.0, alpha: 0.22)).cgColor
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
        activeConstraints[i].constant = isActive ? 18 : 6
        dot.layer?.backgroundColor =
          (isActive ? Theme.nxCyan : NSColor(white: 1.0, alpha: 0.22)).cgColor
      }
      layoutSubtreeIfNeeded()
    }
  }
}

final class LauncherView: NSView {
  private let ambientGradient = CAGradientLayer()
  private let headerBar = NSView()
  private let headerTitle = NSTextField(labelWithString: "nxLaunch")
  private let gameCountLabel = NSTextField(labelWithString: "")
  private let scanStatusStack = NSStackView()
  private let scanSpinner = NSProgressIndicator()
  private let scanStatusLabel = NSTextField(labelWithString: "Scanning…")
  private let clockLabel = NSTextField(labelWithString: "")
  private let scrollView = NSScrollView()
  private let gridContainer = FlippedView()
  private let scrollFadeMask = CAGradientLayer()
  private let scrollTrack = NSView()
  private let scrollThumb = NSView()
  private var scrollFadeTask: Task<Void, Never>?
  private let emptyLabel = NSTextField(wrappingLabelWithString: "")
  private let modeStack = NSStackView()
  private let modeLabel = NSTextField(labelWithString: "Mode:")
  private let modeIconView = NSImageView()
  private let modeBatteryLabel = NSTextField(labelWithString: "")
  private let footerStack = NSStackView()
  private let pageIndicator = PageIndicatorView()
  private var pageIndicatorVerticalConstraints: [NSLayoutConstraint] = []
  private var pageIndicatorHorizontalConstraints: [NSLayoutConstraint] = []
  private let pageStatusLabel = NSTextField(labelWithString: "")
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
  private let quitScrim = NSView()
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

  private var columns: Int { gridLayout.columns }
  private var visibleRows: Int { gridLayout.visibleRows }
  private let peekHeight: CGFloat = 28
  private let gridPadX: CGFloat = 40
  private let gridPadY: CGFloat = 40
  private var lastGridSize: CGSize = .zero
  private var lastGridCardCount: Int = -1
  private var lastGridLayout: GridLayout?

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

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    setupUI()
    startClock()
  }

  required init?(coder: NSCoder) { fatalError() }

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

    let titleFont = NSFont.systemFont(ofSize: 32, weight: .bold)
    let brandTitle = NSMutableAttributedString()
    brandTitle.append(
      NSAttributedString(
        string: "nx",
        attributes: [.font: titleFont, .foregroundColor: Theme.nxCyan]
      )
    )
    brandTitle.append(
      NSAttributedString(
        string: "Launch",
        attributes: [.font: titleFont, .foregroundColor: Theme.nxWhite]
      )
    )
    headerTitle.attributedStringValue = brandTitle
    headerTitle.translatesAutoresizingMaskIntoConstraints = false

    gameCountLabel.font = .systemFont(ofSize: 20, weight: .medium)
    gameCountLabel.textColor = .white.withAlphaComponent(0.82)
    gameCountLabel.alignment = .center
    gameCountLabel.translatesAutoresizingMaskIntoConstraints = false

    scanSpinner.style = .spinning
    scanSpinner.controlSize = .small
    scanSpinner.isIndeterminate = true
    scanSpinner.appearance = NSAppearance(named: .darkAqua)
    scanSpinner.translatesAutoresizingMaskIntoConstraints = false

    scanStatusLabel.font = .systemFont(ofSize: 20, weight: .medium)
    scanStatusLabel.textColor = .white.withAlphaComponent(0.82)
    scanStatusLabel.translatesAutoresizingMaskIntoConstraints = false

    scanStatusStack.orientation = .horizontal
    scanStatusStack.spacing = 8
    scanStatusStack.alignment = .centerY
    scanStatusStack.translatesAutoresizingMaskIntoConstraints = false
    scanStatusStack.addArrangedSubview(scanSpinner)
    scanStatusStack.addArrangedSubview(scanStatusLabel)
    scanStatusStack.isHidden = true

    clockLabel.font = .monospacedDigitSystemFont(ofSize: 20, weight: .medium)
    clockLabel.textColor = .white.withAlphaComponent(0.82)
    clockLabel.translatesAutoresizingMaskIntoConstraints = false

    headerBar.addSubview(headerTitle)
    headerBar.addSubview(gameCountLabel)
    headerBar.addSubview(scanStatusStack)
    headerBar.addSubview(clockLabel)

    scrollView.wantsLayer = true
    scrollView.contentView.wantsLayer = true
    scrollView.drawsBackground = false
    scrollView.hasHorizontalScroller = false
    scrollView.hasVerticalScroller = false
    scrollView.borderType = .noBorder
    scrollView.translatesAutoresizingMaskIntoConstraints = false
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
    scrollThumb.layer?.backgroundColor = Theme.nxCyan.withAlphaComponent(0.55).cgColor
    scrollThumb.layer?.cornerRadius = 1.5
    scrollTrack.addSubview(scrollThumb)

    emptyLabel.font = .systemFont(ofSize: 26, weight: .medium)
    emptyLabel.textColor = Theme.mutedText
    emptyLabel.alignment = .center
    emptyLabel.translatesAutoresizingMaskIntoConstraints = false
    emptyLabel.isHidden = true
    addSubview(emptyLabel)

    modeLabel.font = .systemFont(ofSize: 18, weight: .medium)
    modeLabel.textColor = Theme.mutedText
    modeIconView.contentTintColor = Theme.nxWhite
    modeIconView.symbolConfiguration = .init(pointSize: 24, weight: .medium)
    modeBatteryLabel.font = .systemFont(ofSize: 18, weight: .medium)
    modeBatteryLabel.textColor = Theme.mutedText
    modeBatteryLabel.isHidden = true

    modeStack.wantsLayer = true
    modeStack.orientation = .horizontal
    modeStack.spacing = 8
    modeStack.alignment = .centerY
    modeStack.translatesAutoresizingMaskIntoConstraints = false
    modeStack.addArrangedSubview(modeLabel)
    modeStack.addArrangedSubview(modeIconView)
    modeStack.addArrangedSubview(modeBatteryLabel)
    addSubview(modeStack)

    footerStack.orientation = .horizontal
    footerStack.spacing = 24
    footerStack.translatesAutoresizingMaskIntoConstraints = false
    addSubview(footerStack)

    pageIndicator.translatesAutoresizingMaskIntoConstraints = false
    pageIndicator.isHidden = true
    addSubview(pageIndicator)

    pageStatusLabel.font = .monospacedDigitSystemFont(ofSize: 18, weight: .medium)
    pageStatusLabel.textColor = Theme.mutedText
    pageStatusLabel.alignment = .right
    pageStatusLabel.translatesAutoresizingMaskIntoConstraints = false
    addSubview(pageStatusLabel)

    rebuildFooter()
    refreshStatusLabel()

    toastContainer.wantsLayer = true
    toastContainer.layer?.backgroundColor = NSColor(white: 0.07, alpha: 0.96).cgColor
    toastContainer.layer?.cornerRadius = 22
    toastContainer.layer?.cornerCurve = .continuous
    toastContainer.layer?.borderWidth = 1.5
    toastContainer.layer?.borderColor = NSColor(white: 1.0, alpha: 0.22).cgColor
    toastContainer.layer?.shadowColor = NSColor.black.cgColor
    toastContainer.layer?.shadowOpacity = 0.65
    toastContainer.layer?.shadowRadius = 18
    toastContainer.layer?.shadowOffset = CGSize(width: 0, height: -4)
    toastContainer.isHidden = true
    toastContainer.alphaValue = 0
    toastContainer.translatesAutoresizingMaskIntoConstraints = false

    toastIconView.symbolConfiguration = .init(pointSize: 25, weight: .semibold)
    toastIconView.contentTintColor = Theme.cream
    toastIconView.translatesAutoresizingMaskIntoConstraints = false

    toastLabel.font = .systemFont(ofSize: 27, weight: .semibold)
    toastLabel.textColor = Theme.cream
    toastLabel.lineBreakMode = .byTruncatingTail
    toastLabel.translatesAutoresizingMaskIntoConstraints = false

    toastStack.orientation = .horizontal
    toastStack.spacing = 13
    toastStack.alignment = .centerY
    toastStack.translatesAutoresizingMaskIntoConstraints = false
    toastStack.addArrangedSubview(toastIconView)
    toastStack.addArrangedSubview(toastLabel)
    toastContainer.addSubview(toastStack)
    addSubview(toastContainer)

    NSLayoutConstraint.activate([
      headerBar.leadingAnchor.constraint(equalTo: leadingAnchor),
      headerBar.trailingAnchor.constraint(equalTo: trailingAnchor),
      headerBar.topAnchor.constraint(equalTo: topAnchor),
      headerBar.heightAnchor.constraint(equalToConstant: 82),

      headerTitle.leadingAnchor.constraint(equalTo: headerBar.leadingAnchor, constant: 48),
      headerTitle.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor, constant: 2),

      gameCountLabel.centerXAnchor.constraint(equalTo: headerBar.centerXAnchor),
      gameCountLabel.centerYAnchor.constraint(equalTo: headerTitle.centerYAnchor),

      scanStatusStack.centerXAnchor.constraint(equalTo: headerBar.centerXAnchor),
      scanStatusStack.centerYAnchor.constraint(equalTo: headerTitle.centerYAnchor),

      clockLabel.trailingAnchor.constraint(equalTo: headerBar.trailingAnchor, constant: -48),
      clockLabel.centerYAnchor.constraint(equalTo: headerTitle.centerYAnchor),

      scrollView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
      scrollView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
      scrollView.topAnchor.constraint(equalTo: headerBar.bottomAnchor, constant: -28),
      scrollView.bottomAnchor.constraint(equalTo: footerStack.topAnchor),

      scrollTrack.leadingAnchor.constraint(equalTo: trailingAnchor, constant: -34),
      scrollTrack.widthAnchor.constraint(equalToConstant: 3),
      scrollTrack.topAnchor.constraint(equalTo: scrollView.topAnchor, constant: gridPadY),
      scrollTrack.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: -gridPadY),

      emptyLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
      emptyLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
      emptyLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 960),

      modeStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 48),
      modeStack.centerYAnchor.constraint(equalTo: footerStack.centerYAnchor),

      footerStack.centerXAnchor.constraint(equalTo: centerXAnchor),
      footerStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -24),

      pageStatusLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -48),
      pageStatusLabel.centerYAnchor.constraint(equalTo: footerStack.centerYAnchor),

      toastStack.leadingAnchor.constraint(equalTo: toastContainer.leadingAnchor, constant: 24),
      toastStack.trailingAnchor.constraint(equalTo: toastContainer.trailingAnchor, constant: -24),
      toastStack.topAnchor.constraint(equalTo: toastContainer.topAnchor, constant: 13),
      toastStack.bottomAnchor.constraint(equalTo: toastContainer.bottomAnchor, constant: -13),

      toastContainer.centerXAnchor.constraint(equalTo: centerXAnchor),
      toastContainer.bottomAnchor.constraint(equalTo: footerStack.topAnchor, constant: -16),
      toastContainer.widthAnchor.constraint(lessThanOrEqualToConstant: 784),
    ])

    pageIndicatorVerticalConstraints = [
      pageIndicator.centerXAnchor.constraint(equalTo: scrollTrack.centerXAnchor),
      pageIndicator.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),
    ]
    pageIndicatorHorizontalConstraints = [
      pageIndicator.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -48),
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
    launchTitleLabel.textColor = Theme.cream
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
      NSAnimationContext.runAnimationGroup(
        { ctx in
          ctx.duration = 0.15
          ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
          quitScrim.animator().alphaValue = 0
        },
        completionHandler: { [weak self] in
          guard let self, self.quitScrim.alphaValue == 0 else { return }
          self.quitScrim.isHidden = true
        })
    }
  }

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    ambientGradient.frame = bounds
    CATransaction.commit()
    layoutGrid()
  }

  private func layoutGrid() {
    guard !cards.isEmpty else { return }
    let area = scrollView.bounds.size
    guard area.width > 100, area.height > 100 else { return }
    guard area != lastGridSize || cards.count != lastGridCardCount || gridLayout != lastGridLayout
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
      let peekW: CGFloat = cards.count > columns ? 52 : 0
      let availW = area.width - padX * 2 - hGap * CGFloat(columns - 1) - peekW
      let cellW = floor(availW / CGFloat(columns))
      let cellH = min(floor(area.height - padY * 2), floor(cellW * 1.18))
      let y = max(padY, floor((area.height - cellH) * 0.42))
      let totalWidth =
        padX * 2 + CGFloat(cards.count) * cellW + CGFloat(max(0, cards.count - 1)) * hGap
      gridContainer.frame = NSRect(
        x: 0, y: 0, width: max(area.width, totalWidth), height: area.height)

      for (i, card) in cards.enumerated() {
        let x = padX + CGFloat(i) * (cellW + hGap)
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
    let totalHeight = padY * 2 + CGFloat(totalRows) * cellH + CGFloat(max(0, totalRows - 1)) * vGap
    gridContainer.frame = NSRect(
      x: 0, y: 0, width: area.width, height: max(area.height, totalHeight))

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
      let dirs = config.gamesDir.joined(separator: ", ")
      let attr = NSMutableAttributedString(
        string: "No nxnative games found\n",
        attributes: [
          .font: NSFont.systemFont(ofSize: 28, weight: .semibold),
          .foregroundColor: Theme.nxWhite,
        ]
      )
      attr.append(
        NSAttributedString(
          string: "\(dirs)\n\nPress ",
          attributes: [
            .font: NSFont.systemFont(ofSize: 21, weight: .medium),
            .foregroundColor: Theme.mutedText,
          ]
        )
      )
      attr.append(
        NSAttributedString(
          string: "Menu / ,",
          attributes: [
            .font: NSFont.systemFont(ofSize: 21, weight: .semibold),
            .foregroundColor: Theme.nxCyan,
          ]
        )
      )
      attr.append(
        NSAttributedString(
          string: " for Settings or ",
          attributes: [
            .font: NSFont.systemFont(ofSize: 21, weight: .medium),
            .foregroundColor: Theme.mutedText,
          ]
        )
      )
      attr.append(
        NSAttributedString(
          string: "X / R",
          attributes: [
            .font: NSFont.systemFont(ofSize: 21, weight: .semibold),
            .foregroundColor: Theme.nxCyan,
          ]
        )
      )
      attr.append(
        NSAttributedString(
          string: " to rescan.",
          attributes: [
            .font: NSFont.systemFont(ofSize: 21, weight: .medium),
            .foregroundColor: Theme.mutedText,
          ]
        )
      )
      emptyLabel.attributedStringValue = attr
      emptyLabel.isHidden = false
      scrollView.isHidden = true
      scrollTrack.isHidden = true
      updateAmbientColor(for: nil, animated: false)
      rebuildFooter()
      refreshStatusLabel()
      return
    }

    emptyLabel.isHidden = true
    scrollView.isHidden = false

    for game in games {
      let card = GameCardView(entry: game)
      card.onSelect = { [weak self, weak card] in
        guard let self, let card, let idx = self.cards.firstIndex(where: { $0 === card }) else {
          return
        }
        if idx != self.selectedIndex {
          self.applyNewSelection(idx)
        }
      }
      card.onActivate = { [weak self] in
        self?.onCardActivated?()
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
        if selectedIndex > 0 { next = selectedIndex - 1 }
      case .right:
        if selectedIndex + 1 < cards.count { next = selectedIndex + 1 }
      case .up, .down:
        break
      }
      applyNewSelection(next, direction: dir, isRepeat: isRepeat)
      return
    }
    switch dir {
    case .left:
      if selectedIndex % columns > 0 { next = selectedIndex - 1 }
    case .right:
      if (selectedIndex % columns) < columns - 1, selectedIndex + 1 < cards.count {
        next = selectedIndex + 1
      }
    case .up:
      if selectedIndex - columns >= 0 { next = selectedIndex - columns }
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
    selectedIndex = next
    SoundFX.play(.focus)
    Haptics.play(.tick)
    updateSelection(animated: true, scrollDuration: isRepeat ? 0.09 : 0.18)
    refreshStatusLabel()
    updateAmbientColor(for: cards[selectedIndex].currentAverageColor, animated: true)
    onSelectionChanged?(cards[selectedIndex].entry)
  }

  private func updateSelection(animated: Bool, scrollDuration: CFTimeInterval = 0.18) {
    for (i, card) in cards.enumerated() {
      card.setSelected(i == selectedIndex, shelfLift: gridLayout.isShelf, animated: animated)
    }
    guard cards.indices.contains(selectedIndex) else { return }
    let cardFrame = cards[selectedIndex].frame
    if gridLayout.isShelf {
      let viewW = scrollView.bounds.width
      let totalW = gridContainer.frame.width
      let maxScrollX = max(0, totalW - viewW)
      let curX = scrollView.contentView.bounds.origin.x
      let padX: CGFloat = gridPadX
      let rightPeek: CGFloat = cards.count > columns ? 52 : 0
      var targetX = curX
      if cardFrame.minX - padX < curX {
        targetX = max(0, cardFrame.minX - padX)
      } else if cardFrame.maxX + padX > curX + viewW - rightPeek {
        targetX = min(maxScrollX, cardFrame.maxX + padX - (viewW - rightPeek))
      }

      scrollTrack.isHidden = true
      scrollFadeTask?.cancel()
      scrollTrack.alphaValue = 0

      if targetX != curX || scrollView.contentView.bounds.origin.y != 0 {
        if animated {
          NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = scrollDuration
            ctx.allowsImplicitAnimation = true
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            scrollView.contentView.animator().setBoundsOrigin(NSPoint(x: targetX, y: 0))
          }
        } else {
          scrollView.contentView.setBoundsOrigin(NSPoint(x: targetX, y: 0))
        }
      }
      updateShelfScrollMask(targetX: targetX, maxScrollX: maxScrollX, selectedCardMinX: cardFrame.minX)
      return
    }

    let viewH = scrollView.bounds.height
    let totalH = gridContainer.frame.height
    let maxScrollY = max(0, totalH - viewH)
    let curY = scrollView.contentView.bounds.origin.y
    let bottomPeek: CGFloat = isPaginated ? peekHeight : 0
    var targetY = curY
    if cardFrame.minY - gridPadY < curY {
      targetY = max(0, cardFrame.minY - gridPadY)
    } else if cardFrame.maxY + gridPadY > curY + viewH - bottomPeek {
      targetY = min(maxScrollY, cardFrame.maxY + gridPadY - (viewH - bottomPeek))
    }

    let totalPages = Int(ceil(Double(cards.count) / Double(max(1, columns * visibleRows))))
    let showScrollTrack = maxScrollY > 1 && totalPages > 8
    scrollTrack.isHidden = !showScrollTrack
    if !showScrollTrack {
      scrollFadeTask?.cancel()
      scrollTrack.alphaValue = 0
    }
    let trackH = scrollTrack.bounds.height
    let thumbH = max(28, trackH * (viewH / max(1, totalH)))
    let progress = maxScrollY > 0 ? (targetY / maxScrollY) : 0
    // scrollTrack is non-flipped (y=0 at bottom), so top of track is trackH - thumbH
    let thumbY = (trackH - thumbH) * (1 - progress)
    let targetThumbFrame = NSRect(x: 0, y: thumbY, width: scrollTrack.bounds.width, height: thumbH)

    if targetY != curY || scrollView.contentView.bounds.origin.x != 0 || scrollThumb.frame != targetThumbFrame {
      if animated {
        NSAnimationContext.runAnimationGroup { ctx in
          ctx.duration = scrollDuration
          ctx.allowsImplicitAnimation = true
          ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
          scrollView.contentView.animator().setBoundsOrigin(NSPoint(x: 0, y: targetY))
          scrollThumb.animator().frame = targetThumbFrame
        }
      } else {
        scrollView.contentView.setBoundsOrigin(NSPoint(x: 0, y: targetY))
        scrollThumb.frame = targetThumbFrame
      }
      if animated && showScrollTrack {
        flashScrollIndicator()
      }
    }
    updateScrollMask(targetY: targetY, maxScrollY: maxScrollY, selectedCardMinY: cardFrame.minY)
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
    let bounds = scrollView.bounds
    guard maxScrollX > 1, bounds.width > 0 else {
      scrollView.layer?.mask = nil
      return
    }
    let leftVisibleSelected = (selectedCardMinX - targetX) <= gridPadX + 4
    let hasMoreLeft = targetX > 2 && !leftVisibleSelected
    let hasMoreRight = targetX < maxScrollX - 2
    guard hasMoreLeft || hasMoreRight else {
      scrollView.layer?.mask = nil
      return
    }

    let leftFrac = min(0.06, (gridPadX - 2) / bounds.width)
    let rightFrac = min(0.08, 44.0 / bounds.width)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    scrollFadeMask.frame = bounds
    scrollFadeMask.startPoint = CGPoint(x: 0.0, y: 0.5)
    scrollFadeMask.endPoint = CGPoint(x: 1.0, y: 0.5)
    scrollFadeMask.colors = [
      (hasMoreLeft ? NSColor.clear : NSColor.white).cgColor,
      NSColor.white.cgColor,
      NSColor.white.cgColor,
      (hasMoreRight ? NSColor.clear : NSColor.white).cgColor,
    ]
    scrollFadeMask.locations = [
      0,
      NSNumber(value: leftFrac),
      NSNumber(value: 1 - rightFrac),
      1,
    ]
    if scrollView.layer?.mask !== scrollFadeMask {
      scrollView.layer?.mask = scrollFadeMask
    }
    CATransaction.commit()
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
    guard let layer = modeStack.layer else { return }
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
    refreshStatusLabel()
  }

  private func refreshStatusLabel() {
    let connected = isControllerConnected
    let modeSymbol = connected ? "gamecontroller.fill" : "keyboard"
    modeIconView.image = NSImage(systemSymbolName: modeSymbol, accessibilityDescription: nil)
    if connected, let bat = lastControllerStatus?.batteryText {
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
          attributes: [.font: font, .foregroundColor: Theme.nxCyan]
        )
        attr.append(
          NSAttributedString(
            string: " / \(totalPages)",
            attributes: [.font: mutedFont, .foregroundColor: NSColor(white: 1.0, alpha: 0.45)]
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
      scrollView, headerBar, footerStack, modeStack, pageIndicator, pageStatusLabel,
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
      launchIconView.layer?.cornerRadius = 36
      launchIconView.layer?.shadowColor = (card?.currentAccentColor ?? Theme.nxCyan).cgColor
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
          guard let self, self.isReturningFromLaunch else { return }
          self.resetLaunchOverlayState()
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
        NSAnimationContext.runAnimationGroup(
          { ctx in
            ctx.duration = 0.28
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            launchScrim.animator().alphaValue = 0
          },
          completionHandler: {
            self.resetLaunchOverlayState()
          })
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

    NSAnimationContext.runAnimationGroup(
      { ctx in
        ctx.duration = 0.25
        ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        ctx.allowsImplicitAnimation = true
        launchScrim.layer?.backgroundColor = NSColor.black.cgColor
        launchIconView.animator().alphaValue = 0
        launchTitleLabel.animator().alphaValue = 0
        launchStatusStack.animator().alphaValue = 0
        launchIconView.layer?.setAffineTransform(endTransform)
      },
      completionHandler: {
        self.launchSpinner.stopAnimation(nil)
      })
  }

  func setScanning(_ scanning: Bool) {
    if scanning {
      gameCountLabel.isHidden = true
      scanStatusStack.isHidden = false
      scanSpinner.startAnimation(nil)
    } else {
      scanSpinner.stopAnimation(nil)
      scanStatusStack.isHidden = true
      gameCountLabel.isHidden = false
    }
  }

  func showToast(
    _ message: String,
    symbol: String? = nil,
    style: ToastStyle = .info,
    duration: TimeInterval = 2.6
  ) {
    toastDismissTask?.cancel()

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
      toastIconView.contentTintColor = Theme.nxCyan
      toastContainer.layer?.borderColor = NSColor(white: 1.0, alpha: 0.14).cgColor
    case .success:
      toastIconView.contentTintColor = NSColor(srgbRed: 0.44, green: 0.88, blue: 0.60, alpha: 1.0)
      toastContainer.layer?.borderColor = NSColor(srgbRed: 0.44, green: 0.88, blue: 0.60, alpha: 0.35).cgColor
    case .error:
      toastIconView.contentTintColor = NSColor(srgbRed: 1.0, green: 0.44, blue: 0.44, alpha: 1.0)
      toastContainer.layer?.borderColor = NSColor(srgbRed: 1.0, green: 0.44, blue: 0.44, alpha: 0.45).cgColor
    }

    toastContainer.alphaValue = 0
    toastContainer.isHidden = false
    toastContainer.layoutSubtreeIfNeeded()
    let timing = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
    toastContainer.layer?.setAffineTransform(.identity)
    animateLayer(
      toastContainer.layer,
      keyPath: "transform",
      from: NSValue(caTransform3D: CATransform3DMakeTranslation(0, -10, 0)),
      to: NSValue(caTransform3D: CATransform3DIdentity),
      duration: 0.20,
      timing: timing
    )
    NSAnimationContext.runAnimationGroup { ctx in
      ctx.duration = 0.18
      ctx.timingFunction = timing
      toastContainer.animator().alphaValue = 1
    }

    toastDismissTask = Task { @MainActor [weak self] in
      try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
      guard let self, !Task.isCancelled else { return }
      self.hideToast()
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
      to: NSValue(caTransform3D: CATransform3DMakeTranslation(0, -10, 0)),
      duration: 0.22,
      timing: timing
    )
    NSAnimationContext.runAnimationGroup(
      { ctx in
        ctx.duration = 0.22
        ctx.timingFunction = timing
        toastContainer.animator().alphaValue = 0
      },
      completionHandler: { [weak self] in
        guard let self, self.toastContainer.alphaValue == 0 else { return }
        self.toastContainer.layer?.setAffineTransform(.identity)
        self.toastContainer.isHidden = true
      })
  }

  func setStatusMessage(_ msg: String?) {
    if let msg, !msg.isEmpty {
      showToast(msg, symbol: "exclamationmark.triangle.fill", style: .error, duration: 3.4)
    } else {
      hideToast()
    }
  }

  private func updateAmbientColor(for avgColor: NSColor?, animated: Bool) {
    let topColor: CGColor
    if let avg = avgColor {
      topColor =
        avg.blended(withFraction: 0.5, of: Theme.background)?.cgColor ?? Theme.background.cgColor
    } else {
      topColor = Theme.background.cgColor
    }
    let apply = {
      self.ambientGradient.colors = [topColor, Theme.background.cgColor]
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
  }

  private func rebuildFooter() {
    var footerHints: [(symbol: String, controllerText: String, keyboardText: String)] = [
      (currentGlyphs.a, "Play", "Play (Return)"),
      (currentGlyphs.x, "Rescan", "Rescan (R)"),
      (currentGlyphs.y, "Sort: \(sortMode.label)", "Sort: \(sortMode.label) (Tab)"),
      (currentGlyphs.grid, "Grid: \(gridLayout.label)", "Grid: \(gridLayout.label) (G)"),
    ]
    if isPaginated {
      footerHints.append((currentGlyphs.lb, "Page", "Page (PgUp/PgDn)"))
    }
    footerHints.append((currentGlyphs.menu, "Settings", "Settings (,)"))
    footerHints.append((currentGlyphs.b, "Quit", "Quit (Esc)"))
    Self.populateHintStack(footerStack, hints: footerHints, isControllerConnected: isControllerConnected)

    let quitHints: [(symbol: String, controllerText: String, keyboardText: String)] = [
      (currentGlyphs.a, "Quit", "Quit (Return)"),
      (currentGlyphs.b, "Cancel", "Cancel (Esc)"),
    ]
    Self.populateHintStack(quitHintStack, hints: quitHints, isControllerConnected: isControllerConnected)
  }

  static func populateHintStack(
    _ stack: NSStackView,
    hints: [(symbol: String, controllerText: String, keyboardText: String)],
    isControllerConnected: Bool
  ) {
    stack.arrangedSubviews.forEach {
      stack.removeArrangedSubview($0)
      $0.removeFromSuperview()
    }
    for hint in hints {
      let symbol = isControllerConnected ? hint.symbol : nil
      let text = isControllerConnected ? hint.controllerText : hint.keyboardText
      stack.addArrangedSubview(makeHint(symbol: symbol, text: text))
    }
  }

  private static func makeHint(symbol: String?, text: String) -> NSView {
    let row = NSStackView()
    row.orientation = .horizontal
    row.spacing = 10

    if let symbol {
      let img =
        NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        ?? NSImage(systemSymbolName: "circle", accessibilityDescription: nil)
      let icon = NSImageView(image: img ?? NSImage())
      icon.contentTintColor = Theme.nxWhite.withAlphaComponent(0.90)
      icon.symbolConfiguration = .init(pointSize: 24, weight: .medium)
      row.addArrangedSubview(icon)
    }

    let label = NSTextField(labelWithString: text)
    label.font = .systemFont(ofSize: 18, weight: .medium)
    label.textColor = Theme.mutedText

    row.addArrangedSubview(label)
    return row
  }
}
