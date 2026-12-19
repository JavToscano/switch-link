# GLOSSARY-001 — Technical Glossary

| Field | Value |
|---|---|
| Document ID | GLOSSARY-001 |
| Title | SwitchLink Technical Glossary |
| Version | 1.0-draft |
| Status | Draft |
| Owner role | Technical Writer |
| Related docs | [README](../README.md), [SDD-001](../01-Architecture/SDD-001-System-Architecture.md), [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md), [TST-001](../06-Engineering/TST-001-Testing-Strategy.md), [RISK-001](../07-Operations/RISK-001-Risk-Register.md) |
| Validation status | Definitions of general technical terms are standard usage. Project-specific facts defined here defer to the owning document. Where a term is tied to an unverified protocol fact, it is flagged. |

Alphabetical within each section. "Owner doc" is the document that holds the authoritative specification; the glossary does not restate it.

## 1. Wireless and Bluetooth Terms

| Term | Definition | Owner doc |
|---|---|---|
| Accelerometer | Sensor measuring proper acceleration along three axes (including gravity). In the Switch 2 Pro Controller the IMU is documented by the community as reporting acceleration at roughly +/-8 g full scale; packing over BLE is unverified (NOT FOUND). | MOT-001 |
| ATT (Attribute Protocol) | Low-level protocol of BLE that reads and writes attributes identified by 16-bit handles on a server. GATT is built on it. CoreBluetooth does not expose ATT handles to applications; only UUIDs. | BLE-001 |
| Advertisement (ADV) | Periodic broadcast packet by a BLE peripheral carrying flags, optional name, service data or manufacturer data. The Switch 2 Pro uses manufacturer data (company ID 0x0553 per one source; contradiction C1 with 0x057E). | BLE-001 |
| BLE (Bluetooth Low Energy) | Low-energy variant of Bluetooth (Bluetooth 4.0+). The Switch 2 Pro Controller is documented as BLE only, no BR/EDR, with a proprietary GATT. | BLE-001 |
| CCCD (Client Characteristic Configuration Descriptor) | GATT descriptor (0x2902) a client writes to enable notifications or indications on a characteristic. | BLE-001 |
| Central | BLE role that scans and initiates connections. SwitchLink acts as central via CoreBluetooth. | BLE-001 |
| Characteristic | GATT data element with a value, properties and optionally descriptors, identified by a UUID. | BLE-001 |
| Company ID | 16-bit Bluetooth SIG identifier at the start of manufacturer-specific advertisement data. See C1. | BLE-001 |
| Connection interval | Time between BLE connection events. The console reportedly uses 5 ms, below the 7.5 ms specification minimum (unverified). macOS does not document a way for a central application to set it. | BLE-001, PERF-001 |
| GATT (Generic Attribute Profile) | BLE framework defining services, characteristics and descriptors on top of ATT. | BLE-001 |
| HCI (Host Controller Interface) | Standard interface between a Bluetooth host stack and controller. The console reportedly sets the connection interval by a vendor HCI command. CoreBluetooth gives applications no HCI access. | BLE-001 |
| L2CAP | Logical link layer protocol; CoreBluetooth offers LE credit-based channels (`CBL2CAPChannel`) only; not used by SwitchLink in the documented design. | BLE-001 |
| MTU (Maximum Transmission Unit, ATT) | Largest ATT payload negotiated for a connection; `maximumWriteValueLength(for:)` reflects it on macOS. | BLE-001 |
| Notification | GATT server-initiated value update, enabled via the CCCD; used for input reports and command responses. | BLE-001 |
| Peripheral | BLE role that advertises and accepts connections. The controller is the peripheral. | BLE-001 |
| RSSI (Received Signal Strength Indicator) | Measure of received signal power in dBm; used for signal quality display (FR-BT-010). Value is a coarse indicator, not a calibrated distance. | BLE-001 |
| SMP (Security Manager Protocol) | BLE pairing and key distribution protocol. Documented as NOT supported by the controller: attempting standard SMP makes it drop the link (class C3). | BLE-001, SEC-001 |
| UUID (Universally Unique Identifier) | 128-bit (or 16/32-bit shorthand) identifier of services, characteristics and descriptors. Kept distinct from ATT handles throughout the documentation. | BLE-001 |
| WNR (Write Without Response) | GATT write type with no acknowledgement; used for commands and rumble data. | BLE-001 |

