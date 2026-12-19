# ADR-001 Architecture Decisions

| Field | Value |
|---|---|
| Document ID | ADR-001 |
| Title | SwitchLink Architecture Decision Records |
| Version | 1.0-draft |
| Status | Draft; ADR-006, ADR-007, ADR-010 Provisional (ADR-008 Accepted, performance clause Provisional) |
| Owner role | Software Architect |
| Related docs | [SDD-001](SDD-001-System-Architecture.md), [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md), [REL-001](../07-Operations/REL-001-Release-and-Distribution.md), [RISK-001](../07-Operations/RISK-001-Risk-Register.md), [ROADMAP-001](../07-Operations/ROADMAP-001-Development-Roadmap.md) |
| Validation status | Accepted ADRs rest on documented Apple facts; Provisional ADRs depend on unconfirmed facts and name the PoC that resolves them. No decision has been validated on hardware. |

## 1. How to use this document

Each ADR has: Context, Problem, Alternatives, Decision, Justification, Consequences, Status. Status is `Accepted` or `Provisional`. A Provisional ADR states the **resolving PoC** and a **default direction** that development may follow only for work that is safe under every alternative (the "no-regret" scope). A change of a Provisional ADR to Accepted, or a reversal, is recorded in section 13 and in Revision History, and triggers updates to SRS-001/TRACE-001/RISK-001 as applicable.

Evidence classes (C1-C4) and contradiction numbers (C1..C10) used below are those of [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md).

## 2. Decision log

| ADR | Title | Status | Resolving PoC | Affects (subsystems) | Drives requirements |
|---|---|---|---|---|---|
| ADR-001 | Swift 6 and 100% native Apple stack | Accepted | - | All | NFR-001, NFR-002, NFR-016 |
| ADR-002 | SwiftUI for the presentation layer | Accepted | - | UI | NFR-003, NFR-012 |
| ADR-003 | CoreBluetooth as the BLE transport | Accepted (with documented limits) | PoC-BT-01 confirms limits in practice | BT | FR-BT-001..012 |
| ADR-004 | Swift Concurrency (actors, async streams) as the concurrency model | Accepted | - | All | NFR-003, NFR-004, NFR-008, NFR-012 |
| ADR-005 | SwiftData for persistence (+ UserDefaults for preferences) | Accepted (macOS 14+) | - | DB, PF, DV | FR-PF-*, FR-DV-006/007 |
| ADR-006 | CoreHID vs DriverKit for the virtual device | **Provisional** | PoC-VH-01, PoC-VH-03 | VH | FR-VH-*, AC-09..11 |
| ADR-007 | Virtual controller architecture (descriptor, lifecycle, publishing) | **Provisional** | PoC-VH-01, PoC-VH-02 | VH, IN, MO | FR-VH-*, FR-MO-009 |
| ADR-008 | Internal event model (typed async streams, snapshot + edge events) | Accepted; performance clause Provisional | Perf measurement (PERF-001) | PR, IN, MO, VH, UI | FR-IN-010, NFR-004 |
| ADR-009 | Profile management model | Accepted | - | PF, IN, MO, HA | FR-PF-001..008 |
| ADR-010 | Distribution, signing and permissions | **Provisional** | PoC-VH-01 (entitlement), release dry-run | SY, VH | NFR-015, AC-17, FR-VH-008 |

Status history table is in section 13.

---

## ADR-001 Swift 6 and 100% native Apple stack

**Status:** Accepted

**Context.** SwitchLink is a macOS-only product that must talk to Bluetooth LE, publish a virtual HID device and run for hours without instability. Community implementations of the controller exist as Python scripts and Objective-C++ bridges (Switch2Bridge, Joycon2forMac), which the project explicitly does not want to depend on (AC-18).

**Problem.** Choose the implementation language and platform stack.

