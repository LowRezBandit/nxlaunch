import CoreGraphics

/// Shared viewport scaling helper anchored to a 1080p logical baseline (`1.0x` at 1080p, `2.0x` at native 4K).
enum UIScale {
    static let minFactor: CGFloat = 0.88
    static let maxFactor: CGFloat = 2.0
    static let baselineHeight: CGFloat = 1080.0

    static func factor(for viewportSize: CGSize) -> CGFloat {
        guard viewportSize.width > 0, viewportSize.height > 0 else { return 1.0 }
        return min(max(viewportSize.height / baselineHeight, minFactor), maxFactor)
    }
}
