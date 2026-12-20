// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SwitchLink",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "SwitchLinkBluetooth", targets: ["SwitchLinkBluetooth"]),
        .library(name: "SwitchLinkProtocol", targets: ["SwitchLinkProtocol"]),
        .library(name: "SwitchLinkInput", targets: ["SwitchLinkInput"]),
        .library(name: "SwitchLinkHID", targets: ["SwitchLinkHID"]),
        .executable(name: "switchlink-poc", targets: ["switchlink-poc"]),
        .executable(name: "SwitchLinkApp", targets: ["SwitchLinkApp"]),
    ],
    targets: [
        // L3 Connectivity layer (BLE-001). No third-party dependencies (NFR-016).
        .target(name: "SwitchLinkBluetooth"),
        // L4 Protocol layer (PRO-001, API-001 §4.2). Depends on L3 only through the `ProtocolLink` seam.
        .target(name: "SwitchLinkProtocol", dependencies: ["SwitchLinkBluetooth"]),
        // L5 Input Engine (INP-001): pure, deterministic pipeline from decoded snapshots to normalised state.
        .target(name: "SwitchLinkInput", dependencies: ["SwitchLinkProtocol"]),
        // L8 Virtual HID (HID-001): descriptor, report packing, lifecycle and the backend seam. The only
        // component that touches CoreHID; everything above it is backend independent.
        .target(name: "SwitchLinkHID", dependencies: ["SwitchLinkInput"]),
        // PoC-BT-01 harness (ROADMAP-001 P1). Throwaway-quality; not part of the shipped app.
        .executableTarget(
            name: "switchlink-poc",
            dependencies: ["SwitchLinkBluetooth", "SwitchLinkProtocol", "SwitchLinkInput", "SwitchLinkHID"],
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
        // First SwiftUI front end (UI-001 §5.1-5.3, 5.8 subset). Runs with `swift run SwitchLinkApp`.
        .executableTarget(
            name: "SwitchLinkApp",
            dependencies: ["SwitchLinkBluetooth", "SwitchLinkProtocol", "SwitchLinkInput", "SwitchLinkHID"],
            exclude: ["Info.plist"],
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-sectcreate", "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist", "-Xlinker", "Sources/SwitchLinkApp/Info.plist",
                ])
            ]
        ),
        .testTarget(name: "SwitchLinkHIDTests", dependencies: ["SwitchLinkHID", "SwitchLinkInput"]),
        .testTarget(name: "SwitchLinkBluetoothTests", dependencies: ["SwitchLinkBluetooth"]),
        .testTarget(name: "SwitchLinkInputTests", dependencies: ["SwitchLinkInput", "SwitchLinkProtocol"]),
        .testTarget(name: "SwitchLinkProtocolTests", dependencies: ["SwitchLinkProtocol", "SwitchLinkBluetooth"]),
    ]
)