**Alternatives.**
1. Swift 6 with Apple frameworks only.
2. Swift UI shell around a C/C++/Objective-C++ core.
3. Cross-platform runtime (Electron, React Native, Flutter, Node, Python).
4. Embed or wrap an existing bridge application.

**Decision.** Alternative 1: Swift 6 language mode, Apple frameworks only (SwiftUI, CoreBluetooth, CoreHID or DriverKit per ADR-006, SwiftData, os.Logger, XCTest). DriverKit components, if they become necessary, are the only expected non-Swift code (DriverKit is C++ based) and remain isolated in a separate system-extension target.

**Justification.** Meets NFR-001/016 and AC-18; Swift 6 strict concurrency gives compile-time data-race checking (Apple Swift 6 migration documentation); CoreHID types are actors and async, fitting Swift concurrency. Cross-platform runtimes add dependencies, latency uncertainty and signing complexity; bridges violate AC-18. Requires Xcode with Swift 6 support (exact minimum Xcode version: UNCONFIRMED in research).

**Consequences.** Apple-only talent/tooling; no code reuse on other platforms; community code (Python/ObjC++) can be consulted but not embedded. Third-party licensing: the ndeadly research repository has no license, so protocol facts are re-expressed and cited, never copied (see RISK-001).

---

## ADR-002 SwiftUI for the presentation layer

**Status:** Accepted

**Context.** Layer L1 contains Dashboard, Device Manager, Input Tester, Motion Lab, Haptics Studio, Profiles, Settings and Diagnostics (UI-001). Live views (sticks, motion, plots) need high refresh rates at low CPU cost.

**Problem.** Choose the UI technology.

**Alternatives.** (1) SwiftUI; (2) AppKit; (3) SwiftUI with AppKit islands where needed.

**Decision.** SwiftUI as primary UI framework; AppKit interop (via `NSViewRepresentable`-class bridging) only where SwiftUI cannot meet a specific requirement, each such use recorded as a design note in UI-001. MenuBarExtra and window management by SwiftUI scenes where available on macOS 15.

**Justification.** Declarative state-driven UI matches the event-stream architecture (ADR-008); less code; NFR-003 reachable with careful state throttling (live views consume down-sampled UI snapshots, see SDD-001 section 5.3). SwiftUI rendering performance for plots is not verified; the 60 FPS target is a target.

**Consequences.** View models are `@MainActor` and are the only consumers of hardware-derived state on the main actor; UI cannot call the Connectivity layer directly (NFR-012).

---

## ADR-003 CoreBluetooth as the BLE transport

**Status:** Accepted, with documented limits

**Context.** The controller is a BLE-only peripheral with a proprietary GATT service, no HID-over-GATT, and does not support standard SMP pairing (attempting it makes the controller drop the link, PRO-001 section 4, class C3). Console-side connections use a 5 ms connection interval below the 7.5 ms BLE minimum (class C3).

**Problem.** Choose how to communicate with the controller on macOS.

**Alternatives.**
1. CoreBluetooth (`CBCentralManager` / `CBPeripheral`).
2. IOBluetooth (classic framework).
3. Raw HCI / private frameworks.
4. USB (HID) instead of BLE.

**Decision.** CoreBluetooth central role. No private APIs, no HCI access. USB is out of scope for 1.0.

**Justification.** CoreBluetooth is the public supported BLE API on macOS 10.7+; `NSBluetoothAlwaysUsageDescription` (macOS 11+) and, if sandboxed, `com.apple.security.device.bluetooth` are the documented permission mechanisms. Third-party Mac projects (Switch2Bridge, Joycon2forMac) read input through CoreBluetooth-class APIs (class C2).

**Limits that the architecture must accommodate (from Apple documentation and research notes):**

