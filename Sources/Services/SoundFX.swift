import AVFoundation
import Foundation
import os

enum SoundCue: String, CaseIterable {
    case focus
    case hover
    case blocked
    case check
    case expand
    case processing
    case error
    case wake
    case checkpoint
    case back
    case stop
    case sleep
    case collapse
    case loading
    case connect
    case disconnect
    case reward
    case success
    case info
    case select
    case forward
    case cancel
    case open
    case toggleOn = "toggle-on"
    case toggleOff = "toggle-off"
}

enum SoundFX {
    private static let enabledState = OSAllocatedUnfairLock(initialState: true)
    static var isEnabled: Bool {
        get { enabledState.withLock { $0 } }
        set { enabledState.withLock { $0 = newValue } }
    }

    private static let logger = Logger(subsystem: "com.nxnative.launch", category: "SoundFX")
    private static let engine = SoundEngine()
    @MainActor private static var lastScrollAt: TimeInterval = 0

    @MainActor
    static func play(_ cue: SoundCue) {
        guard isEnabled else { return }
        if cue == .focus || cue == .hover {
            let now = ProcessInfo.processInfo.systemUptime
            guard now - lastScrollAt >= 0.095 else { return }
            lastScrollAt = now
        }
        Task(priority: .userInteractive) {
            await engine.play(cue)
        }
    }

    @MainActor
    static func stop(_ cue: SoundCue) {
        Task(priority: .userInteractive) {
            await engine.stop(cue)
        }
    }

    private actor SoundEngine {
        private var players: [SoundCue: AVAudioPlayer] = [:]
        private var didLoad = false

        func play(_ cue: SoundCue) {
            ensureLoaded()
            guard let player = players[cue] else { return }
            if player.isPlaying {
                player.stop()
            }
            player.currentTime = 0
            player.play()
        }

        func stop(_ cue: SoundCue) {
            players[cue]?.stop()
        }

        private func ensureLoaded() {
            guard !didLoad else { return }
            didLoad = true
            for cue in SoundCue.allCases {
                guard let url = Bundle.main.url(
                    forResource: cue.rawValue,
                    withExtension: "mp3",
                    subdirectory: "sounds/minimal"
                ) else { continue }
                do {
                    let player = try AVAudioPlayer(contentsOf: url)
                    player.prepareToPlay()
                    players[cue] = player
                } catch {
                    SoundFX.logger.error(
                        "Failed to load sound \(cue.rawValue, privacy: .public): \(error.localizedDescription, privacy: .public)"
                    )
                }
            }
        }
    }
}
