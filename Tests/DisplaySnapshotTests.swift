import Foundation
@testable import nxLaunchCore
import Testing

@Suite("DisplaySnapshot")
struct DisplaySnapshotTests {
    private func makeSnapshot(hdr: Bool?) -> DisplaySnapshot {
        DisplaySnapshot(
            displayID: 4,
            vendorNumber: 0x4C2D,
            modelNumber: 0x7123,
            serialNumber: 42,
            modeID: 17,
            width: 1920,
            height: 1080,
            pixelWidth: 3840,
            pixelHeight: 2160,
            refreshRate: 59.940002,
            hdrEnabled: hdr
        )
    }

    private func temporaryURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("nxlaunch-tests-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("display-snapshot.json", isDirectory: false)
    }

    @Test("Saves, loads, and removes the snapshot file")
    func persistence() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        #expect(DisplaySnapshot.load(from: url) == nil)
        let snapshot = makeSnapshot(hdr: true)
        try snapshot.save(to: url)
        #expect(DisplaySnapshot.load(from: url) == snapshot)

        try DisplaySnapshot.remove(at: url)
        #expect(DisplaySnapshot.load(from: url) == nil)
        // Removing a missing file is not an error.
        try DisplaySnapshot.remove(at: url)
    }

    @Test("Round-trips an unknown HDR state as nil")
    func nilHDR() throws {
        let data = try JSONEncoder().encode(makeSnapshot(hdr: nil))
        let decoded = try JSONDecoder().decode(DisplaySnapshot.self, from: data)
        #expect(decoded.hdrEnabled == nil)
    }

    @Test("Converts to a normalized display mode option for restore matching")
    func optionConversion() {
        let option = makeSnapshot(hdr: false).option
        #expect(option.modeID == 17)
        #expect(option.refreshRate == 59.94)
        #expect(option.label == "1920×1080 (HiDPI) @ 59.94Hz")

        let live = DisplayModeDescriptor(
            modeID: 3,
            width: 1920,
            height: 1080,
            pixelWidth: 3840,
            pixelHeight: 2160,
            refreshRate: 59.94,
            isUsableForDesktopGUI: true
        )
        #expect(DisplayModeCatalog.descriptor(live, matches: option, requireModeID: false))
    }

    @Test("Ignores corrupt snapshot files")
    func corruptFile() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: url)
        #expect(DisplaySnapshot.load(from: url) == nil)
    }
}
