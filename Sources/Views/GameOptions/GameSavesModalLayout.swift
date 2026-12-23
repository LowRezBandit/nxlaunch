import AppKit

/// Layout scaling helper for `GameSavesModalView` to keep the modal controller under the file-length ceiling.
@MainActor
enum GameSavesModalLayout {
    struct Targets {
        let card: NSView
        let viewportWidth: CGFloat
        let scaledConstraints: [String: NSLayoutConstraint]
        let titleLabel: NSTextField
        let subtitleLabel: NSTextField
        let statusLabel: NSTextField
        let noteLabel: NSTextField
        let closeButton: ModalCloseButton
        let progressBanner: SaveProgressBannerView
        let scrollView: NSScrollView
        let noteDivider: NSView
        let rowsStack: NSStackView
        let hintsStack: NSStackView
    }

    static func applyScale(_ scale: CGFloat, to targets: Targets) {
        let targetW = round(780 * scale)
        let width = targets.viewportWidth > 0 ? min(targetW, targets.viewportWidth - 64) : targetW
        targets.scaledConstraints["cardW"]?.constant = width
        targets.scaledConstraints["cardMaxH"]?.constant = -round(64 * scale)
        targets.scaledConstraints["titleTop"]?.constant = round(24 * scale)
        targets.scaledConstraints["closeTrail"]?.constant = -round(24 * scale)
        targets.scaledConstraints["scrollH"]?.constant = round(360 * scale)
        targets.scaledConstraints["hintsBot"]?.constant = -round(22 * scale)
        targets.titleLabel.font = .systemFont(ofSize: round(28 * scale), weight: .semibold)
        targets.subtitleLabel.font = .systemFont(ofSize: round(15 * scale), weight: .regular)
        targets.statusLabel.font = .systemFont(ofSize: round(15 * scale), weight: .medium)
        targets.noteLabel.font = .systemFont(ofSize: round(14 * scale), weight: .regular)
        targets.closeButton.updateScale(scale)
        targets.progressBanner.updateScale(scale)
        targets.rowsStack.spacing = round(8 * scale)
        targets.hintsStack.spacing = round(20 * scale)
        for constraint in targets.card.constraints {
            let item = constraint.firstItem as? NSView
            if item === targets.subtitleLabel || item === targets.statusLabel || item === targets.progressBanner
                || item === targets.scrollView || item === targets.noteDivider || item === targets.noteLabel
            {
                if constraint.firstAttribute == .leading {
                    constraint.constant = round(32 * scale)
                } else if constraint.firstAttribute == .trailing {
                    constraint.constant = -round(32 * scale)
                } else if constraint.firstAttribute == .top {
                    let base: CGFloat = (item === targets.subtitleLabel)
                        ? 4
                        : (item === targets.progressBanner ? 8 : (item === targets.noteDivider ? 14 : 10))
                    constraint.constant = round(base * scale)
                }
            } else if item === targets.hintsStack, constraint.firstAttribute == .top {
                constraint.constant = round(14 * scale)
            }
        }
        for view in targets.rowsStack.arrangedSubviews {
            if let header = view as? ModalSectionHeaderLabel {
                header.updateScale(scale)
            } else if let row = view as? SaveDataRowView {
                row.updateScale(scale)
            }
        }
    }

    static func populateHints(
        in stack: NSStackView,
        isBusy: Bool,
        isOverviewRoot: Bool,
        status: ControllerStatus,
        scale: CGFloat
    ) {
        let hints = if isBusy {
            [HintStackBuilder.item(symbol: status.glyphs.b, label: "Cancel", key: "Esc")]
        } else {
            [
                HintStackBuilder.item(symbol: "dpad", label: "Navigate", key: "Arrows"),
                HintStackBuilder.item(symbol: status.glyphs.a, label: "Select", key: "Return"),
                HintStackBuilder.item(
                    symbol: status.glyphs.b,
                    label: isOverviewRoot ? "Close" : "Back",
                    key: "Esc"
                ),
            ]
        }
        HintStackBuilder.populateHintStack(
            stack,
            hints: hints,
            isControllerConnected: status.connected,
            fontSize: round(18 * scale),
            glyphSize: round(24 * scale)
        )
    }
}
