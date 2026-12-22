import Foundation
@testable import nxLaunchCore
import Testing

@Suite("ProfileStore & Prebaked Names")
struct ProfileTests {
    private func makeTempStoreURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("nxLaunch-profile-tests-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("profiles.json", isDirectory: false)
    }

    @Test("Name catalog contains 48 unique names across 4 categories")
    func nameCatalogShape() {
        #expect(ProfileNameCategory.allCases.count == 4)
        for category in ProfileNameCategory.allCases {
            #expect(category.names.count == 12)
        }
        #expect(ProfileNameCatalog.allNames.count == 48)
        #expect(Set(ProfileNameCatalog.allNames).count == 48)
        #expect(ProfileNameCatalog.contains(ProfileNameCatalog.defaultName))
        #expect(!ProfileNameCatalog.contains("Custom Name"))
    }

    @Test("Fresh store defaults to slot 1 active profile")
    func freshStoreDefaults() {
        let url = makeTempStoreURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let store = ProfileStore(fileURL: url)
        #expect(store.profiles.count == 1)
        #expect(store.activeSlot == 1)
        #expect(store.activeProfile.slot == 1)
        #expect(store.activeProfile.name == ProfileNameCatalog.defaultName)
        #expect(store.canAddProfile)
    }

    @Test("Supports CRUD, enforces 4-profile cap, and persists to disk")
    func crudAndCapAndPersistence() {
        let url = makeTempStoreURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let store = ProfileStore(fileURL: url)
        let p2 = store.addProfile(name: "Dumpling", avatarId: "robot", colorToken: "emerald")
        let p3 = store.addProfile(name: "Otter", avatarId: "penguin", colorToken: "amber")
        let p4 = store.addProfile(name: "Gizmo", avatarId: "rocket", colorToken: "violet")
        let p5 = store.addProfile(name: "Waffles", avatarId: "star", colorToken: "coral")

        #expect(p2?.slot == 2)
        #expect(p3?.slot == 3)
        #expect(p4?.slot == 4)
        #expect(p5 == nil)
        #expect(!store.canAddProfile)

        #expect(store.setActiveSlot(3))
        #expect(store.updateProfile(slot: 3, name: "Goose", avatarId: "ghost", colorToken: "rose"))

        let reloaded = ProfileStore(fileURL: url)
        #expect(reloaded.profiles.count == 4)
        #expect(reloaded.activeSlot == 3)
        #expect(reloaded.activeProfile.name == "Goose")
        #expect(reloaded.activeProfile.avatarId == "ghost")
        #expect(reloaded.activeProfile.colorToken == "rose")
    }

    @Test("Delete prevents removing last profile and falls back activeSlot")
    func deleteBehavior() {
        let url = makeTempStoreURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let store = ProfileStore(fileURL: url)
        #expect(!store.deleteProfile(slot: 1))

        _ = store.addProfile(name: "Pickles", avatarId: "frog", colorToken: "emerald")
        #expect(store.setActiveSlot(2))
        #expect(store.deleteProfile(slot: 2))
        #expect(store.profiles.count == 1)
        #expect(store.activeSlot == 1)
    }

    @Test("Invalid persisted slots and values are normalized safely")
    func normalization() throws {
        let url = makeTempStoreURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let raw = """
        {
          "activeSlot": 9,
          "profiles": [
            { "slot": 9, "name": "Ignored", "avatarId": "fox", "colorToken": "cyan" },
            { "slot": 2, "name": "NotInList", "avatarId": "bad_avatar", "colorToken": "bad_color" },
            { "slot": 8, "name": "Waffles", "avatarId": "fox", "colorToken": "emerald" }
          ]
        }
        """
        try Data(raw.utf8).write(to: url)

        let store = ProfileStore(fileURL: url)
        #expect(store.profiles.count == 2)
        #expect(store.activeSlot == 2)
        #expect(store.activeProfile.id == "slot-2")
        #expect(store.activeProfile.name == ProfileNameCatalog.defaultName)
        #expect(store.activeProfile.avatarId == ProfileAvatar.defaultAvatar.id)
        #expect(store.activeProfile.colorToken == ProfileAccentColor.cyan.rawValue)
        #expect(store.activeProfile.maxAge == nil)
        #expect(store.profile(for: 8)?.name == "Waffles")
    }

