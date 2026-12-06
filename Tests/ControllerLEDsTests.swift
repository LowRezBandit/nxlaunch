import Foundation
@testable import nxLaunchCore
import Testing

@Suite("ControllerLEDs")
struct ControllerLEDsTests {
    @Test("Builds Switch Pro/Joy-Con subcommand 0x30 player LED reports")
    func switchPlayerLEDReports() {
        let p1 = ControllerLEDs.switchPlayerLEDReport(playerNumber: 1, packetNumber: 0x05)
        #expect(p1.count == 49)
        #expect(p1[0] == 0x01)
        #expect(p1[1] == 0x05)
        #expect(p1[10] == 0x30)
        #expect(p1[11] == 0x01)

        let p2 = ControllerLEDs.switchPlayerLEDReport(playerNumber: 2, packetNumber: 0x1F)
        #expect(p2[1] == 0x0F)
        #expect(p2[11] == 0x03)

        #expect(ControllerLEDs.switchPlayerLEDReport(playerNumber: 3, packetNumber: 0)[11] == 0x07)
        #expect(ControllerLEDs.switchPlayerLEDReport(playerNumber: 4, packetNumber: 0)[11] == 0x0F)
        #expect(ControllerLEDs.switchPlayerLEDReport(playerNumber: 9, packetNumber: 0)[11] == 0x0F)
    }

    @Test("Builds DualSense USB and Bluetooth player LED reports with CRC-32")
    func dualSensePlayerLEDReports() {
        let usb = ControllerLEDs.dualSenseUSBPlayerLEDReport(playerNumber: 2)
        #expect(usb.count == 48)
        #expect(usb[0] == 0x02)
        #expect(usb[2] == 0x10)
        #expect(usb[44] == 0x0A)

        let bt = ControllerLEDs.dualSenseBluetoothPlayerLEDReport(playerNumber: 1)
        #expect(bt.count == 78)
        #expect(bt[0] == 0x31)
        #expect(bt[1] == 0x02)
        #expect(bt[3] == 0x10)
        #expect(bt[45] == 0x04)

        var crcInput: [UInt8] = [0xA2]
        crcInput.append(contentsOf: bt[0 ..< 74])
        let expectedCRC = ControllerLEDs.crc32(crcInput)
        let actualCRC = UInt32(bt[74])
            | (UInt32(bt[75]) << 8)
            | (UInt32(bt[76]) << 16)
            | (UInt32(bt[77]) << 24)
        #expect(actualCRC == expectedCRC)
    }

    @Test("Builds DualShock 4 USB and Bluetooth lightbar reports with CRC-32")
    func dualShock4PlayerLEDReports() {
        let usb = ControllerLEDs.dualShock4USBPlayerLEDReport(playerNumber: 2)
        #expect(usb.count == 32)
        #expect(usb[0] == 0x05)
        #expect(usb[1] == 0x02)
        #expect(usb[6] == 0x40)
        #expect(usb[7] == 0x00)
        #expect(usb[8] == 0x00)

        let bt = ControllerLEDs.dualShock4BluetoothPlayerLEDReport(playerNumber: 3)
        #expect(bt.count == 78)
        #expect(bt[0] == 0x11)
        #expect(bt[1] == 0xC0)
        #expect(bt[3] == 0x02)
        #expect(bt[8] == 0x00)
        #expect(bt[9] == 0x40)
        #expect(bt[10] == 0x00)

        var crcInput: [UInt8] = [0xA2]
        crcInput.append(contentsOf: bt[0 ..< 74])
        let expectedCRC = ControllerLEDs.crc32(crcInput)
        let actualCRC = UInt32(bt[74])
            | (UInt32(bt[75]) << 8)
            | (UInt32(bt[76]) << 16)
            | (UInt32(bt[77]) << 24)
        #expect(actualCRC == expectedCRC)
    }

    @Test("Matches drivers across Switch, Switch 2, DualSense, and DualShock 4 VID/PIDs")
    func driverRegistryMatching() {
        #expect(ControllerLEDs.driver(forVendorID: 0x057E, productID: 0x2009) == ControllerLEDs.NintendoSwitchLEDDriver.self)
        #expect(ControllerLEDs.driver(forVendorID: 0x057E, productID: 0x2069) == ControllerLEDs.NintendoSwitchLEDDriver.self)
        #expect(ControllerLEDs.driver(forVendorID: 0x057E, productID: 0x2017) == ControllerLEDs.NintendoSwitchLEDDriver.self)
        #expect(ControllerLEDs.driver(forVendorID: 0x057E, productID: 0x0306) == nil) // Wii Remote excluded

        #expect(ControllerLEDs.driver(forVendorID: 0x054C, productID: 0x0CE6) == ControllerLEDs.DualSenseLEDDriver.self)
        #expect(ControllerLEDs.driver(forVendorID: 0x054C, productID: 0x0DF2) == ControllerLEDs.DualSenseLEDDriver.self)
        #expect(ControllerLEDs.driver(forVendorID: 0x054C, productID: 0x05C4) == ControllerLEDs.DualShock4LEDDriver.self)
        #expect(ControllerLEDs.driver(forVendorID: 0x054C, productID: 0x09CC) == ControllerLEDs.DualShock4LEDDriver.self)
        #expect(ControllerLEDs.driver(forVendorID: 0x045E, productID: 0x0B13) == nil) // Xbox
    }

    @Test("Detects combined Joy-Con pair targets")
    func joyConPairDetection() {
        let pair = ControllerLEDTarget(playerNumber: 1, vendorName: "Nintendo", productCategory: "Joy-Con (L/R)")
        let single = ControllerLEDTarget(playerNumber: 2, vendorName: "Nintendo", productCategory: "Joy-Con (L)")
        #expect(pair.isJoyConPair)
        #expect(!single.isJoyConPair)
    }

    @Test("Evaluates low battery flag only when <= 20% and not charging")
    func lowBatteryFlag() {
        let low = ConnectedControllerInfo(playerNumber: 1, batteryPercent: 20, isCharging: false, batteryText: "20%")
        let charging = ConnectedControllerInfo(playerNumber: 1, batteryPercent: 10, isCharging: true, batteryText: "10% ⚡")
        let healthy = ConnectedControllerInfo(playerNumber: 2, batteryPercent: 21, isCharging: false, batteryText: "21%")
        let unknown = ConnectedControllerInfo(playerNumber: 3, batteryPercent: nil, isCharging: false, batteryText: nil)

        #expect(low.isLowBattery)
        #expect(!charging.isLowBattery)
        #expect(!healthy.isLowBattery)
        #expect(!unknown.isLowBattery)
    }
}
