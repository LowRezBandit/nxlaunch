import AppKit
import QuartzCore

/// Fixed-height progress banner shown inside `GameSavesModalView` during backup/restore/copy operations.
final class SaveProgressBannerView: NSView {
    private let spinner = NSProgressIndicator()
    private let label = NSTextField(labelWithString: "")
    private let bar = NSProgressIndicator()
    private var heightConstraint: NSLayoutConstraint?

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
        heightConstraint = hC
        NSLayoutConstraint.activate([
            hC,

            spinner.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            spinner.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            spinner.widthAnchor.constraint(equalToConstant: 16),
            spinner.heightAnchor.constraint(equalToConstant: 16),

            label.leadingAnchor.constraint(equalTo: spinner.trailingAnchor, constant: 10),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            label.centerYAnchor.constraint(equalTo: spinner.centerYAnchor),

            bar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            bar.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            bar.topAnchor.constraint(equalTo: spinner.bottomAnchor, constant: 8),
            bar.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -8),
        ])
    }

    func updateScale(_ scale: CGFloat) {
        heightConstraint?.constant = round(52 * scale)
        layer?.cornerRadius = round(10 * scale)
        label.font = .systemFont(ofSize: round(14 * scale), weight: .medium)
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
