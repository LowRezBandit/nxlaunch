import Foundation

/// Curated accent color tokens for player profile rings and badges.
enum ProfileAccentColor: String, CaseIterable, Codable, Identifiable, Sendable {
    case cyan
    case emerald
    case amber
    case coral
    case violet
    case rose
    case sky
    case cream

    var id: String {
        rawValue
    }

    var displayName: String {
        switch self {
        case .cyan: "Cyan"
        case .emerald: "Emerald"
        case .amber: "Amber"
        case .coral: "Coral"
        case .violet: "Violet"
        case .rose: "Rose"
        case .sky: "Sky"
        case .cream: "Cream"
        }
    }
}

/// Categories for the prebaked MVP profile name picker (until OSK lands in #24).
enum ProfileNameCategory: String, CaseIterable, Identifiable, Sendable {
    case vibe = "Vibes"
    case creatures = "Critters"
    case objects = "Objects"
    case food = "Food"

    var id: String {
        rawValue
    }

    var names: [String] {
        switch self {
        case .food:
            [
                "Waffles", "Dumpling", "Pickles", "Bagel",
                "Meatball", "Pretzel", "Taco", "Cupcake",
                "Sprout", "Raisin", "Butterscotch", "Candy",
            ]
        case .creatures:
            [
                "Pup", "Goose", "Hamster", "Pigeon",
                "Toad", "Slug", "Otter", "Squirrel",
                "Honey Badger", "Ladybug", "Shrimp", "Bear",
            ]
        case .objects:
            [
                "Marbles", "Zipper", "Thimble", "Teacup",
                "Spoon", "Toaster", "Banjo", "Widget",
                "Socks", "Buttons", "Bongo", "Yo-yo",
            ]
        case .vibe:
            [
                "Papa", "Big Kid", "Freckles", "Skipper",
                "Squirt", "Whiz", "Mama", "Tyke",
                "Nugget", "Gizmo", "Sparky", "Zippy",
            ]
        }
    }
}

enum ProfileNameCatalog {
    static let defaultName = "Waffles"

    static let allNames: [String] = ProfileNameCategory.allCases.flatMap(\.names)

    static func contains(_ name: String) -> Bool {
        allNames.contains(name)
    }

    static func nextUnusedName(excluding used: Set<String>) -> String {
        allNames.first { !used.contains($0) } ?? defaultName
    }
}

/// Presets for simple profile-based age restrictions backed by `GameMetadata.minimumAge`.
enum ProfileAgeLimit: CaseIterable, Equatable, Sendable {
    case off
    case everyone
    case everyone10Plus
    case teen
    case mature

    var maxAge: Int? {
        switch self {
        case .off: nil
        case .everyone: 0
        case .everyone10Plus: 10
        case .teen: 13
        case .mature: 17
        }
    }

    var displayLabel: String {
        switch self {
        case .off: "Off"
        case .everyone: "Everyone"
        case .everyone10Plus: "Everyone 10+"
        case .teen: "Teen (13+)"
        case .mature: "Mature (17+)"
        }
    }

    static func from(maxAge: Int?) -> ProfileAgeLimit {
        guard let maxAge else { return .off }
        switch maxAge {
        case ...0: return .everyone
        case 1 ... 10: return .everyone10Plus
        case 11 ... 13: return .teen
        case 14 ... 17: return .mature
        default: return .off
        }
    }
}

/// Per-profile visual preference overrides. `nil` inherits the global `config.json` default.
struct ProfileAppearance: Codable, Equatable, Sendable {
    var backgroundStyle: LauncherBackgroundStyle?
    var heroBackdropEnabled: Bool?
    var screensaverStyle: ScreensaverStyle?

    init(
        backgroundStyle: LauncherBackgroundStyle? = nil,
        heroBackdropEnabled: Bool? = nil,
        screensaverStyle: ScreensaverStyle? = nil
    ) {
        self.backgroundStyle = backgroundStyle
        self.heroBackdropEnabled = heroBackdropEnabled
        self.screensaverStyle = screensaverStyle
    }
}

/// A local player profile mapped to an `nxnative` `account.user` slot (`1...8`).
struct PlayerProfile: Codable, Equatable, Identifiable, Sendable {
    let id: String
    var slot: Int
    var name: String
    var avatarId: String
    var colorToken: String
    var maxAge: Int?
    var appearance: ProfileAppearance?

    /// Stable key used for per-profile stats in `state.json` (survives `nxnative` slot reassignment).
    var statsKey: String {
        id
    }

    var avatar: ProfileAvatar {
        ProfileAvatar.avatar(for: avatarId) ?? .defaultAvatar
    }

    var accentColor: ProfileAccentColor {
        ProfileAccentColor(rawValue: colorToken) ?? .cyan
    }

