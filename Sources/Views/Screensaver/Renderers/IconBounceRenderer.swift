import AppKit
import QuartzCore

/// Classic DVD-logo bounce physics for the spotlighted game icon.
final class IconBounceRenderer: ScreensaverRenderer {
    let rootLayer = CALayer()
    var usesElapsedSpotlightTimer: Bool {
        false
    }

    private(set) var velocity = CGPoint(x: 210, y: 155)
    private(set) var bounceCount = 0
    private let onRequestAdvanceSpotlight: () -> Void

    init(onRequestAdvanceSpotlight: @escaping () -> Void) {
        self.onRequestAdvanceSpotlight = onRequestAdvanceSpotlight
    }

    func build(in context: ScreensaverRenderContext) {
        bounceCount = 0
        let speedX: CGFloat = Bool.random() ? 210 : -210
        let speedY: CGFloat = Bool.random() ? 155 : -155
        velocity = CGPoint(x: speedX, y: speedY)

        let w = max(context.bounds.width, 640)
        let h = max(context.bounds.height, 480)
        context.spotlightStage.container.position = CGPoint(x: w * 0.5, y: h * 0.5)
    }

    func step(frame: ScreensaverFrameContext) {
        let half = frame.spotlightStage.container.bounds.width * 0.5
        var pos = frame.spotlightStage.container.position
        pos.x += velocity.x * frame.dt
        pos.y += velocity.y * frame.dt

        var bounced = false
        if pos.x <= half {
            pos.x = half
            velocity.x = abs(velocity.x)
            bounced = true
        } else if pos.x >= frame.width - half {
            pos.x = frame.width - half
            velocity.x = -abs(velocity.x)
            bounced = true
        }
        if pos.y <= half {
            pos.y = half
            velocity.y = abs(velocity.y)
            bounced = true
        } else if pos.y >= frame.height - half {
            pos.y = frame.height - half
            velocity.y = -abs(velocity.y)
            bounced = true
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        frame.spotlightStage.container.position = pos
        frame.auraLayer.startPoint = CGPoint(x: pos.x / frame.width, y: 1.0 - (pos.y / frame.height))
        CATransaction.commit()

        if bounced, !frame.items.isEmpty {
            bounceCount += 1
            if bounceCount.isMultiple(of: 3) {
                onRequestAdvanceSpotlight()
            }
        }
    }

    func clear() {
        bounceCount = 0
    }
}
