import Foundation
@testable import nxLaunchCore
import Testing

@Suite("GameScanner")
struct GameScannerTests {
    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("nxLaunchTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @discardableResult
    private func createAppBundle(
        in dir: URL,
        folderName: String,
        plist: [String: Any],
        iconFileName: String? = nil
    ) throws -> URL {
        let appURL = dir.appendingPathComponent("\(folderName).app", isDirectory: true)
        let contentsURL = appURL.appendingPathComponent("Contents", isDirectory: true)
        let resourcesURL = contentsURL.appendingPathComponent("Resources", isDirectory: true)
        try FileManager.default.createDirectory(at: resourcesURL, withIntermediateDirectories: true)

        let plistData = try PropertyListSerialization.data(
            fromPropertyList: plist, format: .xml, options: 0
        )
        try plistData.write(to: contentsURL.appendingPathComponent("Info.plist"))

        if let iconFileName {
            try Data([0x00]).write(to: resourcesURL.appendingPathComponent(iconFileName))
        }
        return appURL
    }

    @Test("Filters by DMTitleID when onlyNxnative is enabled and sorts case-insensitively")
    func filtersAndSorts() throws {
        let root = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: root) }

        try createAppBundle(
            in: root,
            folderName: "Zelda",
            plist: [
                "CFBundleDisplayName": "zelda",
                "CFBundleIdentifier": "com.example.zelda",
                "DMTitleID": "01007EF00011E000",
                "CFBundleIconFile": "GameIcon",
            ],
            iconFileName: "GameIcon.icns"
        )
        try createAppBundle(
            in: root,
            folderName: "Celeste",
            plist: [
                "CFBundleName": "Celeste",
                "CFBundleIdentifier": "com.example.celeste",
                "DMTitleID": "01002B30028F6000",
            ],
            iconFileName: "AppIcon.icns"
        )
        try createAppBundle(
            in: root,
            folderName: "PlainApp",
            plist: [
                "CFBundleDisplayName": "Plain App",
                "CFBundleIdentifier": "com.example.plain",
            ]
        )

        let nxOnlyConfig = LauncherConfig(gamesDir: [root.path], onlyNxnative: true)
        let nxOnly = GameScanner.scan(config: nxOnlyConfig)
        #expect(nxOnly.map(\.title) == ["Celeste", "zelda"])
        #expect(nxOnly[0].iconURL?.lastPathComponent == "AppIcon.icns")
        #expect(nxOnly[1].iconURL?.lastPathComponent == "GameIcon.icns")

        let allAppsConfig = LauncherConfig(gamesDir: [root.path], onlyNxnative: false)
        let allApps = GameScanner.scan(config: allAppsConfig)
        #expect(allApps.map(\.title) == ["Celeste", "Plain App", "zelda"])
    }

    @Test("Skips underscore directories, respects maxDepth, and deduplicates symlinks")
    func directoryTraversalAndSymlinkDedup() throws {
        let root = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: root) }

        let sub1 = root.appendingPathComponent("Sub1", isDirectory: true)
        let sub2 = sub1.appendingPathComponent("Sub2", isDirectory: true)
        let tooDeep = sub2.appendingPathComponent("Sub3", isDirectory: true)
        let hiddenUnderscore = root.appendingPathComponent("_cache", isDirectory: true)
        try FileManager.default.createDirectory(at: tooDeep, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(
            at: hiddenUnderscore, withIntermediateDirectories: true
        )

        let gameURL = try createAppBundle(
            in: sub2,
            folderName: "Metroid",
            plist: [
                "CFBundleDisplayName": "Metroid",
                "DMTitleID": "010093801237C000",
            ]
        )
        try createAppBundle(
            in: tooDeep,
            folderName: "TooDeep",
            plist: [
                "CFBundleDisplayName": "TooDeep",
                "DMTitleID": "0100000000000001",
            ]
        )
        try createAppBundle(
            in: hiddenUnderscore,
            folderName: "Cached",
            plist: [
                "CFBundleDisplayName": "Cached",
                "DMTitleID": "0100000000000002",
            ]
        )

        // Symlink at root pointing to the same Metroid.app
        let symlinkURL = root.appendingPathComponent("MetroidLink.app")
        try FileManager.default.createSymbolicLink(at: symlinkURL, withDestinationURL: gameURL)

        let config = LauncherConfig(gamesDir: [root.path], onlyNxnative: true)
        let results = GameScanner.scan(config: config)
        #expect(results.count == 1)
        #expect(results.first?.title == "Metroid")
    }
}
