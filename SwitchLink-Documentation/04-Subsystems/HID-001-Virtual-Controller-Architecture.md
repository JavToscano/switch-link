# HID-001 Virtual Controller Architecture

| Field | Value |
|---|---|
| Document ID | HID-001 |
| Title | Virtual Controller Architecture (Layer L8 Device Integration; subsystem VH) |
| Version | 1.0-draft |
| Status | Draft / PROVISIONAL (architecture decision pending PoC-VH-01, PoC-VH-02, PoC-VH-03) |
| Owner role | Systems Engineer (Device Integration) |
| Related docs | [SDD-001](../01-Architecture/SDD-001-System-Architecture.md), [ADR-001](../01-Architecture/ADR-001-Architecture-Decisions.md) (ADR-006, ADR-007, ADR-010), [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [INP-001](./INP-001-Input-Engine-Specification.md), [HAP-001](./HAP-001-Haptics-Engine-Specification.md), [MOT-001](./MOT-001-Motion-Engine-Specification.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md), [REL-001](../07-Operations/REL-001-Release-and-Distribution.md), [TST-001](../06-Engineering/TST-001-Testing-Strategy.md), [RISK-001](../07-Operations/RISK-001-Risk-Register.md), [ROADMAP-001](../07-Operations/ROADMAP-001-Development-Roadmap.md) |
| Validation status | UNVALIDATED. All platform behavior beyond what Apple documents is UNCONFIRMED and must be established by the PoCs in §14. Confidence labels: DOCUMENTED (Apple documentation), FORUM (Apple-authored forum answer, not official documentation), UNCONFIRMED (no evidence yet). |

---

## 1. Purpose and Position in the Architecture

The virtual controller is the module that turns SwitchLink from "a Bluetooth reader" into "a gamepad for macOS". It republishes the processed controller state (INP-001, optionally MOT-001) as a standard HID gamepad that other software can consume, and forwards output reports (rumble requests) back to the haptics engine.

It is the highest-risk component of the product. The reasons, all from the research evidence, are:

1. The only supported ways to create a "true" HID device on macOS require restricted Apple entitlements with an undocumented approval process (FORUM thread 820708, thread 840311).
2. The OS game controller stack (GameController framework) has checks that ignore virtual HID devices (FORUM thread 812774, Apple engineer).
3. Creating the virtual device may trigger the Accessibility (TCC) prompt (FORUM thread 822647), with consequences for distribution.
4. Whether Steam and emulators see the device is UNCONFIRMED.

Therefore this document (a) lays out both viable architectures, (b) defines everything that is common to both so that the rest of the system is independent of the choice, (c) defines the PoCs that will decide, and (d) states the fallback. The decision itself is ADR-006 and ADR-007 in [ADR-001](../01-Architecture/ADR-001-Architecture-Decisions.md) and remains PROVISIONAL.

### 1.1 Scope

In scope: virtual device creation, descriptor design principles, report publication, output report handling, lifecycle, sleep recovery, duplicate-event avoidance, permissions and distribution consequences, PoC plans. Out of scope: the content of input processing ([INP-001](./INP-001-Input-Engine-Specification.md)), haptics encoding ([HAP-001](./HAP-001-Haptics-Engine-Specification.md)), the Bluetooth link ([BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md)). No source code or descriptor bytes are given here: descriptor byte-level definition is deliberately deferred to an implementation artifact approved after PoC-VH-01.

### 1.2 Requirements addressed (defined in SRS-001)

| ID | Short name | Where addressed |
|---|---|---|
| FR-VH-001 | Create virtual device | §4, §5, §9, §10 |
| FR-VH-002 | Expose buttons | §9.2 |
| FR-VH-003 | Expose sticks | §9.3 |
| FR-VH-004 | Publish input events | §8, §10.3 |
| FR-VH-005 | Keep state in sync | §10.3 |
| FR-VH-006 | Handle disconnects | §10.4 |
| FR-VH-007 | Handle device removal | §10.5 |
| FR-VH-008 | Integrate with macOS | §12 |
| FR-VH-009 | Recognized by Steam | §8 (UNCONFIRMED), PoC-VH-01 |
| FR-VH-010 | Recognized by emulators | §8 (UNCONFIRMED), PoC-VH-01 |
| FR-VH-011 | Avoid duplicate events | §11 |
| FR-VH-012 | Recover from system sleep | §10.6 |
| AC-09, AC-10, AC-11, AC-14 | Acceptance: functional virtual device; Steam recognition; at least two emulators; sleep recovery | §13, §14; items that cannot be verified are documented, never marked complete |
| NFR-004, NFR-005 | Latency targets (targets, not guarantees) | §10.3, [PERF-001](../06-Engineering/PERF-001-Performance-Specification.md) |

---

## 2. Architecture Common to Both Alternatives

### 2.1 Components (Layer L8)

| Component | Responsibility |
|---|---|
| Virtual HID Manager | Owns the lifecycle of the virtual device; the only component aware of which alternative (A or B) is in use; implements the "Virtual Device Backend" interface |
| Virtual Device Descriptor | Provides the HID report descriptor and device properties from a declarative specification (§9); guarantees that descriptor and report layout can never diverge (single source of truth) |
| Input Report Publisher | Converts the normalized controller state from L5 into a report image and hands it to the backend; coalescing and rate rules (§10.3) |
| Device Lifecycle | State machine (§10.1) reacting to connectivity events and system events |
| System Integration | Observes sleep/wake, session changes, permission state (Accessibility, system extension approval) and exposes them to the UI |
| Driver Management | Alternative B only: system extension install/upgrade/removal (§5.4); present as a stub with "not applicable" status when Alternative A is used |

```mermaid
flowchart LR
    subgraph L5[L5 Input Engine]
        IE[Normalized state snapshot]
    end
    subgraph L7[L7 Haptics Engine]
        HE[Haptic request]
    end
    subgraph L8[L8 Device Integration]
        IRP[Input Report Publisher]
        VDD[Virtual Device Descriptor]
        VHM[Virtual HID Manager]
        LC[Device Lifecycle]
        SI[System Integration]
        BK{{Virtual Device Backend interface}}
        BKA[Backend A: CoreHID HIDVirtualDevice]
        BKB[Backend B: DriverKit IOUserHIDDevice via System Extension]
    end
    OS[(macOS HID stack and consumers)]
    IE --> IRP --> VHM --> BK
    VDD --> VHM
    LC --> VHM
    SI --> LC
    BK --> BKA --> OS
    BK --> BKB --> OS
    OS -- Set/Get Report --> BK
    BK --> VHM --> HE
```

Design rules:

1. The "Virtual Device Backend" interface is the isolation point: create, activate, publish report, receive output/feature report requests, invalidate. Everything above it is identical for A and B. This is the mitigation for the PROVISIONAL status of ADR-006 (the product can switch backend without touching L1-L7).
2. The backend interface is specified (names, error semantics) in [API-001](../05-Application/API-001-Internal-Interfaces.md).
3. The virtual device is created lazily after the first controller reaches `Ready` (BLE-001/PRO-001) and is never published with stale or fabricated state: the first report is always built from a real state or the neutral state (§10.2).
4. L8 never reads the Bluetooth link and never parses Nintendo reports; it only consumes L5/L6 output.
5. The loop-back guard (§11): the application's own input stack must never subscribe to the virtual device it publishes.

### 2.2 Data flow and sequence (Alternative A shown; B differs only in the backend)

```mermaid
sequenceDiagram
    autonumber
    participant L5 as Input Engine
    participant IRP as Input Report Publisher
    participant VHM as Virtual HID Manager
    participant LC as Device Lifecycle
    participant BK as Backend
    participant OS as macOS HID stack
    participant APP as Consumer (game, Steam, emulator)

    LC->>VHM: controllerReady
    VHM->>BK: create(properties, descriptor)
    BK-->>VHM: inactive device (or error SL-VH-0xx)
    VHM->>BK: activate(delegate)
    BK->>OS: register virtual device
    OS-->>APP: device appears (consumers vary, see §8)
    loop each processed input state
        L5->>IRP: normalized snapshot
        IRP->>VHM: report image
        VHM->>BK: dispatch input report + timestamp
        BK->>OS: input report
        OS-->>APP: input event
    end
    APP->>OS: Set Report (e.g. rumble request)
    OS->>BK: delegate callback
    BK->>VHM: output report bytes
    VHM->>L5: (via L2) haptic intent to HAP-001
    LC->>VHM: linkLost
    VHM->>BK: neutral report, then policy (§10.4)
```

---

## 3. Platform Facts (what is known, with provenance)

| ID | Fact | Provenance | Class |
|---|---|---|---|
| PF-01 | CoreHID is macOS 15.0+ only; `HIDVirtualDevice` is an actor that "emulates a HID device connected to the system"; "the system treats the device as any other external peripheral" | Apple documentation (corehid, hidvirtualdevice) | DOCUMENTED |
| PF-02 | `HIDVirtualDevice.Properties`: `descriptor` (raw report descriptor data) and `vendorID` are mandatory; optional: productID, transport, product, manufacturer, modelNumber, versionNumber, serialNumber, uniqueID, locationID, localizationCode, extraProperties | Apple documentation | DOCUMENTED |
| PF-03 | `init?(properties:)` returns an inactive device; `activate(delegate:)` is async and required before use; `dispatchInputReport(data:timestamp:)` sends input reports; `HIDVirtualDeviceDelegate` handles Set Report and Get Report requests from system clients | Apple documentation | DOCUMENTED |
| PF-04 | Other apps can see the device through `HIDDeviceClient` / `HIDDeviceManager` (macOS 15) | Apple documentation | DOCUMENTED |
| PF-05 | The "Creating virtual devices" article's example is a keyboard; there is no gamepad example | Apple documentation | DOCUMENTED |
| PF-06 | Entitlement `com.apple.developer.hid.virtual.device` is documented as a Boolean (macOS 10.15 listing) with abstract "indicates whether the driver creates a virtual HID device"; the page body has no further detail | Apple documentation | DOCUMENTED (thin) |
| PF-07 | Both DriverKit and Core HID require restricted entitlements; Virtual Core HID "does not currently have a development variant"; requires the paid Developer Program; entitlement requirement is intentional; CoreHID recommended over DriverKit because it is "a standard user space API"; these two are "the only options that will allow you to create a 'true' HID device"; disabling SIP/AMFI is the only development workaround (not recommended) | Apple DTS (Kevin Elliott), forum thread 820708 | FORUM |
| PF-08 | The developer portal has a Capability Requests entry "HID Virtual Device - com.apple.developer.hid.virtual.device"; no documented procedure; status "Submitted" reported by a poster; CoreHID entitlement does nothing inside a DEXT; the older driverkit.family.hid.virtual.device page mentions contacting Apple but a forum reply calls it defunct | Forum thread 840311 | FORUM |
| PF-09 | Creating a `HIDVirtualDevice` triggers the Accessibility (TCC) prompt; DTS ties it to keyboard/mouse/touchpad-type devices, not general HID, and says it may change; apps requiring Accessibility are generally not eligible for the Mac App Store; a sandboxed app using it was accepted on a personal account and rejected on a company account | Forum thread 822647 | FORUM |
| PF-10 | Whether a pure gamepad descriptor avoids the Accessibility prompt | n/a | UNCONFIRMED |
| PF-11 | "There are some existing checks in the OS game controller support to ignore virtual HID devices, specifically to prevent issues arising from looping game controller input back into the OS"; faking a controller via DriverKit/IOHIDUserDevice "may be technically possible today" but "we can't guarantee this won't break in the future" | Apple frameworks engineer, forum thread 812774 (accepted answer) | FORUM |
| PF-12 | `IOHIDUserDevice` (IOKit C API): no public documentation page reachable; availability and entitlement for new apps UNCONFIRMED; CoreHID is the DTS-recommended replacement | Notes; thread 820708 | UNCONFIRMED |
| PF-13 | HIDDriverKit (macOS 10.15+, DriverKit 19.0+): `IOUserHIDDevice` is a provider object for devices that support interactions with users; subclass supplies device description and report descriptor (`newDeviceDescription`, `newReportDescriptor`), matched via `IOKitPersonalities`; packaged in an app that installs it with SystemExtensions | Apple documentation | DOCUMENTED |
| PF-14 | DriverKit entitlements: `com.apple.developer.driverkit` (macOS 10.15+, must be requested from Apple), `...driverkit.transport.hid`, `...driverkit.family.hid.device`, `...driverkit.family.hid.eventservice`; request via Apple form; requests tied to a team, one group per product; development-only variants exist and disabling checks for local testing (SIP off) is described in "Debugging and testing system extensions"; host app needs `com.apple.developer.system-extension.install` | Apple documentation | DOCUMENTED |
| PF-15 | DTS is "pretty actively against" using DriverKit for a virtual device | Forum thread 822647 | FORUM |
| PF-16 | SystemExtensions (macOS 10.15+): extension in `Contents/Library/SystemExtensions`, filename = bundle id + `.dext`; same Team ID as the app; distributed through the Mac App Store or notarized; app must be in an Applications directory; activation via `OSSystemExtensionRequest.activationRequest(forExtensionWithIdentifier:queue:)` submitted to `OSSystemExtensionManager`; removal on app deletion; `systemextensionsctl list`; Info.plist key `NSSystemExtensionUsageDescription` | Apple documentation | DOCUMENTED |
| PF-17 | The user approval flow in System Settings (Privacy & Security) for a system extension is not described in the pages read | n/a | UNCONFIRMED |
| PF-18 | GameController (macOS 10.9+): `GCController`; `supportsHIDDevice(_:)` (macOS 11.0+) tells whether the framework supports a given `IOHIDDevice`; `shouldMonitorBackgroundEvents` (macOS 11.3+, default false) | Apple documentation | DOCUMENTED |
| PF-19 | `GCVirtualController` is iOS/iPadOS/Mac Catalyst only: on-screen controls in the app's own UI; NOT a system-wide virtual gamepad; not applicable | Apple documentation | DOCUMENTED |
| PF-20 | macOS 14 HID emulation layer: GC-supported controllers get a synthetic HID device (emulating an Xbox 360 wired controller) for IOKit-HID apps; disabled by default; per-game "Increase controller compatibility" switch; property `GCSyntheticDevice` / `kIOHIDGCSyntheticDeviceKey` | Apple documentation | DOCUMENTED |
| PF-21 | Whether GCController supports the Nintendo Switch 2 Pro Controller natively | Not in pages opened | UNCONFIRMED |
| PF-22 | SDL on macOS: legacy IOKit HID backend plus, since about macOS 11, a GameController-framework backend with code to avoid listing the same controller twice | SDL commit (Skia mirror) | FORUM-grade (third-party source) |
| PF-23 | Steam, Dolphin, RetroArch, OpenEmu: input mechanism UNCONFIRMED | n/a | UNCONFIRMED |
| PF-24 | Notarization is required for Developer ID software built after June 1, 2019; use `notarytool`; staple the ticket | Apple documentation | DOCUMENTED |
| PF-25 | Restricted entitlements (hid.virtual.device, driverkit) require a provisioning profile from a paid Developer Program team | Forum thread 820708 | FORUM |

Key consequence of PF-11 and PF-21: even a perfectly working virtual device may be invisible to every game that consumes GCController exclusively. The product must therefore be honest in its UI about which consumer classes are supported (see §8 and [UI-001](../05-Application/UI-001-User-Interface-Specification.md)).

---

## 4. Alternative A: CoreHID `HIDVirtualDevice`

### 4.1 Description

SwitchLink creates the virtual gamepad in-process (or in a helper process of the same app bundle) using CoreHID's `HIDVirtualDevice`. No kernel or driver extension is involved; the device lives as long as the creating process keeps the object active.

### 4.2 APIs used (DOCUMENTED, PF-01..PF-05)

| Need | API element |
|---|---|
| Describe the device | `HIDVirtualDevice.Properties` with `descriptor`, `vendorID`, optional `productID`, `product`, `manufacturer`, `serialNumber`, `uniqueID`, `transport`, `versionNumber`, `locationID`, `extraProperties` |
| Create | `init?(properties:)` returns an inactive device or nothing |
| Activate | async `activate(delegate:)` |
| Send input | `dispatchInputReport(data:timestamp:)` |
| Receive host requests | `HIDVirtualDeviceDelegate` (Set Report, Get Report) |
| Concurrency | The type is an actor; fits Swift 6 strict concurrency (ADR-004) |

### 4.3 Requirements on the environment

| Item | Requirement | Class |
|---|---|---|
| OS | macOS 15.0 or later | DOCUMENTED |
| Entitlement | `com.apple.developer.hid.virtual.device` (restricted) | FORUM/DOCUMENTED (thin) |
| Provisioning | Paid Developer Program team and a provisioning profile that carries the entitlement | FORUM (PF-25) |
| Approval | Requested through Capability Requests in the developer portal; process, timeline and criteria undocumented | UNCONFIRMED |
| Development variant | None ("does not currently have a development variant") | FORUM |
| Development workaround | Disable SIP/AMFI on a test machine; not recommended by DTS | FORUM |
| TCC | Accessibility prompt may appear (PF-09); for a gamepad descriptor UNCONFIRMED | UNCONFIRMED |
| Install | Standard app install; no system extension, no admin approval flow | DOCUMENTED (absence of such requirement) |
| Sandbox | A sandboxed app using it exists (forum); App Store acceptance uncertain | FORUM |
| Notarization | Required for Developer ID distribution (PF-24) | DOCUMENTED |

### 4.4 Strengths

- Standard user-space API recommended by Apple DTS over DriverKit (PF-07).
- No system extension lifecycle, no reboots, no extra user approval step for extensions.
- Native Swift concurrency model; simplest to test (a synthetic input generator can drive the device without any hardware, enabling PoC-VH-01 before the controller protocol works).
- Process-scoped lifetime: if the app exits or crashes the device disappears, a cleaner failure mode than a stale driver.

### 4.5 Weaknesses and unknowns

- Entitlement approval is not guaranteed and cannot be predicted (RISK in [RISK-001](../07-Operations/RISK-001-Risk-Register.md): "CoreHID entitlement denied or delayed").
- No development entitlement variant: iteration on a machine without relaxed security is impossible until approval is granted.
- Possible Accessibility prompt and possible Mac App Store ineligibility (PF-09).
- GameController framework likely ignores it (PF-11). Consumers using IOKit HID or CoreHID `HIDDeviceClient` may see it; unverified.
- macOS 15+ only (consistent with the project baseline).
- The device exists only while the process runs: SwitchLink must be running (menu bar / login item design in [UI-001](../05-Application/UI-001-User-Interface-Specification.md), [REL-001](../07-Operations/REL-001-Release-and-Distribution.md)).

---

## 5. Alternative B: DriverKit `IOUserHIDDevice` plus System Extension

### 5.1 Description

A DriverKit driver extension (DEXT) subclassing HIDDriverKit's `IOUserHIDDevice` supplies a report descriptor and device description; the host app installs it through SystemExtensions, and the host app feeds it input states through a private channel (a user-client interface to the driver, which would have to be designed; no Apple documentation of this channel for this use was read; UNCONFIRMED).

### 5.2 APIs and artifacts (DOCUMENTED, PF-13, PF-14, PF-16)

| Need | Element |
|---|---|
| Driver class | `IOUserHIDDevice` subclass (C++ in DriverKit), implementing `newDeviceDescription`, `newReportDescriptor`; matched via `IOKitPersonalities` in the driver Info.plist |
| Report delivery | UNCONFIRMED in the pages read how a purely virtual (non-hardware-matched) driver publishes reports; requires reading the HIDDriverKit class reference in the PoC |
| Installation | `OSSystemExtensionRequest.activationRequest(forExtensionWithIdentifier:queue:)` through `OSSystemExtensionManager`; the host app must contain the `.dext` in `Contents/Library/SystemExtensions` |
| App entitlement | `com.apple.developer.system-extension.install` |
| Driver entitlements | `com.apple.developer.driverkit`, `com.apple.developer.driverkit.transport.hid`, `com.apple.developer.driverkit.family.hid.device`, `...family.hid.eventservice` as applicable; plus the virtual-device family entitlement documented historically (`com.apple.developer.driverkit.family.hid.virtual.device`, described as defunct by a forum reply) |
| Info.plist | `NSSystemExtensionUsageDescription` |
| Diagnostics | `systemextensionsctl list` |

### 5.3 Requirements on the environment

| Item | Requirement | Class |
|---|---|---|
| OS | macOS 10.15+ for DriverKit; project baseline macOS 15+ | DOCUMENTED |
| Entitlements | Several restricted entitlements requested from Apple through a form; tied to a team; one group per product | DOCUMENTED |
| Development | Development-only variants exist; SIP-off local testing described | DOCUMENTED |
| Signing | Same Team ID for app and DEXT; Mac App Store or notarized | DOCUMENTED |
| Install location | App must be in an Applications directory | DOCUMENTED |
| User approval | System Settings approval flow; details not read | UNCONFIRMED |
| Removal | On app deletion the extension is removed | DOCUMENTED |
| Apple stance | DTS "pretty actively against" using DriverKit for a virtual device (PF-15) | FORUM |
| Compatibility claim | Faking a controller with DriverKit/IOHIDUserDevice "may be technically possible today" but not guaranteed (PF-11) | FORUM |

### 5.4 Driver Management (component sketch)

State machine for the extension: `NotInstalled -> InstallRequested -> AwaitingUserApproval -> Installed -> UpgradePending -> Removed`; failure states map to SL-VH errors (§16). The UI must explain the approval step and its location in System Settings (text to be validated on a real machine, PF-17). Version skew between app and dext is a hazard: the dext interface to the app is versioned and checked at connect time.

### 5.5 Strengths

- Creates a kernel-managed HID device node in the driver stack; potentially better visibility to IOKit-based consumers (UNCONFIRMED, must be proven in PoC-VH-03).
- Development-only entitlement variants are documented, so development is possible before final approval (PF-14), unlike Alternative A.
- Not dependent on the app process staying alive for the device node to exist (the device may persist while the dext is loaded; policy decision).

### 5.6 Weaknesses and unknowns

- Heavy restricted-entitlement set; approval per product group; approval outcome for a "virtual gamepad" use case unknown (and DTS discourages it).
- System extension install UX, approval, upgrades, uninstall, and support burden.
- C++ DriverKit code in a Swift-only product (ADR-001 allows exception only if ADR-006 selects B; NFR-001 "native architecture" remains satisfied, but language policy needs an explicit ADR consequence).
- Apple explicitly cannot guarantee the behavior will not break (PF-11).
- Debugging requires relaxed security on the test bench.
- Larger attack surface and security obligations ([SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md)).

---

## 6. Alternatives Considered and Rejected

| Alternative | Reason for rejection | Source |
|---|---|---|
| `GCVirtualController` | iOS/iPadOS/Mac Catalyst only, on-screen touch controls inside the app, not a system-wide gamepad | PF-19 |
| Direct `IOHIDUserDevice` (IOKit C API) | No public documentation; DTS recommends CoreHID as replacement; unsupported future | PF-12 |
| Third-party bridge or driver software | Violates "no bridge software" (AC-18) and NFR-016 | SRS-001 |
| Keyboard/mouse emulation through synthetic events (CGEvent) | Not a gamepad; requires Accessibility; fails FR-VH-009/010 | Not a substitute for the virtual controller (see §15, closing note) |
| Relying on GCController support for the Switch 2 Pro | Support UNCONFIRMED (PF-21); the project's goal is to be independent of it | PF-21 |
| Disabling SIP/AMFI for end users | Unacceptable for shipping product | PF-07 |

---

## 7. Comparison Table

| Criterion | A: CoreHID | B: DriverKit + System Extension |
|---|---|---|
| Minimum OS | macOS 15.0 | macOS 10.15 (DriverKit); project baseline 15+ |
| Language | Swift (actor, async) | C++ DEXT plus Swift host |
| Entitlements | `com.apple.developer.hid.virtual.device` (restricted, no dev variant) | `com.apple.developer.driverkit` + transport/family HID entitlements + `com.apple.developer.system-extension.install` (dev variants documented) |
| Approval path | Capability Requests in the developer portal; undocumented | Apple form; documented request process |
| Apple recommendation | Recommended by DTS (PF-07) | Actively discouraged for virtual devices (PF-15) |
| Install UX | Normal app | System extension approval in System Settings |
| TCC Accessibility prompt | Possible (PF-09); gamepad case UNCONFIRMED | UNCONFIRMED |
| Mac App Store | Uncertain (PF-09) | Possible in principle (extensions must be MAS or notarized), uncertain |
| Developer ID outside MAS | Likely path (ADR-010 PROVISIONAL) | Likely path |
| Development before approval | Impossible without SIP/AMFI relaxation | Possible with development entitlements |
| Visibility to HIDDeviceClient | DOCUMENTED | UNCONFIRMED but expected |
| Visibility to IOKit HID consumers (SDL IOKit backend, Steam?) | UNCONFIRMED | UNCONFIRMED, plausibly better |
| Visibility to GameController framework | Likely ignored (PF-11) | Likely ignored or "technically possible" but unguaranteed (PF-11) |
| Lifetime of device node | Process lifetime | Dext lifetime |
| Crash blast radius | App only | Driver process (user-space DriverKit; still isolated from kernel) |
| Testability without hardware | Excellent (synthetic generator) | Good once installed; slower iteration |
| Long-term Apple stance | Strategic framework | Unclear for this use |
| Complexity | Low-medium | High |

---

## 8. Consumer Compatibility Matrix (all UNCONFIRMED unless stated)

Each cell is a hypothesis to be filled by the PoCs. No cell may be marked "supported" until a dated hardware/system log exists in [TST-001](../06-Engineering/TST-001-Testing-Strategy.md).

| Consumer class | Mechanism | Expected with A | Expected with B | Evidence now | PoC |
|---|---|---|---|---|---|
| Apps using CoreHID `HIDDeviceClient` / `HIDDeviceManager` | CoreHID | Visible | Visible (expected) | DOCUMENTED for A (PF-04) | VH-01 |
| Apps using IOKit HID Manager | IOHIDManager | Likely visible | Likely visible | UNCONFIRMED | VH-01 |
| SDL (IOKit backend) | IOKit HID | Likely visible | Likely visible | UNCONFIRMED | VH-01 |
| SDL (GameController backend) | GCController | Not visible if GC ignores virtual HID | Same | PF-11, PF-22 | VH-02 |
| GameController framework games | GCController | Likely NOT visible | Likely NOT visible | PF-11 | VH-02 |
| Steam / Steam Input | Not verified | Unknown | Unknown | PF-23 | VH-01 |
| Emulators (Dolphin, RetroArch, OpenEmu, others) | SDL/IOKit/GC | Unknown per emulator | Unknown | PF-23 | VH-01 |
| Browser Gamepad API | Depends on browser's HID/GC use | Unknown | Unknown | none | VH-01 optional |
| Apple "game controller compatibility" HID emulation | GC synthetic device | Not applicable (only for GC-supported controllers) | Same | PF-20 | VH-02 |

Interpretation rule: if the dominant consumers of interest (Steam and at least two emulators) see the device through IOKit-class paths, the product satisfies AC-10/AC-11 even if GCController-only games do not; this limitation is displayed to users and documented as a known limitation, never hidden.

---

## 9. HID Descriptor and Device Design Principles

This section defines principles and a declarative specification; it contains no byte-level descriptor. Byte-level encoding is a deliverable of the implementation stage after PoC-VH-01 approval, generated from the declarative specification below so that the descriptor, report layout and publisher can never diverge.

### 9.1 Device-level properties (design parameters, PROVISIONAL)

| ID | Property | Policy |
|---|---|---|
| DP-VH-01 | Device class | Generic Desktop page, Game Pad usage, as a single top-level application collection (standard HID usage conventions; USB HID Usage Tables are the reference; URL to be verified by the implementation team: https://www.usb.org/hid, not part of the research notes) |
| DP-VH-02 | Collections | One input collection for the gamepad; no keyboard/mouse collections (avoids the keyboard/mouse-triggered Accessibility association, PF-09, and avoids OS treating the device as a pointer) |
| DP-VH-03 | Report ID | Policy: a single input report (and a single output report if haptics are exposed) with a fixed layout; whether a report ID is used is decided with the descriptor and must be consistent between `dispatchInputReport` data and descriptor (CoreHID semantic for report IDs UNCONFIRMED in the pages read) |
| DP-VH-04 | Transport property | Set via `transport` only if documented values are needed; default to leaving unset or "virtual" semantics per PoC (UNCONFIRMED) |
| DP-VH-05 | Product string | "SwitchLink Virtual Gamepad" (our branding; avoids Nintendo trademarks as the product name) |
| DP-VH-06 | Manufacturer string | "SwitchLink" |
| DP-VH-07 | Serial / uniqueID | Stable per physical controller (hash of controller identity from DATA-001) so that consumers that remember controllers by identity keep bindings across sessions; never include raw Bluetooth identifiers (privacy, SEC-001) |
| DP-VH-08 | Version number | Mapped to the descriptor schema version so consumers (and our own support tooling) can distinguish layouts |

### 9.2 Buttons (FR-VH-002)

| Principle | Rule |
|---|---|
| Representation | Individual digital buttons on the Button usage page, numbered contiguously starting at 1, one bit each, with padding to a byte boundary |
| Source set | Physical controls from INP-001: A, B, X, Y, L, R, ZL, ZR, Plus, Minus, Home, Capture, L3, R3 (14), plus optional C, GL, GR if PoC proves they exist (PRO-001 N-014) |
| Order | A stable, documented order (the "SwitchLink button order") defined once in INP-001/HID-001 declarative table; remapping by profiles (FR-IN-012) happens before the descriptor stage, so the descriptor never changes with profiles |
| Face button naming | Nintendo layout names are positional (A east, B south, X north, Y west); the virtual device exposes positions through button numbers and not through labels; a per-profile option may swap A/B and X/Y for consumers that assume Xbox layout |
| Triggers ZL/ZR | The Pro documents digital bits (PRO-001 §9.2); exposed as buttons. An optional compatibility mode may additionally expose two analog trigger axes driven by the digital state (0 or full) for consumers that expect triggers as axes. Decision after PoC-VH-01 compatibility results |
| Home / Capture | Home may be intercepted by macOS/Steam; exposing it as a button is harmless but consumers may not use it; keep exposed |
| Reserved bits | Always zero |

### 9.3 Sticks, D-pad and axes (FR-VH-003)

| Principle | Rule |
|---|---|
| Sticks | Four axes: left X, left Y, right X, right Y; each a fixed-size signed or unsigned integer with an explicit logical min/max and physical range; center value at mid-range; scale produced by INP-001 normalization (the descriptor range is a design parameter DP-VH-09, PROVISIONAL, chosen to be at least as large as the 12-bit raw source range; the raw range 0..4095 is PRO-001 STK-02, C2) |
| Y direction | Convention fixed in INP-001 (up is positive or negative); descriptor documents it; per-profile inversion happens before publishing (FR-IN-008) |
| Axis usage assignment | Standard Generic Desktop axis usages for the two sticks (which usage pairs are used influences how generic mappers such as SDL assign axes; UNCONFIRMED consumer behavior; choose the assignment most conventional for gamepads and validate in PoC-VH-01) |
| D-pad | Default: a hat switch (8 directions plus null state) on the Generic Desktop page; alternative: four additional buttons. The source provides four independent bits (PRO-001 §9.2), so opposing directions simultaneously active (an input that physical hardware prevents) must be resolved by the publisher with a documented rule (e.g. treat as neutral on that axis) |
| Deadzone/response | Applied before the descriptor stage in INP-001; the virtual device publishes the final value |
| Motion | Not part of the 1.0 gamepad descriptor (GCController motion cannot be reached through a virtual HID device; consumer support unknown); MOT-001 data stays inside SwitchLink for the Motion Lab and optional future collections. A separate HID collection for motion is a post-1.0 option (ROADMAP-001) |

### 9.4 Input and output reports

| Aspect | Principle |
|---|---|
| Input report | Fixed length; contains buttons, hat, axes; no variable fields; length is part of the descriptor spec; the publisher builds the report from one immutable snapshot (state coherence, FR-VH-005) |
| Timestamp | `dispatchInputReport` takes a timestamp (DOCUMENTED, PF-03); the publisher uses a monotonic host timestamp captured at notification arrival so that downstream latency is measurable (PERF-001) |
| Output report | If rumble from consumers is to be supported, a vendor-defined or standard output collection is declared; Set Report requests arrive at the delegate (DOCUMENTED, PF-03) and are translated to haptic intents (HAP-001). Which output report layouts consumers actually send to a non-recognized gamepad is UNCONFIRMED; rumble pass-through is therefore an optional capability, not a gate |
| Feature reports | Declared only if a PoC consumer requires them; Get Report returns a static, deterministic response |
| Descriptor immutability | The descriptor and properties are fixed for a given device instance; changing the layout requires destroy and re-create (consumers cache descriptors) |
| Versioning | Descriptor schema version recorded in DATA-001 and in version number (DP-VH-08) |

### 9.5 Virtual VID/PID policy (PROVISIONAL; decision after PoC-VH-01)

`vendorID` is mandatory (PF-02); `productID` is optional.

| Option | Description | Pros | Cons | Status |
|---|---|---|---|---|
| P1 Neutral identity | A SwitchLink-specific vendor/product identity | Honest; avoids impersonation and trademark use; avoids collision with any native OS support for real Nintendo devices; deterministic for our own recognition (loop-back guard) | Consumers with controller-database mappings keyed by VID/PID will not know it; they fall back to a generic layout or require mapping by the user (SDL/Steam behavior UNCONFIRMED) | Default candidate |
| P2 Borrow a widely supported gamepad identity | Present as a well-known gamepad VID/PID so consumers apply an existing mapping | Best out-of-the-box compatibility in principle | Impersonation of another vendor's device; trademark/legal exposure; may conflict with real devices; violates Apple/USB-IF expectations (rules UNCONFIRMED); fragile | Not adopted without legal review; documented only as an option |
| P3 Reuse the Nintendo identity (VID 0x057E, PID 0x2069, PRO-001 ID-01, ID-02) | Match what SDL/Steam may already know for the real controller (SDL knows the PID, PRO-001 ID-02) | Existing mapping for Switch 2 Pro in SDL (a USB driver exists, so mapping is for the SDL HIDAPI driver, which would try to talk to a real device and would not work against our virtual one; consumer behavior UNCONFIRMED) | Impersonation; consumers might try to initialize it with Nintendo commands and fail (SDL's driver expects the vendor interface, PRO-001 ID-05); duplicates if the real controller is also visible to another stack | Rejected as default; may be tested in PoC-VH-01 as an experiment only |

Use of a USB vendor ID that SwitchLink does not own is a legal/compliance item (USB-IF rules UNCONFIRMED here); tracked in RISK-001 (legal) and REL-001. A configurable identity override (advanced setting) is allowed so that the user may select P2/P3 for experimentation, with a visible warning.

---

## 10. Lifecycle, Synchronization, Disconnects, Sleep

### 10.1 Device Lifecycle state machine

```mermaid
stateDiagram-v2
    [*] --> Absent
    Absent --> Preparing: controller Ready AND prerequisites met
    Absent --> Blocked: prerequisite missing (entitlement, TCC, extension approval)
    Blocked --> Absent: prerequisite resolved
    Preparing --> Active: created + activated
    Preparing --> Failed: create/activate error
    Active --> Neutralized: link lost (grace period)
    Neutralized --> Active: link restored within grace
    Neutralized --> Absent: grace expired (device removed)
    Active --> Suspended: system sleep
    Suspended --> Verifying: system wake
    Verifying --> Active: device healthy and controller Ready
    Verifying --> Preparing: device invalid, controller Ready
    Verifying --> Absent: controller not available
    Active --> Absent: user disables / app quits
    Failed --> Absent: reset
```

### 10.2 Initial and neutral state

Every report published when no real data is available is the neutral report: all buttons released, hat at null state, sticks at center, triggers released. The neutral report is mandatory (a) immediately after activation before the first real snapshot, (b) when the controller link is lost, (c) before removal and (d) after wake before any real input is accepted. This prevents stuck buttons in consumers.

### 10.3 Publishing policy (FR-VH-004, FR-VH-005)

1. Single producer: one publisher task per device; reports are sequenced; no concurrent `dispatch` calls.
2. Snapshot coherence: each report is generated from one immutable snapshot of buttons, sticks, hat.
3. Event-driven with coalescing: publish when the state changed from the last published state; if multiple snapshots arrive faster than the publish path, only the latest is published (latest-wins; releases are never lost because the snapshot carries state, not edges).
4. Optional low-rate refresh of the unchanged state is a design option (some consumers expect periodic reports); decide after PoC-VH-01; default off.
5. Stuck-input defense: if INP-001 reports "stale" (no input for a configured time while the link claims to be alive) the publisher outputs the neutral report and raises SL-VH diagnostics.
6. Latency accounting: the publisher records host arrival timestamp (from BLE-001) and publish time to compute internal processing latency (target P95 < 10 ms, a TARGET not a guarantee; end-to-end < 20 ms is environment-dependent). Whether `dispatchInputReport` meets these targets is measured in PoC-VH-01 and published in PERF-001.
7. Back-pressure: if the backend rejects or delays a dispatch, the publisher skips to the newest state and increments a counter (SL-VH diagnostics) rather than queuing.

### 10.4 Disconnect handling (FR-VH-006)

| Phase | Action |
|---|---|
| T0 link lost | Immediately publish neutral report |
| Grace period (provisional design parameter, user-configurable) | Keep the virtual device present so games do not see a controller removal on a brief radio dropout; reconnection per BLE-001 §11.2 |
| Reconnected within grace | Re-run protocol initialization; resume publishing after first valid snapshot; no re-creation |
| Grace expired | Remove the virtual device (invalidate); UI shows disconnected; reconnect creates a new instance |
| User disconnect | Neutral then immediate removal (no grace) |

Whether consumers behave better with "device persists but is idle" versus "device disappears" is UNCONFIRMED and part of PoC-VH-01 experiments; the grace period is a policy parameter precisely so it can be tuned (including zero).

### 10.5 Removal and invalidation (FR-VH-007)

Removal requests come from: user toggling the virtual controller off, controller forgotten, grace expiry, app termination, backend error, system extension removal (B). Removal order: neutral report, stop publisher, deactivate/invalidate backend object (A) or close the user-client connection (B), update lifecycle state, notify consumers via the OS (automatic). Removal must be idempotent. On application termination, removal is performed in the termination path; if the process dies abnormally, Alternative A device vanishes with the process, Alternative B's dext may linger and must tolerate an absent client (recover on next launch, SL-VH error if stale state is found).

### 10.6 Sleep and wake (FR-VH-012)

Facts: what happens to a `HIDVirtualDevice` across system sleep is UNCONFIRMED (no documentation read). Design therefore assumes nothing and verifies:

1. On sleep notification: publish neutral, mark `Suspended`, stop the publisher, let BLE-001 §13 treat the link as lost.
2. On wake: enter `Verifying`: check the backend object health by attempting a harmless operation defined in the backend interface (for example a neutral report dispatch and checking the error result); and check whether the device is still enumerated through a CoreHID `HIDDeviceManager` query when A is used (DOCUMENTED capability of clients, PF-04; use for self-check only, and exclude our own loop-back from the input pipeline).
3. If the device is gone or errors: re-create from the descriptor specification (cheap in A; in B re-open the user-client connection and, if the dext is not loaded, report SL-VH-0xx).
4. Do not publish real input until the controller returns to `Ready` (BLE-001) and one valid snapshot arrives.
5. The test for sleep recovery (TC-VH-012, AC-14) runs on hardware with real sleep/wake cycles; passing is required before the criterion is marked complete.

---

## 11. Duplicate Event Avoidance (FR-VH-011)

"Duplicate events" means a consumer receiving the same physical action more than once (through two device nodes) or receiving a self-induced loop. Sources and mitigations:

| ID | Source of duplication | Mitigation (design) | Verification |
|---|---|---|---|
| DUP-01 | Loop-back: SwitchLink consuming its own virtual device through HID (for example in the Input Tester) | The Input Tester consumes L5 state, never an HID client; any HID-client based self-check filters out the device by our own `uniqueID` and VID/PID; the Apple game-controller stack itself ignores virtual HID devices partly to avoid loop-back (PF-11) | TC-VH-011 |
| DUP-02 | The real controller also paired at OS level (if macOS or another stack exposes the controller as its own HID/GC device) and SwitchLink publishes a second device | Detect the presence of a system-level controller with the same identity where API allows (UNCONFIRMED); show a warning; recommend not pairing it with the OS; never auto-forward from both | PoC-VH-02, TC-VH-011a |
| DUP-03 | GC HID emulation layer (macOS 14) generating a synthetic device for GC-supported controllers (PF-20) | Not applicable to the SwitchLink virtual device unless GC supports the real controller natively (PF-21 UNCONFIRMED); if the real controller is GC-supported and paired at OS level, DUP-02 applies | PoC-VH-02 |
| DUP-04 | Two SwitchLink virtual devices (e.g. after fast reconnect, process restart, extension plus app) | Single-instance guard (lifecycle state), deterministic `uniqueID`, invalidate before create, for B: one dext instance per host | TC-VH-011b |
| DUP-05 | Consumers that enumerate the same device through two backends (SDL IOKit + GameController) | SDL has code to avoid listing the same controller twice (PF-22); our responsibility: consistent identity properties across APIs (same VID/PID/serial) | PoC-VH-01 (SDL test) |
| DUP-06 | Re-publishing an unchanged state and some consumers interpreting each report as an edge | Event-driven coalescing publishes only on change (§10.3); no periodic refresh by default | TC-VH-004 |
| DUP-07 | Repeated button edge after reconnect (state replay) | After reconnection the first published snapshot is compared with the neutral report; transitions are derived from state, not replayed | TC-VH-006 |

---

## 12. Permissions, Entitlements, Signing, Notarization, Sandbox, Installation

### 12.1 Summary matrix

| Topic | Alternative A | Alternative B |
|---|---|---|
| Restricted entitlement | `com.apple.developer.hid.virtual.device` | `com.apple.developer.driverkit` + HID transport/family; app: `com.apple.developer.system-extension.install` |
| Provisioning profile | Needed; team must be approved | Needed for app and dext |
| Info.plist usage strings | `NSBluetoothAlwaysUsageDescription` for BLE (macOS 11+, DOCUMENTED); Accessibility description UNCONFIRMED | Same, plus `NSSystemExtensionUsageDescription` |
| Sandbox | Possible (a sandboxed app using it exists, PF-09); needs `com.apple.security.device.bluetooth` for BLE if sandboxed | App sandbox compatibility with system extension installation UNCONFIRMED |
| Hardened runtime and notarization | Notarization required for Developer ID (PF-24); hardened runtime requirement is general Apple practice and UNCONFIRMED in the research notes, verify in REL-001 | Same; dext signed with same Team ID |
| Mac App Store | Doubtful (Accessibility prompt rule, PF-09) | Doubtful |
| Distribution | Developer ID outside MAS likely (ADR-010 PROVISIONAL) | Developer ID outside MAS likely |
| Install location | Any (Applications recommended) | Must be in an Applications directory (PF-16) |
| First-run permission steps | Bluetooth permission; possibly Accessibility | Bluetooth permission; system extension approval; possibly reboot-free |
| Uninstall | Delete app | Delete app removes extension (PF-16); stale approval records possible (UNCONFIRMED) |

### 12.2 Entitlement acquisition process (action plan, not yet executed)

1. Confirm a paid Developer Program team exists and is the final signing team ([REL-001](../07-Operations/REL-001-Release-and-Distribution.md)).
2. Submit the "HID Virtual Device" Capability Request for the app identifier (PF-08). Record the date, request text, status, and any reply in [RISK-001](../07-Operations/RISK-001-Risk-Register.md) risk "entitlement approval".
3. In parallel prepare the DriverKit entitlement request (one group per product) only if PoC-VH-01 outcome or the approval status justifies it (cost: Apple review, per team).
4. Until approval: all development of the virtual device runs only on a dedicated test machine with SIP/AMFI relaxed (PF-07), explicitly never on a machine that will hold permanent state and never in CI; this is a development-only expedient, documented in [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md) as an accepted risk with compensating controls.
5. The architecture MUST keep L1-L7 functional without the virtual device (diagnostic mode, input tester) so that the project can progress while approval is pending.

### 12.3 Privacy and security notes

The virtual device can inject input into every consumer; therefore: no network-triggered injection, no external API to dispatch reports, the report source is only the L5 pipeline, and the device exists only while a verified controller session is active. See [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md).

---

## 13. Decision Criteria (for ADR-006 / ADR-007 / ADR-010)

### 13.1 Gating criteria

| ID | Criterion | Applies to | Pass means |
|---|---|---|---|
| G1 | Entitlement obtainable (or SIP-relaxed bench available for PoC) | A, B | Request accepted OR bench ready |
| G2 | Device can be created and activated without unrecoverable error | A, B | PoC step results |
| G3 | At least one independent consumer receives correct reports | A, B | VH-01 criterion V3 |
| G4 | Steam and at least two emulators recognize and operate it (AC-10, AC-11) | A, B | VH-01 criteria V5, V6 |
| G5 | Distribution path exists (Developer ID notarized, no MAS requirement) | A, B | REL-001 dry run |
| G6 | No unacceptable prompt chain for the user | A, B | UX review (Accessibility prompt acceptable? system extension approval acceptable?) |

### 13.2 Weighted preference (applied only if both A and B satisfy G1-G6)

| Factor | Weight (provisional) | Favors |
|---|---|---|
| Apple alignment and long-term stability | High | A |
| Install and support complexity | High | A |
| Consumer visibility (IOKit consumers) | High | whichever PoC shows better |
| Development velocity before approval | Medium | B (dev entitlements documented) |
| Language and security surface | Medium | A |
| Persistence of device without app | Low | B |

### 13.3 Decision rules

```mermaid
flowchart TD
    S[Start: P0 documentation complete] --> E{CoreHID entitlement available<br/>or SIP-relaxed bench?}
    E -- no and no bench --> R1[Run L1-L7 work; keep requesting; Risk escalates; ADR-006 stays PROVISIONAL]
    E -- yes --> V1[Execute PoC-VH-01]
    V1 --> Q1{V1..V6 pass?}
    Q1 -- yes --> A1[Select A. Update ADR-006/007 to Accepted. Run PoC-VH-02 for documentation of GC limits]
    Q1 -- no: creation or entitlement problem --> Q2{Is DriverKit entitlement obtainable?}
    Q1 -- no: consumers do not see it --> Q2
    Q2 -- yes --> V3[Execute PoC-VH-03]
    Q2 -- no --> F[Fallback strategy section 15]
    V3 --> Q3{VH-03 criteria pass?}
    Q3 -- yes --> B1[Select B. Update ADR-006/007; add ADR for C++ DEXT exception]
    Q3 -- no --> F
    A1 --> Z[ADR-010 distribution decision]
    B1 --> Z
```

---

## 14. Proof-of-Concept Plans

General conditions: PoCs are throwaway experiments in a separate workspace (not production code); evidence is stored as dated logs in TST-001 hardware records; the target is the production Mac (Mac Studio M5 class, Apple Silicon, macOS 15 or later) for final measurements, with any security relaxation confined to a dedicated test bench. VH-01 does not need the controller: a synthetic input generator (scripted button/axis patterns) drives the device so that the virtual device can be validated independently of PoC-BT-01.

### 14.1 PoC-VH-01: CoreHID virtual gamepad visible to IOKit, SDL, Steam, emulators

Objective: establish whether Alternative A is viable end to end. Roadmap phase: P1/P7 gate ([ROADMAP-001](../07-Operations/ROADMAP-001-Development-Roadmap.md)).

Preconditions: macOS 15+; entitlement granted OR test bench with SIP/AMFI relaxed; a descriptor specification for a gamepad per §9; Steam client and at least three emulators/SDL-based programs installed (selection recorded); SDL test utility available; a HID inspection tool and `ioreg`.

| Step | Action | Observation | Criterion ID |
|---|---|---|---|
| 1 | Create the device with P1 identity, a minimal gamepad descriptor (buttons, 4 axes, hat) | Creation result, any prompts (Accessibility), entitlement errors | V0 |
| 2 | Activate; check no error | Activation result | V1 |
| 3 | Enumerate the system HID registry and a CoreHID `HIDDeviceManager` client | Device listed with expected properties (VID, PID, product, serial, descriptor) | V2 |
| 4 | Dispatch scripted reports; read back with an independent HID client | Values equal to scripted values; latency measured | V3 |
| 5 | Run SDL's joystick test in IOKit mode and in GameController mode | Joystick listed? numbers of buttons/axes/hats; events correct | V4 |
| 6 | Open Steam; check controller list and test input | Listed and operable? Steam Input configuration reachable? | V5 |
| 7 | Test at least two emulators (and a third as spare) | Detected and operable in their input configuration UI | V6 |
| 8 | Repeat 5-7 with identity variants P3 and descriptor variants (hat vs buttons, triggers as buttons vs axes) | Matrix of results | V7 |
| 9 | Observe the Accessibility prompt behavior and whether the app functions without granting it | Prompt Y/N, device usable with/without grant | V8 |
| 10 | Sleep/wake cycle with an active device; note state | Device alive? re-create needed? | V9 |
| 11 | Process kill and relaunch | Device vanishes? duplicates? | V10 |
| 12 | Output reports: have a test client send Set Report to the device; check delegate receipt | Delegate invoked with bytes | V11 |
| 13 | 8-hour stability: continuous scripted reports at the target rate | No leaks, no errors, consumers stable (feeds NFR-008) | V12 |

Pass/fail:

| Result | Condition |
|---|---|
| PASS (A viable) | V0, V1, V2, V3 pass AND V5 (Steam) AND V6 (>= 2 emulators) AND V9 (sleep recovery achievable by re-create) AND V8 acceptable (prompt, if any, is acceptable per G6) |
| PARTIAL | V0-V3 pass but Steam or emulators fail: record which consumer classes work; run PoC-VH-03 if failures are attributable to the device being CoreHID-created (compare behavior of B) |
| FAIL | V0/V1 fail due to entitlement or API; or V2/V3 fail (device not visible to any independent client) |

Deliverables: results table per consumer, tested macOS build numbers, latency numbers, decision recommendation for ADR-006/007, updated risk entries.

#### 14.1.1 Results so far (class C1, one machine, no controller involved)

| ID | Date | Result |
|---|---|---|
| VH-R1 | 2026-12-20 | `swift run switchlink-poc virtual-device --force` on the development Mac (SIP enabled, macOS 15 or later, unsigned SwiftPM executable): the process has **no** `com.apple.developer.hid.virtual.device` entitlement (read from its own signature) and `HIDVirtualDevice(properties:)` returned nil, so V0 fails; reported as SL-VH-002. The descriptor (80 bytes, 12-byte report) was accepted by the type system but never reached the OS, so V1 to V12 are untested. This confirms PF-07 in practice: without the entitlement, or a relaxed SIP/AMFI test bench, the virtual device cannot be created. |

Implementation status (P7, commit after `0737b2b`): `Sources/SwitchLinkHID` contains the descriptor and report packing generated from one layout (17 buttons, hat, four signed 16-bit axes, no report ID, Y negated to the HID convention), the lifecycle manager with neutral-first publishing, coalescing, grace period, sleep/wake verification and re-creation, the backend seam and the CoreHID backend. The app shows the state, and a blocked state is not fatal (PO-02). Everything except the real CoreHID calls is covered by tests with a fake backend; what a consumer (SDL, Steam, emulators) does with the device remains PoC-VH-01 work and needs the entitlement.

### 14.2 PoC-VH-02: GameController visibility

Objective: determine whether GCController-based apps see the virtual device and document what happens (expected: not visible per PF-11).

| Step | Action | Observation |
|---|---|---|
| 1 | Test app prints `GCController.controllers()` and receives connect/disconnect notifications while the virtual device is active | Is a controller object created? Which profile (extended gamepad)? |
| 2 | Call `GCController.supportsHIDDevice(_:)` (macOS 11+) on the virtual device's `IOHIDDevice` | Does the framework claim support? |
| 3 | Repeat with the macOS HID emulation switch ("Increase controller compatibility", PF-20) on a game that uses IOKit | Behavior difference |
| 4 | Pair the real controller at OS level (if macOS allows) and see whether GC exposes it natively (PF-21); then run SwitchLink and check duplication (DUP-02) | Native support yes/no; duplicates yes/no |
| 5 | Run the SDL GameController backend variant and verify no double listing (DUP-05) | Result |

Pass/fail: This PoC is informational. "Pass" is defined as obtaining a conclusive answer for each question (the product does not require GCController visibility). Outcomes feed the UI limitation text and RISK-001 "CoreHID limits". If GC does show the virtual device unexpectedly, record the OS build (the behavior may be non-guaranteed per PF-11), and add a regression test.

### 14.3 PoC-VH-03: DriverKit path

Objective: determine viability of Alternative B if A fails or is blocked.

Preconditions: DriverKit entitlements requested and granted (or development-only variants) and SIP/AMFI relaxation on a test bench for development-only entitlements (PF-14); Developer Program team.

| Step | Action | Observation | Criterion |
|---|---|---|---|
| 1 | Build a minimal DEXT (IOUserHIDDevice subclass with the same gamepad descriptor) inside a host app | Builds, signs | D0 |
| 2 | Install via `OSSystemExtensionRequest`; record the approval prompt text and steps | Installed; `systemextensionsctl list` state | D1 |
| 3 | Establish an app-to-dext channel for reports (design unknown) | Reports reach the dext | D2 |
| 4 | Enumerate with IOKit and CoreHID clients | Visible with correct properties | D3 |
| 5 | Repeat consumer tests of PoC-VH-01 steps 5-7 | Same matrix | D4 |
| 6 | Upgrade/removal flows; app deletion; reboot persistence | Behavior documented | D5 |
| 7 | Sleep/wake and crash recovery | Behavior documented | D6 |
| 8 | Notarization dry run of app plus dext | Notarized and stapled | D7 |

Pass/fail: PASS if D0-D4 pass AND consumer matrix is strictly better than A on the failing classes (otherwise B has no advantage worth its cost), AND D7 passes. FAIL if entitlements are denied, the dext cannot be loaded outside development settings, or no consumer improvement results. The result updates ADR-006/007/010.

---

## 15. Fallback Strategy

| Level | Trigger | Action | Effect on acceptance criteria |
|---|---|---|---|
| F0 | Normal | Alternative A (preferred if criteria pass) | AC-09, AC-10, AC-11 verified by TC-AC-09..11 |
| F1 | A fails or is blocked, B passes PoC-VH-03 | Switch backend via the backend interface (§2.1) | Same criteria; added system extension install steps in UX and REL-001 |
| F2 | Entitlement not approved yet | Develop and ship the rest with the virtual device behind a feature flag; internal builds use the SIP-relaxed bench; keep the request open | AC-09..11 NOT complete; documented as blocked, never marked complete |
| F3 | Neither A nor B viable | Deliver SwitchLink as controller manager and diagnostic tool without a system-wide virtual gamepad (Dashboard, Input Tester, Motion Lab, Haptics Studio); optionally offer an app-level integration (no third-party bridge) | AC-09..11 documented as not achieved with evidence; product scope reduction needs a new ADR and a revised SRS (the SRS requirement is not silently dropped) |
| F4 | Virtual device works but GC-only games cannot see it | Document the known limitation and list supported consumer classes in the UI and in release notes | No change to AC-10/11 if Steam/emulators work |
| F5 | Accessibility prompt is required and unacceptable for MAS | Distribute with Developer ID outside MAS (ADR-010) | None |

Optional compatibility feature (not part of the virtual controller): keyboard/mouse mapping via synthetic events is out of 1.0 scope, requires Accessibility, and is NOT a substitute for FR-VH-009/010.

---

## 16. Error Mapping (SL-VH)

The authoritative catalogue is in [API-001](../05-Application/API-001-Internal-Interfaces.md); this is the intent list. On numbering conflict API-001 prevails.

| Code | Meaning | Typical cause | Severity | Recovery |
|---|---|---|---|---|
| SL-VH-001 | Virtual device unsupported on this macOS | macOS earlier than 15 for A | Error | Show requirement |
| SL-VH-002 | Entitlement missing or not granted | Provisioning lacks entitlement, development bench not configured | Error | Show setup instructions; feature flag off |
| SL-VH-003 | Permission required (Accessibility or equivalent) | TCC prompt denied | Error | Guide to System Settings |
| SL-VH-004 | Device creation failed | Invalid descriptor/properties | Error | Report descriptor diagnostics |
| SL-VH-005 | Device activation failed | System refused | Error | Retry, escalate |
| SL-VH-006 | Report dispatch failed | Device invalid | Warning | Recreate device |
| SL-VH-007 | Output/Set Report received but unsupported | Consumer sent an unknown output | Info | Ignore, log |
| SL-VH-008 | Device lost after wake | Sleep recovery failure | Warning | Recreate (§10.6) |
| SL-VH-009 | Duplicate device detected | DUP-02/04 | Warning | Warn, offer resolution |
| SL-VH-010 | System extension not installed or awaiting approval (B) | User has not approved | Error | Guide user |
| SL-VH-011 | System extension version mismatch (B) | App/dext skew | Error | Reinstall extension |
| SL-VH-012 | Descriptor/report layout mismatch | Programming error caught by self-test | Fatal in debug, Error in release | Abort publishing |

---

## 17. Test Hooks and Requirement Coverage

| Requirement | Test case (conventions rule) | Level | Note |
|---|---|---|---|
| FR-VH-001 | TC-VH-001 | Hardware/Integration | Create/activate |
| FR-VH-002 | TC-VH-002 | Integration | All buttons reach a reference HID client |
| FR-VH-003 | TC-VH-003 | Integration | Axis range, center, inversion |
| FR-VH-004 | TC-VH-004 | Integration/Stress | Event publication, coalescing |
| FR-VH-005 | TC-VH-005 | Integration | State coherence under fast changes |
| FR-VH-006 | TC-VH-006 | Hardware | Link loss, neutral state, grace |
| FR-VH-007 | TC-VH-007 | Integration | Removal idempotence |
| FR-VH-008 | TC-VH-008 | Hardware | System integration (properties, prompts) |
| FR-VH-009 | TC-VH-009 | Hardware | Steam |
| FR-VH-010 | TC-VH-010 | Hardware | >= 2 emulators |
| FR-VH-011 | TC-VH-011 (+011a, 011b) | Integration | §11 |
| FR-VH-012 | TC-VH-012 | Hardware | §10.6, AC-14 |
| AC-09, AC-10, AC-11 | TC-AC-09, TC-AC-10, TC-AC-11 | Hardware | Cannot be marked complete without evidence |
| AC-14 | TC-AC-14 | Hardware | |

A virtual-device test harness (synthetic generator, reference HID client, report recorder) is specified in [TST-001](../06-Engineering/TST-001-Testing-Strategy.md); it allows the L8 tests to run without the physical controller.

---

## 18. Links to Architecture Decisions

| ADR | Relationship |
|---|---|
| [ADR-006](../01-Architecture/ADR-001-Architecture-Decisions.md) CoreHID vs DriverKit | PROVISIONAL; decided by PoC-VH-01/02/03 using §13 |
| [ADR-007](../01-Architecture/ADR-001-Architecture-Decisions.md) Virtual Controller architecture | PROVISIONAL; adopts the backend-interface isolation of §2.1 regardless of A or B |
| [ADR-010](../01-Architecture/ADR-001-Architecture-Decisions.md) Distribution & permissions | PROVISIONAL; depends on entitlement approval and Accessibility behavior (§12) |
| ADR-003 CoreBluetooth | Provides link-loss semantics used in §10.4 |
| ADR-004 Swift Concurrency | CoreHID actor model fit |
| ADR-008 Internal event model | Publisher latency budget |

---

## 19. Open Questions

| ID | Question | Closed by |
|---|---|---|
| OQ-VH-01 | Entitlement approval path, criteria, timeline for a gamepad use case | Capability request (§12.2) |
| OQ-VH-02 | Does a pure gamepad descriptor trigger the Accessibility prompt | PoC-VH-01 step 9 |
| OQ-VH-03 | Which consumers see a CoreHID-created gamepad (IOKit, SDL, Steam, emulators) | PoC-VH-01 |
| OQ-VH-04 | Whether GCController ever lists the virtual device | PoC-VH-02 |
| OQ-VH-05 | Device behavior across sleep and wake | PoC-VH-01 step 10 |
| OQ-VH-06 | Semantics of report IDs and transport property in CoreHID virtual devices | PoC-VH-01 step 1 and documentation read |
| OQ-VH-07 | Report channel from app to dext (B) | PoC-VH-03 step 3 |
| OQ-VH-08 | Does macOS or GC natively support the real Switch 2 Pro (DUP-02/03) | PoC-VH-02 step 4 |
| OQ-VH-09 | Legal position of VID/PID choice | Legal review |
| OQ-VH-10 | Do Steam/emulators need a known VID/PID mapping to use the virtual device properly | PoC-VH-01 step 8 |

---

## Sources

| # | Source | URL |
|---|---|---|
| S1 | CoreHID framework | https://developer.apple.com/documentation/corehid |
| S2 | HIDVirtualDevice | https://developer.apple.com/documentation/corehid/hidvirtualdevice |
| S3 | HIDVirtualDevice.Properties | https://developer.apple.com/documentation/corehid/hidvirtualdevice/properties |
| S4 | Creating virtual devices | https://developer.apple.com/documentation/corehid/creatingvirtualdevices |
| S5 | Entitlement com.apple.developer.hid.virtual.device | https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.hid.virtual.device |
| S6 | Entitlement com.apple.developer.driverkit.family.hid.virtual.device | https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.driverkit.family.hid.virtual.device |
| S7 | Apple Developer Forums thread 820708 (DTS: CoreHID and DriverKit entitlements) | https://developer.apple.com/forums/thread/820708 |
| S8 | Apple Developer Forums thread 840311 (Capability Requests, HID Virtual Device) | https://developer.apple.com/forums/thread/840311 |
| S9 | Apple Developer Forums thread 822647 (Accessibility prompt, DriverKit stance) | https://developer.apple.com/forums/thread/822647 |
| S10 | Apple Developer Forums thread 812774 (game controller support ignores virtual HID) | https://developer.apple.com/forums/thread/812774 |
| S11 | HIDDriverKit | https://developer.apple.com/documentation/hiddriverkit |
| S12 | IOUserHIDDevice | https://developer.apple.com/documentation/hiddriverkit/iouserhiddevice |
| S13 | Requesting entitlements for DriverKit development | https://developer.apple.com/documentation/driverkit/requesting-entitlements-for-driverkit-development |
| S14 | SystemExtensions | https://developer.apple.com/documentation/systemextensions |
| S15 | Installing system extensions and drivers | https://developer.apple.com/documentation/systemextensions/installing-system-extensions-and-drivers |
| S16 | GCController | https://developer.apple.com/documentation/gamecontroller/gccontroller |
| S17 | GCVirtualController | https://developer.apple.com/documentation/gamecontroller/gcvirtualcontroller |
| S18 | Game controller backward compatibility (HID emulation) | https://developer.apple.com/documentation/gamecontroller/understanding-game-controller-backward-compatibility |
| S19 | Notarizing macOS software | https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution |
| S20 | SDL GameController framework support commit (mirror) | https://skia.googlesource.com/third_party/sdl/+/d3cd26c685f64c2e16fedee4734201c8b794931e |
| S21 | Switch 2 PID context | [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md) ID-01, ID-02 |

The Apple documentation was read through the JSON that backs developer.apple.com (rendered pages are JavaScript-only); forum threads are Apple-authored but are not official documentation and may be superseded.

## Revision History

| Version | Date | Author role | Change |
|---|---|---|---|
| 1.0-draft | 2026-12-19 | Systems Engineer | Initial architecture comparison, descriptor principles, lifecycle, PoC plans |