    @Test("Assigning and reassigning nxnative slots 1...8 preserves profile id and blocks collisions")
    func explicitSlotAssignmentAndReassignment() {
        let url = makeTempStoreURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let store = ProfileStore(fileURL: url)
        let p2 = store.addProfile(name: "Dumpling", avatarId: "robot", colorToken: "emerald", slot: 6)
        #expect(p2?.slot == 6)
        guard let originalID = p2?.id else {
            Issue.record("Expected created profile id")
            return
        }

        // Cannot create another profile on an already-linked slot
        #expect(store.addProfile(name: "Otter", avatarId: "fox", colorToken: "amber", slot: 6) == nil)
        // Cannot reassign onto another profile's slot
        #expect(!store.updateProfile(slot: 6, newSlot: 1, name: "Dumpling", avatarId: "robot", colorToken: "emerald"))

        // Reassigning updates activeSlot and preserves stable id/statsKey
        #expect(store.setActiveSlot(6))
        #expect(store.updateProfile(slot: 6, newSlot: 8, name: "Dumpling", avatarId: "robot", colorToken: "emerald"))
        #expect(store.activeSlot == 8)
        #expect(store.activeProfile.id == originalID)
        #expect(store.activeProfile.statsKey == originalID)

        let reloaded = ProfileStore(fileURL: url)
        #expect(reloaded.activeSlot == 8)
        #expect(reloaded.activeProfile.id == originalID)
    }

    @Test("Persists profile age limit and normalizes legacy profiles without maxAge")
    func ageLimitPersistence() {
        let url = makeTempStoreURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let store = ProfileStore(fileURL: url)
        let kid = store.addProfile(name: "Big Kid", avatarId: "fox", colorToken: "emerald", maxAge: 10)
        #expect(kid?.maxAge == 10)
        #expect(kid?.ageLimit == .everyone10Plus)

        let reloaded = ProfileStore(fileURL: url)
        #expect(reloaded.profile(for: 2)?.maxAge == 10)
        #expect(reloaded.updateProfile(slot: 2, name: "Big Kid", avatarId: "fox", colorToken: "emerald", maxAge: nil))
        #expect(reloaded.profile(for: 2)?.ageLimit == .off)
    }

    @Test("Persists visual appearance overrides per profile and keeps global settings separate")
    func profileAppearancePersistence() {
        let url = makeTempStoreURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        let store = ProfileStore(fileURL: url)
        #expect(store.activeProfile.appearance == nil)
        #expect(store.addProfile(name: "Otter", avatarId: "otter", colorToken: "emerald") != nil)

        let slot2Appearance = ProfileAppearance(
            backgroundStyle: .purple,
            heroBackdropEnabled: false,
            screensaverStyle: .waves
        )
        #expect(store.updateAppearance(slot: 2, appearance: slot2Appearance))

        let reloaded = ProfileStore(fileURL: url)
        #expect(reloaded.profile(for: 1)?.appearance == nil)
        #expect(reloaded.profile(for: 2)?.appearance == slot2Appearance)

        let global = LauncherConfig.defaultConfig
        let resolved = global.applying(reloaded.profile(for: 2)?.appearance)
        #expect(resolved.backgroundStyle == .purple)
        #expect(resolved.heroBackdropEnabled == false)
        #expect(resolved.screensaverStyle == .waves)
        #expect(resolved.fullscreen == global.fullscreen)
        #expect(resolved.onlineMetadataEnabled == global.onlineMetadataEnabled)
        #expect(resolved.gamesDir == global.gamesDir)
    }
}
