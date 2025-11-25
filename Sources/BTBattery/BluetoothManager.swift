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

struct PeripheralInfo: Identifiable {
    let id: UUID
    var name: String
    var batteryLevel: Int?
    var state: DeviceConnectionState = .disconnected
}

class BluetoothManager: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    @Published var peripherals: [PeripheralInfo] = []
    
    private var centralManager: CBCentralManager!
    private var discoveredPeripherals: [UUID: CBPeripheral] = [:]
    
    // Battery Service UUID
    private let batteryServiceUUID = CBUUID(string: "180F")
    // Battery Level Characteristic UUID
    private let batteryLevelCharacteristicUUID = CBUUID(string: "2A19")

    override init() {
        super.init()
        centralManager = CBCentralManager(delegate: self, queue: nil)
    }

    func startScanning() {
        if centralManager.state == .poweredOn {
            // 1. Retrieve devices already connected to the system that have the Battery Service
            let connectedPeripherals = centralManager.retrieveConnectedPeripherals(withServices: [batteryServiceUUID])
            for peripheral in connectedPeripherals {
                connect(to: peripheral)
            }
            
            // 2. Scan only for devices advertising the Battery Service
            // This prevents connecting to random devices and causing interference
            centralManager.scanForPeripherals(withServices: [batteryServiceUUID], options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        }
    }
    
    private func connect(to peripheral: CBPeripheral) {
        if discoveredPeripherals[peripheral.identifier] == nil {
            discoveredPeripherals[peripheral.identifier] = peripheral
            peripheral.delegate = self
            
            let name = peripheral.name ?? "Unknown Device"
            let newPeripheral = PeripheralInfo(id: peripheral.identifier, name: name, batteryLevel: nil, state: .connecting)
            
            DispatchQueue.main.async {
                self.peripherals.append(newPeripheral)
            }
            
            centralManager.connect(peripheral, options: nil)
        }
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