| Limit | Impact | Handling |
|---|---|---|
| ATT handles are not exposed; only UUIDs | PRO-001 handle table is reference-only | Discover by UUID at runtime (FR-BT-005/006); handles never hard-coded. |
| `connect` never times out | Hung connects | SwitchLink-side timeout and cancellation (FR-BT-004). |
| `registerForConnectionEvents` not available on macOS | No OS-level reconnect wake | App-level reconnection manager with scan-based reconnect (FR-BT-009). |
| No public API found for connection interval or latency control (UNCONFIRMED in docs opened) | Latency floor outside our control | NFR-005 stays a target; PoC-BT-01 measures observed report rate. |
| No explicit pairing/bonding API; system pairing prompt behaviour on encrypted attributes not verified | Controller may drop link on SMP | PoC-BT-01 verifies whether macOS ever initiates SMP with this controller. |
| `maximumWriteValueLength` reflects negotiated MTU | Chunking of flash reads/long writes | BLE-001 defines write sizing from the queried value. |

**Consequences.** Latency and reconnect quality depend partly on the OS stack. A failed PoC-BT-01 would invalidate large parts of the product; this is RISK-001 top-severity (CoreBluetooth limits / incomplete protocol).

---

## ADR-004 Swift Concurrency as the concurrency model

**Status:** Accepted

**Context.** The system has several concurrently active producers and consumers: CoreBluetooth delegate callbacks, input notifications at high rate, command request/response, motion filtering, haptic scheduling, virtual HID dispatch (`HIDVirtualDevice` is an actor with async APIs), SwiftData persistence and the UI.

**Problem.** Choose a concurrency model that is data-race-safe and keeps the UI unblocked.

**Alternatives.** (1) Swift Concurrency (actors, `AsyncStream`, structured tasks); (2) Grand Central Dispatch queues with manual locking; (3) Combine pipelines; (4) mixed.

**Decision.** Swift Concurrency throughout, Swift 6 language mode. Isolation domains: one `@MainActor` UI domain; one actor per hardware-facing subsystem (topology in SDD-001 section 8); `CBCentralManager` bound to a dedicated serial dispatch queue supplied at creation, with delegate events bridged into the Bluetooth actor and `Sendable` value types crossing boundaries. No locks in application code; no unstructured detached tasks without a lifecycle owner.

**Justification.** Compile-time data-race diagnostics (Swift 6), compatibility with CoreHID actors, structured cancellation for disconnect/sleep handling.

**Consequences.** Actor hops add latency per stage; ADR-008 and PERF-001 define a budget and a "hot path" rule: report parsing, input processing and HID dispatch share one pipeline to limit hops. Bridge points with CoreBluetooth's callback model must be centralised in the Bluetooth Manager. Unmeasured: actor-hop cost, therefore flagged in SDD-001 open questions.

---

## ADR-005 SwiftData for persistence

**Status:** Accepted (requires macOS 14+; project baseline macOS 15+)

**Context.** The app persists known devices, profiles, calibration records, haptic presets, session/diagnostic history and preferences (DATA-001).

**Problem.** Select the persistence mechanism.

**Alternatives.** (1) SwiftData; (2) Core Data; (3) SQLite via a third-party wrapper; (4) JSON/plist files only.

**Decision.** SwiftData for structured entities (devices, profiles, calibrations, presets, sessions); `UserDefaults` for small preferences/UI state; versioned JSON for profile import/export; logs via os.Logger and bounded exported text.

**Justification.** First-party, macOS 14.0+ (Apple documentation), integrates with SwiftUI and Swift Concurrency (`ModelActor`-class isolation), no external dependency (NFR-016). Third-party SQLite wrappers violate NFR-016; plain files lack query and migration tooling.

**Consequences.** Schema versioning and migration plans are mandatory (DATA-001). SwiftData maturity risks (migration limitations) are tracked in RISK-001. Persistence is accessed only through repositories (L9) so a store replacement stays local.

---

## ADR-006 CoreHID versus DriverKit for the virtual device

