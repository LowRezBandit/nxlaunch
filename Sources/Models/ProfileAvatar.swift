import Foundation

/// Metadata for a bundled Fluent UI Emoji `3D` PNG player avatar.
struct ProfileAvatar: Identifiable, Equatable, Sendable {
    let id: String
    let displayName: String

    var assetName: String {
        "avatar_\(id)"
    }

    static let defaultAvatar = ProfileAvatar(id: "fox", displayName: "Fox")

    /// Curated 24 Fluent UI Emoji `3D` PNG avatars bundled in `Assets.xcassets/Avatars`.
    static let catalog: [ProfileAvatar] = [
        // Gaming & Sci-Fi
        ProfileAvatar(id: "video_game", displayName: "Game Controller"),
        ProfileAvatar(id: "alien_monster", displayName: "Alien Monster"),
        ProfileAvatar(id: "robot", displayName: "Robot"),
        ProfileAvatar(id: "rocket", displayName: "Rocket"),
        ProfileAvatar(id: "joystick", displayName: "Joystick"),
        ProfileAvatar(id: "alien", displayName: "Alien"),
        // Characters & Energy
        ProfileAvatar(id: "ghost", displayName: "Ghost"),
        ProfileAvatar(id: "dragon_face", displayName: "Dragon"),
        ProfileAvatar(id: "unicorn", displayName: "Unicorn"),
        ProfileAvatar(id: "crown", displayName: "Crown"),
        ProfileAvatar(id: "fire", displayName: "Fire"),
        ProfileAvatar(id: "high_voltage", displayName: "Lightning"),
        // Animals
        ProfileAvatar(id: "fox", displayName: "Fox"),
        ProfileAvatar(id: "wolf", displayName: "Wolf"),
        ProfileAvatar(id: "cat_face", displayName: "Cat"),
        ProfileAvatar(id: "dog_face", displayName: "Dog"),
        ProfileAvatar(id: "panda", displayName: "Panda"),
        ProfileAvatar(id: "tiger_face", displayName: "Tiger"),
        // More Animals & Icon
        ProfileAvatar(id: "frog", displayName: "Frog"),
        ProfileAvatar(id: "penguin", displayName: "Penguin"),
        ProfileAvatar(id: "owl", displayName: "Owl"),
        ProfileAvatar(id: "bear", displayName: "Bear"),
        ProfileAvatar(id: "t_rex", displayName: "T-Rex"),
        ProfileAvatar(id: "star", displayName: "Star"),
    ]

    static func avatar(for id: String) -> ProfileAvatar? {
        catalog.first { $0.id == id }
    }
}
