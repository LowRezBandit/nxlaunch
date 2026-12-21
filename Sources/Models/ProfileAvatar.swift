import Foundation

/// Categories for grouping player profile avatars in the tabbed picker.
enum ProfileAvatarCategory: String, CaseIterable, Identifiable, Sendable {
    case faces = "Faces"
    case animals = "Animals"
    case food = "Food"
    case gamingFantasy = "Gaming"

    var id: String {
        rawValue
    }

    var avatarIDs: [String] {
        switch self {
        case .faces:
            [
                "grinning_face", "beaming_face_with_smiling_eyes", "melting_face", "face_blowing_a_kiss",
                "nauseated_face", "cowboy_hat_face", "disguised_face", "partying_face",
                "smiling_face_with_horns", "skull", "pile_of_poo", "clown_face",
                "ghost", "alien", "robot", "alien_monster",
            ]
        case .animals:
            [
                "monkey_face", "dog_face", "wolf", "fox",
                "raccoon", "cat_face", "lion", "tiger_face",
                "pig_face", "mouse_face", "hamster", "rabbit_face",
                "bear", "koala", "panda", "frog",
            ]
        case .food:
            [
                "mushroom", "grapes", "watermelon", "banana",
                "red_apple", "peach", "cherries", "strawberry",
                "hamburger", "meat_on_bone", "hot_dog", "pizza",
                "shortcake", "lollipop", "ice_cream", "cupcake",
            ]
        case .gamingFantasy:
            [
                "video_game", "joystick", "magic_wand", "game_die",
                "flying_saucer", "sun_with_face", "new_moon_face", "comet",
                "fire", "snowflake", "high_voltage", "pirate_flag",
                "gem_stone", "crossed_swords", "shield", "bow_and_arrow",
            ]
        }
    }
}

/// Metadata for a bundled Fluent UI Emoji `3D` PNG player avatar.
struct ProfileAvatar: Identifiable, Equatable, Sendable {
    let id: String
    let displayName: String

    var assetName: String {
        "avatar_\(id)"
    }

    var category: ProfileAvatarCategory {
        ProfileAvatarCategory.allCases.first { $0.avatarIDs.contains(id) } ?? .animals
    }

    static let defaultAvatar = ProfileAvatar(id: "fox", displayName: "Fox")