**Status:** **Provisional**. Resolving PoCs: **PoC-VH-01** (CoreHID virtual gamepad visible to IOKit/SDL/Steam), **PoC-VH-03** (DriverKit path). Default direction: CoreHID.

**Context.** The product must republish the controller as a system-visible gamepad (FR-VH-001, AC-09..11). Apple documentation and DTS replies (forum threads 820708, 840311, 822647, 812774) establish:
- CoreHID `HIDVirtualDevice`: actor, macOS 15.0+, user-space, documented as emulating a device the system treats as an external peripheral; recommended by DTS over DriverKit as "a standard user space API".
- Requires restricted entitlement `com.apple.developer.hid.virtual.device`; no development variant exists; requires the paid developer program; approval process undocumented (a Capability Requests entry is reported by a forum poster).
- Creating a `HIDVirtualDevice` triggered the Accessibility (TCC) prompt in one report; whether a gamepad descriptor avoids it is unconfirmed.
- Apple frameworks engineer: OS game-controller support has checks that ignore virtual HID devices; GCController may therefore not see it. IOKit/CoreHID clients can.
- DriverKit (`IOUserHIDDevice`, HIDDriverKit) needs approved DriverKit entitlements, a system extension (SystemExtensions, user approval, must run from /Applications, notarized) and DTS is "pretty actively against" this for virtual devices.

**Problem.** Pick the mechanism to create the virtual gamepad.

**Alternatives.**
1. CoreHID `HIDVirtualDevice` (user space).
2. DriverKit `IOUserHIDDevice` system extension.
3. `IOHIDUserDevice` (IOKit C API) without a dext - availability/entitlement for new apps not confirmed in docs.
4. Keyboard/mouse event injection (CGEvent) - cannot represent a gamepad.
5. `GCVirtualController` - iOS/Mac Catalyst on-screen controller only; not applicable.

**Decision (provisional).** Plan on Alternative 1 as the default. Design the Virtual HID layer (L8) behind a `VirtualHIDBackend` abstraction so Alternative 2 can be substituted without changes above L8. Alternatives 4 and 5 are rejected. Alternative 3 is not pursued unless a PoC shows it is supported.

**Justification.** DTS recommendation, user-space safety, no system extension approval flow, easier signing. The backend abstraction contains the decision risk.

**Consequences.** Development of L8 beyond the abstraction and descriptor design is gated on PoC-VH-01. If the entitlement cannot be obtained (ADR-010) or consumers do not see the device, execute PoC-VH-03 and re-baseline NFR-002 (DriverKit/SystemExtensions available from macOS 10.15, so the baseline could be lowered, but SwiftData needs macOS 14+). Decision-change triggers: entitlement refused; Steam and emulators do not enumerate the CoreHID device; Apple deprecates or alters behaviour (Apple notes the fake-controller approach "may break in the future").

---

## ADR-007 Virtual controller architecture

**Status:** **Provisional**. Resolving PoCs: PoC-VH-01, PoC-VH-02. Detailed design: [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md).

**Context.** Beyond the backend choice, design questions remain: which HID report descriptor (which identity VID/PID, button count, axes, hat switch, triggers, optional motion), whether the device persists across controller disconnects, how output (rumble) from consumers is received (`HIDVirtualDeviceDelegate` Set/Get report), and how duplicates are avoided.

**Problem.** Define the architecture of the virtual gamepad independent of the backend.

**Alternatives.**
1. Generic HID gamepad usage page descriptor with SwitchLink-owned vendor identity.
2. Descriptor emulating a well-known controller (e.g. an Xbox-like layout) so consumers apply existing mappings.
3. Descriptor mirroring the Nintendo controller's own HID layout.

