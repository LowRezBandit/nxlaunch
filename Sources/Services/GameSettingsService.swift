import Foundation

extension EnvFileData {
    static func load(appURL: URL, titleID: String, appSupportBaseURL: URL? = nil) -> EnvFileData {
        let fm = FileManager.default
        var values: [String: String] = [:]
        var entries: [EnvOverrideEntry] = []

        var playerURL: URL?
        if !titleID.isEmpty {
            let base = appSupportBaseURL ?? fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            if let candidate = base?
                .appendingPathComponent("nxnative", isDirectory: true)
                .appendingPathComponent(titleID, isDirectory: true)
                .appendingPathComponent("env.txt", isDirectory: false),
               fm.fileExists(atPath: candidate.path),
               let content = try? String(contentsOf: candidate, encoding: .utf8)
            {
                playerURL = candidate
                for pair in parse(content) where values[pair.key] == nil {
                    values[pair.key] = pair.value
                    entries.append(EnvOverrideEntry(key: pair.key, value: pair.value, source: .player))
                }
            }
        }

        var bundleURL: URL?
        let bundleCandidate = appURL
            .appendingPathComponent("Contents", isDirectory: true)
            .appendingPathComponent("Resources", isDirectory: true)
            .appendingPathComponent("dm", isDirectory: true)
            .appendingPathComponent("env.txt", isDirectory: false)
        if fm.fileExists(atPath: bundleCandidate.path),
           let content = try? String(contentsOf: bundleCandidate, encoding: .utf8)
        {
            bundleURL = bundleCandidate
            for pair in parse(content) where values[pair.key] == nil {
                values[pair.key] = pair.value
                entries.append(EnvOverrideEntry(key: pair.key, value: pair.value, source: .bundle))
            }
        }

        return EnvFileData(
            values: values,
            entries: entries,
            playerEnvURL: playerURL,
            bundleEnvURL: bundleURL
        )
    }
}

enum GameOptionsLoader {
    nonisolated static func load(for game: GameEntry, appSupportBaseURL: URL? = nil) -> LoadedGameOptions {
        let infoURL = game.appURL
            .appendingPathComponent("Contents", isDirectory: true)
            .appendingPathComponent("Info.plist", isDirectory: false)
        var version: String?
        if let infoData = try? Data(contentsOf: infoURL),
           let plist = try? PropertyListSerialization.propertyList(from: infoData, format: nil) as? [String: Any]
        {
            version = plist["CFBundleShortVersionString"] as? String
        }

        let launcherJSONURL = game.appURL
            .appendingPathComponent("Contents", isDirectory: true)
            .appendingPathComponent("Resources", isDirectory: true)
            .appendingPathComponent("dm", isDirectory: true)
            .appendingPathComponent("launcher.json", isDirectory: false)

        var settings: [GameSetting] = []
        var hasManifest = false
        if let jsonData = try? Data(contentsOf: launcherJSONURL),
           let decoded = try? JSONDecoder().decode(GameSettingsFile.self, from: jsonData)
        {
            settings = decoded.settings
            hasManifest = true
        }

        let envData = EnvFileData.load(
            appURL: game.appURL,
            titleID: game.titleID,
            appSupportBaseURL: appSupportBaseURL
        )

        return LoadedGameOptions(
            game: game,
            version: version,
            settings: settings,
            hasManifest: hasManifest,
            envData: envData
        )
    }

    /// Resolves the CFPreferences / UserDefaults domain for a game, falling back to `org.nxnative.<lowercaseTitleID>`.
    nonisolated static func preferencesDomain(for game: GameEntry) -> String? {
        if !game.bundleID.isEmpty {
            return game.bundleID
        }
        if !game.titleID.isEmpty {
            return "org.nxnative.\(game.titleID.lowercased())"
        }
        return nil
    }

    static let accountUserKey = "account.user"

    /// Syncs the active player profile slot into the game's `CFPreferences` / `UserDefaults` domain.
    /// Removes `account.user` when the effective slot is `1` (the `nxnative` default).
    nonisolated static func syncAccountUser(slot: Int, for game: GameEntry, defaults: UserDefaults? = nil) {
        let targetDefaults: UserDefaults? = if let defaults {
            defaults
        } else if let domain = preferencesDomain(for: game) {
            UserDefaults(suiteName: domain)
        } else {
            nil
        }
        guard let targetDefaults else { return }
        let clamped = max(1, min(8, slot))
        if clamped == 1 {
            targetDefaults.removeObject(forKey: accountUserKey)
        } else {
            targetDefaults.set(String(clamped), forKey: accountUserKey)
        }
    }

    /// Reads the effective DM_FULLSCREEN override from env.txt or the game's saved UserDefaults.
    nonisolated static func effectiveFullscreenOverride(for game: GameEntry, appSupportBaseURL: URL? = nil) -> String? {
        let envData = EnvFileData.load(
            appURL: game.appURL,
            titleID: game.titleID,
            appSupportBaseURL: appSupportBaseURL
        )
        if let envVal = envData.values["DM_FULLSCREEN"] {
            return envVal
        }
        guard let domain = preferencesDomain(for: game),
              let defaults = UserDefaults(suiteName: domain),
              let saved = defaults.object(forKey: "launcher.DM_FULLSCREEN") as? String
        else {
            return nil
        }
        return saved
    }
}

