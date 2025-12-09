# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Build Commands

```bash
# Build the app
swift build

# Run the app (note: notifications require running as bundled .app)
swift run

# Build release version
swift build -c release
```

## Architecture

BTBattery is a macOS menu bar application (Swift 5.9+, macOS 11+) that monitors Bluetooth device battery levels using SwiftUI.

### Key Components

- **BTBatteryApp.swift**: App entry point with `AppDelegate` handling menu bar status item setup, dock icon configuration, and notification permissions
- **BluetoothManager.swift**: Core Bluetooth management using `CBCentralManager`. Discovers devices via:
  1. `retrieveConnectedPeripherals` for already-connected system devices
  2. BLE scanning for devices advertising Battery Service (0x180F)
  3. IOKit polling (every 5s) for Apple HID devices
- **IOKitManager.swift**: Queries `AppleDeviceManagementHIDEventService` for Apple peripherals (keyboards, trackpads, mice) with `BatteryPercent` property
- **ContentView.swift**: SwiftUI view displaying device list with battery levels, connection states, and refresh capability

### Bluetooth Service UUIDs

- Battery Service: `180F`
- Battery Level Characteristic: `2A19`
- HID Service: `1812`
- Device Information: `180A`

### Device State Flow

`disconnected` → `connecting` → `connected` → `discoveringServices` → `ready` (or `unsupported`)

### Notifications

Low battery notifications (<10%) require a valid bundle identifier. Running via `swift run` disables notifications; build as .app for full functionality.
