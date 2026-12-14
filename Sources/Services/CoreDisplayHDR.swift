import CoreGraphics
import Darwin
import os

/// Runtime binding to the private CoreDisplay HDR entry points.
///
/// Symbols are resolved with `dlopen`/`dlsym` so a future macOS release that renames or removes
/// them simply reports `isAvailable == false` and the HDR toggle disables itself instead of crashing.
final class CoreDisplayHDR {
    private typealias SupportsFn = @convention(c) (CGDirectDisplayID) -> Bool
    private typealias IsEnabledFn = @convention(c) (CGDirectDisplayID) -> Bool
    private typealias SetEnabledFn = @convention(c) (CGDirectDisplayID, Bool) -> Void

    static let shared = CoreDisplayHDR()

    private static let frameworkPath = "/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay"
    private static let logger = Logger(subsystem: "com.nxnative.launch", category: "CoreDisplayHDR")

    private let supportsFn: SupportsFn?
    private let isEnabledFn: IsEnabledFn?
    private let setEnabledFn: SetEnabledFn?

    private init() {
        // The handle is intentionally never closed: the bound function pointers must stay valid
        // for the lifetime of the process.
        guard let handle = dlopen(Self.frameworkPath, RTLD_LAZY) else {
            let reason = dlerror().map { String(cString: $0) } ?? "unknown error"
            Self.logger.error("CoreDisplay unavailable; HDR toggle disabled: \(reason, privacy: .public)")
            supportsFn = nil
            isEnabledFn = nil
            setEnabledFn = nil
            return
        }
        supportsFn = Self.bind(handle, "CoreDisplay_Display_SupportsHDRMode", as: SupportsFn.self)
        isEnabledFn = Self.bind(handle, "CoreDisplay_Display_IsHDRModeEnabled", as: IsEnabledFn.self)
        setEnabledFn = Self.bind(handle, "CoreDisplay_Display_SetHDRModeEnabled", as: SetEnabledFn.self)
    }

    private static func bind<T>(_ handle: UnsafeMutableRawPointer, _ name: String, as _: T.Type) -> T? {
        guard let symbol = dlsym(handle, name) else {
            logger.error("Missing CoreDisplay symbol \(name, privacy: .public); HDR toggle disabled")
            return nil
        }
        return unsafeBitCast(symbol, to: T.self)
    }

    /// `true` only when every required symbol resolved.
    var isAvailable: Bool {
        supportsFn != nil && isEnabledFn != nil && setEnabledFn != nil
    }

    func supportsHDR(_ displayID: CGDirectDisplayID) -> Bool {
        guard isAvailable, let supportsFn else { return false }
        return supportsFn(displayID)
    }

    func isHDREnabled(_ displayID: CGDirectDisplayID) -> Bool? {
        guard isAvailable, let isEnabledFn else { return nil }
        return isEnabledFn(displayID)
    }

    /// Returns `false` when the binding is unavailable.
    @discardableResult
    func setHDREnabled(_ displayID: CGDirectDisplayID, enabled: Bool) -> Bool {
        guard isAvailable, let setEnabledFn else { return false }
        setEnabledFn(displayID, enabled)
        return true
    }
}
