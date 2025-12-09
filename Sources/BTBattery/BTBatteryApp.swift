import SwiftUI

import AppKit

@main
struct BTBatteryApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

import UserNotifications

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Request Notification Permissions
        // UNUserNotificationCenter requires a valid bundle identifier.
        // When running via 'swift run', the bundle identifier might be nil, causing a crash.
        if Bundle.main.bundleIdentifier != nil {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, error in
                if let error = error {
                    print("Error requesting notification authorization: \(error)")
                }
            }
        } else {
            print("Warning: No Bundle Identifier found. Notifications will be disabled. Run via Xcode or as a bundled .app to enable them.")
        }

        // Setup Menu Bar Item
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem?.button {
            button.image = NSImage(systemSymbolName: "battery.100.bolt", accessibilityDescription: "Battery Tracker")
        }
        
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Show Battery Tracker", action: #selector(showApp), keyEquivalent: "o"))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q"))
        statusItem?.menu = menu

        // Set the app icon for Dock
        if let image = NSImage(systemSymbolName: "battery.100.bolt", accessibilityDescription: nil) {
            let imageView = NSImageView(image: image)
            NSApp.dockTile.contentView = imageView
            NSApp.dockTile.display()
            NSApplication.shared.applicationIconImage = image
        }
        
        // Bring app to front
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func showApp() {
        NSApp.activate(ignoringOtherApps: true)
        // In SwiftUI App lifecycle, the window is usually managed automatically.
        // Bringing the app to front is often enough if the window isn't closed.
    }

    @objc func quitApp() {
        NSApp.terminate(nil)
    }
}


