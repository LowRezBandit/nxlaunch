import Foundation
@testable import nxLaunchCore
import Testing

@Suite("GameSettings")
struct GameSettingsTests {
    private static let sampleJSON = """
    {
      "settings": [
        {
          "env": "DM_OPMODE",
          "kind": "choice",
          "label": "Console mode",
          "note": "",
          "default": "1",
          "section": "Game",
          "level": "basic",
          "options": [["1", "Docked"], ["0", "Handheld"]]
        },
        {
          "env": "DM_RENDER_SCALE",
          "kind": "range",
          "label": "Render scale",
          "note": "Adjusts 3D render resolution.",
          "default": "1.0",
          "section": "Game",
          "level": "basic",
          "min": 0.5,
          "max": 1.0,
          "step": 0.05,
          "base": { "docked": [1920, 1080], "handheld": [1280, 720] }
        },
        {
          "env": "DM_RUMBLE",
          "kind": "toggle",
          "label": "Game rumble",
          "note": "",
          "default": "1",
          "section": "Controls",
          "level": "basic"
        },
        {
          "env": "DM_RUMBLE_GAIN",
          "kind": "range",
          "label": "Rumble strength",
          "note": "Scales controller vibration.",
          "default": "1.0",
          "section": "Controls",
          "needs": "DM_RUMBLE=1",
          "min": 0.0,
          "max": 3.0,
          "step": 0.1
        }
      ]
    }
    """

    @Test("Decodes launcher.json settings and evaluates range labels")
    func decodesAndFormatsRange() throws {
        let data = try #require(Self.sampleJSON.data(using: .utf8))
        let file = try JSONDecoder().decode(GameSettingsFile.self, from: data)
        #expect(file.settings.count == 4)

        let scale = try #require(file.settings.first { $0.env == "DM_RENDER_SCALE" })
        #expect(scale.isBasic)
        #expect(scale.isDefault("1.00"))
        #expect(scale.displayLabel(for: "1.0", handheld: false) == "1920 × 1080 (100%)")
        #expect(scale.displayLabel(for: "0.5", handheld: true) == "640 × 360 (50%)")
    }

    @Test("Evaluates needs visibility and UserDefaults persistence")
    func visibilityAndPersistence() throws {
        let suiteName = "com.nxlaunch.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let data = try #require(Self.sampleJSON.data(using: .utf8))
        let file = try JSONDecoder().decode(GameSettingsFile.self, from: data)
        let game = GameEntry(
            title: "Test Game",
            titleID: "0100000000000001",
            bundleID: suiteName,
            appURL: URL(fileURLWithPath: "/tmp/Test.app"),
            iconURL: nil
        )
        let loaded = LoadedGameOptions(
            game: game,
            version: "1.0.0",
            settings: file.settings,
            hasManifest: true,
            envData: .empty
        )
        let store = GameOptionsStore(loaded: loaded, defaults: defaults)

        let rumble = try #require(file.settings.first { $0.env == "DM_RUMBLE" })
        let rumbleGain = try #require(file.settings.first { $0.env == "DM_RUMBLE_GAIN" })
        #expect(store.isVisible(rumbleGain))

        store.setValue("0", for: rumble)
        #expect(!store.isVisible(rumbleGain))
        #expect(defaults.string(forKey: "launcher.DM_RUMBLE") == "0")
        #expect(store.modifiedCount() == 1)

        // Setting back to default removes the UserDefaults key
        store.setValue("1", for: rumble)
        #expect(store.isVisible(rumbleGain))
        #expect(defaults.object(forKey: "launcher.DM_RUMBLE") == nil)
        #expect(store.modifiedCount() == 0)
    }