final class GameOptionsStore {
    let game: GameEntry
    let version: String?
    let settings: [GameSetting]
    let hasManifest: Bool
    let envData: EnvFileData
    private let defaults: UserDefaults?
    private(set) var values: [String: String] = [:]

    init(loaded: LoadedGameOptions, defaults: UserDefaults? = nil) {
        game = loaded.game
        version = loaded.version
        settings = loaded.settings
        hasManifest = loaded.hasManifest
        envData = loaded.envData
        if let defaults {
            self.defaults = defaults
        } else if let domain = GameOptionsLoader.preferencesDomain(for: loaded.game) {
            self.defaults = UserDefaults(suiteName: domain)
        } else {
            self.defaults = nil
        }

        for setting in settings {
            if let envValue = envData.values[setting.env] {
                values[setting.env] = envValue
                continue
            }
            let saved = self.defaults?.object(forKey: "launcher." + setting.env) as? String
            values[setting.env] = saved.flatMap { setting.accepts($0) ? $0 : nil } ?? setting.def
        }
    }

    var isHandheldMode: Bool {
        (values["DM_OPMODE"] ?? "1") == "0"
    }

    func value(for setting: GameSetting) -> String {
        values[setting.env] ?? setting.def
    }

    func isLockedByEnv(_ setting: GameSetting) -> Bool {
        envData.values[setting.env] != nil
    }

    func isModified(_ setting: GameSetting) -> Bool {
        !isLockedByEnv(setting) && !setting.isDefault(value(for: setting))
    }

    func isVisible(_ setting: GameSetting) -> Bool {
        guard let needs = setting.needs, let eqIdx = needs.firstIndex(of: "=") else {
            return true
        }
        let key = String(needs[..<eqIdx])
        let required = String(needs[needs.index(after: eqIdx)...])
        guard let parent = settings.first(where: { $0.env == key }) else {
            return true
        }
        return value(for: parent) == required
    }

    func sections(basic: Bool) -> [String] {
        var result: [String] = []
        for setting in settings where setting.isBasic == basic && isVisible(setting) {
            if !result.contains(setting.sectionTitle) {
                result.append(setting.sectionTitle)
            }
        }
        return result
    }

    func rows(in section: String, basic: Bool) -> [GameSetting] {
        settings.filter { $0.isBasic == basic && $0.sectionTitle == section && isVisible($0) }
    }

    func hasAdvancedSettings() -> Bool {
        settings.contains { !$0.isBasic && isVisible($0) }
    }

    func modifiedCount(basic: Bool? = nil) -> Int {
        settings.filter { setting in
            if let basic, setting.isBasic != basic {
                return false
            }
            return isVisible(setting) && isModified(setting)
        }.count
    }

    func setValue(_ newValue: String, for setting: GameSetting) {
        guard !isLockedByEnv(setting), setting.accepts(newValue) else { return }
        values[setting.env] = newValue
        let key = "launcher." + setting.env
        if setting.isDefault(newValue) {
            defaults?.removeObject(forKey: key)
        } else {
            defaults?.set(newValue, forKey: key)
        }
    }

    /// Steps a setting by `direction` (-1 or +1) or toggles it when `direction == 0`.
    @discardableResult
    func step(_ setting: GameSetting, direction: Int) -> Bool {
        guard !isLockedByEnv(setting) else { return false }
        let current = value(for: setting)
        switch setting.kind {
        case "toggle":
            let next = current == setting.onValue ? setting.offValue : setting.onValue
            setValue(next, for: setting)
            return true
        case "choice":
            guard let options = setting.options, !options.isEmpty else { return false }
            let idx = options.firstIndex(where: { $0.first == current }) ?? 0
            let delta = direction == 0 ? 1 : direction
            let nextIdx = (idx + delta + options.count) % options.count
            if let nextVal = options[nextIdx].first, nextVal != current {
                setValue(nextVal, for: setting)
                return true
            }
            return false
        case "range":
            guard direction != 0,
                  let lo = setting.min,
                  let hi = setting.max,
                  let cur = Double(current)
            else { return false }
            let stepVal = setting.step ?? 0.05
            let rawNext = Swift.min(hi, Swift.max(lo, cur + Double(direction) * stepVal))
            let snapped = ((rawNext - lo) / stepVal).rounded() * stepVal + lo
            let formatted = setting.formattedRangeValue(snapped)
            if formatted != current {
                setValue(formatted, for: setting)
                return true
            }
            return false
        default:
            return false
        }
    }

    @discardableResult
    func reset(_ setting: GameSetting) -> Bool {
        guard !isLockedByEnv(setting), !setting.isDefault(value(for: setting)) else {
            return false
        }
        setValue(setting.def, for: setting)
        return true
    }

    @discardableResult
    func resetAllToDefaults() -> Bool {
        var changed = false
        for setting in settings where !isLockedByEnv(setting) {
            if !setting.isDefault(value(for: setting)) {
                setValue(setting.def, for: setting)
                changed = true
            } else {
                defaults?.removeObject(forKey: "launcher." + setting.env)
            }
        }
        return changed
    }
}
