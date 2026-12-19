# API-001 — Internal Interfaces

| Field | Value |
|---|---|
| Document ID | API-001 |
| Title | Internal Interfaces, Event Model, Concurrency Strategy and Unified Error Catalogue |
| Version | 1.0-draft |
| Status | Draft (interfaces) / Provisional (items depending on PoC-BT-01, PoC-VH-01..03, PoC-HA-01, PoC-MO-01) |
| Owner role | Software Architect (interfaces); Systems Engineer (error catalogue) |
| Related docs | [SDD-001](../01-Architecture/SDD-001-System-Architecture.md), [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [INP-001](../04-Subsystems/INP-001-Input-Engine-Specification.md), [MOT-001](../04-Subsystems/MOT-001-Motion-Engine-Specification.md), [HAP-001](../04-Subsystems/HAP-001-Haptics-Engine-Specification.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [UI-001](UI-001-User-Interface-Specification.md), [DATA-001](DATA-001-Data-Architecture.md), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md), [PERF-001](../06-Engineering/PERF-001-Performance-Specification.md), [TST-001](../06-Engineering/TST-001-Testing-Strategy.md), [ADR-001](../01-Architecture/ADR-001-Architecture-Decisions.md), [TRACE-001](../02-Requirements/TRACE-001-Requirements-Traceability.md) |
| Validation status | Interfaces: design-level, NOT validated by implementation. Error causes referring to hardware or OS behaviour: unverified (see per-row notes). No item is class C1 (nothing verified on hardware). |

> **Authority statement.** This document is the **single authority for error codes** (section 9). All other documents reference codes by ID (`SL-XX-NNN`) and must not redefine their meaning. It is also the authority for the internal event taxonomy (section 7) and the actor topology (section 8). Component responsibilities and layering are owned by [SDD-001](../01-Architecture/SDD-001-System-Architecture.md); requirement text is owned by [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md). Protocol bytes are owned by [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md) and are deliberately absent here.

> **No code in this document.** Interfaces are described as tables of *operation / input / output / errors*. Type names are conceptual names used for naming consistency across documents; they are not Swift declarations.

---

## 1. Purpose and Scope

Defines the contracts between the internal components of SwitchLink so that subsystems can be implemented and tested independently:

1. Ten component contracts (section 4): `BluetoothManager`, `ProtocolEngine`, `ControllerSession`, `InputEngine`, `MotionEngine`, `HapticsEngine`, `BatteryManager`, `VirtualHIDManager`, `ProfileManager`, `DiagnosticsManager`.
2. Shared value types (section 3).
3. Data-flow and ownership rules (section 5, 6).
4. The internal event model (section 7) — realises [ADR-001](../01-Architecture/ADR-001-Architecture-Decisions.md) ADR-008.
5. The Swift Concurrency strategy and actor topology (section 8) — realises ADR-004.
6. The unified error catalogue (section 9).

Out of scope: UI view models (see [UI-001](UI-001-User-Interface-Specification.md)), persistence schema (see [DATA-001](DATA-001-Data-Architecture.md)), byte layouts (see PRO-001), HID report descriptor content (see [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md)).

### 1.1 Mapping to SDD-001 layers

| Contract in this document | SDD-001 layer(s) / components realised | Subsystem ID |
|---|---|---|
| BluetoothManager | L3 Connectivity: Bluetooth Manager, BLE Scanner, BLE Connection Manager, GATT Discovery, Characteristic Manager, Notification Manager, Reconnection Manager, Bluetooth Diagnostics | BT |
| ProtocolEngine | L4 Protocol: Protocol Discovery, Initialization, Command Encoder, Command Dispatcher, Response Parser, Input Report Parser, Protocol State Machine, Firmware Compatibility Registry, Error Recovery | PR |
| ControllerSession | L2 Application: Controller Coordinator, Session Manager, State Manager, Device Lifecycle Manager | DV (and orchestration of all) |
| InputEngine | L5 Input | IN |
| MotionEngine | L6 Motion | MO |
| HapticsEngine | L7 Haptics | HA |
| BatteryManager | L8/L2 Device information (battery part of Device Integration data) | DV |
| VirtualHIDManager | L8 Device Integration: Virtual HID Manager, Virtual Device Descriptor, Input Report Publisher, System Integration, Driver Management | VH |
| ProfileManager | L2 Configuration Manager + L9 Profile/Calibration/HapticPreset repositories | PF |
| DiagnosticsManager | L3 Bluetooth Diagnostics (aggregation) + L9 Diagnostic repository + cross-cutting logging | DB / SY |

---

## 2. Design Principles for Interfaces

| ID | Principle | Rationale / reference |
|---|---|---|
| IP-01 | UI never touches hardware directly. Only `ControllerSession` facades and state/event streams are visible to Presentation. | Conventions; [SDD-001](../01-Architecture/SDD-001-System-Architecture.md); NFR-012 |
| IP-02 | Every cross-component call crosses an actor boundary only with `Sendable` value types (immutable structs/enums). No shared mutable classes. | ADR-004; Swift 6 strict concurrency (https://developer.apple.com/documentation/swift/adoptingswift6) |
| IP-03 | Streaming data is exposed as `AsyncSequence` (via async streams) with an explicit back-pressure policy per stream (section 6). | NFR-003, NFR-004 |
| IP-04 | One writer per datum. Every piece of mutable state has exactly one owning actor (section 5). | NFR-012, NFR-013 |
| IP-05 | Errors cross interfaces as typed values carrying an `SL-XX-NNN` code plus structured context; no stringly-typed errors. | Section 9 |
| IP-06 | Requests that can block on hardware (commands, writes) are `async` and time-bounded; a timeout maps to a catalogued error, never to an indefinite wait. | FR-PR-007; CoreBluetooth `connect` never times out (https://developer.apple.com/documentation/corebluetooth/cbcentralmanager/scanforperipherals(withservices:options:)) |
| IP-07 | Interfaces expose capabilities, not assumptions: any feature whose protocol format is unknown (HD rumble over BLE, BLE motion packing, battery mapping) is reported through a *capability flag* so callers can degrade gracefully. | PRO-001 gaps (NOT FOUND items) |
| IP-08 | No private API usage behind any interface. | SEC-001 |
| IP-09 | Interfaces are protocol-oriented (conceptually) so each component can be replaced by a test double (NFR-014). | [TST-001](../06-Engineering/TST-001-Testing-Strategy.md) |

---

## 3. Shared Value Types (conceptual)

All are immutable and `Sendable`. They are defined once here; other documents reference them by name.

| Type | Contents (conceptual fields) | Producer | Consumers | Notes |
|---|---|---|---|---|
| `DeviceID` | Stable internal identifier of a known controller (persistent, app-generated) | DV / ProfileManager | all | Not the CoreBluetooth peripheral identifier; maps 1:N to peripheral identifiers over time. |
| `PeripheralRef` | CoreBluetooth peripheral identifier (UUID), advertised name if any, last RSSI | BluetoothManager | ControllerSession, UI | UUID is OS-assigned per host; never an ATT handle. |
| `DiscoveredDevice` | `PeripheralRef`, advertisement summary (company ID seen, VID/PID bytes if present, identity verdict + evidence), RSSI history summary, first/last seen timestamps | BluetoothManager | UI, ControllerSession | Identity verdict values: `confirmed`, `probable`, `unknown`, `rejected` (see BLE-001 identity rules). |
| `ConnectionState` | Enumeration: `idle`, `scanning`, `connecting`, `discoveringServices`, `subscribing`, `initializingProtocol`, `ready`, `degraded`, `reconnecting`, `disconnecting`, `failed` + associated error code when `failed`/`degraded` | ControllerSession | UI, all | State machine owned by ControllerSession; see section 4.3. |
| `RawReport` | Raw notification payload bytes, source characteristic UUID, host monotonic receive timestamp, sequence number assigned by BluetoothManager | BluetoothManager | ProtocolEngine | Bytes kept opaque outside L3/L4. |
| `ProtocolFrame` | Parsed response/command acknowledgement: command identifier, status, payload slice, correlation token | ProtocolEngine | ControllerSession | Layout in PRO-001. |
| `ControllerSnapshot` | Decoded **raw-normalised** controller state: button bit set (full button list per conventions), stick raw values (LX, LY, RX, RY), power-info nibbles, report counter, firmware profile used, receive timestamp | ProtocolEngine | InputEngine, MotionEngine (motion part), BatteryManager (power part) | Report-format specifics hidden behind the active *firmware profile* (FR-PR-009). |
| `InputState` | Calibrated, normalised, profile-processed state: logical buttons (post-remap), axes in a normalised range, hat/D-pad state, derived flags (drift suspected) | InputEngine | VirtualHIDManager, UI (Input Tester), Diagnostics | Axis range and curve semantics in INP-001. |
| `MotionSample` | Processed accelerometer vector, gyroscope vector, optional orientation (quaternion), timestamp, quality flags (bias-compensated, saturated) | MotionEngine | UI (Motion Lab), VirtualHIDManager (if motion mapped), Diagnostics | Units and scale in MOT-001; BLE packing NOT FOUND (PoC-MO-01). |
| `HapticCommand` | Effect identifier or custom pattern, intensity scalar, frequency parameters, priority class, expiry | UI / profile triggers / game-side feedback (HID Set Report, if supported) | HapticsEngine | Encoding is HAP-001/PRO-001 territory. |
| `BatterySnapshot` | Level (device-reported coarse level), voltage (mV) if queryable, charging flag, external-power flag, availability flag, timestamp | BatteryManager | UI, Diagnostics | Percentage mapping NOT FOUND; do not synthesise a percent without a documented mapping. |
| `DeviceInfo` | Hardware identity (VID/PID as observed), firmware version triple if queryable, firmware type, serial (if read), colour data (optional), capability set | ControllerSession | UI, DATA | Serial is personal-device data: see SEC-001 §9. |
| `Capabilities` | Flags: `inputReports`, `motion`, `hdRumble`, `rumbleSamples`, `battery`, `chargeState`, `calibrationFlashRead`, `playerLED`, `virtualDevice`, each with `supported / unsupported / unknown` and an evidence class | ControllerSession | all | Prevents hard-coded assumptions. |
| `Profile` | Name, kind (default/custom), input settings (deadzones, sensitivity, curves, inversion, remap), motion settings, haptic settings, virtual-device options, schema version | ProfileManager | InputEngine, MotionEngine, HapticsEngine, VirtualHIDManager, UI | Persistence schema in DATA-001. |
| `CalibrationSet` | Per-device stick calibration (centre, extents), motion bias, provenance (factory / user / app-derived), validity flags | ProfileManager (store) / ProtocolEngine (source read) | InputEngine, MotionEngine | Flash addresses are PRO-001 content. |
| `DiagnosticEvent` | Timestamp, subsystem ID, severity, SL code (optional), category, redaction-safe message, structured context dictionary | all | DiagnosticsManager | Redaction rules: SEC-001 §11. |
| `SLError` | `SL-XX-NNN` code, severity, subsystem, underlying cause summary (if any), context payload, recoverability hint | all | all | Single catalogue, section 9. |

---

## 4. Component Contracts

Each contract has: responsibility, operations, outputs/streams, events published, errors, dependencies, concurrency, data ownership, and requirements served.

### 4.1 BluetoothManager

**Responsibility.** Own the CoreBluetooth central role: Bluetooth state tracking, scanning, advertisement-based identification, connecting, GATT discovery by UUID, characteristic subscription, raw writes, disconnect detection, RSSI sampling and reconnection scheduling. It knows *nothing* about Nintendo command semantics beyond UUIDs and advertisement identification data supplied by configuration from the protocol registry. Details of behaviour: [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md).

**Requirements served.** FR-BT-001..012, NFR-006, NFR-011.

| Operation | Input | Output | Errors |
|---|---|---|---|
| `startScan` | Scan policy (service filter set — may be empty if the controller advertises no service UUIDs, which the notes mark NOT FOUND; duplicate-reporting policy; timeout) | Async stream of `DiscoveredDevice` updates | SL-BT-001, SL-BT-002, SL-BT-003, SL-BT-004 |
| `stopScan` | — | Completion | — |
| `evaluateIdentity` | `DiscoveredDevice` advertisement data | Identity verdict + evidence list | SL-BT-005 (when verdict `rejected` and user attempted connect) |
| `connect` | `PeripheralRef`, connection policy (app-level timeout, retry budget) | Connected `PeripheralRef` handle (opaque, actor-owned) | SL-BT-006, SL-BT-007, SL-BT-014, SL-BT-015 |
| `disconnect` | `PeripheralRef`, reason (user / app shutdown / error) | Completion | SL-BT-008 (only if abnormal) |
| `discoverGATT` | `PeripheralRef`, expected UUID table from protocol registry | Discovery result: services found, characteristics found per role (e.g. "input report", "command write", "command response" — role resolution is by UUID, with alternatives per firmware profile) | SL-BT-009, SL-BT-010 |
| `subscribe` | `PeripheralRef`, characteristic role | Async stream of `RawReport` | SL-BT-011 |
| `unsubscribe` | `PeripheralRef`, role | Completion | — |
| `write` | `PeripheralRef`, role, payload bytes, write type (without response preferred for command/rumble channels per PRO-001) | Completion (accepted by stack) | SL-BT-012 |
| `readRSSI` | `PeripheralRef` | RSSI sample | SL-BT-008 (if disconnected) |
| `maximumWritePayload` | `PeripheralRef`, write type | Byte count (reflects negotiated ATT MTU; macOS 10.12+; https://developer.apple.com/documentation/corebluetooth/cbperipheral/maximumwritevaluelength(for:)) | — |
| `scheduleReconnect` | `DeviceID`/`PeripheralRef`, backoff policy | Reconnect attempt events | SL-BT-013 |
| `bluetoothStateStream` | — | Async stream of Bluetooth radio/authorisation state | SL-BT-001..003 |
| `forgetPeripheral` | `PeripheralRef` | Completion | — |

**Events published.** `bt.stateChanged`, `bt.deviceDiscovered`, `bt.deviceLost`, `bt.connecting`, `bt.connected`, `bt.servicesDiscovered`, `bt.characteristicsResolved`, `bt.subscribed`, `bt.disconnected`, `bt.reconnectAttempt`, `bt.reconnectExhausted`, `bt.rssi`, `bt.writeCompleted` (see section 7 for taxonomy).

**Dependencies.** CoreBluetooth only (system); Protocol registry data (UUID table, identity hints) injected as configuration; `DiagnosticsManager` as a sink.

**Concurrency.** Implemented as a single actor that owns the `CBCentralManager` and its delegate bridge. Delegate callbacks arrive on a dedicated serial dispatch queue (chosen so that BLE callbacks never run on the main thread) and are forwarded into the actor as events. Per-peripheral sub-state is stored inside the actor, keyed by `PeripheralRef`; no `CBPeripheral` object escapes the actor (not `Sendable`). Notification payloads are copied into `RawReport` value types at the boundary.

**Back-pressure.** Raw report stream: bounded, *newest-wins when full* but never silently — drops are counted and surfaced as `SL-IN-009`/`SL-BT` diagnostics (see section 6). Write path: bounded outgoing queue; when full, `write` suspends the caller up to the operation timeout, then fails with SL-BT-012.

**Data ownership.** Owns: Bluetooth state, discovered-device table, per-peripheral connection state, subscription table, RSSI ring buffer, reconnect schedule. Does not own: identity of persistent devices (DV), protocol state.

**Known limits (platform).** No explicit pairing/bonding API in CoreBluetooth; no public connection-interval control; `registerForConnectionEvents` is not available on macOS; ATT handles are not exposed — only UUIDs; `connect` never times out (so the app enforces its own timeout). All from `research/apple-apis-notes.md` §4 (https://developer.apple.com/documentation/corebluetooth/cbcentralmanager). Whether a controller previously bonded as a system HID device may be hidden from CoreBluetooth is **UNCONFIRMED** (SL-BT-014 covers it).

**Validation status.** Contract: design-level. Behaviour on hardware: pending PoC-BT-01.

---

### 4.2 ProtocolEngine

**Responsibility.** Translate between raw GATT payloads and domain-level data: run the initialisation sequence appropriate to the detected firmware profile, encode and dispatch commands with correlation and timeouts, parse responses and input reports into `ControllerSnapshot`, validate packets, track the protocol state machine and drive error recovery. Byte-level specification: [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md).

**Requirements served.** FR-PR-001..010, FR-DV-003, FR-DV-004 (via firmware info command).

| Operation | Input | Output | Errors |
|---|---|---|---|
| `attach` | Resolved characteristic roles from `BluetoothManager` (via session), BluetoothManager write/subscribe handle, firmware-profile hints | Engine instance bound to one peripheral | SL-PR-008 |
| `initialize` | Init policy (profile id, whether to run pairing exchange — default **off**, see PRO-001 §pairing and SEC-001 §key material) | Init report: steps completed, capabilities discovered, firmware info if read | SL-PR-001, SL-PR-002, SL-PR-008, SL-PR-013 |
| `submit(command)` | Command descriptor (logical command kind + parameters; byte layout hidden) , timeout, priority | `ProtocolFrame` (response) or fire-and-forget acknowledgement | SL-PR-002, SL-PR-003, SL-PR-007, SL-PR-012 |
| `reportStream` | — | Async stream of `ControllerSnapshot` | SL-PR-004, SL-PR-005, SL-PR-006 |
| `readCalibrationBlocks` | Calibration region selector (factory/user stick, motion) | `CalibrationSet` raw material | SL-PR-009, SL-PR-010 |
| `queryFirmwareInfo` | — | Firmware info + type | SL-PR-002, SL-PR-003, SL-DV-003 |
| `queryBattery` | — | Raw battery values (voltage, charge status) | SL-PR-002, SL-DV-002 |
| `setFeatureMask` | Feature set (buttons, sticks, IMU, rumble, ...) | Applied mask echo | SL-PR-001, SL-PR-002 |
| `setPlayerLED` | Pattern | Completion | SL-PR-002 |
| `playSample` | Sample id | Completion | SL-PR-002, SL-HA-009 |
| `sendRumbleFrame` | Opaque encoded frame from HapticsEngine | Completion | SL-HA-003 |
| `protocolStateStream` | — | Async stream of protocol state + counters (valid/invalid packets, timeouts) | — |
| `recover` | Recovery level (resync / re-init / reconnect) | Outcome | SL-PR-011 |
| `detach` | — | Completion | — |

**Events published.** `pr.stateChanged`, `pr.initStep`, `pr.initCompleted`, `pr.initFailed`, `pr.commandTimeout`, `pr.invalidPacket`, `pr.sequenceGap`, `pr.recoveryStarted`, `pr.recoveryCompleted`, `pr.firmwareProfileSelected`.

**Dependencies.** `BluetoothManager` (via a narrow transport interface: write bytes by role, receive `RawReport`), Firmware Compatibility Registry (static data), `DiagnosticsManager`.

**Concurrency.** One actor *per controller session* (instance, not singleton). Parsing of high-rate reports is done inside the actor on a non-main executor; the output stream is conflating (see section 6). Command correlation table is actor-isolated; timeouts are cooperative (structured child tasks with cancellation).

**Back-pressure.** Input: bounded raw report buffer (drop-oldest with counter). Output `reportStream`: *latest-value-wins* so that a slow InputEngine never causes unbounded growth. Command queue: bounded with priority ordering; overflow rejects the lowest-priority submission with SL-PR-012.

**Data ownership.** Owns: protocol state machine state, command correlation table, active firmware profile, report counter tracking, packet statistics. Does not own: calibration values after delivery (ProfileManager), game-facing state.

**Validation status.** Unverified (C3/C4 inputs). Init sequence and framing: pending PoC-BT-01; HD rumble: PoC-HA-01; motion: PoC-MO-01.

---

### 4.3 ControllerSession

**Responsibility.** The orchestration facade for **one** controller. It owns the lifecycle of a connection from "discovered" to "released", wires `BluetoothManager` → `ProtocolEngine` → `InputEngine`/`MotionEngine`/`BatteryManager` → `VirtualHIDManager`, applies the active `Profile`, enforces the session state machine, and is the **only** entry point the Presentation layer uses for device actions. Realises SDD-001's Controller Coordinator / Session Manager / State Manager / Device Lifecycle Manager.

**Requirements served.** FR-BT-004, FR-BT-008, FR-BT-009, FR-DV-001..007 (coordination), FR-PF-007 (apply active profile), FR-VH-005..008, FR-VH-012; NFR-006, NFR-008, NFR-011.

| Operation | Input | Output | Errors |
|---|---|---|---|
| `open` | `DeviceID` or `DiscoveredDevice`, session options (auto-reconnect on/off, virtual device on/off) | Session handle | SL-BT-006, SL-BT-007, SL-PR-001, SL-VH-001 (non-fatal; session continues degraded) |
| `close` | Reason | Completion; virtual device torn down, notifications off | — |
| `stateStream` | — | Async stream of `ConnectionState` (replays current value on subscription) | — |
| `eventStream` | Filter (subsystem set, minimum severity) | Async stream of session-scoped events | — |
| `inputStream` | — | Stream of `InputState` (fan-out from InputEngine; for UI Input Tester) | — |
| `motionStream` | — | Stream of `MotionSample` | — |
| `applyProfile` | `Profile` id | Completion; hot-swaps InputEngine/MotionEngine/Haptics/VirtualHID options without reconnect where possible | SL-DB-006, SL-IN-005, SL-IN-006 |
| `runHapticTest` | `HapticCommand` | Completion | SL-HA-* |
| `calibrate` | Calibration procedure id (stick range sampling, motion bias rest capture) | Calibration result persisted via ProfileManager | SL-IN-001, SL-IN-002, SL-MO-003, SL-MO-004 |
| `deviceInfo` | — | `DeviceInfo`, `Capabilities` | SL-DV-003 |
| `batterySnapshot` | — | `BatterySnapshot` | SL-DV-001, SL-DV-002 |
| `setVirtualDeviceEnabled` | Boolean | Completion | SL-VH-* |
| `handleSystemSleep` / `handleSystemWake` | Notification from SystemIntegration | Completion; wake triggers reconnect and virtual device validation | SL-SY-003, SL-VH-010, SL-BT-013 |
| `exportDiagnostics` | Options | Redacted bundle location | SL-SY-007, SL-SY-012 |

**State machine (ConnectionState).**

```mermaid
stateDiagram-v2
    [*] --> idle
    idle --> scanning: scan requested
    scanning --> connecting: device chosen / auto-connect known device
    connecting --> discoveringServices: link established
    discoveringServices --> subscribing: required characteristics resolved
    subscribing --> initializingProtocol: notifications enabled
    initializingProtocol --> ready: init complete
    ready --> degraded: optional capability failed (e.g. virtual device, IMU)
    degraded --> ready: capability recovered
    ready --> reconnecting: unexpected disconnect
    degraded --> reconnecting: unexpected disconnect
    reconnecting --> connecting: backoff elapsed
    reconnecting --> failed: retry budget exhausted (SL-BT-013)
    connecting --> failed: timeout / error
    discoveringServices --> failed: SL-BT-009 / SL-BT-010
    initializingProtocol --> failed: SL-PR-001 (after recovery attempts)
    ready --> disconnecting: user / shutdown
    disconnecting --> idle
    failed --> idle: user dismisses / retries
```

**Events published.** `sess.stateChanged`, `sess.ready`, `sess.degraded`, `sess.closed`, `sess.profileApplied`, `sess.sleepEntered`, `sess.wakeCompleted`, plus pass-through of subsystem events with a session tag.

**Dependencies.** All subsystem actors of its session; `ProfileManager`; `DiagnosticsManager`; System Integration (sleep/wake notifications — mechanism specified in [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md) §sleep and [SDD-001](../01-Architecture/SDD-001-System-Architecture.md)).

**Concurrency.** An actor per session. It composes child tasks (structured concurrency) for each pipeline stage and cancels them as a group on `close`. No `@MainActor` code is reachable from within; UI subscribes to streams from `@MainActor` view models.

**Back-pressure.** `stateStream`: conflated (latest state only, with transitions also emitted on the lossless event stream). `inputStream`/`motionStream`: per-subscriber latest-wins (UI renders at display rate, not report rate).

**Data ownership.** Owns: session state machine, binding between DeviceID and PeripheralRef, active profile reference, child task handles. Does not own persistent records (ProfileManager / DATA-001).

**Validation status.** Design-level; sleep/wake behaviour needs hardware tests (TC-VH-012, TC-NFR-011 — see [TST-001](../06-Engineering/TST-001-Testing-Strategy.md)).

---

### 4.4 InputEngine

**Responsibility.** Transform `ControllerSnapshot` into `InputState`: button interpretation, stick normalisation with calibration, deadzones, sensitivity, response curves, axis inversion, drift detection, button remapping, and generation of input events. Full algorithms: [INP-001](../04-Subsystems/INP-001-Input-Engine-Specification.md).

**Requirements served.** FR-IN-001..012.

| Operation | Input | Output | Errors |
|---|---|---|---|
| `configure` | Input settings from `Profile`, `CalibrationSet` | Applied-config echo | SL-IN-005, SL-IN-006, SL-IN-007, SL-IN-010, SL-IN-012 |
| `process` | `ControllerSnapshot` (stream-driven; also callable per-sample for tests) | `InputState` | SL-IN-003, SL-IN-008, SL-IN-011 |
| `stateStream` | — | Stream of `InputState` | SL-IN-009 |
| `eventStream` | — | Discrete input events (button press/release, axis threshold crossings, drift alerts) | — |
| `beginCalibration` / `endCalibration` | Procedure kind (centre capture, range sweep) | Interim progress + `CalibrationSet` delta | SL-IN-001, SL-IN-002 |
| `driftReport` | Window | Drift statistics (per stick) | SL-IN-004 |
| `reset` | — | Clears filters, held-button state | — |

**Events published.** `in.buttonChanged`, `in.axisChanged` (conflated), `in.driftSuspected`, `in.calibrationProgress`, `in.configApplied`, `in.dropped`.

**Dependencies.** `ProtocolEngine` output stream (via session), `ProfileManager` (settings + calibration).

**Concurrency.** Actor per session, or a nonisolated pure-function pipeline owned by the session actor to avoid hop latency for NFR-004 (internal P95 target < 10 ms — a **target**, not verified). The choice between "separate actor" and "pure functions executed inside the session actor" is **PROVISIONAL** and resolved by the PoC performance measurement (see [PERF-001](../06-Engineering/PERF-001-Performance-Specification.md), ADR-008).

**Back-pressure.** Snapshot-in is latest-wins; button *edges* must not be lost: edges are computed from state diff in the engine, so conflating snapshots can never drop a press that is still held, but a press shorter than a conflation window could be missed — mitigation: the Protocol layer delivers every valid report to the engine in order (lossless edge detection stage); conflation applies only to the UI-facing fan-out. Publishing to `VirtualHIDManager` uses a lossless-for-edges, conflated-for-axes policy.

**Data ownership.** Owns: calibration application state, filter state, held-button table, drift windows, remap table (copy of profile data). Profile persistence is owned by ProfileManager.

**Validation status.** Button masks per report class are C2/C3 (PRO-001); behaviour untested on hardware.

---

### 4.5 MotionEngine

**Responsibility.** Convert raw IMU data to calibrated, filtered, bias-compensated `MotionSample`s and optional orientation via sensor fusion; allow sensors to be disabled. Specification: [MOT-001](../04-Subsystems/MOT-001-Motion-Engine-Specification.md).

**Requirements served.** FR-MO-001..010.

| Operation | Input | Output | Errors |
|---|---|---|---|
| `configure` | Motion settings (sensitivity, filter strength, enabled sensors, fusion mode), `CalibrationSet` | Echo | SL-MO-008, SL-MO-010 |
| `process` | Motion part of `ControllerSnapshot` | `MotionSample` | SL-MO-001, SL-MO-002, SL-MO-005, SL-MO-006, SL-MO-009 |
| `sampleStream` | — | Stream of `MotionSample` | — |
| `captureBias` | Duration, rest-detection policy | Bias estimate | SL-MO-003, SL-MO-004 |
| `resetOrientation` | — | Completion | SL-MO-011 |
| `setSensorsEnabled` | Accel/gyro flags | Completion; instructs ProtocolEngine to adjust feature mask via session | SL-MO-010 |
| `status` | — | Capability/health: data present, timestamp health, saturation counters | — |

**Events published.** `mo.sampleBatch` (conflated), `mo.biasUpdated`, `mo.saturation`, `mo.timestampAnomaly`, `mo.fusionDiverged`, `mo.disabled`.

**Dependencies.** ProtocolEngine (snapshots), ProfileManager (settings/calibration).

**Concurrency.** Actor per session (or session-owned pipeline). Motion sample rate and block-length behaviour on BLE are NOT FOUND (PRO-001 gaps); the engine must not assume a fixed rate and must derive Δt from device timestamps where reliable, with a host-clock fallback (timestamp reliability issue noted in PRO-001; see SL-MO-005).

**Back-pressure.** Samples are time-ordered and integration-sensitive: the fusion stage must see every sample (lossless, bounded queue; on overflow, fusion is re-initialised and `SL-MO-007`/`SL-MO-005` is raised). Fan-out to UI and virtual device is latest-wins.

**Data ownership.** Owns filter/fusion state, bias estimate, orientation, saturation counters.

**Validation status.** Entire BLE motion packing NOT FOUND (PoC-MO-01). Contract is format-agnostic.

---

### 4.6 HapticsEngine

**Responsibility.** Own effect definitions (library: Click, Soft Impact, Heavy Impact, Explosion, Pulse, Continuous, Custom), scheduling, priority, queue, interruption, intensity/frequency parameters, safety limits and encoding requests to ProtocolEngine. Specification: [HAP-001](../04-Subsystems/HAP-001-Haptics-Engine-Specification.md).

**Requirements served.** FR-HA-001..010.

| Operation | Input | Output | Errors |
|---|---|---|---|
| `play` | `HapticCommand` (effect, intensity, frequency params, priority) | Playback handle | SL-HA-001, SL-HA-002, SL-HA-004, SL-HA-005, SL-HA-008, SL-HA-009 |
| `interrupt` | Playback handle or "all" | Completion | — |
| `defineCustomEffect` | Pattern description (timed amplitude/frequency segments) | Effect id | SL-HA-007, SL-HA-011 |
| `setGlobalIntensity` | Scalar | Echo | SL-HA-004 |
| `playbackStream` | — | Stream of playback state changes | SL-HA-006, SL-HA-010 |
| `capabilities` | — | Which paths exist: HD rumble frames (**unknown pending PoC-HA-01**), built-in sample playback (documented by community, class C3) | — |
| `handleHostRumbleRequest` | Output report requested by system/game via virtual device (if the virtual device channel supports it) | Mapped `HapticCommand` | SL-VH-014, SL-HA-002 |
| `silenceAll` | Reason (disconnect / shutdown / safety) | Completion | — |

**Events published.** `ha.effectStarted`, `ha.effectEnded`, `ha.effectInterrupted`, `ha.queueOverflow`, `ha.safetyClamp`, `ha.unavailable`.

**Dependencies.** ProtocolEngine (frame submission), ProfileManager (haptic presets), VirtualHIDManager (optional inbound rumble requests).

**Concurrency.** Actor per session with a scheduler task running at a fixed output cadence determined by HAP-001 (the cadence value is unknown pending PoC-HA-01; the community USB implementation uses 12 ms, class C3 and USB-only). Queue is bounded; priority classes: `safety`, `game`, `ui`, `test`.

**Back-pressure.** Producers are throttled by the bounded queue (lowest-priority rejection with SL-HA-005). The scheduler never blocks on the BLE write: if `write` is slow it drops *frames of the same effect* (not effect starts/ends) and records SL-HA-010.

**Data ownership.** Owns active playback table, queue, scheduler clock, safety limiter state.

**Validation status.** BLE HD rumble format NOT FOUND; amplitude caps from USB code only (C3 for BLE applicability). Capability flag `hdRumble = unknown` until PoC-HA-01.

---

### 4.7 BatteryManager

**Responsibility.** Poll/derive battery and charging information from whichever sources are available (power-info field in the input report; command-based voltage and charge-status queries), provide smoothing and hysteresis, expose an availability flag, and publish low-battery events.

**Requirements served.** FR-DV-001, FR-DV-002; AC-08 (battery if available).

| Operation | Input | Output | Errors |
|---|---|---|---|
| `ingest` | Power fields from `ControllerSnapshot` | Updated `BatterySnapshot` | — |
| `refresh` | Source preference (report field / command query) | `BatterySnapshot` | SL-DV-001, SL-DV-002, SL-DV-008 |
| `snapshotStream` | — | Stream of `BatterySnapshot` (conflated, change-only) | — |
| `configureThresholds` | Low / critical thresholds (expressed on the device's coarse level, not percent) | Echo | — |
| `availability` | — | Availability + evidence class | — |

**Events published.** `dv.batteryChanged`, `dv.batteryLow`, `dv.chargeStateChanged`, `dv.batteryUnavailable`.

**Dependencies.** ProtocolEngine (queries and snapshots), DiagnosticsManager.

**Concurrency.** Small actor per session (or state held in the session actor). Query commands rate-limited to avoid competing with haptics/input for the write channel.

**Back-pressure.** Change-only conflation; low-rate.

**Data ownership.** Owns the last known snapshot and thresholds. History of battery for sessions: DATA-001 (optional).

**Validation status.** Battery percentage mapping NOT FOUND; level 0-9 field and mV values are C3. UI must show the coarse level or "unavailable" and never a fabricated percent.

---

### 4.8 VirtualHIDManager

**Responsibility.** Publish `InputState` as a virtual gamepad using the mechanism chosen by ADR-006/ADR-007 (CoreHID `HIDVirtualDevice` preferred pending PoC; DriverKit `IOUserHIDDevice` dext as the alternative). Own the report descriptor, report packing, device lifecycle (create/activate/deactivate/remove), duplicate-event avoidance and recovery after sleep. Specification: [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md).

**Requirements served.** FR-VH-001..012.

| Operation | Input | Output | Errors |
|---|---|---|---|
| `checkAvailability` | — | Availability report: macOS version >= 15, entitlement presence, Accessibility authorisation state (if applicable), system-extension state (DriverKit path) | SL-VH-013, SL-VH-002, SL-VH-006, SL-VH-011 |
| `createDevice` | Descriptor id (from HID-001), identity properties (vendor/product/name — values owned by HID-001) | Device handle (inactive) | SL-VH-001, SL-VH-003, SL-VH-002 |
| `activate` | Device handle | Active device | SL-VH-004, SL-VH-006, SL-VH-012 |
| `publish` | `InputState` (stream-driven) | Completion (non-blocking) | SL-VH-005 |
| `deactivate` / `remove` | Device handle, reason | Completion | — |
| `recoverAfterWake` | — | Outcome (reuse, recreate) | SL-VH-010 |
| `deviceStateStream` | — | Stream of virtual device state (`unavailable`, `inactive`, `active`, `removedBySystem`, `error`) | SL-VH-007 |
| `incomingReportStream` | — | Stream of Set Report / Get Report requests from system clients (delegate callbacks in CoreHID) | SL-VH-014 |
| `diagnostics` | — | Dedup counters, publish latency stats | SL-VH-009 |

**Events published.** `vh.availabilityChanged`, `vh.created`, `vh.activated`, `vh.removed`, `vh.reportPublished` (sampled, not per-report), `vh.setReportReceived`, `vh.duplicateSuspected`, `vh.recovered`.

**Dependencies.** CoreHID (`HIDVirtualDevice` is an actor, macOS 15.0+; https://developer.apple.com/documentation/corehid/hidvirtualdevice) or DriverKit extension plus `SystemExtensions` for installation (https://developer.apple.com/documentation/systemextensions); `InputEngine` output; System Integration (sleep/wake); SEC-001 entitlements.

**Concurrency.** Actor facade. In the CoreHID path the facade holds a reference to the `HIDVirtualDevice` actor and uses `await` per dispatch; report dispatch is the hot path and must not allocate per report (see PERF-001). In the DriverKit path the facade communicates with the dext through an app-to-dext channel specified in HID-001 (mechanism **PROVISIONAL**, PoC-VH-03). The input subscription is latest-wins for axes with lossless edges (section 6).

**Back-pressure.** Never block the input pipeline: if the virtual device dispatch is slow, publish the newest state only and count the skipped intermediate states (SL-VH-005 on repeated failure).

**Data ownership.** Owns the virtual device handle, descriptor binding, availability state, dedup bookkeeping.

**Validation status.** **PROVISIONAL.** Whether GameController-framework apps see a CoreHID virtual gamepad is expected to be *no* (Apple engineer statement, https://developer.apple.com/forums/thread/812774); IOKit/SDL/Steam visibility **UNCONFIRMED** (PoC-VH-01, PoC-VH-02). Entitlement approval **UNCONFIRMED** (SEC-001 §5).

---

### 4.9 ProfileManager

**Responsibility.** CRUD, duplication, import/export, selection, validation and persistence of profiles; storage of per-device calibration and haptic presets; default profile set (Default, Precision, Racing, Fighting, Motion Gaming, Custom); migrations; change notifications. Schema: [DATA-001](DATA-001-Data-Architecture.md).

**Requirements served.** FR-PF-001..008; FR-DV-007 (known devices persistence, shared with DATA).

| Operation | Input | Output | Errors |
|---|---|---|---|
| `listProfiles` | Filter | Profile summaries | SL-DB-004 |
| `profile(id)` | Id | `Profile` | SL-DB-006 |
| `create` | Template / name | `Profile` | SL-DB-005, SL-DB-007, SL-DB-003 |
| `update` | Id, mutation | `Profile` | SL-DB-005, SL-DB-003 |
| `delete` | Id | Completion | SL-DB-011, SL-DB-006 |
| `duplicate` | Id, new name | `Profile` | SL-DB-007, SL-DB-003 |
| `importProfile` | File location | `Profile` | SL-DB-005, SL-DB-008, SL-DB-010 |
| `exportProfile` | Id, destination | Completion | SL-DB-009 |
| `activeProfile(device)` / `setActiveProfile` | `DeviceID`, profile id | `Profile` / completion | SL-DB-006 |
| `calibration(device)` / `saveCalibration` | `DeviceID`, `CalibrationSet` | `CalibrationSet` / completion | SL-DB-004, SL-DB-003 |
| `hapticPresets` / `saveHapticPreset` | — | Presets | SL-DB-004, SL-DB-003, SL-HA-011 |
| `changeStream` | — | Stream of profile-change notifications | — |
| `knownDevices` / `rememberDevice` / `forgetDevice` | `DeviceInfo` / `DeviceID` | Records | SL-DV-005, SL-DV-006, SL-DV-012, SL-DB-003 |
| `preferences` / `setPreference` | Key/value in typed settings | Typed settings | SL-DB-013 |
| `storeStatus` | — | Store health, schema version | SL-DB-001, SL-DB-002, SL-DB-010, SL-DB-012 |

**Events published.** `pf.created`, `pf.updated`, `pf.deleted`, `pf.activeChanged`, `db.storeOpened`, `db.migrationStarted`, `db.migrationCompleted`, `db.error`.

**Dependencies.** SwiftData store (macOS 14+; https://developer.apple.com/documentation/swiftdata) and preferences storage (`UserDefaults`) per DATA-001; file system for import/export (user-selected locations only, see SEC-001).

**Concurrency.** A dedicated actor owning the SwiftData model context (single-writer rule); SwiftData model objects are never passed across actor boundaries — only `Profile` / `CalibrationSet` value snapshots. A read-only `@MainActor` query path for UI lists is allowed if DATA-001 chooses it (see DATA-001).

**Back-pressure.** Writes are coalesced (debounced) for rapid UI edits (slider drags); the debounce interval is a tuning parameter owned by DATA-001.

**Data ownership.** Owns all persisted records (profiles, calibration, haptic presets, known devices, preferences, session history through DATA-001 repositories).

**Validation status.** Design-level.

---

### 4.10 DiagnosticsManager

**Responsibility.** Single sink for structured diagnostic events from all components; maintain an in-memory ring buffer for the Diagnostics screen; persist selected events; produce Bluetooth/protocol/session statistics; export redacted bundles; expose health counters. Uses `os.Logger` for system logging (conventions). Redaction and privacy rules are owned by [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md) §11.

**Requirements served.** FR-BT-012, FR-DV-006, NFR-010, NFR-008 (soak telemetry kept locally), AC-16.

| Operation | Input | Output | Errors |
|---|---|---|---|
| `record` | `DiagnosticEvent` (non-blocking, fire-and-forget) | — | — (internal failure surfaces as SL-SY-006 via a side channel) |
| `eventStream` | Filter (subsystem, severity, SL code, time) | Stream of `DiagnosticEvent` | — |
| `snapshot` | Window | Aggregated counters (packets valid/invalid, timeouts, reconnects, drops, latency histograms) | — |
| `captureTrace` | Trace kind (raw report trace, command trace), duration | Trace handle | SL-SY-005 |
| `exportBundle` | Options (include raw traces? default no), destination | Bundle location | SL-SY-007, SL-SY-012 |
| `clear` | Scope | Completion | — |
| `healthStream` | — | Stream of health status (ok / warning / critical per subsystem) | — |
| `sessionHistory` | Query | Session records (via ProfileManager repositories) | SL-DB-004, SL-DV-007 |

**Events published.** `diag.exportStarted`, `diag.exportCompleted`, `diag.healthChanged`, `diag.bufferWrapped`.

**Dependencies.** `os.Logger`, ProfileManager (persistence), file system (export).

**Concurrency.** An actor with a lock-free-style ingestion discipline: `record` is `nonisolated` hand-off into the actor's mailbox and must not suspend the caller. Event stream subscribers get *drop-oldest-with-counter* policy. Hot-path counters (per-report) are sampled/aggregated, never one event per report.

**Back-pressure.** Bounded ring buffer; drop-oldest and a `diag.bufferWrapped` counter. Raw traces only when explicitly started and bounded by size/time.

**Data ownership.** Owns the ring buffer, counters, trace buffers. Persistent diagnostic records live in the Diagnostic repository (DATA-001).

**Validation status.** Design-level.

---

## 5. Data Ownership Matrix

| Datum | Single owner (writer) | Readers | Transfer mechanism |
|---|---|---|---|
| Bluetooth radio/authorisation state | BluetoothManager | Session, UI, Diagnostics | State stream (conflated) |
| Discovered devices table | BluetoothManager | UI (Device Manager), Session | Stream of `DiscoveredDevice` |
| Per-peripheral link + subscriptions | BluetoothManager | — (internal) | — |
| Raw reports | BluetoothManager → ProtocolEngine | Diagnostics (trace) | `RawReport` stream |
| Protocol state, firmware profile, counters | ProtocolEngine | Session, Diagnostics | Protocol state stream |
| `ControllerSnapshot` | ProtocolEngine | InputEngine, MotionEngine, BatteryManager | Snapshot stream |
| Calibration application state | InputEngine / MotionEngine | — | — |
| Persisted calibration | ProfileManager | InputEngine, MotionEngine | `CalibrationSet` value |
| `InputState` | InputEngine | VirtualHIDManager, UI, Diagnostics | Input stream |
| `MotionSample` | MotionEngine | UI, VirtualHIDManager (optional), Diagnostics | Motion stream |
| Haptic playback table | HapticsEngine | UI (Haptics Studio) | Playback stream |
| Battery snapshot | BatteryManager | UI, Diagnostics | Snapshot stream |
| Virtual device handle/state | VirtualHIDManager | Session, UI, Diagnostics | Device state stream |
| Session state | ControllerSession | UI, all | State stream |
| Profiles, presets, known devices, preferences | ProfileManager | all (value snapshots) | Query + change stream |
| Diagnostic buffers | DiagnosticsManager | UI (Diagnostics) | Event stream |

Rule: a component that needs to modify a datum it does not own must send a request to the owner; direct mutation across boundaries is a defect (checked by code review and by Swift 6 strict concurrency).

---

## 6. Stream and Back-pressure Policies

| Stream | Source → Sink | Loss tolerance | Policy | Rationale |
|---|---|---|---|---|
| Raw reports | BluetoothManager → ProtocolEngine | Low | Bounded buffer, drop-oldest, drop counter exposed | Keep latency bounded if parsing stalls (NFR-004) |
| `ControllerSnapshot` for edge detection | ProtocolEngine → InputEngine | None for button edges | Lossless ordered delivery within a bounded buffer; overflow raises SL-IN-009 and forces state resync (full-state comparison) | A missed release leaves a stuck button |
| `InputState` to virtual device | InputEngine → VirtualHIDManager | Axes: tolerant; edges: none | Edge-preserving: latest full state is always sufficient because `InputState` is a *state* (not delta); publisher sends newest state | Reports are state snapshots, so latest-wins is safe |
| `InputState` to UI | InputEngine → UI | High | Latest-wins, delivered at display cadence (60 FPS target; see PERF-001) | UI must not backpressure the pipeline (NFR-003) |
| Motion samples to fusion | ProtocolEngine → MotionEngine | None (integration) | Lossless bounded; overflow resets fusion (SL-MO-005 / SL-MO-007) | Gaps corrupt orientation |
| Motion to UI/VH | MotionEngine → UI/VH | High | Latest-wins | Display only |
| Haptic commands | producers → HapticsEngine | None for start/stop | Bounded priority queue; reject lowest priority (SL-HA-005) | Safety: a stop must not be lost; `silenceAll` bypasses queue |
| Rumble frames | HapticsEngine → ProtocolEngine | Frames tolerant | Drop stale frames of the same effect (SL-HA-010) | Avoid latency build-up |
| Commands | any → ProtocolEngine | None | Bounded priority queue with per-command timeout (SL-PR-002, SL-PR-012) | Correlated request/response |
| Connection/state | Session → UI | Transitions: none; snapshots: tolerant | State stream conflated; lossless transition log on event stream | UI shows latest; diagnostics need history |
| Diagnostics events | all → DiagnosticsManager | Tolerant | Non-blocking hand-off; ring buffer drop-oldest | Logging must never stall the hot path |
| Profile changes | ProfileManager → subscribers | None | Lossless, low rate | Settings consistency |

---

## 7. Internal Event Model

Realises ADR-008 (status Accepted for the model, Provisional on performance — see [ADR-001](../01-Architecture/ADR-001-Architecture-Decisions.md)). There is **no global untyped bus** on the real-time path: hot-path data flows through typed point-to-point `AsyncSequence` streams (section 6). The "event model" covers *control and state-change events*, which are delivered through the session event stream and the Diagnostics sink using the shared envelope below.

### 7.1 Event envelope (conceptual fields)

| Field | Meaning |
|---|---|
| `id` | Monotonic per-process event sequence number |
| `timestamp` | Host monotonic time (plus wall-clock for display) |
| `source` | Subsystem ID (BT, PR, IN, MO, HA, VH, DV, PF, UI, DB, SY) and component |
| `sessionTag` | Optional `DeviceID` for session-scoped events |
| `kind` | Event name from the taxonomy (e.g. `bt.disconnected`) |
| `priority` | P0..P4 (section 7.3) |
| `severity` | Debug / Info / Notice / Warning / Error / Critical |
| `code` | Optional `SL-XX-NNN` |
| `payload` | Event-specific `Sendable` value |
| `redaction` | Sensitivity tag controlling what leaves the process (see SEC-001 §11) |

### 7.2 Event taxonomy

| Domain | Event kinds | Typical producer | Delivery class | Typical consumers |
|---|---|---|---|---|
| Connectivity (BT) | `bt.stateChanged`, `bt.deviceDiscovered`, `bt.deviceLost`, `bt.connecting`, `bt.connected`, `bt.servicesDiscovered`, `bt.characteristicsResolved`, `bt.subscribed`, `bt.disconnected`, `bt.reconnectAttempt`, `bt.reconnectExhausted`, `bt.rssi`, `bt.writeCompleted` | BluetoothManager | Lossless (state events) / conflated (`bt.rssi`) | Session, UI, Diagnostics |
| Protocol (PR) | `pr.stateChanged`, `pr.initStep`, `pr.initCompleted`, `pr.initFailed`, `pr.commandTimeout`, `pr.invalidPacket`, `pr.sequenceGap`, `pr.recoveryStarted`, `pr.recoveryCompleted`, `pr.firmwareProfileSelected` | ProtocolEngine | Lossless; `pr.invalidPacket` rate-limited with counter | Session, Diagnostics |
| Session | `sess.stateChanged`, `sess.ready`, `sess.degraded`, `sess.closed`, `sess.profileApplied`, `sess.sleepEntered`, `sess.wakeCompleted` | ControllerSession | Lossless | UI, Diagnostics |
| Input (IN) | `in.buttonChanged`, `in.axisChanged`, `in.driftSuspected`, `in.calibrationProgress`, `in.configApplied`, `in.dropped` | InputEngine | Buttons lossless; axes conflated | VirtualHIDManager, UI, Diagnostics |
| Motion (MO) | `mo.sampleBatch`, `mo.biasUpdated`, `mo.saturation`, `mo.timestampAnomaly`, `mo.fusionDiverged`, `mo.disabled` | MotionEngine | Samples conflated for UI; anomalies lossless | UI, Diagnostics |
| Haptics (HA) | `ha.effectStarted`, `ha.effectEnded`, `ha.effectInterrupted`, `ha.queueOverflow`, `ha.safetyClamp`, `ha.unavailable` | HapticsEngine | Lossless | UI, Diagnostics |
| Device (DV) | `dv.batteryChanged`, `dv.batteryLow`, `dv.chargeStateChanged`, `dv.batteryUnavailable`, `dv.infoUpdated`, `dv.knownDeviceChanged` | BatteryManager, Session | State-with-replay | UI, Diagnostics |
| Virtual device (VH) | `vh.availabilityChanged`, `vh.created`, `vh.activated`, `vh.removed`, `vh.setReportReceived`, `vh.duplicateSuspected`, `vh.recovered` | VirtualHIDManager | Lossless; `vh.reportPublished` sampled | Session, UI, Diagnostics |
| Profile/Data (PF/DB) | `pf.created`, `pf.updated`, `pf.deleted`, `pf.activeChanged`, `db.storeOpened`, `db.migrationStarted`, `db.migrationCompleted`, `db.error` | ProfileManager | Lossless | UI, Session, Diagnostics |
| System (SY) | `sy.sleep`, `sy.wake`, `sy.permissionChanged`, `sy.memoryPressure`, `sy.shutdown`, `sy.updateAvailable` (if update mechanism chosen: see REL-001) | System Integration | Lossless | Session, UI |
| Diagnostics | `diag.exportStarted`, `diag.exportCompleted`, `diag.healthChanged`, `diag.bufferWrapped` | DiagnosticsManager | Lossless (low rate) | UI |

### 7.3 Priorities

| Priority | Name | Examples | Handling |
|---|---|---|---|
| P0 | Safety / integrity | Disconnect during active rumble, `silenceAll`, system sleep, shutdown | Processed immediately, bypass queues, may pre-empt P1..P4 |
| P1 | Real-time input path | Button edges, stick state to virtual device | Highest scheduling priority tasks; never blocked by logging or UI |
| P2 | Real-time secondary | Motion samples, haptic frames, RSSI | High priority; conflation permitted |
| P3 | State & control | Session state changes, profile changes, battery | Normal priority; lossless |
| P4 | Diagnostics & telemetry (local) | Counters, traces, health | Lowest; droppable with counters |

Priority is mapped to Swift task priority classes in section 8; it is advisory scheduling guidance, not a guarantee (no real-time guarantees exist in Swift Concurrency — treat latency targets in PERF-001 as targets).

### 7.4 Delivery semantics

| Property | Rule |
|---|---|
| Transport | In-process `AsyncSequence` streams; no inter-process delivery (except app ↔ DriverKit extension on the DriverKit path, specified in HID-001) |
| Ordering | Total order per producer; no global total order across producers (use `id`/`timestamp` for reconstruction) |
| Fan-out | Each subscriber gets an independent stream with its own buffer/policy (no shared consumption) |
| Replay | State streams replay the current value on subscribe; event streams do not replay (Diagnostics ring buffer provides history) |
| Delivery guarantee | At-most-once for real-time data (P1/P2 with conflation); exactly-once-in-order within a stream for lossless classes while the subscriber is alive |
| Cancellation | Cancelling a consumer task terminates its stream and releases buffers; producers observe termination and stop work for that subscriber |
| Failure | A failing subscriber never affects producers or other subscribers; producers never `throw` into subscribers except by finishing the stream with a typed `SLError` |
| Idempotence | State events carry full state (not diffs) wherever possible so a lost event is self-healing |
| Main-actor boundary | Streams are consumed by `@MainActor` view models, which hop to the main actor *after* conflation, never per raw report |

---

## 8. Swift Concurrency Strategy

Realises ADR-004. Language mode: Swift 6 with strict concurrency checking (https://developer.apple.com/documentation/swift/adoptingswift6). Xcode 16+ requirement for Swift 6 is **UNCONFIRMED** in the opened page; verify at project setup.

### 8.1 Actor topology

```mermaid
flowchart LR
  subgraph MainActor["@MainActor (Presentation)"]
    VM[View Models<br/>Dashboard / DeviceMgr / InputTester /<br/>MotionLab / HapticsStudio / Profiles /<br/>Settings / Diagnostics]
  end

  subgraph AppActors["Application actors"]
    APP[ApplicationCoordinator<br/>actor]
    SESS[ControllerSession<br/>actor per device]
    PM[ProfileManager<br/>actor + SwiftData context]
    DM[DiagnosticsManager<br/>actor]
    SYS[SystemIntegration<br/>actor]
  end

  subgraph Pipeline["Per-session pipeline actors"]
    PE[ProtocolEngine<br/>actor per session]
    IE[InputEngine]
    ME[MotionEngine]
    HE[HapticsEngine]
    BM2[BatteryManager]
  end

  subgraph IO["I/O isolation"]
    BTM[BluetoothManager<br/>actor owning CBCentralManager<br/>+ dedicated serial queue]
    VHM[VirtualHIDManager<br/>actor facade]
    HIDV[(HIDVirtualDevice actor<br/>CoreHID, macOS 15+)]
    DEXT[[DriverKit dext<br/>PROVISIONAL]]
  end

  VM -->|async calls / streams| APP
  APP --> SESS
  SESS --> BTM
  BTM -->|RawReport stream| PE
  PE -->|ControllerSnapshot stream| IE
  PE --> ME
  PE --> BM2
  IE -->|InputState stream| VHM
  ME -->|MotionSample| VHM
  HE -->|rumble frames| PE
  PE -->|commands| BTM
  VHM --> HIDV
  VHM -.alt path.-> DEXT
  VHM -->|Set Report| HE
  SESS --> PM
  PM --> SESS
  SYS -->|sleep/wake| SESS
  BTM -. events .-> DM
  PE -. events .-> DM
  IE -. events .-> DM
  SESS -. events .-> DM
  VHM -. events .-> DM
  DM --> VM
  SESS --> VM
```

Notes:
- IE/ME/HE/BM2 are drawn as pipeline actors but their *isolation placement* (separate actors vs. session-owned pure pipeline) is PROVISIONAL pending PoC performance measurement (section 4.4, ADR-008).
- `HIDVirtualDevice` is itself an actor (CoreHID); the facade `VirtualHIDManager` is the only caller.
- No pipeline component imports SwiftUI or runs on the main actor.

### 8.2 Isolation rules

| Rule | Statement |
|---|---|
| CS-01 | All UI state lives on `@MainActor` view models. Nothing outside Presentation depends on the main actor. |
| CS-02 | Each hardware-facing component is an actor (or owned by one); reference types crossing actor boundaries must be `Sendable` by construction or wrapped; CoreBluetooth objects never cross. |
| CS-03 | One long-lived structured-concurrency task tree per `ControllerSession`; `close` cancels the whole tree. Detached tasks are prohibited except for documented background maintenance (log export, import/export file work). |
| CS-04 | Blocking calls (file I/O, SwiftData saves, AES/crypto if pairing is implemented) are never executed on the pipeline actors; they are delegated to ProfileManager/utility tasks. |
| CS-05 | Every `await` on hardware is time-bounded (structured timeout via task group racing). |
| CS-06 | Cancellation is cooperative and must leave hardware in a safe state: on cancel, `silenceAll` is invoked for haptics and the virtual device is deactivated (P0 behaviour). |
| CS-07 | No actor re-entrancy assumption: after any suspension point state is re-validated (documented per component in the implementation guide, derived from this document). |
| CS-08 | No global mutable state; singletons (if any) are actors or immutable. |
| CS-09 | Logging/diagnostics hand-off from any context is non-suspending. |
| CS-10 | Ordering-critical streams (raw reports, motion) are consumed by exactly one task per stage; fan-out happens after the stage via independent streams. |

### 8.3 Task priority mapping

| Priority class (section 7.3) | Suggested task priority | Examples |
|---|---|---|
| P0 | User-initiated/high | Safety silence, teardown |
| P1 | User-interactive/high | Report parsing → input processing → virtual publish |
| P2 | High / medium | Motion fusion, haptic scheduler |
| P3 | Medium | Session orchestration, profile ops |
| P4 | Utility/background | Diagnostics aggregation, export |

Exact mapping and executor configuration are decided with PERF-001 measurements; Swift Concurrency provides no hard real-time guarantee, so NFR-004/NFR-005 remain **targets** until verified (TC-NFR-004, TC-NFR-005).

### 8.4 Sequence: unexpected disconnect during rumble

```mermaid
sequenceDiagram
  participant CB as CoreBluetooth
  participant BTM as BluetoothManager
  participant SESS as ControllerSession
  participant HE as HapticsEngine
  participant VHM as VirtualHIDManager
  participant DM as DiagnosticsManager
  CB->>BTM: didDisconnectPeripheral
  BTM-->>SESS: bt.disconnected (P0, SL-BT-008)
  SESS->>HE: silenceAll(reason: disconnect)
  SESS->>VHM: publish neutral state (release all inputs)
  SESS->>SESS: state = reconnecting
  BTM-->>DM: event + counters
  SESS->>BTM: scheduleReconnect(backoff)
  BTM-->>SESS: bt.reconnectAttempt
  Note over SESS: on success -> re-run discovery,<br/>init, re-apply profile
```

Neutral-state publication on disconnect is a design decision to avoid stuck inputs in games (FR-VH-006); whether to deactivate vs. keep the virtual device present is specified in HID-001 (PROVISIONAL).

---

## 9. Unified Error Catalogue (Error Model)

Format: `SL-XX-NNN`. This section is the single authority.

**Severity scale.** *Info* (informational, no action); *Warning* (degraded, auto-continue); *Error* (feature failed, session may continue degraded); *Critical* (session or app cannot continue without user/system action).

**Columns.** Code | Description | Severity | Cause | Recovery | User message | Diagnostic info. "User message" strings are the canonical text keys; localisation and wording final-pass are owned by UI-001. "Diagnostic info" lists the structured context fields attached to the `SLError` / `DiagnosticEvent` (all subject to redaction, SEC-001 §11).

Rows marked **[UNCONFIRMED]** have causes that depend on unverified platform or hardware behaviour.

### 9.1 SL-BT — Bluetooth / Connectivity

| Code | Description | Severity | Cause | Recovery | User message | Diagnostic info |
|---|---|---|---|---|---|---|
| SL-BT-001 | Bluetooth unavailable or unsupported on this Mac | Critical | Central manager reports unsupported state; no Bluetooth hardware | None possible; app stays in read-only mode | "This Mac does not support Bluetooth Low Energy, so SwitchLink cannot connect to a controller." | CB state value, macOS version, model identifier |
| SL-BT-002 | Bluetooth is turned off | Error | Radio powered off in system | Prompt user to enable Bluetooth; auto-resume scanning when state becomes powered on | "Bluetooth is turned off. Turn it on in Control Center or System Settings to continue." | CB state value, timestamp |
| SL-BT-003 | Bluetooth permission denied or restricted | Critical | App not authorised (user denied the Bluetooth prompt, or MDM restriction). Prompt depends on `NSBluetoothAlwaysUsageDescription` (macOS 11+) | Deep-link guidance to System Settings > Privacy & Security > Bluetooth; re-check on app activation | "SwitchLink needs Bluetooth access. Allow it in System Settings > Privacy & Security > Bluetooth." | Authorisation status value, Info.plist key present flag |
| SL-BT-004 | Scan found no candidate controller within timeout / scan could not start | Warning | Controller not advertising (not in pairing/sync mode), out of range, already connected elsewhere | Instruct user to hold SYNC (documented by community, class C2/C3 — see PRO-001); extend scan; retry | "No controller found. Hold the SYNC button on the controller until the lights flash, then scan again." | Scan duration, devices seen (count), filter policy used, Bluetooth state |
| SL-BT-005 | Device did not pass Switch 2 Pro Controller identity validation | Warning | Advertisement lacks expected identifiers (company ID / VID / PID bytes) per BLE-001 rules (contradiction C1: 0x0553 vs 0x057E) | Show evidence; allow advanced override only if policy permits (BLE-001); otherwise ignore | "This device does not look like a Switch 2 Pro Controller." | Company ID bytes seen, VID/PID bytes found, name, verdict + evidence list |
| SL-BT-006 | Connection attempt failed | Error | Peripheral rejected/dropped link, stack error, out of range | Retry with backoff up to budget; suggest re-entering sync mode | "Could not connect to the controller. Move it closer and try again." | Peripheral ref, CB error domain/code, attempt number, RSSI |
| SL-BT-007 | Connection attempt timed out (app-level timeout) | Error | `connect` has no built-in timeout; app timeout elapsed | Cancel the pending connect, retry (SL-BT-006 path) | "The controller did not respond in time." | Timeout value, elapsed, peripheral ref |
| SL-BT-008 | Unexpected disconnect | Warning | Link loss, controller powered off, battery, interference, sleep | P0: silence haptics, neutralise inputs; auto-reconnect (FR-BT-009) | "Controller disconnected. SwitchLink is trying to reconnect…" | Disconnect reason/CB error, session uptime, last RSSI, last report counter |
| SL-BT-009 | Expected GATT service not found | Error | Different firmware/GATT layout, discovery incomplete, controller is not the expected device | Retry discovery once; select alternate firmware profile; otherwise fail session | "The controller's Bluetooth services are not what SwitchLink expected. Its firmware may be unsupported." | Services discovered (UUID list), expected UUID list, firmware profile tried |
| SL-BT-010 | Required characteristic not found (e.g. neither input-report characteristic variant present) | Error | Firmware variance (PRO-001 contradiction C2: `…f8` vs `…f9`, some units lack one) | Try alternate characteristic role per firmware profile; if none, fail | "Could not find the controller's input channel." | Characteristics discovered (UUID + properties), role resolution trace |
| SL-BT-011 | Enabling notifications failed | Error | Stack error, characteristic lacks notify, link dropped | Retry once; fall back to alternate characteristic; fail session | "Could not start receiving data from the controller." | Characteristic UUID, CB error, retry count |
| SL-BT-012 | Write to characteristic failed or queue timed out | Error | Link dropped, stack back-pressure with write-without-response, payload larger than negotiated limit | Retry (commands idempotent only), reduce payload, escalate to session recovery | "A command could not be sent to the controller." | Characteristic role, payload length, max write length, queue depth |
| SL-BT-013 | Automatic reconnection exhausted | Error | Controller off/out of range for the whole retry budget, bond/state mismatch | Stop auto-retry; user action required (press a button/hold SYNC, press Reconnect) | "SwitchLink could not reconnect to the controller. Turn it on and press Reconnect." | Attempt count, backoff schedule, last error code, elapsed |
| SL-BT-014 | Controller not visible to CoreBluetooth / claimed by the system **[UNCONFIRMED]** | Warning | Possibly already connected/claimed by another system component; notes flag as unconfirmed | Ask user to disconnect it from other hosts/System Settings and retry | "The controller may be connected to another app or device. Disconnect it there and retry." | Known peripherals list result, retrieve-connected result |
| SL-BT-015 | Link requested security/pairing that the controller does not support **[UNCONFIRMED]** | Error | Per community notes, standard SMP pairing makes the controller drop the link; if the OS initiates pairing on access, link drops | Do not access encrypted attributes; switch to non-pairing flow; document in BLE-001 | "The controller disconnected while Bluetooth security was being set up." | Event timeline around drop, characteristic accessed, CB error |

### 9.2 SL-PR — Protocol

| Code | Description | Severity | Cause | Recovery | User message | Diagnostic info |
|---|---|---|---|---|---|---|
| SL-PR-001 | Protocol initialisation failed | Error | A mandatory init step failed or timed out after retries | Run ProtocolEngine `recover` (re-init) then reconnect; mark session `failed` if repeated | "SwitchLink could not set up communication with the controller." | Step index/name, last frame, firmware profile, retry count |
| SL-PR-002 | Command timed out | Warning | No response within command timeout; link slow or command unsupported | Retry per command policy; escalate to recovery if repeated | "The controller did not answer a request." | Command kind, correlation id, timeout, queue depth |
| SL-PR-003 | Malformed or unexpected response | Warning | Response framing/status not as specified; firmware variant | Discard, count, retry; consider firmware profile switch | "The controller sent an unexpected reply." | Truncated hex of response (redacted), expected command, status byte |
| SL-PR-004 | Invalid packet length | Warning | Report shorter/longer than the active profile expects | Drop packet; if rate high, trigger resync | (not user-facing unless persistent) | Length, expected length, characteristic role |
| SL-PR-005 | Unknown report type / identifier | Warning | Firmware sends a report not in the profile (e.g. variant layout) | Drop and count; attempt profile re-selection if persistent | "Receiving unrecognised data from the controller." (persistent only) | Report identifier, length, counts |
| SL-PR-006 | Report counter discontinuity | Info | Packet loss/conflation or controller counter wrap | Resync edge-detection state; count | — | Expected vs observed counter, gap size |
| SL-PR-007 | Protocol state violation | Error | Command sent in a state where it is invalid, or unsolicited response out of sequence | Reset state machine, re-init | "The controller communication got out of sync and is being reset." | State, event, transition table row |
| SL-PR-008 | Unsupported firmware / no compatible protocol profile | Error | Firmware not in Compatibility Registry and heuristic detection failed | Offer limited mode (read-only input if safe) or abort; recommend update check | "This controller's firmware is not supported yet." | Firmware version if known, GATT signature, registry lookup result |
| SL-PR-009 | Device rejected a read/write request | Warning | Status indicates rejection (e.g. restricted flash region), wrong parameters | Do not retry blindly; skip dependent feature | "The controller declined a request." | Command, status, address/length (redacted if needed) |
| SL-PR-010 | Calibration data invalid or implausible | Warning | Parsed values out of plausible range or marker missing (contradiction C6 — user-calibration layout unresolved) | Fall back to factory calibration or defaults, flag to user | "Controller calibration data looks invalid; using defaults." | Region, validity checks failed, values (summarised) |
| SL-PR-011 | Protocol recovery failed | Critical | Re-init and reconnect did not restore a valid report stream | Terminate session, require user action | "SwitchLink could not recover communication with the controller." | Recovery levels tried, durations, last errors |
| SL-PR-012 | Command queue overflow | Warning | Producers exceed capacity | Reject lowest priority, apply back-pressure | — | Queue depth, rejected kind, producer |
| SL-PR-013 | Pairing/key-exchange procedure failed **[UNCONFIRMED]** | Warning | Optional console-pairing exchange rejected or byte-order ambiguity (contradiction C8) | Skip pairing (not required for input streaming per community notes); never loop | "Pairing with the controller was skipped." | Sub-step, status; **no key material logged** |
| SL-PR-014 | Feature mask not applied | Warning | Controller echoed a mask different from requested or ignored request | Re-request once; downgrade capabilities (e.g. no IMU) | "Some controller features could not be enabled." | Requested vs applied mask, firmware profile |

### 9.3 SL-IN — Input

| Code | Description | Severity | Cause | Recovery | User message | Diagnostic info |
|---|---|---|---|---|---|---|
| SL-IN-001 | Stick calibration missing | Warning | Factory/user calibration not read or not available | Use default centre/range; offer manual calibration | "No stick calibration found. Run calibration for best accuracy." | Source attempted, region, result |
| SL-IN-002 | Calibration values implausible | Warning | Centre/travel outside plausible limits (C2/C3 ranges in PRO-001) | Reject, fall back, prompt re-calibration | "Calibration values look wrong. Recalibrate the sticks." | Values summary, thresholds |
| SL-IN-003 | Axis value out of expected range | Info | Raw sample beyond calibrated extents | Clamp, count | — | Axis, raw value, bounds |
| SL-IN-004 | Stick drift suspected | Warning | Non-zero resting offset beyond threshold over observation window | Suggest calibration/deadzone increase | "Stick drift detected on the {left/right} stick. Consider increasing the deadzone or recalibrating." | Stick, offset magnitude, window length |
| SL-IN-005 | Invalid deadzone configuration | Error | Value out of range or inner > outer | Reject change, keep previous | "That deadzone setting is not valid." | Parameter, value, allowed range |
| SL-IN-006 | Invalid response curve | Error | Curve parameters non-monotonic/out of range | Reject, keep previous | "That response curve is not valid." | Curve type, parameters |
| SL-IN-007 | Button remap conflict | Warning | Duplicate target or unsupported source/target | Block save; show conflicts | "Two buttons are mapped to the same output." | Conflicting pairs |
| SL-IN-008 | Inconsistent button state | Warning | Impossible combination (e.g. opposing D-pad directions) or stuck state after resync | Normalise per INP-001 rules, resync | — | Raw bits, normalised result |
| SL-IN-009 | Input pipeline overflow (reports dropped) | Warning | Consumer slower than producer | Force full-state resync; investigate performance | (not user-facing unless persistent) | Dropped count, window, stage |
| SL-IN-010 | Invalid sensitivity value | Error | Out of allowed range | Reject | "Sensitivity must be within the allowed range." | Parameter, range |
| SL-IN-011 | Unknown button bit set | Info | Report contains bit not in the button map (firmware/variant) | Ignore, count, log once | — | Report class, byte index, mask |
| SL-IN-012 | Invalid axis inversion/mapping configuration | Error | Contradictory axis mapping | Reject | "That axis mapping is not valid." | Axis, mapping |
| SL-IN-013 | Calibration procedure interrupted | Warning | Disconnect or user cancel during calibration | Discard partial data, keep previous | "Calibration was interrupted. Previous settings were kept." | Procedure, progress |
| SL-IN-014 | Input stale, forced neutral | Warning | No fresh input report within the staleness window (see INP-001 §17.4) | Emit neutral state, resume on next valid report | "Controller input paused; waiting for data." | Last report age, session ID |

### 9.4 SL-MO — Motion

| Code | Description | Severity | Cause | Recovery | User message | Diagnostic info |
|---|---|---|---|---|---|---|
| SL-MO-001 | Motion data unavailable | Warning | IMU feature not enabled/ignored, or no motion block in reports | Re-request feature mask; disable motion UI | "Motion data is not available from this controller." | Feature mask applied, block length seen |
| SL-MO-002 | Motion packing not supported/unknown | Error | BLE motion block format NOT FOUND until PoC-MO-01; unknown length | Disable motion processing; keep rest working | "Motion sensing is not supported for this controller firmware yet." | Block length, firmware profile |
| SL-MO-003 | Motion calibration missing | Warning | Factory/user motion calibration region not readable/parsed (user motion calibration format NOT FOUND) | Use defaults + runtime bias capture | "Motion calibration is missing. Place the controller on a flat surface and calibrate." | Region, result |
| SL-MO-004 | Bias estimation failed | Warning | Controller moved during capture / noise above threshold | Retry; instruct user | "Keep the controller still on a flat surface during calibration." | Variance stats, duration |
| SL-MO-005 | Timestamp anomaly | Warning | Device motion timestamp non-monotonic or in unexpected units (noted as unreliable in PRO-001) | Switch to host-clock Δt, flag lower accuracy | — | Δt samples, unit hypothesis |
| SL-MO-006 | Sensor saturation | Info | Rotation/acceleration beyond full-scale range | Clamp, count, flag samples | — | Axis, magnitude, count |
| SL-MO-007 | Fusion divergence | Warning | Numerical instability or integration gap | Re-initialise fusion, reset orientation | "Motion tracking was reset." | Gap duration, residual error |
| SL-MO-008 | Invalid filter/sensitivity configuration | Error | Parameter out of range | Reject | "That motion setting is not valid." | Parameter, range |
| SL-MO-009 | Unexpected motion block length | Warning | Length not in known set (observed set per PRO-001: not authoritative) | Drop block, count | — | Length observed |
| SL-MO-010 | Sensor disabled by user/profile | Info | FR-MO-010 | None needed | "Motion sensors are turned off." | Which sensors |
| SL-MO-011 | Orientation reset required | Info | Drift beyond threshold or user request | Reset orientation reference | — | Drift estimate |
| SL-MO-012 | Motion processing overload | Warning | Queue overflow in fusion stage | Drop to degraded fusion, log | — | Queue depth, duration |

### 9.5 SL-HA — Haptics

| Code | Description | Severity | Cause | Recovery | User message | Diagnostic info |
|---|---|---|---|---|---|---|
| SL-HA-001 | HD rumble path unavailable | Warning | BLE rumble frame format unknown pending PoC-HA-01 or capability not detected | Fall back to built-in sample playback if available; disable Haptics Studio advanced tools | "HD rumble is not available yet for this controller." | Capability flags, firmware profile |
| SL-HA-002 | Invalid effect definition | Error | Parameters out of range or malformed | Reject | "That haptic effect is not valid." | Effect id, offending field |
| SL-HA-003 | Haptic command write failed | Warning | Underlying SL-BT-012/SL-PR-002 | Retry once; drop frame | — | Underlying code, frame index |
| SL-HA-004 | Amplitude exceeded safety limit (clamped) | Info | Requested intensity above hard cap (community code notes a cap because rumble "can get too strong"; value is C3, USB-only) | Clamp; surface notice in Haptics Studio | "Intensity was limited for safety." | Requested vs applied |
| SL-HA-005 | Effect queue full | Warning | Producers faster than playback | Reject lowest priority | "Too many haptic effects queued." | Queue depth, rejected effect |
| SL-HA-006 | Effect interrupted | Info | Higher priority effect, user stop, disconnect | None | — | Effect id, interrupting source |
| SL-HA-007 | Pattern validation failed | Error | Custom pattern exceeds duration/segment limits | Reject | "This custom pattern is too long or invalid." | Segment count, duration |
| SL-HA-008 | Rumble not available in current state | Warning | Session not `ready`/feature disabled | Queue not allowed; discard | "Connect a controller to test haptics." | Session state |
| SL-HA-009 | Built-in sample unsupported | Warning | Sample ID rejected by firmware | Remove from UI list for this firmware | — | Sample id, status |
| SL-HA-010 | Haptic frame deadline missed | Info | Scheduler lag or slow BLE writes | Drop stale frames | — | Lag ms, effect |
| SL-HA-011 | Custom effect import invalid | Error | Imported preset malformed/unsupported version | Reject, keep previous | "That haptic preset could not be imported." | Format version, parse error |
| SL-HA-012 | Rumble stuck suspected | Critical | Stop command not acknowledged | `silenceAll` retry, then disconnect link as safety fallback | "SwitchLink stopped haptics for safety." | Last start/stop, retries |

### 9.6 SL-VH — Virtual HID

| Code | Description | Severity | Cause | Recovery | User message | Diagnostic info |
|---|---|---|---|---|---|---|
| SL-VH-001 | Virtual device creation failed | Error | Initialisation of virtual device returned failure | Diagnose via availability check; offer retry | "SwitchLink could not create the virtual controller." | Path (CoreHID/DriverKit), result, descriptor id |
| SL-VH-002 | Required entitlement missing or not approved | Critical | `com.apple.developer.hid.virtual.device` (restricted, approval process undocumented) or DriverKit entitlements absent from signature/profile | Developer action; app shows setup-required state; physical connection monitoring still usable | "The virtual controller feature is not enabled in this build." | Entitlement presence per code-signature, provisioning info |
| SL-VH-003 | Invalid HID report descriptor | Error | Descriptor rejected by system | Developer-level defect; fall back to alternate descriptor if defined | "The virtual controller definition was rejected by macOS." | Descriptor id/length, system result |
| SL-VH-004 | Virtual device activation failed | Error | Activation call failed | Retry once; re-create | "Could not start the virtual controller." | Phase, error |
| SL-VH-005 | Input report dispatch failed | Warning | Dispatch error or device invalidated | Retry; if persistent re-create device | — | Failure count, last error |
| SL-VH-006 | Accessibility permission required or denied **[UNCONFIRMED]** | Error | Creating a virtual HID device may trigger the Accessibility (TCC) prompt (Apple forum, https://developer.apple.com/forums/thread/822647); whether a pure gamepad descriptor avoids it is unconfirmed | Guide user to System Settings > Privacy & Security > Accessibility | "macOS needs permission before SwitchLink can create the virtual controller. Open System Settings > Privacy & Security > Accessibility." | TCC state if queryable, trigger phase |
| SL-VH-007 | Virtual device removed by the system | Warning | Device invalidated/removed externally | Re-create automatically (bounded) | "The virtual controller was removed. Recreating it…" | Removal reason if provided |
| SL-VH-008 | Virtual device not visible to GameController apps | Info | Expected limitation: OS game-controller support ignores virtual HID devices (Apple engineer statement, https://developer.apple.com/forums/thread/812774); unconfirmed by test | Show compatibility note: apps using IOKit HID/SDL may work, GameController-only apps may not | "Some apps that use Apple's GameController framework may not detect the virtual controller." | Probe result (PoC-VH-02) |
| SL-VH-009 | Duplicate input suspected | Warning | Same physical controller also visible to the OS/app as a native device (e.g. if controller is also bonded as a system HID device) | Advise disabling one source; dedup per HID-001 | "The game may be seeing both the real and the virtual controller." | Devices enumerated, heuristic reason |
| SL-VH-010 | Recovery after system sleep failed | Error | Virtual device invalid after wake or connection not restored | Re-create virtual device, re-run session recovery | "SwitchLink could not restore the virtual controller after sleep." | Sleep duration, steps tried |
| SL-VH-011 | System extension approval pending (DriverKit path) | Warning | User has not approved the extension in System Settings (flow UNCONFIRMED here) | Show instructions; poll activation state | "Approve the SwitchLink driver in System Settings > Privacy & Security." | Request state |
| SL-VH-012 | System extension activation failed (DriverKit path) | Error | App not in Applications, signature/team mismatch, missing entitlement | Fix installation; instruct user | "SwitchLink's driver could not be installed. Move SwitchLink to the Applications folder and try again." | OSSystemExtension error code, location check |
| SL-VH-013 | macOS version unsupported for virtual device | Critical | CoreHID virtual device requires macOS 15.0+ | None; feature disabled | "The virtual controller requires macOS 15 or later." | OS version |
| SL-VH-014 | Unhandled Set/Get Report request from system client | Info | Client requested a feature report the device does not implement | Return defined default per HID-001 | — | Report id, direction |
| SL-VH-015 | Virtual device feature conflict with another source | Warning | Another component already publishes the same identity (e.g. leftover device from previous run) | Remove stale device, re-create | — | Existing device summary |

### 9.7 SL-DV — Device information / lifecycle

| Code | Description | Severity | Cause | Recovery | User message | Diagnostic info |
|---|---|---|---|---|---|---|
| SL-DV-001 | Battery information unavailable | Info | Capability not present for this firmware/state | Show "unavailable" (no fabricated percent) | "Battery level is not available." | Capability evidence class |
| SL-DV-002 | Battery query failed | Warning | Command timeout/rejection | Retry later with backoff | — | Command, status |
| SL-DV-003 | Firmware information unavailable | Info | Query failed or unsupported | Continue; use heuristic profile | "Firmware version could not be read." | Command, status |
| SL-DV-004 | Hardware identity mismatch | Warning | VID/PID or firmware type differ from the advertised identity | Re-evaluate identity; warn user | "This controller reports a different identity than expected." | Advertised vs reported identity |
| SL-DV-005 | Known-device record conflict | Warning | Same controller matched to multiple records or stale record | Merge/prompt | "Duplicate controller records were found." | Record ids |
| SL-DV-006 | Unknown device reference | Error | `DeviceID` not in store | Re-discover | "This controller is no longer in your saved list." | DeviceID |
| SL-DV-007 | Session history write failed | Warning | Persistence error | Retry; keep in memory | — | Underlying SL-DB code |
| SL-DV-008 | Charge state unavailable | Info | Not reported | Hide charge indicator | — | Source attempted |
| SL-DV-009 | Firmware not in compatibility registry | Warning | New firmware version | Use closest profile in "unverified" mode; log for developers | "This controller firmware has not been tested with SwitchLink." | Firmware version, nearest profile |
| SL-DV-010 | Multiple controllers detected; extra ignored | Info | Product scope is a single active controller in 1.0 unless SRS states otherwise (see SRS-001) | Allow user to choose | "More than one controller was found. Choose which one to use." | Devices list |
| SL-DV-011 | Device name unavailable | Info | Generic Access name value NOT FOUND for this firmware | Use fallback label | — | — |
| SL-DV-012 | Forget device failed | Error | Persistence error or active session | Retry after disconnect | "Could not remove this controller from the list." | DeviceID, underlying code |

### 9.8 SL-DB — Persistence / Data

| Code | Description | Severity | Cause | Recovery | User message | Diagnostic info |
|---|---|---|---|---|---|---|
| SL-DB-001 | Data store could not be opened | Critical | Corrupt store, permission, disk full | Offer reset (with export attempt), run with in-memory defaults | "SwitchLink could not open its data. You can continue with defaults or reset the data." | Store location (redacted), underlying error |
| SL-DB-002 | Data migration failed | Critical | Schema migration error | Keep a backup copy, run with defaults, offer retry | "SwitchLink could not update its data to the new version. Your original data was kept." | From/to schema versions, step |
| SL-DB-003 | Save failed | Error | Disk full, store locked, validation | Retry; keep unsaved change in memory and notify | "Your changes could not be saved." | Entity kind, underlying error |
| SL-DB-004 | Fetch failed | Error | Store error | Retry, fall back to defaults | "Could not load data." | Entity kind, error |
| SL-DB-005 | Profile validation failed | Error | Values out of range / inconsistent | Reject with field-level messages | "This profile has invalid values." | Field list |
| SL-DB-006 | Profile not found | Error | Deleted/never existed | Select default profile | "The selected profile no longer exists. The Default profile was applied." | Profile id |
| SL-DB-007 | Profile name already exists | Warning | Duplicate name | Ask to rename | "A profile with this name already exists." | Name |
| SL-DB-008 | Profile import failed | Error | Corrupt/unsupported file | Reject; no partial import | "That file is not a valid SwitchLink profile." | Parse step, format version |
| SL-DB-009 | Profile export failed | Error | Destination not writable | Retry elsewhere | "Could not write the profile file." | Destination (redacted), error |
| SL-DB-010 | Unsupported schema/profile version | Error | File or store from a newer app version | Ask user to update the app | "This data was created by a newer version of SwitchLink." | Found vs supported version |
| SL-DB-011 | Default profile cannot be deleted | Warning | Attempt to delete a built-in profile | Block | "Built-in profiles cannot be deleted. Duplicate it to make changes." | Profile id |
| SL-DB-012 | Store corruption detected | Critical | Integrity check failure | Backup + reset flow, restore defaults | "Saved data appears to be damaged." | Check type, entity counts |
| SL-DB-013 | Invalid preference value | Warning | Out-of-range stored value | Reset that preference to default | — | Key, value summary |
| SL-DB-014 | Concurrent modification conflict | Warning | Two writers (should not occur under single-writer rule) | Last-writer-wins with log; defect flag | — | Entity, versions |
| SL-DB-015 | Diagnostic log write failure | Warning | Persistent diagnostic store unavailable or full | Fall back to os.Logger only; retry on next session | — | Store error, free space |

### 9.9 SL-SY — System / Application

| Code | Description | Severity | Cause | Recovery | User message | Diagnostic info |
|---|---|---|---|---|---|---|
| SL-SY-001 | Unsupported macOS version | Critical | Below minimum (baseline macOS 15+) | Exit with message | "SwitchLink requires macOS 15 or later." | OS version |
| SL-SY-002 | Unsupported hardware architecture | Warning | Non-Apple-Silicon host (target is Apple Silicon, NFR-002) | Continue unsupported or block per REL-001 policy | "SwitchLink is designed for Apple Silicon Macs." | Architecture |
| SL-SY-003 | Sleep/wake handling error | Error | Failure restoring session after wake | Full session restart | "SwitchLink is restoring the controller connection after sleep." | Sleep duration, step failed |
| SL-SY-004 | Internal invariant violation | Critical | Defect | Capture state to diagnostics, fail the affected session (not the whole app where possible) | "Something unexpected happened. You can export diagnostics from the Diagnostics screen." | Assertion id, state dump (redacted) |
| SL-SY-005 | Resource limit reached (memory/trace buffer) | Warning | Buffer caps exceeded, memory pressure | Trim buffers, stop traces | "Diagnostics capture was stopped to save memory." | Buffer sizes, pressure level |
| SL-SY-006 | Log write failed | Warning | Disk/permission | Keep ring buffer only | — | Underlying error |
| SL-SY-007 | Log/diagnostics export failed | Error | Destination issue | Retry other location | "Could not export diagnostics." | Destination (redacted), error |
| SL-SY-008 | Permission onboarding incomplete | Warning | User skipped required permission step | Re-show onboarding card | "Some permissions are still needed for full functionality." | Missing permission set |
| SL-SY-009 | Task cancelled unexpectedly | Warning | Parent task cancelled outside normal teardown | Restart affected stage | — | Task name, parent |
| SL-SY-010 | Clock/monotonic time anomaly | Info | Time jump | Rebase timestamps | — | Delta |
| SL-SY-011 | Required configuration missing | Error | Bundled registry/descriptor data missing (packaging defect) | Reinstall | "SwitchLink is missing required files. Please reinstall." | Resource name |
| SL-SY-012 | Redaction failed or unsafe export blocked | Error | Redaction rule error; export blocked rather than leaking | Block export, report | "Diagnostics could not be exported safely." | Rule id |
| SL-SY-013 | Launch-at-login / background item registration failed | Warning | System refused registration | Inform user | "Could not enable start at login." | Error |
| SL-SY-014 | Update mechanism error **[provisional until REL-001 decides]** | Warning | Update check/installation failure | Retry later | "Could not check for updates." | Error |

---

## 10. Cross-references and Coverage

### 10.1 Requirement coverage by contract

| Requirement group | Primary contract(s) |
|---|---|
| FR-BT-001..012 | BluetoothManager (4.1), ControllerSession (4.3), DiagnosticsManager (FR-BT-012) |
| FR-PR-001..010 | ProtocolEngine (4.2) |
| FR-IN-001..012 | InputEngine (4.4), ProfileManager (settings), UI Input Tester |
| FR-MO-001..010 | MotionEngine (4.5) |
| FR-HA-001..010 | HapticsEngine (4.6) |
| FR-DV-001..007 | BatteryManager (4.7), ControllerSession (4.3), ProfileManager (known devices), DiagnosticsManager (history) |
| FR-VH-001..012 | VirtualHIDManager (4.8) |
| FR-PF-001..008 | ProfileManager (4.9) |
| NFR-003, NFR-004, NFR-005 | Sections 6, 8 (streams, isolation) — targets only |
| NFR-010 | DiagnosticsManager (4.10), section 7 |
| NFR-011 | ControllerSession (4.3), VirtualHIDManager (recoverAfterWake) |
| NFR-012..014 | Section 2 principles, section 5 ownership |

### 10.2 Error-code consumers

| Document | Uses |
|---|---|
| [UI-001](UI-001-User-Interface-Specification.md) | "User message" column as canonical text for every screen error state |
| [TST-001](../06-Engineering/TST-001-Testing-Strategy.md) | Negative-path test cases reference SL codes (e.g. TC-BT-004 negative variants) |
| [QA-001](../06-Engineering/QA-001-Quality-Assurance.md) | Defect classification by subsystem prefix |
| [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md) | Permission-related codes SL-BT-003, SL-VH-002, SL-VH-006, SL-VH-011/012 |
| [RISK-001](../07-Operations/RISK-001-Risk-Register.md) | Risks map to SL families (e.g. RISK for CoreHID limits ↔ SL-VH-008) |
| [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [HAP-001](../04-Subsystems/HAP-001-Haptics-Engine-Specification.md), [MOT-001](../04-Subsystems/MOT-001-Motion-Engine-Specification.md), [INP-001](../04-Subsystems/INP-001-Input-Engine-Specification.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md) | Subsystem-specific recovery behaviour per code; they must not introduce new codes (request additions here) |

### 10.3 Provisional decisions affecting this document

| Item | Status | Resolved by |
|---|---|---|
| Pipeline actors separate vs session-owned pipeline | Provisional | PoC performance measurement; ADR-008 |
| CoreHID vs DriverKit virtual device | Provisional | PoC-VH-01, PoC-VH-03; ADR-006/007 |
| HD rumble frame encoding | Unknown | PoC-HA-01 |
| BLE motion packing | Unknown | PoC-MO-01 |
| Optional pairing exchange | Provisional (default off) | PoC-BT-01 |
| Entitlement approval | Unconfirmed | ADR-010, SEC-001 |
| Multi-controller support scope | See SRS-001 | SRS-001 |

---

## Sources

| # | Source | URL |
|---|---|---|
| 1 | CoreBluetooth `CBCentralManager` | https://developer.apple.com/documentation/corebluetooth/cbcentralmanager |
| 2 | `scanForPeripherals(withServices:options:)` (connect never times out; scan guidance) | https://developer.apple.com/documentation/corebluetooth/cbcentralmanager/scanforperipherals(withservices:options:) |
| 3 | `maximumWriteValueLength(for:)` | https://developer.apple.com/documentation/corebluetooth/cbperipheral/maximumwritevaluelength(for:) |
| 4 | `NSBluetoothAlwaysUsageDescription` | https://developer.apple.com/documentation/bundleresources/information-property-list/nsbluetoothalwaysusagedescription |
| 5 | CoreHID `HIDVirtualDevice` | https://developer.apple.com/documentation/corehid/hidvirtualdevice |
| 6 | CoreHID overview | https://developer.apple.com/documentation/corehid |
| 7 | Creating virtual devices (CoreHID) | https://developer.apple.com/documentation/corehid/creatingvirtualdevices |
| 8 | Apple forum: CoreHID/DriverKit entitlements (DTS) | https://developer.apple.com/forums/thread/820708 |
| 9 | Apple forum: Accessibility prompt for HIDVirtualDevice | https://developer.apple.com/forums/thread/822647 |
| 10 | Apple forum: game controller stack ignores virtual HID | https://developer.apple.com/forums/thread/812774 |
| 11 | SystemExtensions | https://developer.apple.com/documentation/systemextensions |
| 12 | SwiftData | https://developer.apple.com/documentation/swiftdata |
| 13 | Adopting Swift 6 | https://developer.apple.com/documentation/swift/adoptingswift6 |
| 14 | ndeadly/switch2_controller_research (community protocol notes; unlicensed — cited, not copied) | https://github.com/ndeadly/switch2_controller_research |
| 15 | SDL hidapi Switch 2 driver (zlib) | https://raw.githubusercontent.com/libsdl-org/SDL/main/src/joystick/hidapi/SDL_hidapi_switch2.c |
| 16 | Internal research notes | `research/apple-apis-notes.md`, `research/nintendo-protocol-notes.md` |

## Revision History

| Version | Date | Author role | Change |
|---|---|---|---|
| 1.0-draft | 2026-12-19 | Software Architect | Initial draft: ten contracts, event model, concurrency strategy, unified error catalogue (9 prefixes). |
