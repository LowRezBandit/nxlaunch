import Foundation
import IOKit.hid
import OSLog

struct ControllerLEDTarget: Sendable {
    var playerNumber: Int
    var vendorName: String?
    var productCategory: String?

    var isJoyConPair: Bool {
        let combined = "\(vendorName ?? "") \(productCategory ?? "")"
        return combined.localizedCaseInsensitiveContains("joy-con (l/r)")
    }
}

protocol ControllerLEDDriver {
    static var vendorID: Int { get }
    static func matches(vendorID: Int, productID: Int) -> Bool
    static func buildReport(
        playerNumber: Int,
        transport: String,
        packetCounter: inout UInt8
    ) -> (reportID: CFIndex, bytes: [UInt8])
}

enum ControllerLEDs {
    private static let logger = Logger(subsystem: "com.nxnative.launch", category: "ControllerLEDs")

    static let drivers: [any ControllerLEDDriver.Type] = [
        NintendoSwitchLEDDriver.self,
        DualSenseLEDDriver.self,
        DualShock4LEDDriver.self,
    ]

    private static let worker = ControllerLEDWorker()

    static func applyPlayerIndices(_ targets: [ControllerLEDTarget]) {
        Task {
            await worker.apply(targets)
        }
    }

    static func driver(forVendorID vendorID: Int, productID: Int) -> (any ControllerLEDDriver.Type)? {
        drivers.first { $0.matches(vendorID: vendorID, productID: productID) }
    }

    static func switchPlayerLEDReport(playerNumber: Int, packetNumber: UInt8) -> [UInt8] {
        let bitmask: UInt8 = switch max(1, min(4, playerNumber)) {
        case 1: 0x01
        case 2: 0x03
        case 3: 0x07
        default: 0x0F
        }
        var report = [UInt8](repeating: 0, count: 49)
        report[0] = 0x01
        report[1] = packetNumber & 0x0F
        // Neutral rumble bytes (required by Switch Pro / Joy-Con output report 0x01)
        report[2] = 0x00
        report[3] = 0x01
        report[4] = 0x40
        report[5] = 0x40
        report[6] = 0x00
        report[7] = 0x01
        report[8] = 0x40
        report[9] = 0x40
        report[10] = 0x30
        report[11] = bitmask
        return report
    }

    static func dualSensePlayerLEDMask(for playerNumber: Int) -> UInt8 {
        switch max(1, min(4, playerNumber)) {
        case 1: 0x04
        case 2: 0x0A
        case 3: 0x15
        default: 0x1B
        }
    }

    static func dualSenseUSBPlayerLEDReport(playerNumber: Int) -> [UInt8] {
        var report = [UInt8](repeating: 0, count: 48)
        report[0] = 0x02
        report[2] = 0x10 // valid_flag1: player LEDs
        report[44] = dualSensePlayerLEDMask(for: playerNumber)
        return report
    }

    static func dualSenseBluetoothPlayerLEDReport(playerNumber: Int) -> [UInt8] {
        var report = [UInt8](repeating: 0, count: 78)
        report[0] = 0x31
        report[1] = 0x02
        report[3] = 0x10 // valid_flag1: player LEDs
        report[45] = dualSensePlayerLEDMask(for: playerNumber)
        appendBluetoothCRC32(&report)
        return report
    }

    static func dualShock4PlayerColor(for playerNumber: Int) -> (red: UInt8, green: UInt8, blue: UInt8) {
        switch max(1, min(4, playerNumber)) {
        case 1: (0x00, 0x00, 0x40) // Blue
        case 2: (0x40, 0x00, 0x00) // Red
        case 3: (0x00, 0x40, 0x00) // Green
        default: (0x20, 0x00, 0x20) // Pink
        }
    }

    static func dualShock4USBPlayerLEDReport(playerNumber: Int) -> [UInt8] {
        let color = dualShock4PlayerColor(for: playerNumber)
        var report = [UInt8](repeating: 0, count: 32)
        report[0] = 0x05
        report[1] = 0x02 // k_EPS4EffectLED
        report[6] = color.red
        report[7] = color.green
        report[8] = color.blue
        return report
    }

