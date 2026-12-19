# Apple APIs research notes (SwitchLink)

Collected 2026-12-19. Sources: Apple documentation JSON backing developer.apple.com/documentation (same content as the rendered pages; the rendered pages are JS-only and could not be read by WebFetch, so I read `https://developer.apple.com/tutorials/data/documentation/<path>.json`), plus Apple Developer Forums threads answered by Apple staff (labelled FORUM: not official docs, but Apple-authored). Anything not confirmed is marked UNCONFIRMED.

## 1. CoreHID (virtual device)

- Framework: CoreHID, macOS 15.0+ only (no other platform listed). https://developer.apple.com/documentation/corehid
- Overview text: can "emulate a device connected to the system, such as a virtual game controller, and send input to other apps without physical hardware."
- `HIDVirtualDevice`: actor, macOS 15.0+. "emulates a HID device connected to the system" and "the system treats the device as any other external peripheral". https://developer.apple.com/documentation/corehid/hidvirtualdevice
  - Created from `HIDVirtualDevice.Properties`; `descriptor` (raw HID report descriptor `Data`) and `vendorID` are mandatory. Optional: productID, transport, product, manufacturer, modelNumber, versionNumber, serialNumber, uniqueID, locationID, localizationCode, extraProperties. https://developer.apple.com/documentation/corehid/hidvirtualdevice/properties
  - `init?(properties:)` returns an inactive device; call `activate(delegate:)` (async) before use. `dispatchInputReport(data:timestamp:)` sends input reports. `HIDVirtualDeviceDelegate` handles Set Report / Get Report requests from system clients. Doc article "Creating virtual devices" https://developer.apple.com/documentation/corehid/creatingvirtualdevices (example is a keyboard; no gamepad example).
  - Consumers: `HIDDeviceClient` / `HIDDeviceManager` (macOS 15) can see the device, "could be received by a HIDDeviceClient listening ... in other apps".
- Entitlement `com.apple.developer.hid.virtual.device`: documented as Boolean, macOS 10.15, abstract "indicates whether the driver creates a virtual HID device" (the doc page body has no further detail; it is listed under HIDDriverKit). https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.hid.virtual.device
- FORUM (DTS engineer Kevin Elliott), https://developer.apple.com/forums/thread/820708 : "Both DriverKit and Core HID require restricted entitlements"; Virtual Core HID "does not currently have a development variant" (he was trying to get one); requires the paid developer program; entitlement requirement is intentional (security); CoreHID is recommended over DriverKit because it is "a standard user space API"; these two are "the only options that will allow you to create a 'true' HID device". Disabling SIP/AMFI is the only dev workaround (not recommended).
- FORUM, https://developer.apple.com/forums/thread/840311 : the portal's Capability Requests has an entry "HID Virtual Device - com.apple.developer.hid.virtual.device" (per the poster, status "Submitted", no documented procedure). DTS: CoreHID virtual device exists mainly so people don't need DEXTs; the CoreHID entitlement does nothing inside a DEXT; the older `com.apple.developer.driverkit.family.hid.virtual.device` doc page says "To request ... contact/request/system-extension" (https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.driverkit.family.hid.virtual.device) but a forum reply calls it defunct. UNCONFIRMED how/when Apple approves the CoreHID entitlement for a given team.
- FORUM, https://developer.apple.com/forums/thread/822647 : creating a `HIDVirtualDevice` triggers the Accessibility (TCC) prompt; DTS says this is tied to keyboard/mouse/touchpad-type devices, not general HID, and may change; apps needing Accessibility are generally not eligible for the Mac App Store; one sandboxed app using it was accepted on a personal account and rejected on a company account. UNCONFIRMED whether a pure gamepad descriptor avoids the prompt.
- Visible system-wide? Apple docs say other apps' `HIDDeviceClient` can see it. For game apps (GameController, SDL): FORUM https://developer.apple.com/forums/thread/812774 (Apple frameworks engineer "Justin", accepted answer): "There are some existing checks in the OS game controller support to ignore virtual HID devices, specifically to prevent issues arising from looping game controller input back into the OS"; faking a controller via DriverKit/IOHIDUserDevice "may be technically possible today ... But we can't guarantee this won't break in the future". So the GameController framework (GCController) may NOT enumerate a CoreHID virtual gamepad. IOKit-HID-based consumers (SDL IOKit backend, Steam?) UNCONFIRMED but plausible. Must be tested on hardware.

