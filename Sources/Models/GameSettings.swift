import Foundation

struct GameSetting: Codable, Identifiable, Equatable {
    struct RenderBase: Codable, Equatable {
        let docked: [Int]
        let handheld: [Int]
    }

    let env: String
    let kind: String
    let label: String
    let note: String
    let def: String
    let section: String?
    let needs: String?
    let level: String?
    let base: RenderBase?
    let options: [[String]]?
    let min: Double?
    let max: Double?
    let step: Double?
    let on: String?
    let off: String?

    var id: String {
        env
    }

    var sectionTitle: String {
        section ?? "Game"
    }

    var isBasic: Bool {
        level == "basic"
    }

    var onValue: String {
        on ?? "1"
    }

    var offValue: String {
        off ?? "0"
    }

    enum CodingKeys: String, CodingKey {
        case env, kind, label, note
        case def = "default"
        case section, needs, level, base, options, min, max, step, on, off
    }

    func isDefault(_ value: String) -> Bool {
        if kind == "range" {
            guard let lhs = Double(value), let rhs = Double(def) else { return false }
            return abs(lhs - rhs) < 1e-6
        }
        return value == def
    }

    func accepts(_ value: String) -> Bool {
        switch kind {
        case "choice":
            return options?.contains { $0.first == value } ?? false
        case "range":
            guard !value.contains(where: { $0 == "x" || $0 == "X" }),
                  let number = Double(value), number.isFinite,
                  let lo = min, let hi = max
            else {
                return false
            }
            return number >= lo && number <= hi
        case "toggle":
            return value == onValue || value == offValue
        default:
            return true
        }
    }

    func displayLabel(for rawValue: String, handheld: Bool) -> String {
        switch kind {
        case "choice":
            if let match = options?.first(where: { $0.first == rawValue }), match.count >= 2 {
                return match[1]
            }
            return rawValue
        case "range":
            guard let numeric = Double(rawValue) else { return rawValue }
            return Self.rangeLabel(base: base, value: numeric, handheld: handheld)
        case "toggle":
            return rawValue == onValue ? "On" : "Off"
        default:
            return rawValue
        }
    }

    func formattedRangeValue(_ numeric: Double) -> String {
        let clamped: Double = if let lo = min, let hi = max {
            Swift.min(hi, Swift.max(lo, numeric))
        } else {
            numeric
        }
        let stepVal = step ?? 0.05
        let decimals = Self.decimalPlaces(for: stepVal)
        return String(format: "%.\(decimals)f", clamped)
    }

    private static func decimalPlaces(for step: Double) -> Int {
        guard step > 0, step < 1 else { return 1 }
        var scaled = step
        var places = 0
        while places < 4, abs(scaled - scaled.rounded()) > 1e-4 {
            scaled *= 10
            places += 1
        }
        return Swift.max(1, places)
    }

    static func rangeLabel(base: RenderBase?, value: Double, handheld: Bool) -> String {
        let pct = "\(Int((value * 100).rounded()))%"
        guard let base else { return pct }
        let size = handheld ? base.handheld : base.docked
        guard size.count == 2 else { return pct }
        let width = Int((Double(size[0]) * value).rounded())
        let height = Int((Double(size[1]) * value).rounded())
        return "\(width) × \(height) (\(pct))"
    }
}

struct GameSettingsFile: Codable {
    let settings: [GameSetting]
}

enum EnvOverrideSource: String, Equatable {
    case player = "Application Support"
    case bundle = "App Bundle"
}

struct EnvOverrideEntry: Equatable {
    let key: String
    let value: String
    let source: EnvOverrideSource
}

struct EnvFileData: Equatable {
    let values: [String: String]
    let entries: [EnvOverrideEntry]
    let playerEnvURL: URL?
    let bundleEnvURL: URL?

    static let empty = EnvFileData(values: [:], entries: [], playerEnvURL: nil, bundleEnvURL: nil)

    static func parse(_ content: String) -> [(key: String, value: String)] {
        var parsed: [(key: String, value: String)] = []
        for rawLine in content.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty, !line.hasPrefix("#"), let eqIndex = line.firstIndex(of: "=") else { continue }
            let key = String(line[..<eqIndex]).trimmingCharacters(in: .whitespaces)
            let value = String(line[line.index(after: eqIndex)...]).trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty else { continue }
            parsed.append((key: key, value: value))
        }
        return parsed
    }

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

struct LoadedGameOptions {
    let game: GameEntry
    let version: String?
    let settings: [GameSetting]
    let hasManifest: Bool
    let envData: EnvFileData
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
