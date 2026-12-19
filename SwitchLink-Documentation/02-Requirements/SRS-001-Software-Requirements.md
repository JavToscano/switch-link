# SRS-001 Software Requirements Specification

| Field | Value |
|---|---|
| Document ID | SRS-001 |
| Title | SwitchLink Software Requirements Specification |
| Version | 1.0-draft |
| Status | Draft (requirements baseline proposed; several requirements Provisional, see section 6) |
| Owner role | Systems Engineer / Requirements Owner |
| Related docs | [SDD-001](../01-Architecture/SDD-001-System-Architecture.md), [ADR-001](../01-Architecture/ADR-001-Architecture-Decisions.md), [TRACE-001](TRACE-001-Requirements-Traceability.md), [TST-001](../06-Engineering/TST-001-Testing-Strategy.md), [QA-001](../06-Engineering/QA-001-Quality-Assurance.md), [API-001](../05-Application/API-001-Internal-Interfaces.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [RISK-001](../07-Operations/RISK-001-Risk-Register.md), [ROADMAP-001](../07-Operations/ROADMAP-001-Development-Roadmap.md) |
| Validation status | Requirements reviewed for internal consistency only. No requirement has been verified on hardware (evidence class C1 does not yet exist, see [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md)). |

## 1. Purpose and authority

This document is the **single authority** for every functional requirement (FR-*), non-functional requirement (NFR-*) and release acceptance criterion (AC-*) of SwitchLink 1.0. All other documents reference these IDs and must not redefine them. If another document contradicts this one on a requirement statement, this document wins and the other document must be corrected.

Rules applied in this document:

- Requirement statements use "shall". Targets are stated as **targets**, never as guarantees. Section 4 separates **NFR targets** from **verified guarantees**; today the verified-guarantee list is empty because no hardware verification exists.
- The primary test case of FR-XX-nnn is TC-XX-nnn; of NFR-nnn is TC-NFR-nnn; of AC-nn is TC-AC-nn (rule owned by [TST-001](../06-Engineering/TST-001-Testing-Strategy.md)). Extra cases carry a letter suffix (e.g. TC-BT-004a). The full case catalogue (level, input, expected result) lives only in TST-001; the requirement-to-everything matrix lives in [TRACE-001](TRACE-001-Requirements-Traceability.md).
- Subsystem IDs: BT, PR, IN, MO, HA, VH, DV, PF, UI, DB, SY (defined in [SDD-001 section 4](../01-Architecture/SDD-001-System-Architecture.md)).
- **Condition column** values: `Firm` (depends only on documented/controllable facts), `Conditional` (depends on a fact that is single-source, contradicted or API-unconfirmed; the requirement stands but its implementation approach may change), `Pending PoC-xx` (cannot be committed until the named proof of concept resolves it; if the PoC fails the requirement is downgraded or removed through a documented change, never silently).
- Verification methods: **T** = test (automated or scripted), **D** = demonstration on real hardware, **I** = inspection (review of artefact/config), **A** = analysis (calculation/measurement analysis).
- Priority: **Must** (needed for 1.0 acceptance), **Should** (expected; may slip with documented justification), **Could** (optional).

## 2. Product scope

### 2.1 In scope (SwitchLink 1.0)

SwitchLink is a native macOS application (Swift 6, SwiftUI) that connects a Nintendo Switch 2 Pro Controller over Bluetooth Low Energy using its own implementation of the controller's proprietary protocol, interprets its inputs (buttons, sticks, motion), drives its haptics where the protocol permits, manages profiles and diagnostics, and republishes the controller as a virtual HID gamepad so that other macOS software can consume it. See [SDD-001 section 1](../01-Architecture/SDD-001-System-Architecture.md) for vision and [ADR-001](../01-Architecture/ADR-001-Architecture-Decisions.md) for the technology decisions.

### 2.2 Out of scope (1.0)

| Item | Reason |
|---|---|
| Other controllers (Joy-Con 2, NSO GameCube, Switch 1 controllers) | Only the Pro Controller 2 (USB PID 0x2069 per PRO-001) is targeted. |
| USB (wired) transport | Product is BLE-only for 1.0; USB facts in research notes are used only as cross-reference. |
| Console pairing / wake of a Switch console, firmware update, flash writes, NFC, headset audio, charging-grip features, mouse/magnetometer features | Not required by any FR; firmware update can brick devices (PRO-001). Flash **writes** are forbidden by design (see [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md)). |
| Third-party bridge software, Electron/React Native/Flutter/Node/Python in production, cloud services | NFR-001, NFR-016, NFR-009. |
| iOS/iPadOS/Windows/Linux ports, Intel Macs | NFR-002 (Apple Silicon, macOS 15+). |
| Mac App Store distribution as a 1.0 commitment | Provisional, see ADR-010. |
| Telemetry or analytics upload | NFR-009. |

### 2.3 Assumptions

| ID | Assumption | Validation status |
|---|---|---|
| ASM-01 | The Switch 2 Pro Controller communicates over BLE using a proprietary GATT service and not HID-over-GATT. | C3 (single source, ndeadly research); validate with PoC-BT-01. |
| ASM-02 | The controller can stream input to a macOS host without console-style pairing. | C2 (claimed by two third-party projects, not tested by us); PoC-BT-01. |
| ASM-03 | CoreBluetooth exposes the needed characteristics by UUID (ATT handles are not exposed by macOS). | Platform fact; characteristic UUIDs C3. |
| ASM-04 | A CoreHID `HIDVirtualDevice` can be created by a team that is granted `com.apple.developer.hid.virtual.device`. | Entitlement approval process undocumented (ADR-010); PoC-VH-01. |
| ASM-05 | Third-party consumers (Steam, SDL-based emulators) can see a CoreHID virtual gamepad. | Unconfirmed; Apple states GameController ignores virtual HID devices. PoC-VH-01 / PoC-VH-02. |
| ASM-06 | Development and acceptance testing have access to at least one physical Switch 2 Pro Controller and a Mac Studio (M5) on macOS 15+. | Project-management assumption. |
| ASM-07 | Documented SwitchLink behaviour never depends on private Apple APIs. | Design constraint (SEC-001). |

### 2.4 User classes

| ID | User class | Needs | Primary requirements |
|---|---|---|---|
| UC-01 | Player | Plug-and-play connection, working buttons/sticks/rumble in games, auto-reconnect, profiles | FR-BT, FR-IN, FR-HA, FR-VH, FR-PF, NFR-006 |
| UC-02 | Power user / tinkerer | Calibration, deadzones, curves, remapping, motion tuning, Haptics Studio | FR-IN-004..012, FR-MO, FR-HA, FR-PF |
| UC-03 | Developer / tester | Input/Motion/Haptics test views, diagnostics, structured logs, export | FR-BT-012, FR-IN-011, FR-HA-010, NFR-010 |
| UC-04 | Maintainer (internal) | Testable architecture, firmware-compatibility tracking | NFR-012..014, FR-PR-008/009 |

## 3. Functional requirements

Column legend: **Cond.** = condition class (section 1). **Owner** = subsystem ID. **Primary TC** = primary test case ID (defined in TST-001). Rationale is deliberately short; design is in the referenced documents.

### 3.1 Bluetooth connectivity (BT) - design in [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md)

| ID | Statement | Rationale | Prio | Ver. | Primary TC | Cond. / dependency notes |
|---|---|---|---|---|---|---|
| FR-BT-001 | The system shall scan for BLE peripherals (CBCentralManager) and report discovered devices with their advertisement data. | Entry point of the connection flow. | Must | T, D | TC-BT-001 | Firm. Scanning filter: advertised service UUIDs not found in sources (PRO-001 gaps), so scan may need to be unfiltered; see BLE-001. |
| FR-BT-002 | The system shall identify a discovered peripheral as a Switch 2 Pro Controller candidate using advertisement manufacturer data. | Avoid connecting to unrelated devices. | Must | T, D | TC-BT-002 | Conditional. Company ID 0x0553 (ndeadly) vs 0x057E (Switch2Bridge) contradiction C1; PID 0x2069 inside payload (class C3). PoC-BT-01 resolves. |
| FR-BT-003 | The system shall validate the identity of a candidate using verifiable data (vendor/product identifiers in manufacturer data and, after connection, the presence of the expected GATT service and optionally firmware-info response) before treating it as a supported device. | Prevent false positives from a name match alone; advertised local name is NOT FOUND. | Must | T, D | TC-BT-003 | Conditional. Name matching alone is not sufficient (exact name unverified). Depends on FR-BT-005, FR-PR-003. |
| FR-BT-004 | The system shall establish a BLE connection to a selected supported device and report success, failure or timeout. | Core function. `connect` has no inherent timeout in CoreBluetooth, so a SwitchLink timeout is required. | Must | D | TC-BT-004 | Pending PoC-BT-01 (no hardware verification yet). |
| FR-BT-005 | The system shall discover the GATT services of a connected device by UUID and detect a missing or unexpected service set. | ATT handles are not exposed by CoreBluetooth; firmware changes the database (PRO-001 C3). | Must | T, D | TC-BT-005 | Conditional; UUIDs are C3. Handles shall never be hard-coded. |
| FR-BT-006 | The system shall discover the characteristics of the Nintendo service by UUID and resolve at runtime which input characteristic is present (primary vs fallback), per firmware. | Input characteristic differs by firmware (contradiction C2). | Must | T, D | TC-BT-006 | Conditional; PoC-BT-01. |
| FR-BT-007 | The system shall manage characteristic notification subscriptions (enable, confirm, disable) and deliver notified values to the Protocol layer in arrival order. | Input and command responses are notification-based. | Must | T, D | TC-BT-007 | Firm on mechanism; characteristic roles Conditional. |
| FR-BT-008 | The system shall detect and classify disconnections (user-initiated, link loss, controller power-off, system sleep, Bluetooth off) and notify dependent layers. | Required for VH state sync and recovery. | Must | T, D | TC-BT-008 | Firm. `registerForConnectionEvents` is not available on macOS; detection relies on delegate callbacks. |
| FR-BT-009 | The system shall automatically reconnect to a known device after an unexpected disconnect, with bounded backoff and a user-visible state. | NFR-006, AC-13. | Must | D, T | TC-BT-009 | Pending PoC-BT-01. Reconnect advertising format is C3 (host address inside payload); whether macOS reconnects without console-style pairing is unconfirmed. |
| FR-BT-010 | The system shall display the signal quality (RSSI) of discovered and connected devices, updating periodically. | Diagnostics, user feedback. | Should | T, D | TC-BT-010 | Conditional. RSSI read API on a connected peripheral not verified in research notes; treat as to-be-confirmed in BLE-001. |
| FR-BT-011 | The system shall maintain a list of multiple discovered devices and allow the user to select one, remembering known devices (see FR-DV-007). | Multi-controller environments. | Should | T, D | TC-BT-011 | Firm. 1.0 supports one active connected controller (assumption, see SDD-001 section 11). |
| FR-BT-012 | The system shall log connection events (scan start/stop, discovery, connect, disconnect, reconnect attempts, errors) in structured form. | Diagnostics, NFR-010. | Must | T, I | TC-BT-012 | Firm. Uses SL-BT codes ([API-001](../05-Application/API-001-Internal-Interfaces.md) Error Model). |

### 3.2 Nintendo protocol (PR) - design in [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md)

| ID | Statement | Rationale | Prio | Ver. | Primary TC | Cond. / dependency notes |
|---|---|---|---|---|---|---|
| FR-PR-001 | The system shall initialise the controller protocol after connection (feature selection, enable of input notifications and any required handshake) following a sequence defined in PRO-001. | Without init some data is not emitted (IMU needs feature bit 2). | Must | D | TC-PR-001 | Pending PoC-BT-01. Three init variants exist in sources (console order C3, minimal third-party C2, USB C2); which is required for Pro over BLE is unverified. |
| FR-PR-002 | The system shall encode and send protocol commands (8-byte header plus data) to the command characteristic, serialising them and tracking each pending command. | Command channel is request/response over notify. | Must | T, D | TC-PR-002 | Conditional; header semantics partly inconsistent between sources (C7). |
| FR-PR-003 | The system shall decode command responses and match them to pending commands. | Needed for calibration reads, firmware info, battery. | Must | T, D | TC-PR-003 | Conditional (C3). |
| FR-PR-004 | The system shall process input reports (report 0x09 layout and firmware variants) into typed raw-state values and forward them to the Input and Motion layers. | Core data path. | Must | T, D | TC-PR-004 | Conditional. Button/stick fields C2/C3; motion block packing NOT FOUND (PoC-MO-01). |
| FR-PR-005 | The system shall validate each received packet (length, expected report type, field ranges, counter continuity where applicable) before use. | Robustness against malformed data. | Must | T | TC-PR-005 | Firm in mechanism; exact ranges Conditional. |
| FR-PR-006 | The system shall detect invalid, truncated, out-of-sequence or unknown packets, discard them without corrupting state, and count them for diagnostics. | Stability, NFR-008. | Must | T | TC-PR-006 | Firm. |
| FR-PR-007 | The system shall manage timeouts for commands and for input-report silence and report them as protocol errors. | Detect stalled links. | Must | T | TC-PR-007 | Firm; timeout values are design decisions in PRO-001 (not source facts). |
| FR-PR-008 | The system shall identify the protocol/firmware variant of the connected controller and select a matching protocol profile. | Firmware changes the GATT layout (>= 2.0.0 per ndeadly). | Should | T, D | TC-PR-008 | Conditional (C3); depends on FR-DV-004. |
| FR-PR-009 | The system shall maintain a firmware compatibility registry that records known-good, known-different and unknown firmware versions and degrades gracefully on unknown ones. | Firmware updates are expected. | Should | T, I | TC-PR-009 | Firm in mechanism; registry content starts empty (no verified versions). |
| FR-PR-010 | The system shall recover from inconsistent protocol states (e.g. unexpected response, lost init, stale subscription) by re-initialising or reconnecting without user action where possible. | NFR-006, NFR-008. | Must | T, D | TC-PR-010 | Firm in mechanism; recovery paths depend on PoC-BT-01. |

### 3.3 Input processing (IN) - design in [INP-001](../04-Subsystems/INP-001-Input-Engine-Specification.md)

| ID | Statement | Rationale | Prio | Ver. | Primary TC | Cond. / dependency notes |
|---|---|---|---|---|---|---|
| FR-IN-001 | The system shall interpret all buttons: A, B, X, Y, L, R, ZL, ZR, Plus, Minus, Home, Capture, L3, R3 and the D-pad (4 directions), and expose the rear/extra buttons present in the report as additional inputs. | AC-03. | Must | T, D | TC-IN-001 | Conditional. Bit masks of report 0x09 are C2/C3; masks differ between report types (C4/C5) and shall not be reused across reports. |
| FR-IN-002 | The system shall interpret both analogue sticks (LX, LY, RX, RY) from the packed 12-bit values. | AC-04. | Must | T, D | TC-IN-002 | Conditional (packing C2: two implementations agree). |
| FR-IN-003 | The system shall normalise analogue stick values to a defined range using the calibration data. | Consistent downstream values. | Must | T | TC-IN-003 | Conditional (calibration layout, C6). |
| FR-IN-004 | The system shall apply stick calibration, reading factory calibration from the controller and honouring user calibration when present and valid, with a SwitchLink fallback when neither is usable. | AC-05. | Must | T, D | TC-IN-004 | Conditional. Flash addresses and user-calibration location contradict between sources (C6); read-only. |
| FR-IN-005 | The system shall support configurable deadzones (inner and outer, per stick). | Precision and drift control. | Must | T | TC-IN-005 | Firm. Controller-native deadzone values are NOT FOUND, so defaults are SwitchLink design values. |
| FR-IN-006 | The system shall support configurable sensitivity per stick. | Profile feature. | Should | T | TC-IN-006 | Firm. |
| FR-IN-007 | The system shall support configurable response curves per stick. | Profile feature. | Should | T | TC-IN-007 | Firm. |
| FR-IN-008 | The system shall support axis inversion per axis. | Profile feature. | Should | T | TC-IN-008 | Firm. |
| FR-IN-009 | The system shall detect stick drift (non-zero resting output outside tolerance) and notify the user. | Diagnostics. | Should | T, D | TC-IN-009 | Firm in mechanism; thresholds are design values. |
| FR-IN-010 | The system shall generate typed input events (state snapshots and edge events) consumable by the Virtual HID, UI and Motion layers via the internal event model (ADR-008). | Decoupling. | Must | T | TC-IN-010 | Firm; event-model performance Provisional (ADR-008). |
| FR-IN-011 | The system shall provide a visual input test (Input Tester) displaying button, stick and trigger state in real time. | AC-03/04, UC-03. | Must | D | TC-IN-011 | Firm. |
| FR-IN-012 | The system shall support remapping of buttons to other buttons or to disabled, per profile. | Profile feature. | Should | T | TC-IN-012 | Firm. |

### 3.4 Motion (MO) - design in [MOT-001](../04-Subsystems/MOT-001-Motion-Engine-Specification.md)

| ID | Statement | Rationale | Prio | Ver. | Primary TC | Cond. / dependency notes |
|---|---|---|---|---|---|---|
| FR-MO-001 | The system shall read accelerometer data from the controller. | AC-06. | Must | D | TC-MO-001 | Pending PoC-MO-01. The BLE report 0x09 motion block packing is NOT FOUND; the documented 0x12-byte layout belongs to report 0x05 (C3). |
| FR-MO-002 | The system shall read gyroscope data from the controller. | AC-06. | Must | D | TC-MO-002 | Pending PoC-MO-01. Scale values (+-8 g, +-2000 dps) documented for report 0x05 only (C3); no sensor specification is asserted by SwitchLink. |
| FR-MO-003 | The system shall apply sensor calibration (factory and user data where readable). | Accuracy. | Should | T, D | TC-MO-003 | Pending PoC-MO-01. Gyro/accel bias locations C3 (SDL); user motion calibration format NOT FOUND. |
| FR-MO-004 | The system shall estimate and compensate sensor bias (e.g. stationary calibration). | Drift reduction. | Should | T, D | TC-MO-004 | Firm in mechanism; effectiveness unverified. |
| FR-MO-005 | The system shall filter sensor noise with configurable filtering. | Quality. | Should | T | TC-MO-005 | Firm in mechanism. |
| FR-MO-006 | The system shall compute device orientation. | Motion gaming, Motion Lab. | Should | T, D | TC-MO-006 | Pending PoC-MO-01 (depends on FR-MO-001/002). |
| FR-MO-007 | The system shall fuse accelerometer and gyroscope data into a stable orientation estimate. | Orientation quality. | Should | T | TC-MO-007 | Algorithm choice is a design decision in MOT-001. |
| FR-MO-008 | The system shall support configurable motion sensitivity (per axis/profile). | Profile feature. | Should | T | TC-MO-008 | Firm. |
| FR-MO-009 | The system shall expose processed motion data to the UI (Motion Lab) and, where the virtual device format allows, to the Virtual HID layer. | AC-06. | Must | T, D | TC-MO-009 | Conditional: motion over a CoreHID gamepad descriptor is a design decision (HID-001). |
| FR-MO-010 | The system shall allow motion sensors to be disabled (stop requesting/processing IMU data). | Power/performance/privacy. | Should | T | TC-MO-010 | Firm in mechanism; feature-mask semantics C3. |

### 3.5 Haptics (HA) - design in [HAP-001](../04-Subsystems/HAP-001-Haptics-Engine-Specification.md)

| ID | Statement | Rationale | Prio | Ver. | Primary TC | Cond. / dependency notes |
|---|---|---|---|---|---|---|
| FR-HA-001 | The system shall control the controller's HD rumble actuators (left and right) over BLE. | AC-07. | Must | D | TC-HA-001 | Pending PoC-HA-01. The 16-byte BLE HD rumble format is NOT FOUND. Fallback: built-in sample playback (command 0x0A sub 0x02, C3) provides coarse feedback only and would not satisfy full HD control. |
| FR-HA-002 | The system shall encode haptic parameters into the controller's rumble data format. | Core of haptics path. | Must | T, D | TC-HA-002 | Pending PoC-HA-01. Unit tests may only assert the encoder against a format once that format is recorded in PRO-001. |
| FR-HA-003 | The system shall support configurable intensity (amplitude) with a safe upper limit. | Safety; USB reference code caps amplitude as potentially dangerous (C3). | Must | T, D | TC-HA-003 | Conditional; cap value is a SwitchLink design decision. |
| FR-HA-004 | The system shall support configurable frequency (low/high bands). | HD rumble semantic. | Should | T, D | TC-HA-004 | Pending PoC-HA-01. |
| FR-HA-005 | The system shall support creation of haptic patterns (timed sequences of intensity/frequency). | Haptics Studio. | Should | T | TC-HA-005 | Firm in mechanism. |
| FR-HA-006 | The system shall play effects from a library: Click, Soft Impact, Heavy Impact, Explosion, Pulse, Continuous, Custom. | Product feature. | Must | D | TC-HA-006 | Pending PoC-HA-01 for fidelity. |
| FR-HA-007 | The system shall interrupt a playing effect on request or on higher priority. | Control. | Must | T, D | TC-HA-007 | Firm in mechanism. |
| FR-HA-008 | The system shall manage effect priority (preemption/mixing rules defined in HAP-001). | Deterministic behaviour. | Should | T | TC-HA-008 | Firm. |
| FR-HA-009 | The system shall manage an effect queue with bounded size and defined overflow behaviour. | Avoid unbounded memory (NFR-007). | Should | T | TC-HA-009 | Firm. |
| FR-HA-010 | The system shall provide manual haptic tests (Haptics Studio) letting the user trigger effects and adjust parameters. | UC-03, AC-07. | Must | D | TC-HA-010 | Firm in UI; effect fidelity per PoC-HA-01. |

### 3.6 Device information (DV) - design in [SDD-001](../01-Architecture/SDD-001-System-Architecture.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md)

| ID | Statement | Rationale | Prio | Ver. | Primary TC | Cond. / dependency notes |
|---|---|---|---|---|---|---|
| FR-DV-001 | The system shall query and display the battery state: the 0-9 level field and/or millivolt reading when the controller provides them. | AC-08 ("if available"). | Should | D | TC-DV-001 | Conditional. Percentage mapping NOT FOUND; any percentage shown is a SwitchLink approximation and shall be labelled as such. |
| FR-DV-002 | The system shall query and display the charge state (charging, external power) when the controller provides it. | AC-08. | Should | D | TC-DV-002 | Conditional (bits C3). |
| FR-DV-003 | The system shall identify the connected hardware (model class, vendor/product identifiers, serial where readable). | Device manager, compatibility. | Should | D | TC-DV-003 | Conditional (serial at flash 0x13002 C3; read-only). |
| FR-DV-004 | The system shall record the controller firmware version when it is queryable (command 0x10 sub 0x01). | Firmware registry (FR-PR-009). | Should | D | TC-DV-004 | Conditional (decoding of the sample in the source is inconsistent, C9). |
| FR-DV-005 | The system shall maintain connection information (state, since-time, RSSI, negotiated parameters if observable) for the active device. | Diagnostics. | Should | T, D | TC-DV-005 | Firm. |
| FR-DV-006 | The system shall record session history (connection sessions, durations, disconnect reasons) persistently. | Diagnostics, AC-16. | Should | T | TC-DV-006 | Firm. |
| FR-DV-007 | The system shall manage known devices (remember, rename, forget, last-seen). | Reconnect, UX. | Must | T, D | TC-DV-007 | Firm. Persistence in DATA-001. |

### 3.7 Virtual controller (VH) - design in [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md); decisions ADR-006, ADR-007, ADR-010

| ID | Statement | Rationale | Prio | Ver. | Primary TC | Cond. / dependency notes |
|---|---|---|---|---|---|---|
| FR-VH-001 | The system shall create a virtual HID gamepad device visible to the operating system. | AC-09. | Must | D | TC-VH-001 | Pending PoC-VH-01. Requires restricted entitlement `com.apple.developer.hid.virtual.device` for CoreHID, with no development variant and an undocumented approval process (ADR-010); DriverKit alternative is PoC-VH-03. |
| FR-VH-002 | The virtual device shall expose all supported buttons defined in FR-IN-001. | AC-09. | Must | D | TC-VH-002 | Pending PoC-VH-01. |
| FR-VH-003 | The virtual device shall expose both sticks as analogue axes (and triggers per HID-001 descriptor decision). | AC-09. | Must | D | TC-VH-003 | Pending PoC-VH-01. |
| FR-VH-004 | The system shall publish input events as HID input reports to the virtual device. | Core function. | Must | D, T | TC-VH-004 | Pending PoC-VH-01. |
| FR-VH-005 | The system shall keep the virtual device state synchronised with the physical controller (no stuck buttons after reconnect, a defined neutral state on disconnect). | Correctness. | Must | T, D | TC-VH-005 | Firm in mechanism. |
| FR-VH-006 | The system shall handle controller disconnects by publishing neutral state and preserving or removing the virtual device according to the policy decided in ADR-007. | Policy dependent on consumer behaviour. | Must | T, D | TC-VH-006 | Provisional (ADR-007). |
| FR-VH-007 | The system shall handle removal of the virtual device (by the system or on app exit) and re-create it when needed. | Lifecycle. | Must | T, D | TC-VH-007 | Pending PoC-VH-01. |
| FR-VH-008 | The system shall integrate with macOS (entitlements, permission prompts, system approval flows) and present required approvals clearly to the user. | Permissions (SEC-001). | Must | D, I | TC-VH-008 | Conditional: an Accessibility (TCC) prompt may appear on `HIDVirtualDevice` creation; whether a pure gamepad descriptor avoids it is unconfirmed. |
| FR-VH-009 | The virtual gamepad shall be recognised by Steam as a controller. | AC-10. | Must | D | TC-VH-009 | **Pending PoC-VH-01/02.** Steam recognition mechanism not verified; Apple states the OS game-controller stack ignores virtual HID devices. If not achievable, AC-10 shall be recorded as "not verifiable / not met" (section 5). |
| FR-VH-010 | The virtual gamepad shall be recognised by emulators (at least two verified emulators for AC-11). | AC-11. | Must | D | TC-VH-010 | **Pending PoC-VH-01.** Emulator input backends (SDL IOKit/GameController) unconfirmed for virtual devices. |
| FR-VH-011 | The system shall avoid duplicate input events, including double enumeration with the native physical controller path where the OS may also expose the same hardware. | Correctness. | Must | T, D | TC-VH-011 | Conditional. Whether macOS exposes the controller itself (HID-over-GATT claim) is unconfirmed; the controller uses a proprietary GATT, so duplication is expected to be unlikely (ASM-01). |
| FR-VH-012 | The system shall recover the virtual device and connection after system sleep and wake. | NFR-011, AC-14. | Must | D | TC-VH-012 | Pending PoC-BT-01 and PoC-VH-01. |

### 3.8 Profiles (PF) - design in [DATA-001](../05-Application/DATA-001-Data-Architecture.md), [UI-001](../05-Application/UI-001-User-Interface-Specification.md)

| ID | Statement | Rationale | Prio | Ver. | Primary TC | Cond. / dependency notes |
|---|---|---|---|---|---|---|
| FR-PF-001 | The system shall create profiles. | AC-12. | Must | T | TC-PF-001 | Firm. |
| FR-PF-002 | The system shall edit profiles. | AC-12. | Must | T | TC-PF-002 | Firm. |
| FR-PF-003 | The system shall delete profiles (default profiles are protected from deletion; they may be reset). | Safety. | Must | T | TC-PF-003 | Firm. |
| FR-PF-004 | The system shall duplicate profiles. | UX. | Should | T | TC-PF-004 | Firm. |
| FR-PF-005 | The system shall import profiles from a versioned, validated file format. | Sharing/backup. | Should | T | TC-PF-005 | Firm; untrusted input handling per SEC-001. |
| FR-PF-006 | The system shall export profiles to a versioned file. | Sharing/backup. | Should | T | TC-PF-006 | Firm. |
| FR-PF-007 | The system shall allow selecting the active profile (globally and per known device). | Core UX. | Must | T, D | TC-PF-007 | Firm. Per-application switching is out of 1.0 scope. |
| FR-PF-008 | The system shall persist per-profile settings (deadzones, curves, sensitivity, inversion, remapping, motion and haptic settings) and ship default profiles: Default, Precision, Racing, Fighting, Motion Gaming, Custom. | AC-12. | Must | T | TC-PF-008 | Firm. Default parameter values are SwitchLink design values (INP-001/MOT-001). |

## 4. Non-functional requirements

Targets (T-class) are engineering goals to be measured; they are **not** guarantees. Guarantees (G-class) are statements that have been verified and recorded in QA-001/TRACE-001; none exist yet. See section 4.2.

### 4.1 NFR catalogue

| ID | Statement | Kind | Rationale | Prio | Ver. | Primary TC | Owner | Notes |
|---|---|---|---|---|---|---|---|---|
| NFR-001 | The application shall be 100% native Apple technology (Swift 6, SwiftUI, CoreBluetooth, CoreHID or DriverKit, SwiftData, os.Logger); no Electron, React Native, Flutter, Node or Python in the shipped product. | Constraint | ADR-001/002. | Must | I | TC-NFR-001 | SY | Verified by build-artefact inspection. |
| NFR-002 | The application shall target Apple Silicon and macOS 15 or later (CoreHID `HIDVirtualDevice` requires macOS 15.0). | Constraint | ADR-006. | Must | I, T | TC-NFR-002 | SY | If DriverKit becomes the chosen path the baseline may be re-evaluated (ADR-006 Provisional). |
| NFR-003 | The user interface shall never block on Bluetooth, protocol, or I/O work; UI updates shall run at a target of 60 FPS during live views. | Target | Responsiveness. | Must | T, A | TC-NFR-003 | UI | Target. |
| NFR-004 | Internal processing latency (from notification delivery to virtual HID report dispatch) shall have a P95 target below 10 ms. | Target | PERF-001. | Must | A, T | TC-NFR-004 | SY | Target, not guaranteed; measured in-process. |
| NFR-005 | End-to-end latency (controller action to consumer observation) shall have a target below 20 ms where environment permits. | Target | PERF-001. | Should | A | TC-NFR-005 | SY | Target. BLE connection interval is controlled by the controller/OS: the console uses 5 ms, below the spec minimum, and default stacks may be limited (PRO-001 section 1; no public macOS API found to set it). May be unachievable; if so document, do not mark as met. |
| NFR-006 | The system shall reconnect automatically after link loss, with a reconnect time target under 5 s in favourable conditions. | Target | AC-13. | Must | D, T | TC-NFR-006 | BT | Target; depends on PoC-BT-01. |
| NFR-007 | Memory usage shall remain bounded (no unbounded queues, caches or logs) with a target steady-state ceiling defined in PERF-001. | Target | Stability. | Must | T, A | TC-NFR-007 | SY | Ceiling value to be set from measurements. |
| NFR-008 | The application shall run stably for 8 hours of continuous operation with a connected controller without crash, leak growth beyond PERF-001 thresholds, or input loss. | Target/Acceptance | AC-15. | Must | T (soak) | TC-NFR-008 | SY | Soak case TC-ST-nn in TST-001. |
| NFR-009 | All data shall stay local: no network transmission of user, device or diagnostic data; no telemetry. | Constraint | Privacy. | Must | I, T | TC-NFR-009 | SY | Network-entitlement-free design (SEC-001). |
| NFR-010 | The system shall emit structured logs (os.Logger with subsystem/category) with levels, error codes (SL-XX-NNN) and private-data redaction, and shall support exporting diagnostics locally. | Constraint | Diagnostics. | Must | I, T | TC-NFR-010 | SY | |
| NFR-011 | The system shall handle system sleep/wake and Bluetooth power state changes without manual intervention. | Behavioural | AC-14. | Must | D | TC-NFR-011 | SY | Pending PoC-BT-01. |
| NFR-012 | The code base shall separate concerns by the nine layers of SDD-001, with dependencies only pointing downward and the UI never accessing hardware directly. | Constraint | Architecture. | Must | I, A | TC-NFR-012 | SY | Enforced by module boundaries and review. |
| NFR-013 | The code base shall be maintainable: documented public interfaces (API-001), no dead layers, static-analysis clean (no strict-concurrency warnings in Swift 6 mode). | Constraint | Longevity. | Should | I | TC-NFR-013 | SY | |
| NFR-014 | The code base shall be testable: hardware and OS services shall be abstracted behind protocols so that Unit, Protocol and Integration tests run without a physical controller. | Constraint | TST-001. | Must | I, T | TC-NFR-014 | SY | |
| NFR-015 | Release builds shall be code-signed with Developer ID and notarized, with the ticket stapled. | Constraint | AC-17. | Must | I, D | TC-NFR-015 | SY | Provisional for restricted entitlement provisioning (ADR-010). Notarization via `notarytool` per Apple documentation. |
| NFR-016 | The product shall have no external production dependencies (no third-party libraries or services at runtime); development tooling is excluded. | Constraint | AC-18. | Must | I | TC-NFR-016 | SY | |

### 4.2 Targets versus verified guarantees

| Item | Class | Current status |
|---|---|---|
| NFR-004 (P95 internal <10 ms) | Target | Unmeasured. A guarantee may be recorded only after TC-NFR-004 passes with documented method in PERF-001. |
| NFR-005 (end-to-end <20 ms) | Target | Unmeasured; may be physically limited by BLE connection interval. |
| NFR-003 (60 FPS UI) | Target | Unmeasured. |
| NFR-006 (reconnect <5 s) | Target | Unmeasured. |
| NFR-007/008 (memory ceiling, 8 h stability) | Target / acceptance | Unmeasured. |
| NFR-001, 002, 009, 012, 013, 014, 016 | Design constraints | Verifiable by inspection once the code base exists; not yet verified. |
| **Verified guarantees** | - | **None. No requirement is verified on hardware.** QA-001 shall keep the guarantee ledger; a requirement moves from Target to Guarantee only with a passing test report that names environment, controller firmware and macOS version. |

## 5. Acceptance criteria for SwitchLink 1.0

An AC is "met" only when its primary test case passes under the stated environment. Items that cannot be verified because of hardware or API limits shall be **documented as not verifiable, never marked complete** (rule from the project brief).

| ID | Criterion | Primary TC | Depends on (FR/NFR) | Owner | Condition / risk note |
|---|---|---|---|---|---|
| AC-01 | A wireless (BLE) connection to a Switch 2 Pro Controller is established and maintained. | TC-AC-01 | FR-BT-001..008 | BT | Pending PoC-BT-01. |
| AC-02 | The Nintendo protocol is initialised and input reports are received. | TC-AC-02 | FR-PR-001..007 | PR | Pending PoC-BT-01. |
| AC-03 | All buttons of FR-IN-001 are detected correctly. | TC-AC-03 | FR-IN-001, FR-IN-011 | IN | Conditional (C2/C3 masks). |
| AC-04 | Both sticks work across their full range with correct normalisation. | TC-AC-04 | FR-IN-002/003 | IN | |
| AC-05 | Calibration is applied and deadzones/curves function. | TC-AC-05 | FR-IN-004..007 | IN | Calibration layout C6. |
| AC-06 | Motion (accelerometer and gyroscope) is read and processed. | TC-AC-06 | FR-MO-001..009 | MO | Pending PoC-MO-01. If not resolved, document as not verifiable. |
| AC-07 | HD rumble works with the haptic library. | TC-AC-07 | FR-HA-001..010 | HA | Pending PoC-HA-01. Fallback sample playback would be a documented partial result, not full AC-07. |
| AC-08 | Battery level is shown when the controller provides it. | TC-AC-08 | FR-DV-001/002 | DV | Conditional: "if available"; percentage mapping unknown. |
| AC-09 | A functional virtual gamepad device exists and carries all inputs. | TC-AC-09 | FR-VH-001..005 | VH | Pending PoC-VH-01 and entitlement approval (ADR-010). |
| AC-10 | The virtual controller is recognised by Steam. | TC-AC-10 | FR-VH-009 | VH | Pending PoC-VH-01/02; may be unachievable (Apple: OS ignores virtual HID in game-controller stack). |
| AC-11 | At least two emulators recognise and use the virtual controller. | TC-AC-11 | FR-VH-010 | VH | Pending PoC-VH-01; emulator selection documented in QA-001. |
| AC-12 | Profiles persist across restarts and default profiles exist. | TC-AC-12 | FR-PF-001..008 | PF | |
| AC-13 | Auto-reconnect works after disconnect. | TC-AC-13 | FR-BT-009, NFR-006 | BT | Pending PoC-BT-01. |
| AC-14 | The application recovers from system sleep/wake. | TC-AC-14 | FR-VH-012, NFR-011 | SY | |
| AC-15 | The application runs 8 hours stably. | TC-AC-15 | NFR-008 | SY | Uses TC-NFR-008 soak evidence. |
| AC-16 | Diagnostics (logs, connection history, export) are available. | TC-AC-16 | FR-BT-012, FR-DV-005/006, NFR-010 | SY | |
| AC-17 | The release is signed and notarized. | TC-AC-17 | NFR-015 | SY | Provisional on ADR-010. |
| AC-18 | No bridge or third-party bridging software is required or bundled. | TC-AC-18 | NFR-001, NFR-016 | SY | |

## 6. Provisional and conditional requirement summary

| Requirement group | Why not firm | Resolving PoC / ADR | Fallback if PoC fails |
|---|---|---|---|
| FR-BT-002/003/005/006, FR-PR-001..004, 008 | Company-ID and characteristic contradictions (C1, C2); single-source protocol (C3). | PoC-BT-01 | Adjust discovery/identity rules; update PRO-001/BLE-001 and keep requirement. |
| FR-BT-004/009, NFR-006, NFR-011 | No hardware verification; macOS reconnect behaviour unconfirmed. | PoC-BT-01 | Redefine reconnect as user-assisted if unattended reconnect proves impossible (change request on SRS). |
| FR-BT-010 | RSSI API on a connected peripheral not confirmed in notes. | BLE-001 research | Show RSSI only during scanning. |
| FR-MO-001..003, 006, AC-06 | BLE motion block packing NOT FOUND. | PoC-MO-01 | Motion marked not verifiable for 1.0; scope reduced by change request. |
| FR-HA-001, 002, 004, 006, AC-07 | BLE HD rumble format NOT FOUND. | PoC-HA-01 | Sample-playback-only haptics; AC-07 recorded as partially met. |
| FR-DV-001/002/004, AC-08 | Battery percentage and fw-info decoding unverified. | PoC-BT-01 | Show level/voltage only, or hide. |
| FR-VH-001..012, AC-09..11 | Restricted entitlement, game-controller visibility, Accessibility prompt unconfirmed. | PoC-VH-01, PoC-VH-02, PoC-VH-03; ADR-006/007/010 | DriverKit path (PoC-VH-03); otherwise AC-10/AC-11 documented as not verifiable. |
| NFR-015, AC-17 | Provisioning profile for restricted entitlement unconfirmed. | ADR-010 | Distribute notarized build with whatever entitlement route is approved; document limitation. |

## 7. Error-management requirements overview

The system shall use a unified error model. Requirements on it:

- Every error condition surfaced by any layer shall carry a code of the form SL-XX-NNN where XX is one of BT, PR, IN, MO, HA, VH, DV, DB, SY.
- Each code shall have a catalogue entry with: description, severity, probable cause, recovery action, user-facing message and diagnostic payload. The catalogue is owned by [API-001 (Error Model)](../05-Application/API-001-Internal-Interfaces.md); this document and others only reference codes.
- Errors shall be typed values propagated across actor boundaries (no silent failure), logged per NFR-010 and mapped to user messages by the Application layer; the UI shall not interpret raw protocol errors.
- Recovery policy per severity (retry, re-init, reconnect, degrade, abort) is defined in [SDD-001 section 10](../01-Architecture/SDD-001-System-Architecture.md).
- Corresponding functional requirements: FR-BT-008/012, FR-PR-005/006/007/010, FR-VH-005..007, NFR-008, NFR-010.

## 8. Requirement counts and consistency check

| Group | Count | IDs |
|---|---|---|
| FR-BT | 12 | 001-012 |
| FR-PR | 10 | 001-010 |
| FR-IN | 12 | 001-012 |
| FR-MO | 10 | 001-010 |
| FR-HA | 10 | 001-010 |
| FR-DV | 7 | 001-007 |
| FR-VH | 12 | 001-012 |
| FR-PF | 8 | 001-008 |
| **FR total** | **81** | |
| NFR | 16 | 001-016 |
| AC | 18 | 01-18 |

Priority distribution and per-subsystem allocation tables are generated in [TRACE-001](TRACE-001-Requirements-Traceability.md) to avoid duplication here.

## 9. Change control

A change to a requirement statement, priority or condition shall be made only in this document, recorded in the Revision History, and followed by an update of TRACE-001 and the affected test cases in TST-001. Downgrading a `Pending PoC-xx` requirement after a failed PoC requires an ADR entry (ADR-001) and a RISK-001 update.

## Sources

| # | Source | Used for |
|---|---|---|
| S1 | Product brief / SwitchLink master SDD prompt (project input) | Requirement set, AC list, scope |
| S2 | https://github.com/ndeadly/switch2_controller_research (commit a3306b473acff0d6844fb1e288883a3940df0baf) | Protocol facts behind Conditional notes (C1-C9); no license file, cited not copied |
| S3 | https://github.com/aureliendesert/switch2bridge-macos (MIT) | Third-party minimal init, characteristic fallback |
| S4 | https://github.com/libsdl-org/SDL (src/joystick/hidapi/SDL_hidapi_switch2.c) | Calibration/IMU/rumble reference (USB) |
| S5 | https://developer.apple.com/documentation/corehid/hidvirtualdevice | CoreHID virtual device, macOS 15.0+ |
| S6 | https://developer.apple.com/forums/thread/820708 , /840311 , /822647 , /812774 | Entitlement, Accessibility prompt, game-controller behaviour (Apple staff forum replies, not official docs) |
| S7 | https://developer.apple.com/documentation/corebluetooth/cbcentralmanager | `connect` has no timeout; scanning |
| S8 | https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution | Notarization (`notarytool`) |
| S9 | https://developer.apple.com/documentation/swiftdata | SwiftData macOS 14+ |
| S10 | Local research notes: research/nintendo-protocol-notes.md, research/apple-apis-notes.md | Consolidated evidence |

## Revision History

| Version | Date | Author role | Change |
|---|---|---|---|
| 1.0-draft | 2026-12-19 | Software Architect / Systems Engineer | Initial requirements baseline: 81 FR, 16 NFR, 18 AC; conditions and PoC dependencies annotated. |