    static func dualShock4BluetoothPlayerLEDReport(playerNumber: Int) -> [UInt8] {
        let color = dualShock4PlayerColor(for: playerNumber)
        var report = [UInt8](repeating: 0, count: 78)
        report[0] = 0x11
        report[1] = 0xC0
        report[3] = 0x02 // k_EPS4EffectLED
        report[8] = color.red
        report[9] = color.green
        report[10] = color.blue
        appendBluetoothCRC32(&report)
        return report
    }

    private static func appendBluetoothCRC32(_ report: inout [UInt8]) {
        guard report.count == 78 else { return }
        var crcInput = [UInt8]()
        crcInput.reserveCapacity(75)
        crcInput.append(0xA2)
        crcInput.append(contentsOf: report[0 ..< 74])
        let crc = crc32(crcInput)
        report[74] = UInt8(crc & 0xFF)
        report[75] = UInt8((crc >> 8) & 0xFF)
        report[76] = UInt8((crc >> 16) & 0xFF)
        report[77] = UInt8((crc >> 24) & 0xFF)
    }

    static func crc32(_ bytes: [UInt8]) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in bytes {
            crc ^= UInt32(byte)
            for _ in 0 ..< 8 {
                let mask = UInt32(bitPattern: -Int32(crc & 1))
                crc = (crc >> 1) ^ (0xEDB8_8320 & mask)
            }
        }
        return ~crc
    }

    enum NintendoSwitchLEDDriver: ControllerLEDDriver {
        static let vendorID = 0x057E
        static let joyConLeftProductIDs: Set<Int> = [0x2006, 0x2067]
        static let joyConRightProductIDs: Set<Int> = [0x2007, 0x2066]
        static let supportedProductIDs: Set<Int> = [
            0x2006, // Switch Joy-Con (L)
            0x2007, // Switch Joy-Con (R)
            0x2008, // Switch Joy-Con Pair
            0x2009, // Switch Pro Controller (+ 8BitDo Switch mode)
            0x200E, // Switch Joy-Con Charging Grip
            0x2017, // NSO SNES Controller
            0x2019, // NSO N64 Controller
            0x201E, // NSO Genesis Controller
            0x2066, // Switch 2 Joy-Con (R)
            0x2067, // Switch 2 Joy-Con (L)
            0x2068, // Switch 2 Joy-Con Pair
            0x2069, // Switch 2 Pro Controller
            0x2073, // Switch 2 GameCube Controller
        ]

        static func matches(vendorID: Int, productID: Int) -> Bool {
            vendorID == self.vendorID && supportedProductIDs.contains(productID)
        }

        static func buildReport(
            playerNumber: Int,
            transport _: String,
            packetCounter: inout UInt8
        ) -> (reportID: CFIndex, bytes: [UInt8]) {
            packetCounter = (packetCounter + 1) & 0x0F
            return (CFIndex(0x01), ControllerLEDs.switchPlayerLEDReport(playerNumber: playerNumber, packetNumber: packetCounter))
        }
    }

    enum DualSenseLEDDriver: ControllerLEDDriver {
        static let vendorID = 0x054C
        static let supportedProductIDs: Set<Int> = [
            0x0CE6, // DualSense
            0x0DF2, // DualSense Edge
        ]

        static func matches(vendorID: Int, productID: Int) -> Bool {
            vendorID == self.vendorID && supportedProductIDs.contains(productID)
        }

        static func buildReport(
            playerNumber: Int,
            transport: String,
            packetCounter _: inout UInt8
        ) -> (reportID: CFIndex, bytes: [UInt8]) {
            if transport.localizedCaseInsensitiveContains("bluetooth") {
                return (CFIndex(0x31), ControllerLEDs.dualSenseBluetoothPlayerLEDReport(playerNumber: playerNumber))
            }
            return (CFIndex(0x02), ControllerLEDs.dualSenseUSBPlayerLEDReport(playerNumber: playerNumber))
        }
    }

    enum DualShock4LEDDriver: ControllerLEDDriver {
        static let vendorID = 0x054C
        static let supportedProductIDs: Set<Int> = [
            0x05C4, // DualShock 4
            0x09CC, // DualShock 4 Slim
            0x0BA0, // DualShock 4 USB Wireless Adapter
        ]

        static func matches(vendorID: Int, productID: Int) -> Bool {
            vendorID == self.vendorID && supportedProductIDs.contains(productID)
        }

        static func buildReport(
            playerNumber: Int,
            transport: String,
            packetCounter _: inout UInt8
        ) -> (reportID: CFIndex, bytes: [UInt8]) {
            if transport.localizedCaseInsensitiveContains("bluetooth") {
                return (CFIndex(0x11), ControllerLEDs.dualShock4BluetoothPlayerLEDReport(playerNumber: playerNumber))
            }
            return (CFIndex(0x05), ControllerLEDs.dualShock4USBPlayerLEDReport(playerNumber: playerNumber))
        }
    }

    private actor ControllerLEDWorker {
        private var packetCounter: UInt8 = 0
        private var assignedPlayersByDeviceKey: [String: Int] = [:]

        func apply(_ targets: [ControllerLEDTarget]) {
            let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
            let matching: [[String: Any]] = [
                [
                    kIOHIDDeviceUsagePageKey as String: kHIDPage_GenericDesktop,
                    kIOHIDDeviceUsageKey as String: kHIDUsage_GD_GamePad,
                ],
                [
                    kIOHIDDeviceUsagePageKey as String: kHIDPage_GenericDesktop,
                    kIOHIDDeviceUsageKey as String: kHIDUsage_GD_Joystick,
                ],
            ]
            IOHIDManagerSetDeviceMatchingMultiple(manager, matching as CFArray)
            let openResult = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
            guard openResult == kIOReturnSuccess else {
                logger.debug("IOHIDManagerOpen failed: \(openResult)")
                return
            }
            defer { IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone)) }

            guard let deviceSet = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> else { return }
            let supportedDevices: [(device: IOHIDDevice, key: String, vid: Int, pid: Int, driver: any ControllerLEDDriver.Type)] = deviceSet
                .compactMap { device in
                    let vid = intProperty(device, key: kIOHIDVendorIDKey) ?? 0
                    let pid = intProperty(device, key: kIOHIDProductIDKey) ?? 0
                    guard let driver = ControllerLEDs.driver(forVendorID: vid, productID: pid) else {
                        return nil
                    }
                    let key = deviceKey(for: device, vid: vid, pid: pid)
                    return (device, key, vid, pid, driver)
                }
                .sorted { $0.key < $1.key }

            guard !supportedDevices.isEmpty else {
                assignedPlayersByDeviceKey.removeAll()
                return
            }

            let activeKeys = Set(supportedDevices.map(\.key))
            assignedPlayersByDeviceKey = assignedPlayersByDeviceKey.filter { activeKeys.contains($0.key) }

            let sortedTargets = targets.sorted { $0.playerNumber < $1.playerNumber }
            var nintendoTargets = sortedTargets.filter { isNintendoTarget($0) }
            var sonyTargets = sortedTargets.filter { isSonyTarget($0) }
            var fallbackTargets = sortedTargets

            var resolvedByKey: [String: Int] = [:]
            var claimedPlayerNumbers = Set<Int>()
            var pairedJoyConPlayerBySide: (leftAssigned: Bool, rightAssigned: Bool, playerNumber: Int)?

            // First pass: preserve existing device -> playerNumber assignments.
            for entry in supportedDevices {
                guard let existingPlayer = assignedPlayersByDeviceKey[entry.key] else { continue }
                let isJoyCon = isJoyConDevice(vid: entry.vid, pid: entry.pid)
                if isJoyCon,
                   let pairTarget = sortedTargets.first(where: { $0.playerNumber == existingPlayer && $0.isJoyConPair })
                {
                    let isLeft = NintendoSwitchLEDDriver.joyConLeftProductIDs.contains(entry.pid)
                    if var pair = pairedJoyConPlayerBySide, pair.playerNumber == existingPlayer {
                        if isLeft {
                            pair.leftAssigned = true
                        } else {
                            pair.rightAssigned = true
                        }
                        pairedJoyConPlayerBySide = (pair.leftAssigned && pair.rightAssigned) ? nil : pair
                        resolvedByKey[entry.key] = existingPlayer
                        continue
                    } else if !claimedPlayerNumbers.contains(existingPlayer) {
                        claimedPlayerNumbers.insert(existingPlayer)
                        removeTarget(playerNumber: pairTarget.playerNumber, from: &nintendoTargets, &sonyTargets, &fallbackTargets)
                        pairedJoyConPlayerBySide = (isLeft, !isLeft, existingPlayer)
                        resolvedByKey[entry.key] = existingPlayer
                        continue
                    }
                }

                guard !claimedPlayerNumbers.contains(existingPlayer),
                      sortedTargets.contains(where: { $0.playerNumber == existingPlayer })
                else {
                    continue
                }
                claimedPlayerNumbers.insert(existingPlayer)
                removeTarget(playerNumber: existingPlayer, from: &nintendoTargets, &sonyTargets, &fallbackTargets)
                resolvedByKey[entry.key] = existingPlayer
            }

            // Second pass: assign remaining playerNumbers to new or unassigned devices.
            for entry in supportedDevices where resolvedByKey[entry.key] == nil {
                let playerNumber: Int
                if isJoyConDevice(vid: entry.vid, pid: entry.pid) {
                    let isLeft = NintendoSwitchLEDDriver.joyConLeftProductIDs.contains(entry.pid)
                    if var pair = pairedJoyConPlayerBySide,
                       (isLeft && !pair.leftAssigned) || (!isLeft && !pair.rightAssigned)
                    {
                        playerNumber = pair.playerNumber
                        if isLeft {
                            pair.leftAssigned = true
                        } else {
                            pair.rightAssigned = true
                        }
                        pairedJoyConPlayerBySide = (pair.leftAssigned && pair.rightAssigned) ? nil : pair
                    } else if let next = popTarget(primary: &nintendoTargets, fallback: &fallbackTargets, excluding: claimedPlayerNumbers) {
                        playerNumber = next.playerNumber
                        claimedPlayerNumbers.insert(playerNumber)
                        removeTarget(playerNumber: playerNumber, from: &nintendoTargets, &sonyTargets, &fallbackTargets)
                        if next.isJoyConPair {
                            pairedJoyConPlayerBySide = (isLeft, !isLeft, playerNumber)
                        }
                    } else {
                        continue
                    }
                } else if entry.vid == NintendoSwitchLEDDriver.vendorID,
                          let next = popTarget(primary: &nintendoTargets, fallback: &fallbackTargets, excluding: claimedPlayerNumbers)
                {
                    playerNumber = next.playerNumber
                    claimedPlayerNumbers.insert(playerNumber)
                    removeTarget(playerNumber: playerNumber, from: &nintendoTargets, &sonyTargets, &fallbackTargets)
                } else if entry.vid == DualSenseLEDDriver.vendorID,
                          let next = popTarget(primary: &sonyTargets, fallback: &fallbackTargets, excluding: claimedPlayerNumbers)
                {
                    playerNumber = next.playerNumber
                    claimedPlayerNumbers.insert(playerNumber)
                    removeTarget(playerNumber: playerNumber, from: &nintendoTargets, &sonyTargets, &fallbackTargets)
                } else if let next = fallbackTargets.first(where: { !claimedPlayerNumbers.contains($0.playerNumber) }) {
                    playerNumber = next.playerNumber
                    claimedPlayerNumbers.insert(playerNumber)
                    removeTarget(playerNumber: playerNumber, from: &nintendoTargets, &sonyTargets, &fallbackTargets)
                } else {
                    continue
                }

                resolvedByKey[entry.key] = playerNumber
            }

            for entry in supportedDevices {
                guard let playerNumber = resolvedByKey[entry.key] else { continue }
                let previous = assignedPlayersByDeviceKey[entry.key]
                assignedPlayersByDeviceKey[entry.key] = playerNumber
                if previous != playerNumber {
                    sendPlayerLED(to: entry.device, driver: entry.driver, playerNumber: playerNumber)
                }
            }
        }

        private func isNintendoTarget(_ target: ControllerLEDTarget) -> Bool {
            let text = "\(target.vendorName ?? "") \(target.productCategory ?? "")"
            return text.localizedCaseInsensitiveContains("nintendo")
                || text.localizedCaseInsensitiveContains("switch")
                || text.localizedCaseInsensitiveContains("joy-con")
                || text.localizedCaseInsensitiveContains("8bitdo")
        }

        private func isSonyTarget(_ target: ControllerLEDTarget) -> Bool {
            let text = "\(target.vendorName ?? "") \(target.productCategory ?? "")"
            return text.localizedCaseInsensitiveContains("dualsense")
                || text.localizedCaseInsensitiveContains("dualshock")
                || text.localizedCaseInsensitiveContains("sony")
        }

        private func isJoyConDevice(vid: Int, pid: Int) -> Bool {
            vid == NintendoSwitchLEDDriver.vendorID
                && (NintendoSwitchLEDDriver.joyConLeftProductIDs.contains(pid)
                    || NintendoSwitchLEDDriver.joyConRightProductIDs.contains(pid))
        }

        private func removeTarget(
            playerNumber: Int,
            from nintendo: inout [ControllerLEDTarget],
            _ sony: inout [ControllerLEDTarget],
            _ fallback: inout [ControllerLEDTarget]
        ) {
            nintendo.removeAll { $0.playerNumber == playerNumber }
            sony.removeAll { $0.playerNumber == playerNumber }
            fallback.removeAll { $0.playerNumber == playerNumber }
        }

        private func popTarget(
            primary: inout [ControllerLEDTarget],
            fallback: inout [ControllerLEDTarget],
            excluding claimed: Set<Int>
        ) -> ControllerLEDTarget? {
            if let idx = primary.firstIndex(where: { !claimed.contains($0.playerNumber) }) {
                return primary.remove(at: idx)
            }
            if let idx = fallback.firstIndex(where: { !claimed.contains($0.playerNumber) }) {
                return fallback.remove(at: idx)
            }
            return nil
        }

        private func deviceKey(for device: IOHIDDevice, vid: Int, pid: Int) -> String {
            let serial = (IOHIDDeviceGetProperty(device, kIOHIDSerialNumberKey as CFString) as? String) ?? ""
            let uniqueID = intProperty(device, key: kIOHIDUniqueIDKey) ?? 0
            let locationID = intProperty(device, key: kIOHIDLocationIDKey) ?? 0
            return "\(vid):\(pid):\(serial):\(uniqueID):\(locationID)"
        }

        private func sendPlayerLED(
            to device: IOHIDDevice,
            driver: any ControllerLEDDriver.Type,
            playerNumber: Int
        ) {
            let openStatus = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
            guard openStatus == kIOReturnSuccess else {
                logger.debug("IOHIDDeviceOpen failed (\(openStatus)) for vendor 0x\(String(driver.vendorID, radix: 16))")
                return
            }
            defer { IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone)) }

            let transport = (IOHIDDeviceGetProperty(device, kIOHIDTransportKey as CFString) as? String) ?? ""
            let (reportID, report) = driver.buildReport(
                playerNumber: playerNumber,
                transport: transport,
                packetCounter: &packetCounter
            )

            let status = report.withUnsafeBufferPointer { buf -> IOReturn in
                guard let base = buf.baseAddress else { return kIOReturnBadArgument }
                return IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, reportID, base, buf.count)
            }
            if status != kIOReturnSuccess {
                logger.debug("IOHIDDeviceSetReport failed (\(status)) for vendor 0x\(String(driver.vendorID, radix: 16)) P\(playerNumber)")
            }
        }

        private func intProperty(_ device: IOHIDDevice, key: String) -> Int? {
            guard let number = IOHIDDeviceGetProperty(device, key as CFString) as? NSNumber else {
                return nil
            }
            return number.intValue
        }
    }
}
