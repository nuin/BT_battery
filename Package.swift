// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "BTBattery",
    platforms: [
        .macOS(.v11)
    ],
    products: [
        .executable(name: "BTBattery", targets: ["BTBattery"])
    ],
    targets: [
        .executableTarget(
            name: "BTBattery",
            path: "Sources/BTBattery"
        )
    ]
)