    /// Curated 64 Fluent UI Emoji `3D` PNG avatars bundled in `Assets.xcassets/Avatars`.
    static let catalog: [ProfileAvatar] = [
        // Faces (16)
        ProfileAvatar(id: "grinning_face", displayName: "Grinning Face"),
        ProfileAvatar(id: "beaming_face_with_smiling_eyes", displayName: "Beaming Face"),
        ProfileAvatar(id: "melting_face", displayName: "Melting Face"),
        ProfileAvatar(id: "face_blowing_a_kiss", displayName: "Blowing a Kiss"),
        ProfileAvatar(id: "nauseated_face", displayName: "Nauseated Face"),
        ProfileAvatar(id: "cowboy_hat_face", displayName: "Cowboy"),
        ProfileAvatar(id: "disguised_face", displayName: "Disguised"),
        ProfileAvatar(id: "partying_face", displayName: "Partying"),
        ProfileAvatar(id: "smiling_face_with_horns", displayName: "Imp"),
        ProfileAvatar(id: "skull", displayName: "Skull"),
        ProfileAvatar(id: "pile_of_poo", displayName: "Poo"),
        ProfileAvatar(id: "clown_face", displayName: "Clown"),
        ProfileAvatar(id: "ghost", displayName: "Ghost"),
        ProfileAvatar(id: "alien", displayName: "Alien"),
        ProfileAvatar(id: "robot", displayName: "Robot"),
        ProfileAvatar(id: "alien_monster", displayName: "Alien Monster"),
        // Animals (16)
        ProfileAvatar(id: "monkey_face", displayName: "Monkey"),
        ProfileAvatar(id: "dog_face", displayName: "Dog"),
        ProfileAvatar(id: "wolf", displayName: "Wolf"),
        ProfileAvatar(id: "fox", displayName: "Fox"),
        ProfileAvatar(id: "raccoon", displayName: "Raccoon"),
        ProfileAvatar(id: "cat_face", displayName: "Cat"),
        ProfileAvatar(id: "lion", displayName: "Lion"),
        ProfileAvatar(id: "tiger_face", displayName: "Tiger"),
        ProfileAvatar(id: "pig_face", displayName: "Pig"),
        ProfileAvatar(id: "mouse_face", displayName: "Mouse"),
        ProfileAvatar(id: "hamster", displayName: "Hamster"),
        ProfileAvatar(id: "rabbit_face", displayName: "Rabbit"),
        ProfileAvatar(id: "bear", displayName: "Bear"),
        ProfileAvatar(id: "koala", displayName: "Koala"),
        ProfileAvatar(id: "panda", displayName: "Panda"),
        ProfileAvatar(id: "frog", displayName: "Frog"),
        // Food (16)
        ProfileAvatar(id: "mushroom", displayName: "Mushroom"),
        ProfileAvatar(id: "grapes", displayName: "Grapes"),
        ProfileAvatar(id: "watermelon", displayName: "Watermelon"),
        ProfileAvatar(id: "banana", displayName: "Banana"),
        ProfileAvatar(id: "red_apple", displayName: "Red Apple"),
        ProfileAvatar(id: "peach", displayName: "Peach"),
        ProfileAvatar(id: "cherries", displayName: "Cherries"),
        ProfileAvatar(id: "strawberry", displayName: "Strawberry"),
        ProfileAvatar(id: "hamburger", displayName: "Hamburger"),
        ProfileAvatar(id: "meat_on_bone", displayName: "Meat on Bone"),
        ProfileAvatar(id: "hot_dog", displayName: "Hot Dog"),
        ProfileAvatar(id: "pizza", displayName: "Pizza"),
        ProfileAvatar(id: "shortcake", displayName: "Shortcake"),
        ProfileAvatar(id: "lollipop", displayName: "Lollipop"),
        ProfileAvatar(id: "ice_cream", displayName: "Ice Cream"),
        ProfileAvatar(id: "cupcake", displayName: "Cupcake"),
        // Gaming (16)
        ProfileAvatar(id: "video_game", displayName: "Game Controller"),
        ProfileAvatar(id: "joystick", displayName: "Joystick"),
        ProfileAvatar(id: "magic_wand", displayName: "Magic Wand"),
        ProfileAvatar(id: "game_die", displayName: "Dice"),
        ProfileAvatar(id: "flying_saucer", displayName: "UFO"),
        ProfileAvatar(id: "sun_with_face", displayName: "Sun"),
        ProfileAvatar(id: "new_moon_face", displayName: "Moon"),
        ProfileAvatar(id: "comet", displayName: "Comet"),
        ProfileAvatar(id: "fire", displayName: "Fire"),
        ProfileAvatar(id: "snowflake", displayName: "Snowflake"),
        ProfileAvatar(id: "high_voltage", displayName: "Lightning"),
        ProfileAvatar(id: "pirate_flag", displayName: "Pirate Flag"),
        ProfileAvatar(id: "gem_stone", displayName: "Gem"),
        ProfileAvatar(id: "crossed_swords", displayName: "Swords"),
        ProfileAvatar(id: "shield", displayName: "Shield"),
        ProfileAvatar(id: "bow_and_arrow", displayName: "Bow & Arrow"),
    ]

    static func avatar(for id: String) -> ProfileAvatar? {
        catalog.first { $0.id == id }
    }

    static func avatars(in category: ProfileAvatarCategory) -> [ProfileAvatar] {
        category.avatarIDs.compactMap { avatar(for: $0) }
    }
}
