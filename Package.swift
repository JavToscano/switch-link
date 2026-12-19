// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SwitchLink",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "SwitchLinkBluetooth", targets: ["SwitchLinkBluetooth"]),
        .executable(name: "switchlink-poc", targets: ["switchlink-poc"]),
    ],
    targets: [
        // L3 Connectivity layer (BLE-001). No third-party dependencies (NFR-016).
        .target(name: "SwitchLinkBluetooth"),
        // PoC-BT-01 harness (ROADMAP-001 P1). Throwaway-quality; not part of the shipped app.
        .executableTarget(
            name: "switchlink-poc",
            dependencies: ["SwitchLinkBluetooth"],
            exclude: ["Info.plist"],
            linkerSettings: [
                // A command-line tool needs an embedded Info.plist to carry
                // NSBluetoothAlwaysUsageDescription, otherwise macOS terminates it on first use.
                .unsafeFlags([
                    "-Xlinker", "-sectcreate", "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist", "-Xlinker", "Sources/switchlink-poc/Info.plist",
                ])
            ]
        ),
        .testTarget(name: "SwitchLinkBluetoothTests", dependencies: ["SwitchLinkBluetooth"]),
    ]
)
