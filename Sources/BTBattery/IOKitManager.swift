import Foundation
import IOKit

struct IOKitDevice: Identifiable {
    let id: UUID
    let name: String
    let batteryLevel: Int
}

class IOKitManager {
    private var deviceUUIDs: [String: UUID] = [:]

    func getConnectedDevices() -> [IOKitDevice] {
        var devices: [IOKitDevice] = []
        var seenKeys: Set<String> = []

        // Search for Apple Bluetooth HID devices (Magic Trackpad, Magic Keyboard, Magic Mouse)
        let matchingDict = IOServiceMatching("AppleDeviceManagementHIDEventService")
        var iterator: io_iterator_t = 0

        let result = IOServiceGetMatchingServices(kIOMasterPortDefault, matchingDict, &iterator)

        if result == kIOReturnSuccess {
            while case let service = IOIteratorNext(iterator), service != 0 {
                var deviceName = "Unknown Apple Device"
                var batteryLevel = -1
                var serial = ""

                // Get Name
                if let nameRef = IORegistryEntryCreateCFProperty(service, "Product" as CFString, kCFAllocatorDefault, 0),
                   let name = nameRef.takeRetainedValue() as? String {
                    deviceName = name
                }

                // Get Battery
                if let batteryRef = IORegistryEntryCreateCFProperty(service, "BatteryPercent" as CFString, kCFAllocatorDefault, 0),
                   let level = batteryRef.takeRetainedValue() as? Int {
                    batteryLevel = level
                }

                // Get Serial (for stable ID)
                if let serialRef = IORegistryEntryCreateCFProperty(service, "SerialNumber" as CFString, kCFAllocatorDefault, 0),
                   let serialStr = serialRef.takeRetainedValue() as? String {
                    serial = serialStr
                }

                // Only add if we have a valid battery level
                if batteryLevel >= 0 {
                    let uniqueKey = serial.isEmpty ? deviceName : serial

                    if !seenKeys.contains(uniqueKey) {
                        seenKeys.insert(uniqueKey)

                        let id: UUID
                        if let cached = deviceUUIDs[uniqueKey] {
                            id = cached
                        } else {
                            id = UUID()
                            deviceUUIDs[uniqueKey] = id
                        }

                        devices.append(IOKitDevice(id: id, name: deviceName, batteryLevel: batteryLevel))
                    }
                }

                IOObjectRelease(service)
            }
            IOObjectRelease(iterator)
        }

        return devices
    }
}
