@testable import nxLaunchCore
import Testing

@Suite("ControllerBluetooth")
struct ControllerBluetoothTests {
    @Test("Matches common Bluetooth controller names when a controller is active")
    func matchesCommonControllers() {
        let active = [
            ControllerBluetooth.ActiveControllerDescriptor(
                vendorName: "DualSense Wireless Controller",
                productCategory: "DualSense"
            ),
        ]
        #expect(ControllerBluetooth.matchesController(deviceName: "DualSense Wireless Controller", activeControllers: active))
        #expect(ControllerBluetooth.matchesController(deviceName: "DUALSHOCK 4 Wireless Controller", activeControllers: active))
        #expect(ControllerBluetooth.matchesController(deviceName: "Pro Controller", activeControllers: active))
        #expect(ControllerBluetooth.matchesController(deviceName: "Joy-Con (L)", activeControllers: active))
        #expect(ControllerBluetooth.matchesController(deviceName: "Xbox Wireless Controller", activeControllers: active))
    }

    @Test("Excludes non-controller Bluetooth peripherals")
    func excludesNonControllerPeripherals() {
        let active = [
            ControllerBluetooth.ActiveControllerDescriptor(
                vendorName: "Xbox Wireless Controller",
                productCategory: "Xbox One"
            ),
        ]
        #expect(!ControllerBluetooth.matchesController(deviceName: "Magic Keyboard", activeControllers: active))
        #expect(!ControllerBluetooth.matchesController(deviceName: "Magic Mouse", activeControllers: active))
        #expect(!ControllerBluetooth.matchesController(deviceName: "Magic Trackpad", activeControllers: active))
        #expect(!ControllerBluetooth.matchesController(deviceName: "AirPods Pro", activeControllers: active))
        #expect(!ControllerBluetooth.matchesController(deviceName: "Sony Headphones", activeControllers: active))
        #expect(!ControllerBluetooth.matchesController(deviceName: nil, activeControllers: active))
        #expect(!ControllerBluetooth.matchesController(deviceName: "   ", activeControllers: active))
    }

    @Test("Does not match when no controllers are active")
    func doesNotMatchWithoutActiveControllers() {
        #expect(!ControllerBluetooth.matchesController(deviceName: "DualSense Wireless Controller", activeControllers: []))
    }
}
