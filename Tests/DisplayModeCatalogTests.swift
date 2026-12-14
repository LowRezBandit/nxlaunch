@testable import nxLaunchCore
import Testing

@Suite("DisplayModeCatalog")
struct DisplayModeCatalogTests {
    private func mode(
        _ id: Int32,
        _ width: Int,
        _ height: Int,
        pixels: (Int, Int)? = nil,
        hz: Double = 60,
        usable: Bool = true,
        native: Bool = false,
        isDefault: Bool = false
    ) -> DisplayModeDescriptor {
        DisplayModeDescriptor(
            modeID: id,
            width: width,
            height: height,
            pixelWidth: pixels?.0 ?? width,
            pixelHeight: pixels?.1 ?? height,
            refreshRate: hz,
            isUsableForDesktopGUI: usable,
            isNative: native,
            isDefault: isDefault
        )
    }

    @Test("Labels HiDPI resolutions and formats refresh rates")
    func labels() {
        let hidpi = DisplayResolution(width: 1920, height: 1080, pixelWidth: 3840, pixelHeight: 2160)
        let native = DisplayResolution(width: 3840, height: 2160, pixelWidth: 3840, pixelHeight: 2160)
        #expect(hidpi.label == "1920×1080 (HiDPI)")
        #expect(native.label == "3840×2160")

        let option = DisplayModeOption(modeID: 1, resolution: hidpi, refreshRate: 60, isNative: false)
        #expect(option.label == "1920×1080 (HiDPI) @ 60Hz")
        #expect(DisplayModeCatalog.refreshLabel(for: 59.940002) == "59.94Hz")
        #expect(DisplayModeCatalog.refreshLabel(for: 23.976) == "23.98Hz")
        #expect(DisplayModeCatalog.refreshLabel(for: 119.999) == "120Hz")
        #expect(DisplayModeCatalog.refreshLabel(for: 0) == "60Hz")
    }

    @Test("Filters unusable modes and treats a 0 Hz refresh rate as 60 Hz")
    func filtering() {
        let options = DisplayModeCatalog.options(from: [
            mode(1, 1920, 1080, usable: false),
            mode(2, 1512, 982, pixels: (3024, 1964), hz: 0),
            mode(3, 0, 0),
        ])
        #expect(options.count == 1)
        #expect(options.first?.modeID == 2)
        #expect(options.first?.refreshRate == 60)
    }

    @Test("Keeps 59.94 Hz and 60 Hz distinct but collapses float noise")
    func fractionalRefresh() {
        let options = DisplayModeCatalog.options(from: [
            mode(1, 1920, 1080, hz: 60),
            mode(2, 1920, 1080, hz: 59.94),
            mode(3, 1920, 1080, hz: 59.940002),
        ])
        #expect(options.map(\.refreshRate) == [60, 59.94])
    }

    @Test("Keeps HiDPI and non-HiDPI variants of the same point size apart")
    func hidpiDistinct() {
        let options = DisplayModeCatalog.options(from: [
            mode(1, 1920, 1080),
            mode(2, 1920, 1080, pixels: (3840, 2160)),
        ])
        #expect(options.count == 2)
        // Same point size: higher backing resolution first.
        #expect(options.first?.resolution.isHiDPI == true)
    }

    @Test("Deduplicates by geometry and refresh, preferring native then default modes")
    func dedupPreference() {
        let options = DisplayModeCatalog.options(from: [
            mode(10, 3840, 2160, hz: 60),
            mode(11, 3840, 2160, hz: 60, isDefault: true),
            mode(12, 3840, 2160, hz: 60, native: true),
            mode(13, 3840, 2160, hz: 60),
        ])
        #expect(options.count == 1)
        #expect(options.first?.modeID == 12)
        #expect(options.first?.isNative == true)
    }

