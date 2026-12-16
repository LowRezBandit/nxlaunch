@testable import nxLaunchCore
import Testing

@Suite("GlobalReturnHotKey")
struct GlobalReturnHotKeyTests {
    @Test("Register and unregister lifecycle is idempotent")
    @MainActor
    func registerAndUnregisterLifecycle() {
        let hotKey = GlobalReturnHotKey()
        #expect(!hotKey.isRegistered)

        hotKey.register()
        #expect(hotKey.isRegistered)

        // Calling register again while already registered should remain registered cleanly.
        hotKey.register()
        #expect(hotKey.isRegistered)

        hotKey.unregister()
        #expect(!hotKey.isRegistered)

        // Calling unregister again when already unregistered should be a safe no-op.
        hotKey.unregister()
        #expect(!hotKey.isRegistered)
    }
}