## 2. IOHIDUserDevice / DriverKit

- `IOHIDUserDevice` (IOKit C API, user-space virtual HID): no public doc page reachable via the JSON API (UNCONFIRMED availability/entitlement from docs). FORUM 812774 above names it as a possible-but-unsupported way to fake a controller. UNCONFIRMED entitlement requirement for new apps; CoreHID is the DTS-recommended replacement (FORUM 820708).
- HIDDriverKit: macOS 10.15+/DriverKit 19.0+, C++ classes; `IOUserHIDDevice` is "a provider object for devices that support interactions with users", subclass to supply device description / report descriptor (`newDeviceDescription`, `newReportDescriptor`), matched via `IOKitPersonalities`. Packaged in an app that installs it via SystemExtensions. https://developer.apple.com/documentation/hiddriverkit , https://developer.apple.com/documentation/hiddriverkit/iouserhiddevice
- DriverKit entitlements: `com.apple.developer.driverkit` (macOS 10.15+, must be requested from Apple), `com.apple.developer.driverkit.transport.hid`, `com.apple.developer.driverkit.family.hid.device`, `...family.hid.eventservice`; request via Apple form; requests tied to team and must be one group per product; development-only variants and disabling checks for local testing (SIP off per "Debugging and testing system extensions"). Host app needs `com.apple.developer.system-extension.install`. https://developer.apple.com/documentation/driverkit/requesting-entitlements-for-driverkit-development
- DTS is "pretty actively against" using DriverKit for a virtual device (FORUM 822647).

## 3. System Extensions

- SystemExtensions framework macOS 10.15+. Extension lives in `Contents/Library/SystemExtensions`, filename = bundle id + `.dext`; same Team ID as app; must be Mac App Store distributed or notarized; app must be in an Applications directory; activation via `OSSystemExtensionRequest.activationRequest(forExtensionWithIdentifier:queue:)` submitted to `OSSystemExtensionManager`; removal on app deletion; `systemextensionsctl list`. Entitlement `com.apple.developer.system-extension.install` (macOS 10.15). Info.plist key `NSSystemExtensionUsageDescription`. https://developer.apple.com/documentation/systemextensions , https://developer.apple.com/documentation/systemextensions/installing-system-extensions-and-drivers
- User approval flow in System Settings (Privacy & Security): the pages above do not describe it in text I extracted. UNCONFIRMED (widely known but not verified here).

## 4. CoreBluetooth (central role)