    @Test("Parses env.txt and locks overridden settings")
    func envFilePrecedence() throws {
        let fm = FileManager.default
        let tmpRoot = fm.temporaryDirectory.appendingPathComponent("nxlaunch-env-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: tmpRoot) }

        let titleID = "0100000000000002"
        let appURL = tmpRoot.appendingPathComponent("Game.app", isDirectory: true)
        let bundleEnvDir = appURL.appendingPathComponent("Contents/Resources/dm", isDirectory: true)
        let playerEnvDir = tmpRoot.appendingPathComponent("AppSupport/nxnative/\(titleID)", isDirectory: true)
        try fm.createDirectory(at: bundleEnvDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: playerEnvDir, withIntermediateDirectories: true)

        try "# bundle comment\nDM_OPMODE=1\nDM_LOG=1\n".write(
            to: bundleEnvDir.appendingPathComponent("env.txt"),
            atomically: true,
            encoding: .utf8
        )
        try "DM_OPMODE=0\n".write(
            to: playerEnvDir.appendingPathComponent("env.txt"),
            atomically: true,
            encoding: .utf8
        )

        let envData = EnvFileData.load(
            appURL: appURL,
            titleID: titleID,
            appSupportBaseURL: tmpRoot.appendingPathComponent("AppSupport", isDirectory: true)
        )
        #expect(envData.values["DM_OPMODE"] == "0")
        #expect(envData.values["DM_LOG"] == "1")
        #expect(envData.entries.count == 2)

        let data = try #require(Self.sampleJSON.data(using: .utf8))
        let file = try JSONDecoder().decode(GameSettingsFile.self, from: data)
        let game = GameEntry(title: "Env Game", titleID: titleID, bundleID: "", appURL: appURL, iconURL: nil)
        let store = GameOptionsStore(
            loaded: LoadedGameOptions(game: game, version: nil, settings: file.settings, hasManifest: true, envData: envData)
        )
        let opmode = try #require(file.settings.first { $0.env == "DM_OPMODE" })
        #expect(store.isLockedByEnv(opmode))
        #expect(store.value(for: opmode) == "0")
        #expect(!store.step(opmode, direction: 1))
    }

    @Test("Resolves CFPreferences domain with org.nxnative.<lowercaseTitleID> fallback")
    func preferencesDomainFallback() throws {
        let appURL = URL(fileURLWithPath: "/tmp/Fallback.app")
        let explicit = GameEntry(
            title: "Explicit",
            titleID: "0100ABCDEF012345",
            bundleID: "com.example.game",
            appURL: appURL,
            iconURL: nil
        )
        #expect(GameOptionsLoader.preferencesDomain(for: explicit) == "com.example.game")

        let fallback = GameEntry(
            title: "Fallback",
            titleID: "0100ABCDEF012345",
            bundleID: "",
            appURL: appURL,
            iconURL: nil
        )
        #expect(GameOptionsLoader.preferencesDomain(for: fallback) == "org.nxnative.0100abcdef012345")

        let empty = GameEntry(title: "Empty", titleID: "", bundleID: "", appURL: appURL, iconURL: nil)
        #expect(GameOptionsLoader.preferencesDomain(for: empty) == nil)

        let fallbackDomain = try #require(GameOptionsLoader.preferencesDomain(for: fallback))
        let defaults = try #require(UserDefaults(suiteName: fallbackDomain))
        defer { defaults.removePersistentDomain(forName: fallbackDomain) }
        defaults.set("1", forKey: "launcher.DM_FULLSCREEN")

        let override = GameOptionsLoader.effectiveFullscreenOverride(
            for: fallback,
            appSupportBaseURL: URL(fileURLWithPath: "/tmp/nonexistent-support-\(UUID().uuidString)")
        )
        #expect(override == "1")
    }

    @Test("Syncs account.user for slots 2...8 and removes it for slot 1")
    func syncAccountUserSlot() throws {
        let suiteName = "com.nxlaunch.tests.account.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let game = GameEntry(
            title: "Save Test Game",
            titleID: "0100000000000099",
            bundleID: suiteName,
            appURL: URL(fileURLWithPath: "/tmp/SaveTest.app"),
            iconURL: nil
        )

        GameOptionsLoader.syncAccountUser(slot: 2, for: game, defaults: defaults)
        #expect(defaults.string(forKey: GameOptionsLoader.accountUserKey) == "2")

        GameOptionsLoader.syncAccountUser(slot: 4, for: game, defaults: defaults)
        #expect(defaults.string(forKey: GameOptionsLoader.accountUserKey) == "4")

        GameOptionsLoader.syncAccountUser(slot: 1, for: game, defaults: defaults)
        #expect(defaults.object(forKey: GameOptionsLoader.accountUserKey) == nil)
    }