    var ageLimit: ProfileAgeLimit {
        ProfileAgeLimit.from(maxAge: maxAge)
    }

    enum CodingKeys: String, CodingKey {
        case id
        case slot
        case name
        case avatarId
        case colorToken
        case maxAge
        case appearance
    }

    init(
        id: String? = nil,
        slot: Int,
        name: String,
        avatarId: String,
        colorToken: String,
        maxAge: Int? = nil,
        appearance: ProfileAppearance? = nil
    ) {
        self.id = id ?? "slot-\(slot)"
        self.slot = slot
        self.name = name
        self.avatarId = avatarId
        self.colorToken = colorToken
        self.maxAge = maxAge
        self.appearance = appearance
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedSlot = try container.decode(Int.self, forKey: .slot)
        let decodedID = try container.decodeIfPresent(String.self, forKey: .id)
        let trimmedID = decodedID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        id = trimmedID.isEmpty ? "slot-\(decodedSlot)" : trimmedID
        slot = decodedSlot
        name = try container.decode(String.self, forKey: .name)
        avatarId = try container.decode(String.self, forKey: .avatarId)
        colorToken = try container.decode(String.self, forKey: .colorToken)
        maxAge = try container.decodeIfPresent(Int.self, forKey: .maxAge)
        appearance = try container.decodeIfPresent(ProfileAppearance.self, forKey: .appearance)
    }

    static func defaultProfile(slot: Int = 1) -> PlayerProfile {
        PlayerProfile(
            id: "slot-\(slot)",
            slot: slot,
            name: ProfileNameCatalog.defaultName,
            avatarId: ProfileAvatar.defaultAvatar.id,
            colorToken: ProfileAccentColor.cyan.rawValue,
            maxAge: nil
        )
    }
}

struct ProfileStoreData: Codable, Equatable, Sendable {
    var activeSlot: Int
    var profiles: [PlayerProfile]
}

/// Persists up to 4 player profiles in `Application Support/nxLaunch/profiles.json`.
/// Each profile can link to any `nxnative` `account.user` slot in `1...8`.
final class ProfileStore {
    static let maxProfiles = 4
    static let accountSlotRange = 1 ... 8
    static let slotRange = accountSlotRange

    private(set) var profiles: [PlayerProfile]
    private(set) var activeSlot: Int
    private let fileURL: URL

    var activeProfile: PlayerProfile {
        profiles.first { $0.slot == activeSlot }
            ?? profiles.first
            ?? .defaultProfile()
    }

    var canAddProfile: Bool {
        profiles.count < Self.maxProfiles
    }