## 2. Input, Sensors and Haptics Terms

| Term | Definition | Owner doc |
|---|---|---|
| Axis inversion | Optional sign flip of a stick axis (FR-IN-008). | INP-001 |
| Calibration | Mapping from raw sensor or stick values to normalised ones using neutral and range data (factory or user) read from controller flash. Source locations carry contradiction C6. | INP-001, MOT-001 |
| D-pad | Directional pad; four directions, diagonals as combinations. | INP-001 |
| Deadzone | Region around stick centre in which output is forced to zero (or rescaled) to suppress noise and drift. Configurable per profile (FR-IN-005). | INP-001 |
| Drift | Slow, unintended offset in a stick's resting value or in integrated gyro output. Stick drift detection is FR-IN-009; gyro drift is handled by bias compensation and sensor fusion. | INP-001, MOT-001 |
| Effect (haptic) | Named haptic behaviour from the library: Click, Soft Impact, Heavy Impact, Explosion, Pulse, Continuous, Custom. | HAP-001 |
| Gyroscope | Sensor measuring angular velocity about three axes (documented full scale around 2000 dps for this controller by community sources; BLE packing unverified). | MOT-001 |
| HD Rumble | High-definition vibration using linear resonant actuators with independently controlled frequency and amplitude. The BLE data format is NOT FOUND (PoC-HA-01). | HAP-001 |
| IMU (Inertial Measurement Unit) | Combined accelerometer and gyroscope (and in some controllers a magnetometer). | MOT-001 |
| LRA (Linear Resonant Actuator) | Vibration actuator driven near a resonant frequency; the Pro Controller uses one per side (documented as left and right 16-byte blocks). | HAP-001 |
| Normalisation | Scaling a raw value to a standard range (sticks to -1.0..1.0). | INP-001 |
| Orientation | Estimated attitude of the controller, typically as a quaternion, computed from gyro (and accelerometer) data. | MOT-001 |
| Remapping | Reassigning a physical button to a different logical one (FR-IN-012). | INP-001 |
| Response curve | Non-linear function between stick deflection and output (FR-IN-007). | INP-001 |
| Sensor fusion | Combining accelerometer and gyroscope (and possibly magnetometer) data to obtain a more accurate orientation than either alone, for example to cancel gyro drift using gravity. | MOT-001 |
| Sensitivity | Scale factor applied to stick or motion output. | INP-001, MOT-001 |

## 3. HID, Driver and Platform Terms

