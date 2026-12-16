import Carbon
import Foundation
import os

/// Registers a system-wide `Cmd+Shift+Esc` Carbon hotkey while a game is running so the
/// keystroke is intercepted before reaching the game and triggers Quick-Return to nxLaunch.
@MainActor
final class GlobalReturnHotKey {
    private static let logger = Logger(subsystem: "com.nxnative.launch", category: "GlobalReturnHotKey")
    private static let signature: OSType = 0x4E58_4C48 // "NXLH"
    private static let hotKeyID: UInt32 = 1

    var onTriggered: (() -> Void)?

    private(set) var isRegistered = false
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?

    deinit {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
        }
    }

    func register() {
        guard !isRegistered else { return }

        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let userData = Unmanaged.passUnretained(self).toOpaque()
        var handlerRef: EventHandlerRef?
        let handlerStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            Self.carbonEventCallback,
            1,
            &eventSpec,
            userData,
            &handlerRef
        )
        guard handlerStatus == noErr, let handlerRef else {
            Self.logger.error("InstallEventHandler failed with OSStatus \(handlerStatus, privacy: .public)")
            return
        }
        eventHandlerRef = handlerRef

        let hotKeyIdentifier = EventHotKeyID(signature: Self.signature, id: Self.hotKeyID)
        var registeredRef: EventHotKeyRef?
        let registerStatus = RegisterEventHotKey(
            UInt32(kVK_Escape),
            UInt32(cmdKey | shiftKey),
            hotKeyIdentifier,
            GetApplicationEventTarget(),
            0,
            &registeredRef
        )
        guard registerStatus == noErr, let registeredRef else {
            Self.logger.error("RegisterEventHotKey failed with OSStatus \(registerStatus, privacy: .public)")
            RemoveEventHandler(handlerRef)
            eventHandlerRef = nil
            return
        }
        hotKeyRef = registeredRef
        isRegistered = true
    }

    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
        isRegistered = false
    }

    private func handleHotKey() {
        onTriggered?()
    }

    private static let carbonEventCallback: EventHandlerUPP = { _, event, userData in
        guard let event, let userData else {
            return OSStatus(eventNotHandledErr)
        }
        var hotKeyID = EventHotKeyID()
        let status = GetEventParameter(
            event,
            EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID),
            nil,
            MemoryLayout<EventHotKeyID>.size,
            nil,
            &hotKeyID
        )
        guard status == noErr,
              hotKeyID.signature == GlobalReturnHotKey.signature,
              hotKeyID.id == GlobalReturnHotKey.hotKeyID
        else {
            return OSStatus(eventNotHandledErr)
        }
        let instance = Unmanaged<GlobalReturnHotKey>.fromOpaque(userData).takeUnretainedValue()
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                instance.handleHotKey()
            }
        } else {
            Task { @MainActor in
                instance.handleHotKey()
            }
        }
        return noErr
    }
}