    @Test("Writes nxnative-users-2 save.users, merges existing slots, and fails closed on corrupt files")
    func syncAccountUsersRegistryBehavior() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("nxlaunch-users-test-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: base) }

        let titleID = "0100000000000088"
        let gameDir = base.appendingPathComponent("nxnative/\(titleID)", isDirectory: true)
        try fm.createDirectory(at: gameDir, withIntermediateDirectories: true)

        let game = GameEntry(
            title: "Registry Test",
            titleID: titleID,
            bundleID: "org.nxnative.0100000000000088",
            appURL: base.appendingPathComponent("Test.app"),
            iconURL: nil
        )
        let usersURL = gameDir.appendingPathComponent("save.users")

        let profiles = [
            PlayerProfile(slot: 1, name: "Papa", avatarId: "bear", colorToken: "cyan"),
            PlayerProfile(slot: 2, name: "Big Kid", avatarId: "fox", colorToken: "emerald"),
        ]

        // Fresh write creates nxnative-users-2 with mask 0x3 and nicknames
        GameOptionsLoader.syncAccountUsersRegistry(profiles: profiles, for: game, appSupportBaseURL: base)
        let initial = try String(contentsOf: usersURL, encoding: .utf8)
        #expect(initial == "nxnative-users-2 3\nname 1 Papa\nname 2 Big Kid\n")

        // Existing slot 5 (bit 4 = 0x10) is preserved when merging
        try "nxnative-users-2 11\nname 5 Friend\n".write(to: usersURL, atomically: true, encoding: .utf8)
        GameOptionsLoader.syncAccountUsersRegistry(profiles: profiles, for: game, appSupportBaseURL: base)
        let merged = try String(contentsOf: usersURL, encoding: .utf8)
        #expect(merged == "nxnative-users-2 13\nname 1 Papa\nname 2 Big Kid\nname 5 Friend\n")

        // Corrupt file is left untouched (fail closed)
        try "corrupt-garbage".write(to: usersURL, atomically: true, encoding: .utf8)
        GameOptionsLoader.syncAccountUsersRegistry(profiles: profiles, for: game, appSupportBaseURL: base)
        let untouched = try String(contentsOf: usersURL, encoding: .utf8)
        #expect(untouched == "corrupt-garbage")
    }

    @Test("saveUsersFileURL respects DM_SAVE override in env.txt")
    func saveUsersFileURLRespectsDMSave() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("nxlaunch-dmsave-test-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: base) }

        let titleID = "0100000000000077"
        let gameDir = base.appendingPathComponent("nxnative/\(titleID)", isDirectory: true)
        try fm.createDirectory(at: gameDir, withIntermediateDirectories: true)
        try "DM_SAVE=/tmp/custom-save/\n".write(
            to: gameDir.appendingPathComponent("env.txt"),
            atomically: true,
            encoding: .utf8
        )

        let game = GameEntry(
            title: "Custom Save Path",
            titleID: titleID,
            bundleID: "org.nxnative.0100000000000077",
            appURL: base.appendingPathComponent("Custom.app"),
            iconURL: nil
        )
        let url = try #require(GameOptionsLoader.saveUsersFileURL(for: game, appSupportBaseURL: base))
        #expect(url.path == "/tmp/custom-save.users")
    }
}
