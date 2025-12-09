import Foundation
import CoreBluetooth
import Combine
import UserNotifications

enum DeviceConnectionState {
    case disconnected
    case connecting
    case connected
    case discoveringServices
    case unsupported
    case ready
}

enum DeviceType {
    case keyboard
    case mouse
    case trackpad
    case headphones
    case gameController
    case unknown

    var iconName: String {
        switch self {
        case .keyboard: return "keyboard"
        case .mouse: return "computermouse"
        case .trackpad: return "trackpad"
        case .headphones: return "headphones"
        case .gameController: return "gamecontroller"
        case .unknown: return "wave.3.right.circle"
        }
    }

    static func from(name: String) -> DeviceType {
        let lowercased = name.lowercased()
        if lowercased.contains("keyboard") || lowercased.contains("keychron") {
            return .keyboard
        }
        if lowercased.contains("mouse") || lowercased.contains("mx master") || lowercased.contains("mx anywhere") {
            return .mouse
        }
        if lowercased.contains("trackpad") {
            return .trackpad
        }
        if lowercased.contains("airpod") || lowercased.contains("headphone") || lowercased.contains("beats") {
            return .headphones
        }
        if lowercased.contains("controller") || lowercased.contains("gamepad") {
            return .gameController
        }
        return .unknown
    }
}

struct PeripheralInfo: Identifiable {
    let id: UUID
    var name: String
    var batteryLevel: Int?
    var state: DeviceConnectionState = .disconnected
    var deviceType: DeviceType = .unknown
}

