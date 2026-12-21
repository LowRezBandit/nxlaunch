import Foundation
@testable import nxLaunchCore
import Testing

@Suite("ProfileAvatar Catalog")
struct ProfileAvatarTests {
    @Test("Catalog contains 64 unique Fluent UI Emoji avatars across 4 categories of 16")
    func catalogHas64UniqueAvatars() {
        let catalog = ProfileAvatar.catalog
        #expect(catalog.count == 64)
        let uniqueIDs = Set(catalog.map(\.id))
        #expect(uniqueIDs.count == 64)

        #expect(ProfileAvatarCategory.allCases.count == 4)
        var categorizedIDs: [String] = []
        for category in ProfileAvatarCategory.allCases {
            let avatars = ProfileAvatar.avatars(in: category)
            #expect(avatars.count == 16)
            categorizedIDs.append(contentsOf: avatars.map(\.id))
        }
        #expect(Set(categorizedIDs) == uniqueIDs)
    }

    @Test("Bear belongs to the Animals category")
    func bearIsInAnimalsCategory() {
        let bear = ProfileAvatar.avatar(for: "bear")
        #expect(bear?.category == .animals)
    }

    @Test("Asset names use avatar_ prefix and imagesets exist on disk")
    func assetNamesUsePrefix() {
        let avatarsDir = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/Assets.xcassets/Avatars", isDirectory: true)
        for avatar in ProfileAvatar.catalog {
            #expect(avatar.assetName == "avatar_\(avatar.id)")
            #expect(!avatar.displayName.isEmpty)
            let pngURL = avatarsDir
                .appendingPathComponent("\(avatar.assetName).imageset", isDirectory: true)
                .appendingPathComponent("\(avatar.assetName).png", isDirectory: false)
            #expect(FileManager.default.fileExists(atPath: pngURL.path))
        }
    }

    @Test("Default avatar is present and lookup works")
    func defaultAvatarAndLookup() {
        #expect(ProfileAvatar.catalog.contains(ProfileAvatar.defaultAvatar))
        #expect(ProfileAvatar.avatar(for: ProfileAvatar.defaultAvatar.id) == ProfileAvatar.defaultAvatar)
        #expect(ProfileAvatar.avatar(for: "nonexistent_avatar") == nil)
    }
}
