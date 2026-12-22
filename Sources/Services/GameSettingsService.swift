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

    private static let maxNicknameUTF8Bytes = 32
    private static let maxAccountUsers = 8

    /// Resolves the `<DM_SAVE>.users` registry path for a game, respecting `DM_SAVE` overrides in `env.txt`.
    nonisolated static func saveUsersFileURL(for game: GameEntry, appSupportBaseURL: URL? = nil) -> URL? {
        let envData = EnvFileData.load(
            appURL: game.appURL,
            titleID: game.titleID,
            appSupportBaseURL: appSupportBaseURL
        )
        if let rawSave = envData.values["DM_SAVE"]?.trimmingCharacters(in: .whitespaces), !rawSave.isEmpty {
            var trimmed = rawSave
            while trimmed.count > 1, trimmed.hasSuffix("/") {
                trimmed.removeLast()
            }
            return URL(fileURLWithPath: trimmed + ".users", isDirectory: false)
        }
        guard !game.titleID.isEmpty else { return nil }
        let base = appSupportBaseURL ?? FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first
        return base?
            .appendingPathComponent("nxnative", isDirectory: true)
            .appendingPathComponent(game.titleID, isDirectory: true)
            .appendingPathComponent("save.users", isDirectory: false)
    }

    /// Registers `nxLaunch` profile slots and nicknames into `nxnative`'s `<DM_SAVE>.users` registry.
    /// Merges with existing entries without dropping previously registered slots, and fails closed on corrupt files.
    nonisolated static func syncAccountUsersRegistry(
        profiles: [PlayerProfile],
        for game: GameEntry,
        appSupportBaseURL: URL? = nil
    ) {
        guard !profiles.isEmpty,
              let url = saveUsersFileURL(for: game, appSupportBaseURL: appSupportBaseURL)
        else { return }

        guard var registry = readSaveUsersRegistry(at: url) else {
            NSLog("nxLaunch: Refusing to overwrite unreadable/corrupt save.users at \(url.path)")
            return
        }

        registry.mask |= 1
        for profile in profiles where (1 ... maxAccountUsers).contains(profile.slot) {
            registry.mask |= UInt(1 << (profile.slot - 1))
            if let nick = sanitizeAccountNickname(profile.name) {
                registry.nicknames[profile.slot] = nick
            }
        }

        var lines = ["nxnative-users-2 \(String(registry.mask, radix: 16))"]
        for slot in registry.nicknames.keys.sorted() {
            if let nick = registry.nicknames[slot] {
                lines.append("name \(slot) \(nick)")
            }
        }
        let payload = lines.joined(separator: "\n") + "\n"
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data(payload.utf8).write(to: url, options: .atomic)
        } catch {
            NSLog("nxLaunch: Failed to write save.users at \(url.path): \(error.localizedDescription)")
        }
    }

    private nonisolated static func sanitizeAccountNickname(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: CharacterSet(charactersIn: " "))
        guard !trimmed.isEmpty else { return nil }
        var result = ""
        var byteCount = 0
        for scalar in trimmed.unicodeScalars {
            if scalar.value < 0x20 || scalar.value == 0x7F {
                continue
            }
            let encodedLength = String(scalar).utf8.count
            if byteCount + encodedLength > maxNicknameUTF8Bytes {
                break
            }
            result.unicodeScalars.append(scalar)
            byteCount += encodedLength
        }
        let final = result.trimmingCharacters(in: CharacterSet(charactersIn: " "))
        return final.isEmpty ? nil : final
    }

    struct DiscoveredAccountSlot: Equatable, Sendable {
        let slot: Int
        let gameCount: Int
        let nicknames: [String]
    }

    /// Scans `save.users` across the library off the main actor to discover existing `nxnative` slots (`1...8`).
    nonisolated static func discoverAccountSlots(
        for games: [GameEntry],
        appSupportBaseURL: URL? = nil
    ) async -> [Int: DiscoveredAccountSlot] {
        await Task.detached(priority: .utility) { () -> [Int: DiscoveredAccountSlot] in
            var counts: [Int: Int] = [:]
            var names: [Int: [String]] = [:]
            var seenURLs = Set<URL>()

            for game in games {
                if Task.isCancelled {
                    return [:]
                }
                guard let url = saveUsersFileURL(for: game, appSupportBaseURL: appSupportBaseURL),
                      seenURLs.insert(url.standardizedFileURL).inserted,
                      FileManager.default.fileExists(atPath: url.path),
                      let registry = readSaveUsersRegistry(at: url)
                else { continue }

                for slot in 1 ... maxAccountUsers where (registry.mask & UInt(1 << (slot - 1))) != 0 {
                    counts[slot, default: 0] += 1
                    if let nick = registry.nicknames[slot], !(names[slot]?.contains(nick) ?? false) {
                        names[slot, default: []].append(nick)
                    }
                }
            }

            var result: [Int: DiscoveredAccountSlot] = [:]
            for (slot, count) in counts {
                result[slot] = DiscoveredAccountSlot(
                    slot: slot,
                    gameCount: count,
                    nicknames: names[slot] ?? []
                )
            }
            return result
        }.value
    }

    /// Returns `(mask: 1, nicknames: [:])` if the file is missing, or `nil` if corrupt/unreadable.
    private nonisolated static func readSaveUsersRegistry(at url: URL) -> (mask: UInt, nicknames: [Int: String])? {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return (mask: 1, nicknames: [:])
        }
        guard let data = try? Data(contentsOf: url),
              !data.isEmpty,
              !data.contains(0),
              let content = String(data: data, encoding: .utf8)
        else { return nil }

        let rawLines = content.split(separator: "\n", omittingEmptySubsequences: false)
        guard let headerSub = rawLines.first else { return nil }
        let header = String(headerSub).trimmingCharacters(in: CharacterSet(charactersIn: "\r"))
        let headerParts = header.split(separator: " ", omittingEmptySubsequences: true)
        guard headerParts.count == 2 else { return nil }

        let version: Int
        if headerParts[0] == "nxnative-users-1" {
            version = 1
        } else if headerParts[0] == "nxnative-users-2" {
            version = 2
        } else {
            return nil
        }

        guard let mask = UInt(headerParts[1], radix: 16),
              (mask & 1) != 0,
              mask < (1 << maxAccountUsers)
        else { return nil }

        var nicknames: [Int: String] = [:]
        for lineSub in rawLines.dropFirst() {
            let line = String(lineSub).trimmingCharacters(in: CharacterSet(charactersIn: "\r"))
            if line.isEmpty {
                continue
            }
            guard version >= 2, line.hasPrefix("name ") else { return nil }
            let rest = line.dropFirst(5)
            guard rest.count >= 3,
                  let slotChar = rest.first,
                  let slot = Int(String(slotChar)),
                  (1 ... maxAccountUsers).contains(slot),
                  rest[rest.index(after: rest.startIndex)] == " ",
                  (mask & UInt(1 << (slot - 1))) != 0,
                  nicknames[slot] == nil
            else { return nil }
            let nick = String(rest.dropFirst(2))
            guard !nick.isEmpty,
                  nick.utf8.count <= maxNicknameUTF8Bytes,
                  !nick.hasPrefix(" "),
                  !nick.hasSuffix(" ")
            else { return nil }
            nicknames[slot] = nick
        }
        return (mask: mask, nicknames: nicknames)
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