class BluetoothManager: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    @Published var peripherals: [PeripheralInfo] = []
    
    private var centralManager: CBCentralManager!
    private var discoveredPeripherals: [UUID: CBPeripheral] = [:]
    
    // Battery Service UUID
    private let batteryServiceUUID = CBUUID(string: "180F")
    // HID Service UUID
    private let hidServiceUUID = CBUUID(string: "1812")
    // Battery Level Characteristic UUID
    private let batteryLevelCharacteristicUUID = CBUUID(string: "2A19")

    private var ioKitManager = IOKitManager()
    private var ioKitTimer: Timer?
    private var rescanTimer: Timer?

    override init() {
        super.init()
        centralManager = CBCentralManager(delegate: self, queue: nil)
    }

    func startScanning() {
        guard centralManager.state == .poweredOn else { return }

        // Stop any existing scan
        centralManager.stopScan()

        // 1. Retrieve devices already connected to the system
        let connectedPeripherals = centralManager.retrieveConnectedPeripherals(withServices: [batteryServiceUUID, hidServiceUUID])
        for peripheral in connectedPeripherals {
            connect(to: peripheral)
        }

        // 2. Scan for devices advertising Battery or HID Service
        centralManager.scanForPeripherals(withServices: [batteryServiceUUID], options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])

        // 3. Start IOKit polling for Apple devices (Trackpad, etc.)
        startIOKitPolling()

        // 4. Start periodic rescan for newly connected devices
        startPeriodicRescan()
    }

    private func startPeriodicRescan() {
        rescanTimer?.invalidate()
        rescanTimer = Timer.scheduledTimer(withTimeInterval: 15.0, repeats: true) { [weak self] _ in
            self?.rescanForNewDevices()
        }
    }

    private func rescanForNewDevices() {
        guard centralManager.state == .poweredOn else { return }

        // Re-check system-connected peripherals for any new devices
        let connectedPeripherals = centralManager.retrieveConnectedPeripherals(withServices: [batteryServiceUUID, hidServiceUUID])
        for peripheral in connectedPeripherals {
            // Only connect if we don't already have this device
            if !discoveredPeripherals.keys.contains(peripheral.identifier) {
                connect(to: peripheral)
            }
        }
    }

    private func startIOKitPolling() {
        ioKitTimer?.invalidate()
        ioKitTimer = Timer.scheduledTimer(withTimeInterval: 10.0, repeats: true) { [weak self] _ in
            self?.fetchIOKitDevices()
        }
        fetchIOKitDevices()
    }

    private func fetchIOKitDevices() {
        let ioDevices = ioKitManager.getConnectedDevices()

        DispatchQueue.main.async {
            for device in ioDevices {
                if let index = self.peripherals.firstIndex(where: { $0.name == device.name }) {
                    // Update existing device's battery level
                    self.peripherals[index].batteryLevel = device.batteryLevel
                    self.peripherals[index].state = .ready
                } else {
                    // New device from IOKit
                    let deviceType = DeviceType.from(name: device.name)
                    let newPeripheral = PeripheralInfo(
                        id: device.id,
                        name: device.name,
                        batteryLevel: device.batteryLevel,
                        state: .ready,
                        deviceType: deviceType
                    )
                    self.peripherals.append(newPeripheral)
                }
            }
        }
    }
    
    private func connect(to peripheral: CBPeripheral) {
        let name = peripheral.name ?? "Unknown Device"

        // Store reference
        discoveredPeripherals[peripheral.identifier] = peripheral
        peripheral.delegate = self

        // Check if already in our list
        if let index = peripherals.firstIndex(where: { $0.id == peripheral.identifier }) {
            // Already tracked - just reconnect if needed
            if peripheral.state != .connected {
                centralManager.connect(peripheral, options: nil)
                DispatchQueue.main.async {
                    self.peripherals[index].state = .connecting
                }
            }
            return
        }

        // Check if exists by name (from IOKit maybe)
        if peripherals.contains(where: { $0.name == name }) {
            // Already have this device by name, skip
            return
        }

        // New device
        let deviceType = DeviceType.from(name: name)
        let newPeripheral = PeripheralInfo(id: peripheral.identifier, name: name, batteryLevel: nil, state: .connecting, deviceType: deviceType)

        DispatchQueue.main.async {
            self.peripherals.append(newPeripheral)
        }

        centralManager.connect(peripheral, options: nil)
    }
    private func updatePeripheral(_ uuid: UUID, update: @escaping (inout PeripheralInfo) -> Void) {
        DispatchQueue.main.async {
            if let index = self.peripherals.firstIndex(where: { $0.id == uuid }) {
                var info = self.peripherals[index]
                update(&info)
                self.peripherals[index] = info
            }
        }
    }

    // MARK: - CBCentralManagerDelegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn {
            startScanning()
        } else {
            print("Bluetooth is not available: \(central.state.rawValue)")
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String : Any], rssi RSSI: NSNumber) {
        connect(to: peripheral)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.delegate = self
        updatePeripheral(peripheral.identifier) { $0.state = .connected }
        peripheral.discoverServices([batteryServiceUUID])
        updatePeripheral(peripheral.identifier) { $0.state = .discoveringServices }
    }
    
    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        updatePeripheral(peripheral.identifier) { $0.state = .disconnected }
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        updatePeripheral(peripheral.identifier) { $0.state = .disconnected }
    }

    // MARK: - CBPeripheralDelegate
    
    func peripheralDidUpdateName(_ peripheral: CBPeripheral) {
        if let name = peripheral.name {
            updatePeripheral(peripheral.identifier) { $0.name = name }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error = error {
            print("Error discovering services: \(error)")
            updatePeripheral(peripheral.identifier) { $0.state = .unsupported }
            return
        }
        
        guard let services = peripheral.services, services.contains(where: { $0.uuid == batteryServiceUUID }) else {
            updatePeripheral(peripheral.identifier) { $0.state = .unsupported }
            return
        }

        for service in services {
            if service.uuid == batteryServiceUUID {
                peripheral.discoverCharacteristics([batteryLevelCharacteristicUUID], for: service)
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        if let characteristics = service.characteristics {
            for characteristic in characteristics {
                if characteristic.uuid == batteryLevelCharacteristicUUID {
                    peripheral.readValue(for: characteristic)
                    peripheral.setNotifyValue(true, for: characteristic)
                }
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        if characteristic.uuid == batteryLevelCharacteristicUUID, let data = characteristic.value {
            let batteryLevel = Int(data[0])
            updatePeripheral(peripheral.identifier) {
                // Check if we need to notify (e.g., dropped below 10% and wasn't already low)
                if let oldLevel = $0.batteryLevel, oldLevel >= 10, batteryLevel < 10 {
                    self.sendLowBatteryNotification(deviceName: $0.name, level: batteryLevel)
                } else if $0.batteryLevel == nil, batteryLevel < 10 {
                    // Initial read is low
                    self.sendLowBatteryNotification(deviceName: $0.name, level: batteryLevel)
                }
                
                $0.batteryLevel = batteryLevel
                $0.state = .ready
            }
        }
    }
    
    private func sendLowBatteryNotification(deviceName: String, level: Int) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        
        let content = UNMutableNotificationContent()
        content.title = "Low Battery Warning"
        content.body = "\(deviceName) is at \(level)% battery."
        content.sound = .default
        
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
