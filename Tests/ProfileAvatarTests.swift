@testable import nxLaunchCore
import Testing

@Suite("ProfileAvatar Catalog")
struct ProfileAvatarTests {
    @Test("Catalog contains 24 unique Fluent UI Emoji avatars")
    func catalogHas24UniqueAvatars() {
        let catalog = ProfileAvatar.catalog
        #expect(catalog.count == 24)
        let uniqueIDs = Set(catalog.map(\.id))
        #expect(uniqueIDs.count == 24)
    }

    @Test("Asset names use avatar_ prefix")
    func assetNamesUsePrefix() {
        for avatar in ProfileAvatar.catalog {
            #expect(avatar.assetName == "avatar_\(avatar.id)")
            #expect(!avatar.displayName.isEmpty)
        }
    }

    @Test("Default avatar is present and lookup works")
    func defaultAvatarAndLookup() {
        #expect(ProfileAvatar.catalog.contains(ProfileAvatar.defaultAvatar))
        #expect(ProfileAvatar.avatar(for: ProfileAvatar.defaultAvatar.id) == ProfileAvatar.defaultAvatar)
        #expect(ProfileAvatar.avatar(for: "nonexistent_avatar") == nil)
    }
}
