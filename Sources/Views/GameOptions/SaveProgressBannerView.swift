import AppKit
import QuartzCore

/// Fixed-height progress banner shown inside `GameSavesModalView` during backup/restore/copy operations.
final class SaveProgressBannerView: NSView {
    private let spinner = NSProgressIndicator()
    private let label = NSTextField(labelWithString: "")
    private let bar = NSProgressIndicator()

    private var heightConstraint: NSLayoutConstraint?
    private var spinnerLeadingConstraint: NSLayoutConstraint?
    private var spinnerTopConstraint: NSLayoutConstraint?
    private var spinnerWidthConstraint: NSLayoutConstraint?
    private var spinnerHeightConstraint: NSLayoutConstraint?
    private var labelLeadingConstraint: NSLayoutConstraint?
    private var labelTrailingConstraint: NSLayoutConstraint?
    private var barLeadingConstraint: NSLayoutConstraint?
    private var barTrailingConstraint: NSLayoutConstraint?
    private var barTopConstraint: NSLayoutConstraint?
    private var barBottomConstraint: NSLayoutConstraint?
    private var currentScale: CGFloat = 1.0

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = NSColor(white: 1.0, alpha: 0.06).cgColor
        layer?.cornerRadius = 10
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        layer?.borderColor = Theme.subtleBorder.cgColor
        isHidden = true
        translatesAutoresizingMaskIntoConstraints = false

        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        spinner.appearance = NSAppearance(named: .darkAqua)
        spinner.translatesAutoresizingMaskIntoConstraints = false

        label.font = .systemFont(ofSize: 14, weight: .medium)
        label.textColor = Theme.nxWhite
        label.lineBreakMode = .byTruncatingMiddle
        label.translatesAutoresizingMaskIntoConstraints = false

        bar.style = .bar
        bar.controlSize = .small
        bar.isIndeterminate = true
        bar.minValue = 0
        bar.maxValue = 1
        bar.doubleValue = 0
        bar.appearance = NSAppearance(named: .darkAqua)
        bar.translatesAutoresizingMaskIntoConstraints = false

        addSubview(spinner)
        addSubview(label)
        addSubview(bar)

        let hC = heightAnchor.constraint(equalToConstant: 52)
        let sLead = spinner.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14)
        let sTop = spinner.topAnchor.constraint(equalTo: topAnchor, constant: 10)
        let sWidth = spinner.widthAnchor.constraint(equalToConstant: 16)
        let sHeight = spinner.heightAnchor.constraint(equalToConstant: 16)
        let lLead = label.leadingAnchor.constraint(equalTo: spinner.trailingAnchor, constant: 10)
        let lTrail = label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14)
        let bLead = bar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14)
        let bTrail = bar.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14)
        let bTop = bar.topAnchor.constraint(equalTo: spinner.bottomAnchor, constant: 8)
        let bBottom = bar.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -8)

        heightConstraint = hC
        spinnerLeadingConstraint = sLead
        spinnerTopConstraint = sTop
        spinnerWidthConstraint = sWidth
        spinnerHeightConstraint = sHeight
        labelLeadingConstraint = lLead
        labelTrailingConstraint = lTrail
        barLeadingConstraint = bLead
        barTrailingConstraint = bTrail
        barTopConstraint = bTop
        barBottomConstraint = bBottom

        NSLayoutConstraint.activate([
            hC,
            sLead,
            sTop,
            sWidth,
            sHeight,
            lLead,
            lTrail,
            label.centerYAnchor.constraint(equalTo: spinner.centerYAnchor),
            bLead,
            bTrail,
            bTop,
            bBottom,
        ])
    }

    func updateScale(_ scale: CGFloat) {
        guard abs(scale - currentScale) > 0.01 else { return }
        currentScale = scale

        let horizontalPad = round(14 * scale)
        let spinnerSize = round(16 * scale)
        let controlSize: NSControl.ControlSize = scale >= 1.75 ? .large : (scale >= 1.25 ? .regular : .small)

        heightConstraint?.constant = round(56 * scale)
        layer?.cornerRadius = round(10 * scale)
        layer?.borderWidth = max(1, round(scale * 2) / 2)

        spinner.controlSize = controlSize
        bar.controlSize = controlSize

        spinnerLeadingConstraint?.constant = horizontalPad
        spinnerTopConstraint?.constant = round(11 * scale)
        spinnerWidthConstraint?.constant = spinnerSize
        spinnerHeightConstraint?.constant = spinnerSize

        label.font = .systemFont(ofSize: round(14 * scale), weight: .medium)
        labelLeadingConstraint?.constant = round(10 * scale)
        labelTrailingConstraint?.constant = -horizontalPad

        barLeadingConstraint?.constant = horizontalPad
        barTrailingConstraint?.constant = -horizontalPad
        barTopConstraint?.constant = round(8 * scale)
        barBottomConstraint?.constant = -round(9 * scale)
    }

    func showIndeterminate(_ message: String) {
        label.stringValue = message
        bar.isIndeterminate = true
        bar.startAnimation(nil)
        spinner.startAnimation(nil)
        isHidden = false
    }

    func showDeterminate(_ message: String, completed: Int, total: Int) {
        label.stringValue = message
        let safeTotal = max(1, total)
        bar.isIndeterminate = false
        bar.minValue = 0
        bar.maxValue = Double(safeTotal)
        bar.doubleValue = Double(min(max(0, completed), safeTotal))
        bar.stopAnimation(nil)
        spinner.startAnimation(nil)
        isHidden = false
    }

    func hide() {
        spinner.stopAnimation(nil)
        bar.stopAnimation(nil)
        isHidden = true
    }
}
