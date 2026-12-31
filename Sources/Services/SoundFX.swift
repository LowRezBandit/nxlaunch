import AVFoundation
import Foundation
import os

enum SoundBus: String, Decodable {
    case nav
    case action
    case transition
    case system
}

enum SoundCue: String, CaseIterable {
    case hover
    case check
    case blocked
    case toggleOn = "toggle-on"
    case toggleOff = "toggle-off"
    case open
    case back
    case expand
    case collapse
    case launch
    case stop
    case sleep
    case connect
    case disconnect
    case success
    case error
    case info
    case checkpoint
    case reward
    case loading

    var defaultBus: SoundBus {
        switch self {
        case .hover: .nav
        case .check, .blocked, .toggleOn, .toggleOff: .action
        case .open, .back, .expand, .collapse, .launch, .stop, .sleep: .transition
        case .connect, .disconnect, .success, .error, .info, .checkpoint, .reward, .loading: .system
        }
    }
}

enum SoundFX {
    private static let enabledState = OSAllocatedUnfairLock(initialState: true)
    static var isEnabled: Bool {
        get { enabledState.withLock { $0 } }
        set { enabledState.withLock { $0 = newValue } }
    }

    private static let logger = Logger(subsystem: "com.nxnative.launch", category: "SoundFX")
    private static let engine = SoundEngine()

    @MainActor
    static func play(_ cue: SoundCue) {
        guard isEnabled else { return }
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
        private let outputVolume: Float = 0.45
        private let maxPitchJitter: Float = 0.025
        private var players: [SoundCue: AVAudioPlayer] = [:]
        private var metadata: [SoundCue: SoundManifestEntry] = [:]
        private var lastPlayedAt: [SoundCue: TimeInterval] = [:]
        private var didLoad = false

        func play(_ cue: SoundCue) {
            ensureLoaded()
            let now = ProcessInfo.processInfo.systemUptime
            let entry = metadata[cue]
            let bus = entry?.bus ?? cue.defaultBus
            let cooldownSec = TimeInterval(entry?.cooldownMs ?? (bus == .nav ? 90 : 0)) / 1000.0
            if cooldownSec > 0, let last = lastPlayedAt[cue], now - last < cooldownSec {
                return
            }
            lastPlayedAt[cue] = now

            // Enforce bus priority: transitions silence trailing nav/action ticks.
            if bus == .transition {
                stopAll(in: .nav)
                stopAll(in: .action)
            } else if bus == .action {
                stopAll(in: .nav)
            }

            guard let player = players[cue] else { return }
            if player.isPlaying {
                player.stop()
            }
            player.currentTime = 0
            player.volume = max(0, min(1, (entry?.gain ?? 1.0) * outputVolume))
            let jitter = min(maxPitchJitter, max(0, entry?.pitchJitter ?? 0))
            if jitter > 0 {
                player.rate = Float.random(in: (1 - jitter) ... (1 + jitter))
            }
            player.play()
        }

        func stop(_ cue: SoundCue) {
            players[cue]?.stop()
        }

        private func stopAll(in targetBus: SoundBus) {
            for (cue, player) in players where player.isPlaying {
                let bus = metadata[cue]?.bus ?? cue.defaultBus
                if bus == targetBus {
                    player.stop()
                }
            }
        }

        private func ensureLoaded() {
            guard !didLoad else { return }
            didLoad = true
            loadManifest()
            for cue in SoundCue.allCases {
                let fileName = metadata[cue]?.file ?? "\(cue.rawValue).wav"
                let baseName = (fileName as NSString).deletingPathExtension
                let ext = (fileName as NSString).pathExtension.isEmpty ? "wav" : (fileName as NSString).pathExtension
                guard let url = Bundle.main.url(
                    forResource: baseName,
                    withExtension: ext,
                    subdirectory: "sounds"
                ) else {
                    SoundFX.logger.error("Missing sound asset: \(fileName, privacy: .public)")
                    continue
                }
                do {
                    let player = try AVAudioPlayer(contentsOf: url)
                    let jitter = min(maxPitchJitter, max(0, metadata[cue]?.pitchJitter ?? 0))
                    player.enableRate = jitter > 0
                    player.prepareToPlay()
                    players[cue] = player
                } catch {
                    SoundFX.logger.error(
                        "Failed to load sound \(fileName, privacy: .public): \(error.localizedDescription, privacy: .public)"
                    )
                }
            }
        }

        private func loadManifest() {
            guard let url = Bundle.main.url(
                forResource: "sound-map",
                withExtension: "json",
                subdirectory: "sounds"
            ) else {
                SoundFX.logger.info("sound-map.json not found; using default cue metadata")
                return
            }
            do {
                let data = try Data(contentsOf: url)
                let manifest = try JSONDecoder().decode(SoundManifest.self, from: data)
                for cue in SoundCue.allCases {
                    if let entry = manifest.cues[cue.rawValue] {
                        metadata[cue] = entry
                    }
                }
            } catch {
                SoundFX.logger.error(
                    "Failed to decode sound-map.json: \(error.localizedDescription, privacy: .public)"
                )
            }
        }
    }
}

private struct SoundManifestEntry: Decodable {
    let file: String
    let bus: SoundBus
    let gain: Float
    let cooldownMs: Int
    let pitchJitter: Float
}

private struct SoundManifest: Decodable {
    let cues: [String: SoundManifestEntry]
}