- `CBCentralManager`: macOS 10.7+. Scan/connect/discover. https://developer.apple.com/documentation/corebluetooth/cbcentralmanager
- Scanning: pass service UUIDs; recommended; nil returns all. Background scan on iOS needs `bluetooth-central` mode (not applicable to macOS). `connect(_:options:)` never times out. https://developer.apple.com/documentation/corebluetooth/cbcentralmanager/scanforperipherals(withservices:options:)
- `maximumWriteValueLength(for:)`: macOS 10.12+; "maximum amount of data, in bytes, you can send to a characteristic in a single write type" (reflects negotiated ATT MTU). https://developer.apple.com/documentation/corebluetooth/cbperipheral/maximumwritevaluelength(for:)
- `CBL2CAPChannel`: macOS 10.13+; LE credit-based channels via PSM (streams), not raw HCI/ACL. https://developer.apple.com/documentation/corebluetooth/cbl2capchannel
- `registerForConnectionEvents`: NOT available on macOS (iOS 13+/tvOS/watchOS/visionOS only per platform list).
- `NSBluetoothAlwaysUsageDescription`: macOS 11.0+, required if app uses Bluetooth. https://developer.apple.com/documentation/bundleresources/information-property-list/nsbluetoothalwaysusagedescription
- `com.apple.security.device.bluetooth`: macOS 10.7+, sandbox hardware Bluetooth entitlement (enable App Sandbox, Hardware > Bluetooth). https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.device.bluetooth
- UNCONFIRMED from docs I opened: no public API for HCI access, connection interval/latency control from a macOS central (none seen in CBCentralManager/CBPeripheral topic lists; Apple's Bluetooth Accessory Design Guidelines govern what the peripheral may request), explicit pairing/bonding API (CoreBluetooth has none; system pairing prompt appears on access to encrypted attributes - not verified here), background behavior on macOS beyond ordinary app execution. Note a HID-over-GATT (HOGP) controller already bonded as a system HID device may be claimed by the OS and hidden from CoreBluetooth - UNCONFIRMED.

## 5. GameController framework

- macOS 10.9+; `GCController` real/virtual/snapshot. https://developer.apple.com/documentation/gamecontroller/gccontroller . Profiles: extendedGamepad, GCDualShockGamepad, GCXboxGamepad, GCDualSenseGamepad, microGamepad; also `motion`, `haptics`, `light`, `battery`.
- `GCController.supportsHIDDevice(_:)` macOS 11.0+: tells if the framework supports a given IOHIDDevice (then use GC instead of IOKit).
- `shouldMonitorBackgroundEvents` macOS 11.3+, default false (no input forwarded when not frontmost on macOS 11.3+).
- `GCVirtualController`: iOS 15 / iPadOS 15 / Mac Catalyst 15 only; on-screen touch controls inside your own app; not a macOS system-wide virtual gamepad. https://developer.apple.com/documentation/gamecontroller/gcvirtualcontroller
- Supported controller list (Switch 2 Pro included?): the overview names DualShock 4, DualSense, Xbox, MFi etc. Nintendo Switch Pro Controller / Switch 2 Pro support in GCController: UNCONFIRMED (not in pages opened).
- macOS 14 HID emulation layer: GC-supported controllers get a synthetic HID device (emulating Xbox 360 wired controller) for IOKit-HID apps; disabled by default, per-game "Increase controller compatibility" switch; property `GCSyntheticDevice` / `kIOHIDGCSyntheticDeviceKey`. https://developer.apple.com/documentation/gamecontroller/understanding-game-controller-backward-compatibility
- FORUM 812774: no macOS virtual-controller framework; OS ignores virtual HID devices in game controller support; exclusive capture of a physical controller is doubtful.

## 6. App Sandbox / distribution

- `com.apple.security.app-sandbox` macOS 10.7+. Bluetooth hardware entitlement above. USB: `com.apple.security.device.usb`. Sandboxed app creating HIDVirtualDevice exists (FORUM 822647) but Mac App Store acceptance uncertain (Accessibility prompt).
- Notarization: required for Developer ID software built after June 1, 2019 (macOS 10.15+); use `notarytool` (altool/Xcode 13 notarization closed 2023-11-01); staple ticket; can notarize apps, disk images, pkgs. https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution . Developer ID signing page not read: UNCONFIRMED details.
- Restricted entitlements (hid.virtual.device, driverkit) need a provisioning profile from a paid Apple Developer Program team (FORUM 820708).

## 7. SwiftData / Swift 6

- SwiftData: macOS 14.0+ (iOS 17). https://developer.apple.com/documentation/swiftdata
- Swift 6 language mode enables strict concurrency checking (data-race safety at compile time). https://developer.apple.com/documentation/swift/adoptingswift6 . Swift 6 requires Xcode 16+ (not verified in the opened page: UNCONFIRMED). CoreHID types are actors and use async APIs (fits Swift concurrency).

## 8. How other apps read controllers (not Apple-official)

- SDL macOS: legacy IOKit HID backend (`src/joystick/darwin/SDL_sysjoystick.c`); since ~2020 (macOS 11) also a GameController-framework backend (`SDL_JOYSTICK_MFI`) with code to avoid listing the same controller twice. Source: SDL commit "Fixed bug 5355 - Add GameController Framework support to macOS" (https://skia.googlesource.com/third_party/sdl/+/d3cd26c685f64c2e16fedee4734201c8b794931e).
- Steam, Dolphin, RetroArch, OpenEmu: UNCONFIRMED here (no official docs fetched). Dolphin/RetroArch are believed to use SDL/IOKit HID and/or GameController; Steam Input mechanism not verified.

## Key answers

1. CoreHID (macOS 15+) can publish a virtual HID device that IOKit/CoreHID clients system-wide can see. Documented. Whether GCController-based games see it: Apple says the game controller stack ignores virtual HID devices, so likely not; UNCONFIRMED by test.
2. Entitlement: `com.apple.developer.hid.virtual.device` (restricted, requested via the Developer portal's Capability Requests; no dev variant; paid program). DriverKit path needs `com.apple.developer.driverkit` + transport/family entitlements + `com.apple.developer.system-extension.install`, approved by Apple. Expect the Accessibility prompt.