    @Test("Sorts by resolution descending, then refresh rate descending")
    func sorting() {
        let options = DisplayModeCatalog.options(from: [
            mode(1, 1920, 1080, hz: 60),
            mode(2, 3840, 2160, hz: 30),
            mode(3, 1920, 1080, hz: 120),
            mode(4, 3840, 2160, hz: 60),
            mode(5, 1280, 720, hz: 60),
        ])
        #expect(options.map(\.label) == [
            "3840×2160 @ 60Hz",
            "3840×2160 @ 30Hz",
            "1920×1080 @ 120Hz",
            "1920×1080 @ 60Hz",
            "1280×720 @ 60Hz",
        ])
        #expect(DisplayModeCatalog.resolutions(in: options).map(\.label) == ["3840×2160", "1920×1080", "1280×720"])
    }

    @Test("Refresh options and closest-rate matching for a resolution")
    func refreshMatching() throws {
        let options = DisplayModeCatalog.options(from: [
            mode(1, 1920, 1080, hz: 120),
            mode(2, 1920, 1080, hz: 60),
            mode(3, 1920, 1080, hz: 59.94),
            mode(4, 3840, 2160, hz: 30),
        ])
        let fhd = DisplayResolution(width: 1920, height: 1080, pixelWidth: 1920, pixelHeight: 1080)
        let uhd = DisplayResolution(width: 3840, height: 2160, pixelWidth: 3840, pixelHeight: 2160)

        #expect(DisplayModeCatalog.refreshOptions(for: fhd, in: options).map(\.refreshRate) == [120, 60, 59.94])
        let closestTo100 = try #require(DisplayModeCatalog.closestOption(for: fhd, preferredRefreshRate: 100, in: options))
        #expect(closestTo100.refreshRate == 120)
        let closestTo60 = try #require(DisplayModeCatalog.closestOption(for: fhd, preferredRefreshRate: 60, in: options))
        #expect(closestTo60.refreshRate == 60)
        let uhdOnly = try #require(DisplayModeCatalog.closestOption(for: uhd, preferredRefreshRate: 120, in: options))
        #expect(uhdOnly.refreshRate == 30)
    }

    @Test("Matches a live mode descriptor to its option with or without mode ID")
    func descriptorMatching() throws {
        let options = DisplayModeCatalog.options(from: [mode(7, 2560, 1440, pixels: (5120, 2880), hz: 59.94)])
        let option = try #require(options.first)
        let live = mode(99, 2560, 1440, pixels: (5120, 2880), hz: 59.940002)

        #expect(DisplayModeCatalog.option(matching: live, in: options) == option)
        #expect(DisplayModeCatalog.descriptor(live, matches: option, requireModeID: false))
        #expect(!DisplayModeCatalog.descriptor(live, matches: option, requireModeID: true))
    }

    @Test("Filters console resolutions to standard TV tiers while keeping HiDPI variants")
    func consoleResolutions() {
        let options = DisplayModeCatalog.options(from: [
            mode(1, 3840, 2160),
            mode(2, 3008, 1692, pixels: (6016, 3384)),
            mode(3, 2560, 1440),
            mode(4, 2048, 1152),
            mode(5, 1920, 1080, pixels: (3840, 2160)),
            mode(6, 1920, 1080),
            mode(7, 1600, 900),
            mode(8, 1280, 720),
            mode(9, 1024, 576),
        ])

        let resolutions = DisplayModeCatalog.consoleResolutions(in: options)
        #expect(resolutions.map(\.consoleLabel) == [
            "4K",
            "1440p",
            "1080p (HiDPI)",
            "1080p",
        ])
    }

    @Test("Falls back to all resolutions and raw labels for non-TV displays")
    func consoleResolutionsFallback() {
        let options = DisplayModeCatalog.options(from: [
            mode(1, 1512, 982, pixels: (3024, 1964)),
            mode(2, 1352, 878, pixels: (2704, 1756)),
        ])

        let resolutions = DisplayModeCatalog.consoleResolutions(in: options)
        #expect(resolutions.map(\.consoleLabel) == [
            "1512×982 (HiDPI)",
            "1352×878 (HiDPI)",
        ])
    }
}