    static var defaultFileURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return appSupport
            .appendingPathComponent("nxLaunch", isDirectory: true)
            .appendingPathComponent("profiles.json", isDirectory: false)
    }

    init(fileURL: URL = ProfileStore.defaultFileURL) {
        self.fileURL = fileURL
        let loaded = Self.loadData(from: fileURL)
        let normalized = Self.normalize(loaded)
        profiles = normalized.profiles
        activeSlot = normalized.activeSlot
    }

    func profile(for slot: Int) -> PlayerProfile? {
        profiles.first { $0.slot == slot }
    }

    func nextAvailableSlot() -> Int? {
        let used = Set(profiles.map(\.slot))
        return Self.slotRange.first { !used.contains($0) }
    }

    func suggestedNewProfile() -> PlayerProfile {
        let slot = nextAvailableSlot() ?? 1
        let usedNames = Set(profiles.map(\.name))
        let usedAvatars = Set(profiles.map(\.avatarId))
        let usedColors = Set(profiles.map(\.colorToken))
        let avatar = ProfileAvatar.catalog.first { !usedAvatars.contains($0.id) } ?? .defaultAvatar
        let color = ProfileAccentColor.allCases.first { !usedColors.contains($0.rawValue) } ?? .cyan
        return PlayerProfile(
            slot: slot,
            name: ProfileNameCatalog.nextUnusedName(excluding: usedNames),
            avatarId: avatar.id,
            colorToken: color.rawValue
        )
    }

    @discardableResult
    func setActiveSlot(_ slot: Int) -> Bool {
        guard profiles.contains(where: { $0.slot == slot }) else { return false }
        activeSlot = slot
        save()
        return true
    }

    @discardableResult
    func addProfile(
        name: String,
        avatarId: String,
        colorToken: String,
        maxAge: Int? = nil,
        slot requestedSlot: Int? = nil
    ) -> PlayerProfile? {
        guard canAddProfile else { return nil }
        let targetSlot: Int?
        if let requestedSlot {
            let used = Set(profiles.map(\.slot))
            guard Self.accountSlotRange.contains(requestedSlot), !used.contains(requestedSlot) else {
                return nil
            }
            targetSlot = requestedSlot
        } else {
            targetSlot = nextAvailableSlot()
        }
        guard let slot = targetSlot else { return nil }
        let sanitized = PlayerProfile(
            id: UUID().uuidString,
            slot: slot,
            name: ProfileNameCatalog.contains(name) ? name : ProfileNameCatalog.defaultName,
            avatarId: ProfileAvatar.avatar(for: avatarId)?.id ?? ProfileAvatar.defaultAvatar.id,
            colorToken: ProfileAccentColor(rawValue: colorToken)?.rawValue ?? ProfileAccentColor.cyan.rawValue,
            maxAge: ProfileAgeLimit.from(maxAge: maxAge).maxAge
        )
        profiles.append(sanitized)
        profiles.sort { $0.slot < $1.slot }
        save()
        return sanitized
    }

    @discardableResult
    func updateProfile(
        slot: Int,
        newSlot: Int? = nil,
        name: String,
        avatarId: String,
        colorToken: String,
        maxAge: Int? = nil
    ) -> Bool {
        guard let index = profiles.firstIndex(where: { $0.slot == slot }) else { return false }
        let targetSlot = newSlot ?? slot
        guard Self.accountSlotRange.contains(targetSlot) else { return false }
        if targetSlot != slot, profiles.contains(where: { $0.slot == targetSlot }) {
            return false
        }
        profiles[index].slot = targetSlot
        profiles[index].name = ProfileNameCatalog.contains(name) ? name : profiles[index].name
        profiles[index].avatarId = ProfileAvatar.avatar(for: avatarId)?.id ?? profiles[index].avatarId
        profiles[index].colorToken = ProfileAccentColor(rawValue: colorToken)?.rawValue ?? profiles[index].colorToken
        profiles[index].maxAge = ProfileAgeLimit.from(maxAge: maxAge).maxAge
        if activeSlot == slot {
            activeSlot = targetSlot
        }
        profiles.sort { $0.slot < $1.slot }
        save()
        return true
    }

    @discardableResult
    func updateAppearance(slot: Int, appearance: ProfileAppearance) -> Bool {
        guard let index = profiles.firstIndex(where: { $0.slot == slot }) else { return false }
        profiles[index].appearance = appearance
        save()
        return true
    }

    @discardableResult
    func deleteProfile(slot: Int) -> Bool {
        guard profiles.count > 1,
              let index = profiles.firstIndex(where: { $0.slot == slot })
        else { return false }
        profiles.remove(at: index)
        if activeSlot == slot {
            activeSlot = profiles.first?.slot ?? 1
        }
        save()
        return true
    }

    func save() {
        let data = ProfileStoreData(activeSlot: activeSlot, profiles: profiles)
        do {
            let dir = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let encoded = try encoder.encode(data)
            try encoded.write(to: fileURL, options: .atomic)
        } catch {
            NSLog("nxLaunch: Failed to save profiles.json: \(error.localizedDescription)")
        }
    }

    private static func loadData(from url: URL) -> ProfileStoreData? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            let raw = try Data(contentsOf: url)
            return try JSONDecoder().decode(ProfileStoreData.self, from: raw)
        } catch {
            NSLog("nxLaunch: Failed to load profiles.json: \(error.localizedDescription)")
            return nil
        }
    }

    private static func normalize(_ data: ProfileStoreData?) -> ProfileStoreData {
        guard let data else {
            return ProfileStoreData(activeSlot: 1, profiles: [.defaultProfile(slot: 1)])
        }
        var seenSlots = Set<Int>()
        var validProfiles: [PlayerProfile] = []
        for profile in data.profiles.sorted(by: { $0.slot < $1.slot }) {
            guard validProfiles.count < maxProfiles,
                  accountSlotRange.contains(profile.slot),
                  !seenSlots.contains(profile.slot)
            else { continue }
            seenSlots.insert(profile.slot)
            let safeName = ProfileNameCatalog.contains(profile.name) ? profile.name : ProfileNameCatalog.defaultName
            let safeAvatar = ProfileAvatar.avatar(for: profile.avatarId)?.id ?? ProfileAvatar.defaultAvatar.id
            let safeColor = ProfileAccentColor(rawValue: profile.colorToken)?.rawValue ?? ProfileAccentColor.cyan.rawValue
            validProfiles.append(PlayerProfile(
                id: profile.id,
                slot: profile.slot,
                name: safeName,
                avatarId: safeAvatar,
                colorToken: safeColor,
                maxAge: ProfileAgeLimit.from(maxAge: profile.maxAge).maxAge,
                appearance: profile.appearance
            ))
        }
        if validProfiles.isEmpty {
            validProfiles = [.defaultProfile(slot: 1)]
        }
        let active = validProfiles.contains(where: { $0.slot == data.activeSlot })
            ? data.activeSlot
            : (validProfiles.first?.slot ?? 1)
        return ProfileStoreData(activeSlot: active, profiles: validProfiles)
    }
}
