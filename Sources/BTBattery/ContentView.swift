import SwiftUI

struct ContentView: View {
    @StateObject private var bluetoothManager = BluetoothManager()
    @State private var showAllDevices = false

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Bluetooth Battery")
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                Spacer()
                
                Toggle("Show All", isOn: $showAllDevices)
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .font(.caption)
                
                Button(action: {
                    bluetoothManager.startScanning()
                }) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 14))
                }
                .buttonStyle(.borderless)
                .help("Refresh Devices")
                .padding(.leading, 4)
                
                if bluetoothManager.peripherals.isEmpty {
                    ProgressView()
                        .scaleEffect(0.6)
                }
            }
            .padding()
            .background(Color(NSColor.windowBackgroundColor))
            
            Divider()

            if bluetoothManager.peripherals.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.system(size: 40))
                        .foregroundColor(.gray.opacity(0.5))
                    Text("Scanning for devices...")
                        .font(.callout)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(NSColor.controlBackgroundColor))
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(bluetoothManager.peripherals.filter { 
                            showAllDevices || 
                            $0.state == .ready || 
                            $0.state == .connected || 
                            $0.state == .discoveringServices 
                        }) { peripheral in
                            DeviceRow(peripheral: peripheral)
                        }
                    }
                    .padding()
                }
                .background(Color(NSColor.controlBackgroundColor))
            }
        }
        .frame(minWidth: 250, minHeight: 300)
        .onAppear {
            bluetoothManager.startScanning()
        }
    }
}

struct DeviceRow: View {
    let peripheral: PeripheralInfo

    var body: some View {
        HStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(Color.blue)
                    .frame(width: 32, height: 32)

                Image(systemName: peripheral.deviceType.iconName)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.white)
            }
            
            VStack(alignment: .leading, spacing: 1) {
                Text(peripheral.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                Text(statusText(for: peripheral))
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            if let batteryLevel = peripheral.batteryLevel {
                HStack(spacing: 4) {
                    Text("\(batteryLevel)%")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                    Image(systemName: batteryIcon(for: batteryLevel))
                        .font(.system(size: 14))
                }
                .foregroundColor(batteryColor(for: batteryLevel))
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(batteryColor(for: batteryLevel).opacity(0.1))
                .cornerRadius(6)
            } else if peripheral.state == .unsupported {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundColor(.orange)
                    .font(.system(size: 14))
                    .help("Battery Service not found")
            } else {
                ProgressView()
                    .scaleEffect(0.4)
            }
        }
        .padding(8)
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(10)
        .shadow(color: Color.black.opacity(0.05), radius: 1, x: 0, y: 1)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.gray.opacity(0.1), lineWidth: 1)
        )
    }

    func statusText(for peripheral: PeripheralInfo) -> String {
        switch peripheral.state {
        case .disconnected: return "Disconnected"
        case .connecting: return "Connecting..."
        case .connected: return "Connected"
        case .discoveringServices: return "Checking..."
        case .unsupported: return "Not Supported"
        case .ready: return "Live"
        }
    }

    func batteryColor(for level: Int) -> Color {
        switch level {
        case 0...15: return .red
        case 16...30: return .orange
        default: return .green
        }
    }

    func batteryIcon(for level: Int) -> String {
        switch level {
        case 0...15: return "battery.0"
        case 16...35: return "battery.25"
        case 36...60: return "battery.50"
        case 61...85: return "battery.75"
        default: return "battery.100"
        }
    }
}