| Term | Definition | Owner doc |
|---|---|---|
| CoreHID | Apple framework (macOS 15.0+) providing, among others, `HIDVirtualDevice` to emulate a HID device system-wide and clients such as `HIDDeviceClient`. Creating a virtual device requires the restricted entitlement `com.apple.developer.hid.virtual.device`. | HID-001, ADR-006 |
| DriverKit | Apple framework for writing drivers as user-space extensions (DEXTs). Its HID family provides `IOUserHIDDevice`. Requires approved DriverKit entitlements and a system extension. | HID-001, ADR-006 |
| Entitlement | Code-signing declaration granting an app a capability. "Restricted" entitlements must be approved by Apple and carried by a provisioning profile. | SEC-001, REL-001 |
| GameController (framework) | Apple framework for game controller input (`GCController`). Reportedly ignores virtual HID devices (Apple engineer statement, UNCONFIRMED by test). `GCVirtualController` is an on-screen iOS control and not applicable. | HID-001 |
| Gatekeeper | macOS security feature that checks signatures and notarisation of downloaded software. | REL-001 |
| HID (Human Interface Device) | USB/Bluetooth device class and descriptor-based data model for input devices. | HID-001 |
| HID Descriptor (report descriptor) | Binary structure describing the layout and meaning of a HID device's reports (buttons, axes). `HIDVirtualDevice` requires one. | HID-001 |
| HID report | Data packet: input (device to host), output or feature. | HID-001 |
| HOGP (HID over GATT Profile) | Standard BLE profile for HID devices. The Switch 2 Pro does **not** use it (proprietary GATT). | BLE-001 |
| IOKit HID | Legacy macOS user-space HID API used by many games and SDL. | HID-001 |
| IOUserHIDDevice | HIDDriverKit class representing a HID device in a DEXT. | HID-001 |
| Notarisation | Apple's automated malware scan of Developer ID software; required for distribution outside the App Store; ticket is stapled. | REL-001 |
| SDL | Simple DirectMedia Layer; a cross-platform library used by many games and emulators to read controllers (macOS via IOKit HID and, in recent versions, GameController). | HID-001 |
| System Extension | macOS mechanism for extensions (including DriverKit DEXTs) installed by an app through SystemExtensions and approved by the user in System Settings. | REL-001, HID-001 |
| TCC (Transparency, Consent and Control) | macOS permission system (Bluetooth, Accessibility, and others). Creating a virtual HID device may trigger the Accessibility prompt (UNCONFIRMED for gamepads). | SEC-001 |
| Virtual device | Software-created HID device that other applications treat like physical hardware. | HID-001 |

## 4. Swift and Software Terms

| Term | Definition | Owner doc |
|---|---|---|
| Actor (Swift) | Reference type that serialises access to its mutable state, preventing data races under Swift concurrency. `HIDVirtualDevice` is itself an actor. | SDD-001, ADR-004 |
| AsyncSequence | Swift protocol for asynchronous iteration of values over time (`for await`); used for event streams in the internal event model. | API-001, ADR-008 |
| Hot path | The code executed per input report from notification to publish; subject to PERF-001 budgets. | PERF-001 |
| os_signpost | Apple API to emit interval markers visible in Instruments. | PERF-001 |
| os.Logger | Apple's structured logging API; used for NFR-010. | SEC-001, API-001 |
| Sendable | Swift marker for types safe to share across concurrency domains, enforced in Swift 6 language mode. | SDD-001 |
| SwiftData | Apple persistence framework (macOS 14.0+). | DATA-001, ADR-005 |
| SwiftUI | Apple declarative UI framework. | UI-001, ADR-002 |
| Swift Concurrency | Language-level async/await, actors and structured tasks. | ADR-004 |

## 5. Project-Specific Terms