**Decision (provisional).** Define a single descriptor in HID-001 chosen by consumer recognition; default direction is Alternative 1 with a hat switch and standard gamepad usages, upgraded to Alternative 2 only if PoC-VH-01/02 shows consumers need a known layout. Identity values (VID/PID) shall not impersonate another vendor's product without legal review (RISK-001, legal/licensing). The virtual device is created when the application starts a "controller session" and persists across short controller disconnects with a neutral state published (policy to be confirmed against consumer behaviour); removed on app quit. Consumer-originated rumble reports (if any) route through the Event Dispatcher to Haptics (FR-HA-*), subject to PoC-HA-01.

**Justification.** Keeps the descriptor decision data-driven by the PoCs; avoids premature impersonation.

**Consequences.** Motion over the virtual gamepad (FR-MO-009) is optional in 1.0 and decided in HID-001. Persistence-vs-recreate policy impacts FR-VH-006/007.

---

## ADR-008 Internal event model

**Status:** Accepted; the performance clause is Provisional pending PERF-001 measurements.

**Context.** Input reports arrive as BLE notifications; multiple consumers need them: Virtual HID (lowest latency), Input Tester/UI (throttled), Motion Lab, diagnostics.

**Problem.** Define how typed data moves between layers without coupling or unbounded buffering.

**Alternatives.**
1. Typed `AsyncStream`s per data kind with explicit buffering policies; a central Event Dispatcher for control/lifecycle events.
2. Combine publishers.
3. NotificationCenter / loose notifications.
4. Delegate callbacks per consumer.
5. Direct function calls on the hot path.

**Decision.** (a) Hot data path (raw report to parsed state to processed input to HID dispatch) uses a single ordered pipeline with typed `Sendable` value snapshots and a bounded "latest state wins" policy for sampled consumers; button edges are not dropped on the hot path. (b) Lifecycle/control events (connection state, errors, profile changes, battery) flow through the Event Dispatcher as `AsyncStream`s with `Sendable` event enums. (c) The UI consumes down-sampled snapshots on the main actor. Buffer policies per stream are defined in API-001.

**Justification.** Avoids unbounded memory (NFR-007), preserves ordering, removes loose coupling (NotificationCenter), fits ADR-004.

**Consequences.** Each stream has a documented producer, consumer, buffering policy and drop semantics in API-001. **Provisional clause:** whether `AsyncStream` overhead satisfies NFR-004 is unmeasured; if PERF-001 benchmarks fail, the hot path falls back to a direct single-actor call chain (design records this fallback in SDD-001 section 8).

---

## ADR-009 Profile management model

**Status:** Accepted

**Context.** FR-PF-001..008 require profiles with deadzones, curves, sensitivity, inversion, remaps, motion and haptic settings; six default profiles; import/export; per-device active profile.

**Problem.** Decide the profile data model and application semantics.

**Alternatives.**
1. One monolithic profile record with all settings.
2. Composition: profile = references to typed sub-configurations (Input, Motion, Haptics, Mapping), each versioned.
3. Free-form key/value dictionaries.

**Decision.** Alternative 2, stored in SwiftData with a versioned schema; the *active profile* is resolved by the Configuration Manager and published as an immutable `Sendable` snapshot to the processing engines (engines never read the store directly). Default profiles (Default, Precision, Racing, Fighting, Motion Gaming, Custom) are seeded, protected from deletion, and resettable. Import/export uses a versioned JSON envelope that is validated and rejected on unknown major version. Calibration is stored separately from profiles (per physical device) because it is hardware-specific (DATA-001).

**Justification.** Testable pure engines, safe hot-reload, clear migration path.

**Consequences.** Switching profile is an atomic snapshot swap; no partial state. Per-application profile switching is deferred beyond 1.0.

---

## ADR-010 Distribution, signing and permissions

**Status:** **Provisional**. Resolving: PoC-VH-01 (entitlement behaviour) plus a release dry-run (REL-001).

