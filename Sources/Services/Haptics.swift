import CoreHaptics
import GameController
import os

enum HapticCue {
    case tick
    case bump
    case launch
}

/// Triggers subtle CoreHaptics feedback on the first haptic-capable connected controller.
enum Haptics {
    static var isEnabled = true
    private static let logger = Logger(subsystem: "com.nxnative.launch", category: "Haptics")
    private static var engine: CHHapticEngine?
    private static var engineControllerID: ObjectIdentifier?
    private static var lastTickAt: TimeInterval = 0

    static func play(_ cue: HapticCue) {
        guard isEnabled,
              let controller = GCController.controllers().first(where: { $0.haptics != nil }),
              let haptics = controller.haptics else {
            return
        }
        if cue == .tick {
            let now = ProcessInfo.processInfo.systemUptime
            guard now - lastTickAt >= 0.095 else { return }
            lastTickAt = now
        }

        let controllerID = ObjectIdentifier(controller)
        if engine == nil || engineControllerID != controllerID {
            engine?.stop(completionHandler: nil)
            engine = haptics.createEngine(withLocality: .default)
            engineControllerID = controllerID
            engine?.stoppedHandler = { _ in
                engine = nil
            }
            engine?.resetHandler = {
                try? engine?.start()
            }
        }

        guard let engine else { return }
        do {
            try engine.start()
            let pattern = try makePattern(for: cue)
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            logger.debug("Haptic playback skipped: \(error.localizedDescription)")
        }
    }

    private static func makePattern(for cue: HapticCue) throws -> CHHapticPattern {
        let events: [CHHapticEvent]
        switch cue {
        case .tick:
            events = [
                CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.32),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.65)
                    ],
                    relativeTime: 0
                )
            ]
        case .bump:
            events = [
                CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.65),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.25)
                    ],
                    relativeTime: 0
                )
            ]
        case .launch:
            events = [
                CHHapticEvent(
                    eventType: .hapticContinuous,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.45),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.4)
                    ],
                    relativeTime: 0,
                    duration: 0.16
                ),
                CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.8),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.75)
                    ],
                    relativeTime: 0.16
                )
            ]
        }
        return try CHHapticPattern(events: events, parameters: [])
    }
}