| Term | Definition | Owner doc |
|---|---|---|
| AC-nn | Acceptance criterion of release 1.0 (AC-01..AC-18). | SRS-001 |
| ADR | Architecture Decision Record, ADR-001..ADR-010; status Accepted or PROVISIONAL. | ADR-001 |
| BENCH-n | A defined hardware/OS test configuration (BENCH-1 Mac Studio M5). | QA-001, PERF-001 |
| Blocked | Test status for a case that cannot be evaluated because of hardware, entitlement or protocol gap; never counted as Passed. | TST-001, QA-001 |
| C1..C10 (research contradictions) | Numbered contradictions or inconsistencies in the source research (for example C1 company ID 0x0553 vs 0x057E, C2 input characteristic f8 vs f9, C6 user stick calibration location). Do not confuse with evidence classes C1..C4. | PRO-001 |
| Class C1 / C2 / C3 / C4 (evidence classes) | C1 verified on hardware by the project; C2 documented by a reliable source or two agreeing implementations; C3 inferred by reverse engineering (single source); C4 hypothesis pending validation. Currently nothing is C1. | PRO-001, BLE-001 |
| DBL-x | Test double identifiers (DBL-BLE, DBL-PRO, DBL-HID, DBL-CLOCK, DBL-STORE, DBL-SYS). | TST-001 |
| FR-XX-nnn / NFR-nnn | Functional / non-functional requirement identifiers; defined only in SRS-001. Subsystem codes XX: BT, PR, IN, MO, HA, DV, VH, PF. | SRS-001 |
| FX-xx | Test fixture identifiers. | TST-001 |
| NOT FOUND | Marker meaning the information was searched for in the sources and not located; the item is class C4 and listed as "Pending research". | PRO-001 |
| Level (UT/PT/HT/IT/ST) | Test levels: Unit, Protocol, Hardware, Integration, Stress. | TST-001 |
| PERF metric IDs (PM-nn), scenario IDs (SC-nn) | Metrics and scenarios in the performance specification. | PERF-001 |
| PoC | Proof of concept: PoC-BT-01, PoC-VH-01, PoC-VH-02, PoC-VH-03, PoC-HA-01, PoC-MO-01. | ROADMAP-001 |
| Provisional (decision) | An ADR or document status meaning the decision depends on an unresolved PoC or approval. ADR-006, ADR-007, ADR-010 are PROVISIONAL. | ADR-001 |
| RISK-nnn | Risk identifier in the register. | RISK-001 |
| SL-XX-NNN (SL codes) | Unified error codes: SL-BT, SL-PR, SL-IN, SL-MO, SL-HA, SL-VH, SL-DV, SL-DB, SL-SY. Catalogue in API-001 Error Model. | API-001 |
| Subsystem IDs | BT, PR, IN, MO, HA, VH, DV, PF, UI, DB, SY. | SDD-001 |
| TARGET vs VERIFIED GUARANTEE | A TARGET is a design goal; a VERIFIED GUARANTEE is a figure met on all supported configurations at a release gate. | PERF-001 |
| TC-XX-nnn | Test case; primary case of FR-XX-nnn; lettered suffix for extra cases; TC-NFR, TC-AC, TC-ST variants. | TST-001 |
| Layers L1..L9 | Presentation, Application, Connectivity, Protocol, Input, Motion, Haptics, Device Integration, Persistence. | SDD-001 |
| Wake advertisement | Advertisement pattern (wake flag in manufacturer data) used by the controller to wake or reconnect to a host (class C3). | BLE-001 |

## 6. Abbreviations

| Abbreviation | Meaning |
|---|---|
| ACK | Acknowledgement |
| BD address | Bluetooth device address |
| DEXT | DriverKit extension |
| dps | Degrees per second |
| E2E | End to end |
| FPS | Frames per second |
| FW | Firmware |
| HT | Hardware test level |
| IT | Integration test level |
| LTK | Long Term Key (used in the controller's custom pairing description; class C3) |
| MAS | Mac App Store |
| P95 | 95th percentile |
| PT | Protocol test level |
| SIP | System Integrity Protection |
| ST | Stress test level |
| UT | Unit test level |

## Sources

| # | Source | Used for |
|---|---|---|
| 1 | Project conventions (research/00-conventions.md) | Project terms and IDs |
| 2 | https://github.com/ndeadly/switch2_controller_research | Controller-specific facts (class C3) |
| 3 | https://developer.apple.com/documentation/corehid | CoreHID |
| 4 | https://developer.apple.com/documentation/hiddriverkit | DriverKit |
| 5 | https://developer.apple.com/documentation/corebluetooth | CoreBluetooth terms |
| 6 | https://developer.apple.com/documentation/gamecontroller | GameController |
| 7 | https://developer.apple.com/documentation/swiftdata | SwiftData |
| 8 | Bluetooth Core Specification (general standard usage; document not fetched for this draft) | General BLE definitions. UNCONFIRMED against current spec text |

## Revision History

| Version | Date | Author role | Change |
|---|---|---|---|
| 1.0-draft | 2026-12-19 | Technical Writer | Initial glossary |