**Context.** Facts from Apple documentation/forums: notarization is required for Developer ID software (via `notarytool`); the restricted entitlement `com.apple.developer.hid.virtual.device` needs a provisioning profile from a paid developer team with no development variant (workaround is disabling SIP/AMFI on a test machine, not recommended); Mac App Store acceptance is uncertain (Accessibility prompt; one sandboxed app accepted on a personal and rejected on a company account); CoreBluetooth needs `NSBluetoothAlwaysUsageDescription` and, if sandboxed, the Bluetooth hardware entitlement.

**Problem.** Choose the distribution channel, sandbox posture and permission set.

**Alternatives.**
1. Developer ID distribution outside the Mac App Store, hardened runtime, notarized, (optionally) App Sandbox.
2. Mac App Store, sandboxed.
3. Both in parallel.

**Decision (provisional).** Alternative 1 as the 1.0 target: Developer ID + notarization + stapling (NFR-015). Sandbox posture (sandboxed with Bluetooth entitlement versus hardened-runtime non-sandboxed) is to be decided during the PoC with the minimum entitlement set that works (principle of least privilege, SEC-001). Mac App Store is not a 1.0 commitment. If DriverKit is chosen (ADR-006) the host app additionally needs `com.apple.developer.system-extension.install` and the app must be run from /Applications.

**Justification.** Only route compatible with an entitlement that has no development variant and uncertain MAS acceptance. The approval path itself is the major unknown.

**Consequences.** Risk that the entitlement is not granted for the team (RISK-001 high severity); until granted, VH features can be developed against the abstraction but only exercised on a machine with relaxed security settings, which must not be used as the acceptance environment. User-facing permission prompts (Bluetooth, possibly Accessibility) are documented in UI-001/SEC-001. Notarization of a build that embeds a restricted entitlement is unverified.

---

## 13. Status history

| Date | ADR | Change | Evidence |
|---|---|---|---|
| 2026-12-19 | ADR-001..010 | Initial authoring | Research notes (apple-apis-notes, nintendo-protocol-notes) |
| (future) | ADR-006 | Provisional -> Accepted or reversed | PoC-VH-01/03 report |
| (future) | ADR-007 | Provisional -> Accepted | PoC-VH-01/02 report |
| (future) | ADR-008 | Performance clause resolved | PERF-001 benchmark |
| (future) | ADR-010 | Provisional -> Accepted | Entitlement outcome, notarization dry-run |

## Sources

| # | Source |
|---|---|
| S1 | https://developer.apple.com/documentation/corehid/hidvirtualdevice |
| S2 | https://developer.apple.com/forums/thread/820708 (DTS: restricted entitlements, no development variant, CoreHID over DriverKit) |
| S3 | https://developer.apple.com/forums/thread/840311 , https://developer.apple.com/forums/thread/822647 (capability request; Accessibility prompt; DTS stance on DriverKit) |
| S4 | https://developer.apple.com/forums/thread/812774 (OS ignores virtual HID in game-controller support) |
| S5 | https://developer.apple.com/documentation/hiddriverkit/iouserhiddevice ; https://developer.apple.com/documentation/driverkit/requesting-entitlements-for-driverkit-development ; https://developer.apple.com/documentation/systemextensions |
| S6 | https://developer.apple.com/documentation/corebluetooth/cbcentralmanager ; .../cbperipheral/maximumwritevaluelength(for:) ; https://developer.apple.com/documentation/bundleresources/information-property-list/nsbluetoothalwaysusagedescription |
| S7 | https://developer.apple.com/documentation/swiftdata ; https://developer.apple.com/documentation/swift/adoptingswift6 |
| S8 | https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution |
| S9 | https://developer.apple.com/documentation/gamecontroller/gcvirtualcontroller |
| S10 | https://github.com/ndeadly/switch2_controller_research (pairing/transport facts, class C3) |
| S11 | Local research notes: research/apple-apis-notes.md, research/nintendo-protocol-notes.md |

## Revision History

| Version | Date | Author role | Change |
|---|---|---|---|
| 1.0-draft | 2026-12-19 | Software Architect | Initial ADR-001..010 with decision log. |
