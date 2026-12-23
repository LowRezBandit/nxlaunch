import AppKit
import QuartzCore

/// Labelled preview panel displaying discovered game icons during onboarding.
final class OnboardingIconStripView: NSView {
    private let headerLabel = NSTextField(labelWithString: "")
    private let iconsStack = NSStackView()
    private let container = NSStackView()
    private var loadTask: Task<Void, Never>?
    private var currentKey: String?
    private var currentScale: CGFloat = 1.0
    private var iconsHeightConstraint: NSLayoutConstraint?
    private var containerPadConstraints: [NSLayoutConstraint] = []

    private static let iconSize: CGFloat = 40
    private static let maxVisibleIcons = 10

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.04).cgColor
        layer?.borderColor = NSColor(white: 1.0, alpha: 0.09).cgColor
        layer?.borderWidth = 1
        layer?.cornerRadius = 12
        layer?.cornerCurve = .continuous
        translatesAutoresizingMaskIntoConstraints = false

        headerLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        headerLabel.textColor = NSColor(white: 1.0, alpha: 0.55)
        headerLabel.alignment = .center
        headerLabel.translatesAutoresizingMaskIntoConstraints = false

        iconsStack.orientation = .horizontal
        iconsStack.spacing = 8
        iconsStack.alignment = .centerY
        iconsStack.translatesAutoresizingMaskIntoConstraints = false

        container.addArrangedSubview(headerLabel)
        container.addArrangedSubview(iconsStack)
        container.orientation = .vertical
        container.spacing = 10
        container.alignment = .centerX
        container.translatesAutoresizingMaskIntoConstraints = false
        addSubview(container)

        let top = container.topAnchor.constraint(equalTo: topAnchor, constant: 12)
        let bot = container.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12)
        let lead = container.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 16)
        let trail = container.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -16)
        let iconsH = iconsStack.heightAnchor.constraint(equalToConstant: Self.iconSize)
        containerPadConstraints = [top, bot, lead, trail]
        iconsHeightConstraint = iconsH

        NSLayoutConstraint.activate([
            top,
            bot,
            lead,
            trail,
            container.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconsH,
        ])
        isHidden = true
    }

    func updateScale(_ scale: CGFloat) {
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale
        layer?.cornerRadius = round(12 * scale)
        headerLabel.font = .systemFont(ofSize: round(12 * scale), weight: .semibold)
        iconsStack.spacing = round(8 * scale)
        container.spacing = round(10 * scale)
        iconsHeightConstraint?.constant = round(Self.iconSize * scale)
        if containerPadConstraints.count == 4 {
            containerPadConstraints[0].constant = round(12 * scale)
            containerPadConstraints[1].constant = -round(12 * scale)
            containerPadConstraints[2].constant = round(16 * scale)
            containerPadConstraints[3].constant = -round(16 * scale)
        }
        for subview in iconsStack.arrangedSubviews {
            let slotSize = round(Self.iconSize * scale)
            if subview.subviews.first is NSImageView {
                subview.layer?.cornerRadius = round(9 * scale)
                for constraint in subview.constraints where constraint.secondItem == nil {
                    if constraint.firstAttribute == .width || constraint.firstAttribute == .height {
                        constraint.constant = slotSize
                    }
                }
            } else if let label = subview.subviews.first as? NSTextField {
                subview.layer?.cornerRadius = round(10 * scale)
                label.font = .systemFont(ofSize: round(13 * scale), weight: .semibold)
                if let hC = subview.constraints.first(where: { $0.firstAttribute == .height && $0.secondItem == nil }) {
                    hC.constant = round(26 * scale)
                }
                for constraint in subview.constraints where constraint.firstItem === label {
                    if constraint.firstAttribute == .leading {
                        constraint.constant = round(9 * scale)
                    } else if constraint.firstAttribute == .trailing {
                        constraint.constant = -round(9 * scale)
                    }
                }
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        loadTask?.cancel()
    }

    func update(games: [GameEntry], totalCount: Int, title: String? = nil, animated: Bool = true) {
        let visible = Array(games.prefix(Self.maxVisibleIcons))
        guard !visible.isEmpty, totalCount > 0 else {
            reset()
            return
        }

        let noun = totalCount == 1 ? "game" : "games"
        headerLabel.stringValue = (title ?? "\(totalCount) \(noun) ready to play").uppercased()

        let key = visible.map(\.appURL.path).joined(separator: "|") + "#\(totalCount)"
        if key == currentKey, !iconsStack.arrangedSubviews.isEmpty {
            isHidden = false
            return
        }
        currentKey = key
        loadTask?.cancel()
        clearStack()
        isHidden = false

        var imageViews: [NSImageView] = []
        for _ in visible {
            let slot = NSView()
            slot.wantsLayer = true
            slot.layer?.cornerRadius = round(9 * currentScale)
            slot.layer?.cornerCurve = .continuous
            slot.layer?.masksToBounds = true
            slot.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.06).cgColor
            slot.layer?.borderColor = NSColor(white: 1.0, alpha: 0.14).cgColor
            slot.layer?.borderWidth = 1
            slot.translatesAutoresizingMaskIntoConstraints = false

            let imageView = NSImageView()
            imageView.imageScaling = .scaleProportionallyUpOrDown
            imageView.translatesAutoresizingMaskIntoConstraints = false
            slot.addSubview(imageView)

            let slotSize = round(Self.iconSize * currentScale)
            NSLayoutConstraint.activate([
                slot.widthAnchor.constraint(equalToConstant: slotSize),
                slot.heightAnchor.constraint(equalToConstant: slotSize),
                imageView.topAnchor.constraint(equalTo: slot.topAnchor),
                imageView.bottomAnchor.constraint(equalTo: slot.bottomAnchor),
                imageView.leadingAnchor.constraint(equalTo: slot.leadingAnchor),
                imageView.trailingAnchor.constraint(equalTo: slot.trailingAnchor),
            ])
            iconsStack.addArrangedSubview(slot)
            imageViews.append(imageView)

            if animated {
                slot.alphaValue = 0
                slot.layer?.transform = CATransform3DMakeScale(0.75, 0.75, 1)
            }
        }

        let overflow = totalCount - visible.count
        if overflow > 0 {
            let badge = makeOverflowBadge(count: overflow)
            iconsStack.addArrangedSubview(badge)
            if animated {
                badge.alphaValue = 0
                badge.layer?.transform = CATransform3DMakeScale(0.8, 0.8, 1)
            }
        }

        loadTask = Task { [weak self] in
            var loaded: [NSImage?] = []
            for game in visible {
                if Task.isCancelled {
                    return
                }
                let assets = await GameAssetStore.shared.assets(for: game.appURL, iconURL: game.iconURL)
                loaded.append(assets?.image)
            }
            guard !Task.isCancelled, let self else {
                return
            }
            await MainActor.run {
                for (idx, image) in loaded.enumerated() where idx < imageViews.count {
                    imageViews[idx].image = image
                }
                if animated {
                    for (idx, subview) in self.iconsStack.arrangedSubviews.enumerated() {
                        let delay = Double(idx) * 0.04
                        NSAnimationContext.runAnimationGroup { ctx in
                            ctx.duration = 0.22
                            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 1.0, 0.3, 1.0)
                            let anim = CABasicAnimation(keyPath: "transform")
                            anim.fromValue = NSValue(caTransform3D: CATransform3DMakeScale(0.75, 0.75, 1))
                            anim.toValue = NSValue(caTransform3D: CATransform3DIdentity)
                            anim.duration = 0.24
                            anim.beginTime = CACurrentMediaTime() + delay
                            anim.fillMode = .backwards
                            anim.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 1.0, 0.3, 1.0)
                            subview.layer?.transform = CATransform3DIdentity
                            subview.layer?.add(anim, forKey: "popIn")
                            subview.animator().alphaValue = 1
                        }
                    }
                }
            }
        }
    }

    func reset() {
        loadTask?.cancel()
        currentKey = nil
        clearStack()
        isHidden = true
    }

    private func clearStack() {
        for subview in iconsStack.arrangedSubviews {
            iconsStack.removeArrangedSubview(subview)
            subview.removeFromSuperview()
        }
    }

    private func makeOverflowBadge(count: Int) -> NSView {
        let pill = NSView()
        pill.wantsLayer = true
        pill.layer?.cornerRadius = round(10 * currentScale)
        pill.layer?.cornerCurve = .continuous
        pill.layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.10).cgColor
        pill.layer?.borderColor = NSColor(white: 1.0, alpha: 0.16).cgColor
        pill.layer?.borderWidth = 1
        pill.translatesAutoresizingMaskIntoConstraints = false

        let label = NSTextField(labelWithString: "+\(count)")
        label.font = .systemFont(ofSize: round(13 * currentScale), weight: .semibold)
        label.textColor = Theme.nxWhite.withAlphaComponent(0.88)
        label.translatesAutoresizingMaskIntoConstraints = false
        pill.addSubview(label)

        let pad = round(9 * currentScale)
        NSLayoutConstraint.activate([
            pill.heightAnchor.constraint(equalToConstant: round(26 * currentScale)),
            label.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: pad),
            label.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -pad),
            label.centerYAnchor.constraint(equalTo: pill.centerYAnchor),
        ])
        return pill
    }
}
