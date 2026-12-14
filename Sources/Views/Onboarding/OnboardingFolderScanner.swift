import Foundation

enum OnboardingFolderScanner {
    static func folderPresets(currentDir: String?) -> [String] {
        var list: [String] = []
        if LauncherConfig.nxCompileGamesDir() != nil {
            list.append(LauncherConfig.compileSentinel)
        }
        for dir in ["~/Applications/nxnative", "~/Applications", "/Applications"] {
            list.append(dir)
        }
        if let current = currentDir, !list.contains(current) {
            list.insert(current, at: 0)
        }
        return list
    }

    static func displayLabel(for rawDir: String) -> String {
        SettingsConfigController.displayLabel(for: rawDir)
    }

    static func scanCounts(presets: [String], onlyNxnative: Bool) async -> [String: Int] {
        await Task.detached(priority: .userInitiated) { () -> [String: Int] in
            var result: [String: Int] = [:]
            for preset in presets {
                if Task.isCancelled {
                    return result
                }
                let probeConfig = LauncherConfig(gamesDir: [preset], onlyNxnative: onlyNxnative)
                result[preset] = GameScanner.scan(config: probeConfig).count
            }
            return result
        }.value
    }
}
