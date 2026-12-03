import AppKit

enum SoundCue: String, CaseIterable {
    case focus
    case blocked
    case check
    case expand
    case processing
    case error
    case wake
    case checkpoint
    case back
    case stop
    case loading
    case connect
    case disconnect
    case reward
    case success
    case info
    case select
    case cancel
    case open
    case toggleOn = "toggle-on"
    case toggleOff = "toggle-off"
}

enum SoundFX {
    static var isEnabled = true
    private static var activeSounds: [SoundCue: NSSound] = [:]
    private static var lastFocusAt: TimeInterval = 0

    private static let cache: [SoundCue: Data] = {
        var loaded: [SoundCue: Data] = [:]
        for cue in SoundCue.allCases {
            if let url = Bundle.main.url(
                forResource: cue.rawValue,
                withExtension: "mp3",
                subdirectory: "sounds/minimal"
            ), let data = try? Data(contentsOf: url) {
                loaded[cue] = data
            }
        }
        return loaded
    }()

    static func play(_ cue: SoundCue) {
        guard isEnabled, let data = cache[cue], let sound = NSSound(data: data) else { return }
        if cue == .focus {
            let now = ProcessInfo.processInfo.systemUptime
            guard now - lastFocusAt >= 0.095 else { return }
            lastFocusAt = now
        }
        activeSounds[cue]?.stop()
        activeSounds[cue] = sound
        sound.play()
    }

    static func stop(_ cue: SoundCue) {
        activeSounds.removeValue(forKey: cue)?.stop()
    }
}
