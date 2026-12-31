import Foundation
import GameController
import IOBluetooth
import os

/// Best-effort Bluetooth disconnect helper for classic Bluetooth game controllers on quit.
/// BLE controllers owned by macOS (`bluetoothd`) do not expose a public disconnect API and are skipped gracefully.
enum ControllerBluetooth {
    private static let logger = Logger(subsystem: "com.nxnative.launch", category: "bluetooth")

    private static let knownControllerTokens = [
        "controller",
        "gamepad",
        "dualsense",
        "dualshock",
        "wireless controller",
        "joy-con",
        "joycon",
        "pro controller",
        "xbox",
        "8bitdo",
        "nintendo switch",
        "backbone",
        "kishi",
        "nimbus",
    ]

    private static let excludedTokens = [
        "keyboard",
        "mouse",
        "trackpad",
        "airpods",
        "beats",
        "headphone",
        "headset",
        "speaker",
        "pencil",
        "watch",
    ]

    struct ActiveControllerDescriptor: Equatable {
        let vendorName: String?
        let productCategory: String
    }

    static func matchesController(
        deviceName: String?,
        activeControllers: [ActiveControllerDescriptor]
    ) -> Bool {
        guard let rawName = deviceName?.trimmingCharacters(in: .whitespacesAndNewlines), !rawName.isEmpty else {
            return false
        }
        let lowerDevice = rawName.lowercased()
        if excludedTokens.contains(where: { lowerDevice.contains($0) }) {
            return false
        }

        for controller in activeControllers {
            if let vendor = controller.vendorName?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
               !vendor.isEmpty,
               lowerDevice == vendor || lowerDevice.contains(vendor) || vendor.contains(lowerDevice)
            {
                return true
            }
            let category = controller.productCategory.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !category.isEmpty, lowerDevice.contains(category) {
                return true
            }
        }

        return knownControllerTokens.contains(where: { lowerDevice.contains($0) }) && !activeControllers.isEmpty
    }

    @MainActor
    static func disconnectActiveControllers() {
        let activeControllers = GCController.controllers().compactMap { controller -> ActiveControllerDescriptor? in
            guard controller.extendedGamepad != nil else { return nil }
            return ActiveControllerDescriptor(
                vendorName: controller.vendorName,
                productCategory: controller.productCategory
            )
        }
        guard !activeControllers.isEmpty else { return }

        guard let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] else {
            logger.info("No paired Bluetooth devices returned by IOBluetooth")
            return
        }

        var matchedCount = 0
        for device in paired where device.isConnected() {
            // Only consider Bluetooth HID / peripheral devices (major class 0x05).
            guard device.deviceClassMajor == 0x05,
                  matchesController(deviceName: device.name, activeControllers: activeControllers)
            else {
                continue
            }
            matchedCount += 1
            let name = device.name ?? "Unknown controller"
            let status = device.closeConnection()
            if status == kIOReturnSuccess {
                logger.info("Disconnected Bluetooth controller: \(name, privacy: .public)")
            } else {
                logger.info(
                    "Could not disconnect Bluetooth controller '\(name, privacy: .public)' (IOReturn: \(status, privacy: .public))"
                )
            }
        }

        if matchedCount == 0 {
            logger.info("No matching classic Bluetooth controllers found (BLE controllers may not be exposed)")
        }
    }
}
