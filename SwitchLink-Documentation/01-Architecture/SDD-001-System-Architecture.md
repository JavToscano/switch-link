# SDD-001 System Architecture

| Field | Value |
|---|---|
| Document ID | SDD-001 |
| Title | SwitchLink Software Design Document - System Architecture (master) |
| Version | 1.0-draft |
| Status | Draft (architecture proposed; virtual-device layer Provisional, see ADR-006/007/010) |
| Owner role | Software Architect |
| Related docs | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [ADR-001](ADR-001-Architecture-Decisions.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [INP-001](../04-Subsystems/INP-001-Input-Engine-Specification.md), [MOT-001](../04-Subsystems/MOT-001-Motion-Engine-Specification.md), [HAP-001](../04-Subsystems/HAP-001-Haptics-Engine-Specification.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [UI-001](../05-Application/UI-001-User-Interface-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md), [PERF-001](../06-Engineering/PERF-001-Performance-Specification.md), [TST-001](../06-Engineering/TST-001-Testing-Strategy.md), [ROADMAP-001](../07-Operations/ROADMAP-001-Development-Roadmap.md), [RISK-001](../07-Operations/RISK-001-Risk-Register.md), [GLOSSARY-001](../08-Reference/GLOSSARY-001-Technical-Glossary.md) |
| Validation status | Design only. No part has been validated on hardware; protocol-derived assumptions carry evidence classes from PRO-001 (currently none is C1). |

## 1. Purpose, vision and scope of this document

This is the master design document. It defines the layered architecture, the components and their responsibilities, the runtime behaviour (data flow, connection lifecycle, concurrency), the cross-cutting concerns, and the allocation of every requirement group to components. It does **not** restate requirements ([SRS-001](../02-Requirements/SRS-001-Software-Requirements.md) owns them), protocol bytes ([PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md) owns them), error codes ([API-001](../05-Application/API-001-Internal-Interfaces.md) owns them) or decisions ([ADR-001](ADR-001-Architecture-Decisions.md) owns them). Subsystem-level detail lives in the subsystem specifications; this document gives the contract each of them must honour.

### 1.1 Product vision

SwitchLink is a native macOS application that connects a Nintendo Switch 2 Pro Controller over Bluetooth LE with its own protocol implementation, interprets buttons, sticks and motion, drives haptics where possible, lets the user manage profiles and diagnose the link, and republishes the controller as a virtual gamepad that macOS games and emulators can use, with no third-party bridge software.

### 1.2 Quality goals (ordered)

1. **Correctness of the input path** (no stuck buttons, no cross-report mask reuse, deterministic neutral state on disconnect).
2. **Resilience** (reconnect, sleep/wake, protocol recovery; NFR-006/008/011).
3. **Low latency** (targets NFR-004/005; targets, not guarantees).
4. **Evolvability under uncertainty**: the protocol is community-documented, single-source, and firmware-dependent; the virtual-device mechanism is undecided. Architecture isolates both behind replaceable boundaries.
5. **Privacy and least privilege** (NFR-009, SEC-001).

## 2. Constraints

| ID | Constraint | Source | Consequence |
|---|---|---|---|
| CON-01 | Swift 6 language mode; native Apple stack only | ADR-001, NFR-001/016 | No third-party runtime libraries. |
| CON-02 | macOS 15+ baseline, Apple Silicon | NFR-002, CoreHID `HIDVirtualDevice` macOS 15.0+ | Lower baselines only if ADR-006 flips to DriverKit (but SwiftData needs 14+). |
| CON-03 | BLE only; CoreBluetooth public API | ADR-003 | No ATT handles, no connection-interval control, `connect` has no timeout. |
| CON-04 | Proprietary protocol known from community research only (class C2/C3/C4) | PRO-001 | Everything protocol-related is behind a versioned, firmware-aware Protocol layer; hardware verification is a gating activity. |
| CON-05 | Virtual device needs a restricted entitlement (CoreHID) or DriverKit approvals | ADR-006/010 | L8 behind a backend abstraction; PoC gates. |
| CON-06 | UI never touches hardware | NFR-012 | UI only talks to the Application layer. |
| CON-07 | No private APIs, no flash writes, no firmware commands | SEC-001 | Command allow-list in Protocol layer. |
| CON-08 | All data local, no telemetry | NFR-009 | No network entitlement, no analytics SDKs. |
| CON-09 | Development on a Mac Studio (M5); controller hardware access required for any C1 evidence | Project | Hardware tests are not automatable on CI without the device. |
| CON-10 | No fictitious timelines | ROADMAP-001 | Phases defined by gates, not durations. |

## 3. Architecture principles

| ID | Principle | Practical rule |
|---|---|---|
| AP-01 | Strict downward layering | A layer calls only the layer below via protocols; upward communication only via event streams (ADR-008). |
| AP-02 | Hardware abstraction by protocol | L3 and L8 expose protocol-typed interfaces so L4-L7 and tests run against fakes (NFR-014). |
| AP-03 | Pure engines | Input, Motion and Haptics engines are deterministic functions of (raw state, configuration snapshot, time); no I/O, no store access. |
| AP-04 | Evidence-tagged protocol | Every protocol assumption used in code is traced to a PRO-001 row and its evidence class; unverified items are feature-flagged to fail safe. |
| AP-05 | Discover, never hard-code | GATT elements are found by UUID at runtime; handles are documentation only (PRO-001 C2/C3). |
| AP-06 | Fail safe to neutral | Any loss of trust in the input path publishes a neutral state to the virtual device before recovery. |
| AP-07 | Immutable configuration snapshots | Profiles are applied as atomic `Sendable` snapshots (ADR-009). |
| AP-08 | Bounded everything | Queues, logs, histories have explicit bounds and drop policies (NFR-007). |
| AP-09 | One source of truth per fact | Specs reference, never duplicate (this document included). |

## 4. Layered architecture

Subsystem IDs: BT, PR, IN, MO, HA, VH, DV, PF, UI, DB, SY. The nine layers are L1 to L9; the same IDs are used by TRACE-001.

### 4.1 Layer diagram

```mermaid
flowchart TB
  subgraph L1["L1 Presentation (UI)"]
    UI1[Dashboard]; UI2[Device Manager]; UI3[Input Tester]; UI4[Motion Lab]; UI5[Haptics Studio]; UI6[Profiles]; UI7[Settings]; UI8[Diagnostics]
  end
  subgraph L2["L2 Application (SY, DV, PF coordination)"]
    A1[Application Coordinator]; A2[Controller Coordinator]; A3[Session Manager]; A4[State Manager]; A5[Device Lifecycle Manager]; A6[Configuration Manager]; A7[Event Dispatcher]
  end
  subgraph L3["L3 Connectivity (BT)"]
    B1[Bluetooth Manager]; B2[BLE Scanner]; B3[BLE Connection Manager]; B4[GATT Discovery]; B5[Characteristic Manager]; B6[Notification Manager]; B7[Reconnection Manager]; B8[Bluetooth Diagnostics]
  end
  subgraph L4["L4 Protocol (PR)"]
    P1[Protocol Discovery]; P2[Initialization]; P3[Command Encoder]; P4[Command Dispatcher]; P5[Response Parser]; P6[Input Report Parser]; P7[Protocol State Machine]; P8[Firmware Compatibility Registry]; P9[Error Recovery]
  end
  L5["L5 Input Engine (IN)"]
  L6["L6 Motion Engine (MO)"]
  L7["L7 Haptics Engine (HA)"]
  subgraph L8["L8 Device Integration (VH)"]
    V1[Virtual HID Manager]; V2[Virtual Device Descriptor]; V3[Input Report Publisher]; V4[Device Lifecycle]; V5[System Integration]; V6[Driver Management]
  end
  subgraph L9["L9 Persistence (DB)"]
    D1[Device Repo]; D2[Profile Repo]; D3[Calibration Repo]; D4[HapticPreset Repo]; D5[Preferences Repo]; D6[Diagnostic Repo]
  end
  L1 --> L2
  L2 --> L3
  L2 --> L5
  L2 --> L6
  L2 --> L7
  L2 --> L8
  L2 --> L9
  L3 --> L4
  L4 --> L5
  L4 --> L6
  L7 --> L4
  L5 --> L8
  L6 --> L8
```

Reading rules for the diagram: arrows are *call or ownership direction*; data flowing upward (reports, state, errors) travels on event streams (ADR-008) and does not create upward dependencies. L7 Haptics sends encoded commands through L4 (Command Encoder/Dispatcher), never through L3 directly. L8 is driven by L5/L6 output and by L2 lifecycle commands.

### 4.2 Layer responsibilities summary

| Layer | Subsystem ID(s) | Responsibility | Detailed spec |
|---|---|---|---|
| L1 Presentation | UI | Views and view models; user intent in, display state out | [UI-001](../05-Application/UI-001-User-Interface-Specification.md) |
| L2 Application | SY, DV, PF | Orchestration, session and state, device lifecycle, configuration, event routing, error-to-user mapping | this document, [API-001](../05-Application/API-001-Internal-Interfaces.md) |
| L3 Connectivity | BT | CoreBluetooth wrapping: scanning, connect, GATT, notifications, reconnection | [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md) |
| L4 Protocol | PR | Nintendo protocol: init, commands, parsing, state machine, firmware registry, recovery | [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md) |
| L5 Input | IN | Buttons, sticks, calibration, deadzones, curves, remapping, drift | [INP-001](../04-Subsystems/INP-001-Input-Engine-Specification.md) |
| L6 Motion | MO | IMU conversion, calibration, filtering, fusion, orientation | [MOT-001](../04-Subsystems/MOT-001-Motion-Engine-Specification.md) |
| L7 Haptics | HA | Effects, patterns, priority, queue, rumble encoding | [HAP-001](../04-Subsystems/HAP-001-Haptics-Engine-Specification.md) |
| L8 Device Integration | VH | Virtual gamepad creation, descriptor, publishing, system integration, driver management | [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md) |
| L9 Persistence | DB | SwiftData repositories, migrations, preferences | [DATA-001](../05-Application/DATA-001-Data-Architecture.md) |

Subsystem ID to layer mapping: BT -> L3; PR -> L4; IN -> L5; MO -> L6; HA -> L7; VH -> L8; DV -> L2 (Device Lifecycle Manager, battery/info queries via L4) with persistence in L9; PF -> L2 (Configuration Manager) with persistence in L9; UI -> L1; DB -> L9; SY -> L2 plus cross-cutting concerns (section 10).

## 5. Component architecture

### 5.1 Component diagram

```mermaid
flowchart LR
  subgraph UI["L1 @MainActor"]
    VM[View Models]
  end
  subgraph APP["L2"]
    AC[Application Coordinator]
    CC[Controller Coordinator]
    SM[Session Manager]
    ST[State Manager]
    DLM[Device Lifecycle Manager]
    CM[Configuration Manager]
    ED[Event Dispatcher]
  end
  subgraph CONN["L3"]
    BM[Bluetooth Manager]
    SC[BLE Scanner]
    CN[BLE Connection Manager]
    GD[GATT Discovery]
    CH[Characteristic Manager]
    NM[Notification Manager]
    RM[Reconnection Manager]
    BD[Bluetooth Diagnostics]
  end
  subgraph PROTO["L4"]
    PD[Protocol Discovery]
    PI[Initialization]
    CE[Command Encoder]
    CD[Command Dispatcher]
    RP[Response Parser]
    IR[Input Report Parser]
    PS[Protocol State Machine]
    FR[Firmware Compat Registry]
    ER[Error Recovery]
  end
  IE[L5 Input Engine]
  ME[L6 Motion Engine]
  HE[L7 Haptics Engine]
  subgraph DEV["L8"]
    VHM[Virtual HID Manager]
    VDD[Virtual Device Descriptor]
    IRP[Input Report Publisher]
    SI[System Integration]
  end
  subgraph DB["L9"]
    REPO[Repositories]
  end
  VM --> AC
  AC --> CC
  CC --> SM
  CC --> DLM
  CC --> CM
  CC --> ED
  DLM --> BM
  BM --> SC
  BM --> CN
  CN --> GD
  GD --> CH
  CH --> NM
  CN --> RM
  BM --> BD
  NM --> IR
  NM --> RP
  PD --> FR
  PI --> PS
  CE --> CD
  CD --> CH
  IR --> IE
  IR --> ME
  RP --> DLM
  HE --> CE
  IE --> IRP
  ME --> IRP
  IRP --> VHM
  VHM --> VDD
  VHM --> SI
  CM --> REPO
  DLM --> REPO
  ER --> PS
```

### 5.2 Component glossary and ownership

| Component | Layer | Owner subsystem | Primary requirements | Spec location |
|---|---|---|---|---|
| Application Coordinator | L2 | SY | NFR-012 | this document 6.1 |
| Controller Coordinator | L2 | SY | FR-BT-011, FR-VH-005..007 | 6.1 |
| Session Manager | L2 | DV | FR-DV-005, FR-DV-006 | 6.1 |
| State Manager | L2 | SY | NFR-003 | 6.1 |
| Device Lifecycle Manager | L2 | DV | FR-DV-001..007, FR-BT-009 | 6.1 |
| Configuration Manager | L2 | PF | FR-PF-001..008 | 6.1, DATA-001 |
| Event Dispatcher | L2 | SY | FR-IN-010 | 6.1, API-001 |
| Bluetooth Manager, BLE Scanner, BLE Connection Manager, GATT Discovery, Characteristic Manager, Notification Manager, Reconnection Manager, Bluetooth Diagnostics | L3 | BT | FR-BT-001..012 | BLE-001 |
| Protocol Discovery, Initialization, Command Encoder, Command Dispatcher, Response Parser, Input Report Parser, Protocol State Machine, Firmware Compatibility Registry, Error Recovery | L4 | PR | FR-PR-001..010 | PRO-001 |
| Input Engine | L5 | IN | FR-IN-001..012 | INP-001 |
| Motion Engine | L6 | MO | FR-MO-001..010 | MOT-001 |
| Haptics Engine | L7 | HA | FR-HA-001..010 | HAP-001 |
| Virtual HID Manager, Virtual Device Descriptor, Input Report Publisher, Device Lifecycle (L8), System Integration, Driver Management | L8 | VH | FR-VH-001..012 | HID-001 |
| Device, Profile, Calibration, HapticPreset, Preferences, Diagnostic repositories | L9 | DB | FR-PF-*, FR-DV-006/007, FR-BT-012 | DATA-001 |

Two components are called "Device Lifecycle": the L2 *Device Lifecycle Manager* (known devices, connect intent, battery/info) and the L8 *Device Lifecycle* (virtual device create/remove). Where ambiguous, documents shall write "L2 DLM" or "L8 VDL".

### 5.3 Data granularity rules

- Raw bytes exist only in L3 (as `Data` from notifications) and L4 (parsers/encoders). Above L4 only typed values exist.
- Typed values crossing actors are `Sendable` value types: `RawInputState` (L4 output), `ProcessedInputState`, `MotionSample`/`Orientation`, `HapticCommand`, `DeviceInfo`, `ConnectionState`, `SLError`. Exact shapes are defined in API-001.
- The UI receives down-sampled snapshots (target refresh equals display refresh, 60 Hz) independent of the controller report rate.

## 6. Module specifications

Each subsection: responsibilities, dependencies, error model, test strategy, acceptance criteria. Test IDs are in [TST-001](../06-Engineering/TST-001-Testing-Strategy.md); error codes are in [API-001](../05-Application/API-001-Internal-Interfaces.md) (prefix shown). Acceptance criteria here are *module-level gates*; product acceptance is AC-01..18 in SRS-001.

### 6.1 L2 Application layer

| Aspect | Specification |
|---|---|
| Responsibilities | **Application Coordinator**: boot order, dependency wiring, global lifecycle (launch, quit, sleep/wake notifications). **Controller Coordinator**: orchestrates one active controller session end to end (select device, connect, initialise, start engines, start virtual device, stop). **Session Manager**: creates/closes session records, owns session timing and counters. **State Manager**: single source of truth for observable app state (connection, protocol, virtual device, battery) exposed to the UI as snapshots. **Device Lifecycle Manager**: known-device registry, connect intent, auto-reconnect policy decisions, battery/firmware query scheduling. **Configuration Manager**: profiles CRUD, active-profile resolution, snapshot publication (ADR-009). **Event Dispatcher**: routes lifecycle/control events, maps `SLError` to user-presentable states. |
| Dependencies | L3 (via `BluetoothTransport` protocol), L5-L8 (via engine protocols), L9 (repositories). Never L1. |
| Error model | Receives all SL-* codes from below; classifies by severity and applies recovery policy (section 10.1); user messages come from the API-001 catalogue. Own codes: SL-SY-NNN. |
| Test strategy | Unit tests with fake transport/engines; state-machine tests of the Controller Coordinator against the lifecycle diagram (section 7); integration tests with a simulated report source (TST-001). |
| Acceptance criteria | MC-L2-1 Every transition in the section 7 state diagram is covered by a test. MC-L2-2 No L2 type imports a UI framework. MC-L2-3 Profile switch is atomic (no mixed old/new settings in any published snapshot). |

### 6.2 L3 Connectivity (BT) - see [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md)

| Aspect | Specification |
|---|---|
| Responsibilities | Wrap CoreBluetooth: scanning with identity candidate filtering (FR-BT-001..003), connect with SwitchLink-side timeout (FR-BT-004), discover services/characteristics by UUID (FR-BT-005/006), subscribe/unsubscribe (FR-BT-007), classify disconnects (FR-BT-008), reconnection with bounded backoff (FR-BT-009), RSSI (FR-BT-010), multiple discovered devices (FR-BT-011), event logging (FR-BT-012). Expose only a `BluetoothTransport` abstraction (peripheral id, characteristic role, write, notification stream). |
| Dependencies | CoreBluetooth only (plus L2 for configuration of timeouts). |
| Error model | SL-BT-NNN (Bluetooth off/unauthorised, scan failure, connect timeout, service/characteristic missing, subscription failure, write failure, unexpected disconnect, reconnect exhausted). |
| Test strategy | Unit tests on a `BluetoothTransport` fake; hardware tests (HT) for real connect/discover/notify (TC-BT-*); stress tests of repeated connect/disconnect (TC-ST-*). CoreBluetooth cannot be mocked at the framework level, hence the thin wrapper. |
| Acceptance criteria | MC-L3-1 No ATT handle appears in code; roles resolved by UUID. MC-L3-2 All CoreBluetooth delegate callbacks are translated to typed events on one serial path. MC-L3-3 PoC-BT-01 passes before L3 is declared complete. |

### 6.3 L4 Protocol (PR) - see [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md)

| Aspect | Specification |
|---|---|
| Responsibilities | Select protocol variant from discovered GATT and firmware (Protocol Discovery, Firmware Compatibility Registry; FR-PR-008/009); run the init sequence (FR-PR-001); build/serialise commands with a command allow-list (read-only flash reads, LED, vibration sample, battery, firmware info, feature select; no flash write, no firmware update, no pairing 0x15 in 1.0) (FR-PR-002, CON-07); parse responses and match to requests (FR-PR-003); parse input reports into `RawInputState` and raw motion block (FR-PR-004); validate and reject invalid packets (FR-PR-005/006); timeouts (FR-PR-007); Protocol State Machine and Error Recovery (FR-PR-010). |
| Dependencies | L3 (`BluetoothTransport`). |
| Error model | SL-PR-NNN (init failure, command timeout, response mismatch, invalid packet, unsupported firmware, state inconsistency). Recovery order: re-send, re-init, resubscribe, reconnect (section 10.1). |
| Test strategy | Protocol tests (PT) on recorded/hand-crafted byte vectors for parsers, encoders and the state machine; fuzz-style property tests on malformed input; hardware tests for init and responses. Test vectors derived from PRO-001 are tagged with evidence class so that C3/C4 vectors are never reported as "verified". |
| Acceptance criteria | MC-L4-1 Parsers never trap on arbitrary bytes. MC-L4-2 Command allow-list enforced by construction. MC-L4-3 Every PRO-001 datum used has a row ID and evidence class referenced in code documentation. MC-L4-4 Unknown firmware yields a degraded-but-safe mode, not a crash. |

### 6.4 L5 Input Engine (IN) - see [INP-001](../04-Subsystems/INP-001-Input-Engine-Specification.md)

| Aspect | Specification |
|---|---|
| Responsibilities | Convert `RawInputState` to `ProcessedInputState`: button decode and remap (FR-IN-001, FR-IN-012), stick decode/normalise/calibrate (FR-IN-002..004), deadzone/sensitivity/curve/inversion (FR-IN-005..008), drift detection (FR-IN-009), event generation (FR-IN-010), feed Input Tester (FR-IN-011). Pure, configuration-snapshot driven (AP-03). |
| Dependencies | L4 types, configuration snapshot (from L2), calibration data (from L2/L9 through L4 flash reads). |
| Error model | SL-IN-NNN (calibration unreadable or implausible, invalid raw range, configuration invalid). |
| Test strategy | Unit tests with table-driven vectors; property tests (monotonic curves, deadzone bounds, symmetric inversion); hardware test of every button and stick range (TC-IN-001/002). |
| Acceptance criteria | MC-L5-1 Processing is side-effect free. MC-L5-2 Button edges never dropped on the hot path. MC-L5-3 Output range is exactly the range defined in INP-001 for all inputs including corrupted calibration (fallback applied). |

### 6.5 L6 Motion Engine (MO) - see [MOT-001](../04-Subsystems/MOT-001-Motion-Engine-Specification.md)

| Aspect | Specification |
|---|---|
| Responsibilities | Decode motion samples (FR-MO-001/002) once their packing is established (PoC-MO-01), apply calibration and bias compensation (FR-MO-003/004), filter (FR-MO-005), orientation and fusion (FR-MO-006/007), sensitivity (FR-MO-008), expose processed data (FR-MO-009), enable/disable (FR-MO-010). |
| Dependencies | L4 raw motion block, configuration snapshot. Isolated from L5 (independent pipelines). |
| Error model | SL-MO-NNN (unsupported packing, timestamp anomaly, saturation, calibration missing). |
| Test strategy | Unit tests with synthetic IMU streams (known rotations, constant bias, noise); numerical tolerance tests; hardware tests for sign conventions/axes (TC-MO-*). |
| Acceptance criteria | MC-L6-1 Disabled motion costs no processing and requests no IMU data. MC-L6-2 No sensor specification is asserted without a PRO-001 row. MC-L6-3 Gated on PoC-MO-01. |

### 6.6 L7 Haptics Engine (HA) - see [HAP-001](../04-Subsystems/HAP-001-Haptics-Engine-Specification.md)

| Aspect | Specification |
|---|---|
| Responsibilities | Effect library, pattern model, priority/queue/interrupt (FR-HA-005..009), intensity and frequency parameters with safe caps (FR-HA-003/004), encode to controller rumble format (FR-HA-002) via L4, manual tests (FR-HA-010). |
| Dependencies | L4 Command Encoder/Dispatcher. Reads HapticPreset via L2. |
| Error model | SL-HA-NNN (unsupported encoding, queue overflow, write failure, effect invalid). |
| Test strategy | Unit tests of scheduler/queue/priority with a virtual clock; encoder tests only against a recorded format (Pending PoC-HA-01); hardware perceptual tests (manual, documented in QA-001). |
| Acceptance criteria | MC-L7-1 Scheduler is deterministic under a virtual clock. MC-L7-2 Amplitude never exceeds the configured cap. MC-L7-3 Queue is bounded. MC-L7-4 Gated on PoC-HA-01 for rumble encoding. |

### 6.7 L8 Device Integration (VH) - see [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md)

| Aspect | Specification |
|---|---|
| Responsibilities | Create and own the virtual gamepad (FR-VH-001), descriptor (FR-VH-002/003), publish reports (FR-VH-004), sync state and neutral-on-disconnect (FR-VH-005/006), handle removal/recreation (FR-VH-007), system integration and approval flows (FR-VH-008), duplicate avoidance (FR-VH-011), sleep/wake recovery (FR-VH-012). Contains the `VirtualHIDBackend` abstraction with CoreHID (default) and DriverKit (contingent) implementations (ADR-006). Receives output/feature reports from consumers via delegate and forwards to L2 (rumble). |
| Dependencies | CoreHID (or DriverKit system extension), L5/L6 output types, L2 lifecycle commands. |
| Error model | SL-VH-NNN (entitlement missing, creation failed, activation failed, dispatch failed, device removed by system, permission denied). |
| Test strategy | Unit tests of descriptor generation (byte-for-byte golden files stored in HID-001) and report packing; integration tests with a mock backend; hardware/system tests (PoC-VH-01/02 consumers: IOKit/SDL test tool, Steam, emulators). |
| Acceptance criteria | MC-L8-1 Report packing matches the descriptor (round-trip test). MC-L8-2 Neutral report published within one pipeline step of disconnect. MC-L8-3 Backend swap does not alter any type above L8. MC-L8-4 Gated on PoC-VH-01. |

### 6.8 L9 Persistence (DB) - see [DATA-001](../05-Application/DATA-001-Data-Architecture.md)

| Aspect | Specification |
|---|---|
| Responsibilities | Repositories for Device, Profile, Calibration, HapticPreset, Preferences, Diagnostic data; schema versioning and migrations; import/export validation envelopes; retention and bounds. |
| Dependencies | SwiftData, UserDefaults. |
| Error model | SL-DB-NNN (store unavailable, migration failed, validation failed, import rejected, record not found). |
| Test strategy | Unit tests with in-memory stores; migration tests across all released schema versions; corruption-handling tests. |
| Acceptance criteria | MC-L9-1 Every repository operation is async and actor-isolated. MC-L9-2 Migration from every earlier schema version is tested. MC-L9-3 Default profiles seeded idempotently. |

### 6.9 L1 Presentation (UI) - see [UI-001](../05-Application/UI-001-User-Interface-Specification.md)

| Aspect | Specification |
|---|---|
| Responsibilities | Eight screens (Dashboard, Device Manager, Input Tester, Motion Lab, Haptics Studio, Profiles, Settings, Diagnostics), view models on `@MainActor`, permission explanation flows. |
| Dependencies | L2 only (State Manager snapshots, intent calls). |
| Error model | Displays messages for SL-* codes from the catalogue; never interprets raw protocol data. |
| Test strategy | View-model unit tests; snapshot/UI tests where practical; accessibility checklist in QA-001; performance check of live views (NFR-003). |
| Acceptance criteria | MC-L1-1 No import of CoreBluetooth/CoreHID in L1 modules. MC-L1-2 Live views consume throttled snapshots. |

## 7. Connection lifecycle

### 7.1 State diagram

Application-level states of the Controller Coordinator, composed from L3 and L4 states. The "Protocol init" sub-states are defined by the Protocol State Machine in PRO-001; "Virtual device" states are defined in HID-001.

```mermaid
stateDiagram-v2
  [*] --> Idle
  Idle --> BluetoothUnavailable: BT off / unauthorized
  BluetoothUnavailable --> Idle: BT available
  Idle --> Scanning: user scan / known device wanted
  Scanning --> Candidate: device matched (FR-BT-002)
  Candidate --> Connecting: user select / auto
  Connecting --> Discovering: link up
  Connecting --> Idle: timeout (SL-BT)
  Discovering --> Validating: services found
  Discovering --> Failed: service/characteristic missing
  Validating --> Initializing: identity validated (FR-BT-003)
  Validating --> Failed: not a supported controller
  Initializing --> Active: init complete, reports flowing
  Initializing --> Recovering: init error / timeout
  Active --> Recovering: protocol inconsistency / silence
  Active --> Disconnected: link loss / user disconnect / sleep
  Recovering --> Initializing: re-init
  Recovering --> Disconnected: recovery exhausted
  Disconnected --> Reconnecting: unexpected loss and policy allows
  Disconnected --> Idle: user-initiated
  Reconnecting --> Discovering: reconnected
  Reconnecting --> Idle: attempts exhausted (SL-BT reconnect)
  Failed --> Idle: user acknowledges
  Active --> Suspended: system sleep
  Suspended --> Reconnecting: system wake
```

### 7.2 State rules

| Rule | Description |
|---|---|
| LC-1 | On every transition out of `Active`, the virtual device receives a neutral input state before any recovery step (AP-06, FR-VH-005/006). |
| LC-2 | `Connecting` has a SwitchLink-owned timeout (CoreBluetooth `connect` never times out). |
| LC-3 | `Reconnecting` uses bounded backoff with a hard attempt/time limit defined in BLE-001; after exhaustion the state is `Idle` with a diagnostic entry (FR-BT-012). |
| LC-4 | `Validating` requires identity evidence from more than the advertised name (FR-BT-003). |
| LC-5 | `Suspended` is entered on the system sleep notification; resources are quiesced; wake enters `Reconnecting` (NFR-011, FR-VH-012). Whether the BLE link survives sleep is unverified (PoC-BT-01). |
| LC-6 | Every state change is a logged event with SL code if error-triggered (NFR-010). |
| LC-7 | One active controller in 1.0 (assumption A-1, section 11). |

### 7.3 Sequence: first connection (nominal, hypothesised)

```mermaid
sequenceDiagram
  participant UI as L1 UI
  participant CC as Controller Coordinator
  participant BT as L3 Bluetooth
  participant PR as L4 Protocol
  participant EN as L5/L6 Engines
  participant VH as L8 Virtual HID
  UI->>CC: connect(device)
  CC->>BT: scan, select candidate
  BT-->>CC: candidate(identity evidence)
  CC->>BT: connect
  BT->>BT: discover services by UUID
  BT-->>PR: roles resolved (input char, command char)
  PR->>PR: select protocol variant
  PR->>BT: enable notifications
  PR->>BT: init commands (PRO-001 sequence)
  BT-->>PR: responses
  PR-->>CC: protocol ready (firmware, battery)
  CC->>VH: ensure virtual device active
  CC->>EN: apply configuration snapshot
  PR-->>EN: input reports (stream)
  EN-->>VH: processed state
  CC-->>UI: state = Active
```

Validation status: the content of "init commands" and whether pairing is required for streaming are unverified (ASM-02, PoC-BT-01).

## 8. Data flow and concurrency

### 8.1 Data flow of an input report (BLE to virtual HID)

```mermaid
flowchart LR
  A[Controller] -- BLE notification --> B[CoreBluetooth delegate queue]
  B -- "Data (Sendable)" --> C[L3 Notification Manager]
  C -- ordered stream --> D[L4 Input Report Parser]
  D -- "validate, decode" --> E[RawInputState + raw motion block]
  E --> F[L5 Input Engine: calibrate, deadzone, curve, remap]
  E --> G[L6 Motion Engine: calibrate, filter, fuse]
  F -- ProcessedInputState --> H[L8 Input Report Publisher]
  G -- MotionSample/Orientation --> H
  H -- "pack per descriptor" --> I[HIDVirtualDevice dispatch]
  I --> J[System HID consumers]
  F -. throttled snapshot .-> K[L2 State Manager]
  G -. throttled snapshot .-> K
  K -.-> L[L1 UI @MainActor]
  D -. counters .-> M[L3/L4 diagnostics]
```

Stage budget (target allocation only, to be validated in PERF-001; no stage has been measured): the internal P95 target of NFR-004 covers notification delivery to HID dispatch, i.e. stages C to I. Per-stage budgets are defined in PERF-001; unmeasured actor hop count is the main uncertainty (open question OQ-04).

Hot-path rules:

1. No allocation-heavy work or logging at info level per report; counters aggregated and logged periodically.
2. One ordered pipeline per controller; stages may share an isolation domain to avoid hops (section 8.2).
3. If the consumer (virtual HID) is slow, latest-state-wins for analogue values, edge events preserved (ADR-008).
4. UI and persistence are off the hot path.

### 8.2 Concurrency and actor topology

Proposed topology (provisional until PERF-001 measures hop cost; ADR-004/008).

```mermaid
flowchart TB
  subgraph MA["@MainActor"]
    VM2[View Models]
  end
  subgraph AA["Application actor (L2)"]
    CO[Coordinators + State Manager + Event Dispatcher]
  end
  subgraph BA["Bluetooth actor (L3) + dedicated CB serial queue"]
    BTM[Bluetooth Manager et al.]
  end
  subgraph PA["Device pipeline actor (L4 + L5 + L6 hot path)"]
    PP[Parser, Protocol SM, Input Engine, Motion Engine]
  end
  subgraph HA2["Haptics actor (L7)"]
    HS[Scheduler / Queue]
  end
  subgraph VA["Virtual HID actor (L8)"]
    HV[HIDVirtualDevice owner / backend]
  end
  subgraph DA["Persistence actor (L9, ModelActor)"]
    RP2[Repositories]
  end
  VM2 <-- snapshots / intents --> CO
  CO <-- commands / events --> BTM
  BTM -- notifications --> PP
  PP -- commands --> BTM
  PP -- processed state --> HV
  CO -- config snapshot --> PP
  CO -- lifecycle --> HV
  HS -- encoded commands --> PP
  CO <-- async calls --> RP2
  CO <-- effects --> HS
```

Rules:

| ID | Rule |
|---|---|
| CC-1 | Each actor owns its mutable state exclusively; cross-actor data is `Sendable` value types only (Swift 6 strict concurrency). |
| CC-2 | `CBCentralManager` is created with a dedicated serial queue; delegate callbacks are forwarded to the Bluetooth actor via an `AsyncStream` continuation without blocking the delegate queue. |
| CC-3 | The Device pipeline actor merges L4/L5/L6 hot-path stages to avoid per-stage actor hops; the engines remain separate *types* (modularity) but are invoked synchronously inside the pipeline actor. Split into separate actors only if profiling proves it beneficial. |
| CC-4 | Cancellation is structured: the Controller Coordinator owns a task group per session; cancelling it on disconnect tears down streams in reverse order (UI, engines, HID neutral, protocol, transport). |
| CC-5 | No blocking calls, no `Thread.sleep`, no synchronous waits in any actor; timeouts use cooperative sleep with cancellation. |
| CC-6 | Haptics Scheduler runs its own clock on the Haptics actor; encoded writes are handed to the pipeline/Bluetooth actor through an async call with bounded queueing. |
| CC-7 | The Virtual HID actor is the only owner of the backend; `HIDVirtualDevice` is itself an actor and is wrapped, not shared. |
| CC-8 | Persistence never runs on the hot path; engines read only immutable snapshots. |

## 9. Allocation of requirements to components

Complete per-requirement allocation is in [TRACE-001](../02-Requirements/TRACE-001-Requirements-Traceability.md); this table allocates **groups** and lists the primary component(s).

| Requirement group (SRS-001) | Primary component(s) | Layer | Detail doc |
|---|---|---|---|
| FR-BT-001..003 | BLE Scanner, Bluetooth Manager, Protocol Discovery (identity validation) | L3/L4 | BLE-001, PRO-001 |
| FR-BT-004..008 | BLE Connection Manager, GATT Discovery, Characteristic Manager, Notification Manager | L3 | BLE-001 |
| FR-BT-009 | Reconnection Manager, Device Lifecycle Manager | L3/L2 | BLE-001 |
| FR-BT-010..012 | Bluetooth Diagnostics, Controller Coordinator, Diagnostic Repository | L3/L2/L9 | BLE-001 |
| FR-PR-001..003 | Initialization, Command Encoder/Dispatcher, Response Parser | L4 | PRO-001 |
| FR-PR-004..006 | Input Report Parser | L4 | PRO-001 |
| FR-PR-007, 010 | Protocol State Machine, Error Recovery | L4 | PRO-001 |
| FR-PR-008, 009 | Protocol Discovery, Firmware Compatibility Registry | L4 | PRO-001 |
| FR-IN-001..003, 012 | Input Engine (decode, normalise, remap) | L5 | INP-001 |
| FR-IN-004 | Input Engine + Calibration Repository + Command Dispatcher (flash read) | L5/L4/L9 | INP-001 |
| FR-IN-005..009 | Input Engine | L5 | INP-001 |
| FR-IN-010 | Event Dispatcher, Input Engine | L2/L5 | API-001 |
| FR-IN-011 | Input Tester view model, State Manager | L1/L2 | UI-001 |
| FR-MO-001..010 | Motion Engine (+ L4 raw motion block) | L6 | MOT-001 |
| FR-HA-001..010 | Haptics Engine (+ L4 encoder) | L7 | HAP-001 |
| FR-DV-001..004 | Device Lifecycle Manager, Command Dispatcher, Response Parser | L2/L4 | this doc 6.1, PRO-001 |
| FR-DV-005..007 | Session Manager, Device Repository | L2/L9 | DATA-001 |
| FR-VH-001..004 | Virtual HID Manager, Descriptor, Input Report Publisher | L8 | HID-001 |
| FR-VH-005..007, 012 | Virtual HID Manager, L8 Device Lifecycle, Controller Coordinator | L8/L2 | HID-001 |
| FR-VH-008 | System Integration, Driver Management | L8 | HID-001, SEC-001 |
| FR-VH-009..011 | Virtual HID Manager + descriptor choice (ADR-007) | L8 | HID-001 |
| FR-PF-001..008 | Configuration Manager, Profile Repository | L2/L9 | DATA-001, UI-001 |
| NFR-001, 002, 016 | Build/project configuration | SY | REL-001 |
| NFR-003 | State Manager throttling, view models | L1/L2 | UI-001, PERF-001 |
| NFR-004, 005 | Device pipeline (L4-L8 hot path) | L3-L8 | PERF-001 |
| NFR-006, 011 | Reconnection Manager, Controller Coordinator, Application Coordinator | L3/L2 | BLE-001 |
| NFR-007, 008 | All (bounded structures), soak harness | SY | PERF-001, TST-001 |
| NFR-009, 010 | Logging cross-cut, SEC-001 policy | SY | SEC-001 |
| NFR-012, 013, 014 | Module boundaries, protocol abstractions | SY | this doc |
| NFR-015 | Release pipeline | SY | REL-001 |
| AC-01..18 | See SRS-001 section 5 and TRACE-001 | - | - |

## 10. Cross-cutting concerns

### 10.1 Error handling

- **Taxonomy:** codes SL-XX-NNN, XX in BT, PR, IN, MO, HA, VH, DV, DB, SY. Catalogue and fields in [API-001 Error Model](../05-Application/API-001-Internal-Interfaces.md).
- **Representation:** a typed error value (code, severity, context, underlying cause, timestamp) that is `Sendable`; thrown within an actor, converted to events across actors.
- **Severity and default policy:**

| Severity | Meaning | Default policy |
|---|---|---|
| Info | Expected condition (e.g. user disconnect) | Log only. |
| Warning | Degraded but functional (e.g. one invalid packet) | Count, log at debug/notice, no user action. |
| Recoverable | Operation failed, automatic recovery possible | Escalating recovery: retry -> re-init -> resubscribe -> reconnect; user sees status. |
| Fatal-for-session | Session cannot continue (e.g. unsupported controller, entitlement missing) | Publish neutral, stop session, show message with action. |
| Fatal-for-app | Persistence unusable at launch, etc. | Run degraded (no persistence) where possible; otherwise show recovery dialog. |

- **Rule:** no layer swallows an error without logging; no layer shows raw error text to the user; the Event Dispatcher maps codes to catalogue messages.

### 10.2 Logging

- `os.Logger` with subsystem `com.switchlink` style naming (final identifier in REL-001) and per-layer categories (bluetooth, protocol, input, motion, haptics, virtualhid, device, database, system).
- Levels: debug (development detail, includes hex of packets, never persisted), info (state transitions), notice (user-relevant events), error/fault (SL errors). Privacy: device identifiers and serials are logged as private; hashed or truncated in exported diagnostics.
- Hot-path logging is aggregated (counters, periodic summaries) not per report (CC/8.1 rule 1).
- Diagnostic export is a local bounded file built from the Diagnostic Repository and log extracts; never transmitted (NFR-009).

### 10.3 Configuration

Configuration reaches engines only as immutable snapshots (ADR-009). Static configuration (timeouts, bounds, backoff, defaults) is defined in a typed configuration structure owned by L2, documented in the subsystem specs; no hidden constants in engines.

### 10.4 Security and privacy summary

Least privilege (entitlements only for Bluetooth, and for the virtual device), no network, no private APIs, command allow-list, import validation. Details: [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md).

### 10.5 Power and lifecycle

Sleep/wake handled by the Application Coordinator and Controller Coordinator (LC-5); idle scan is stopped when no wanted device exists; sensors are disabled when motion is unused (FR-MO-010) to reduce traffic.

## 11. Assumptions, scope decisions and open technical questions

### 11.1 Architecture assumptions

| ID | Assumption | Impact if wrong |
|---|---|---|
| A-1 | One active controller per app instance in 1.0 (multiple discovered/known devices allowed). | Multi-controller requires per-device pipelines and multiple virtual devices; component interfaces are designed with a device identifier to allow it. |
| A-2 | Engine processing is cheap relative to the stage costs of actor hops. | CC-3 merging already hedges; PERF-001 measures. |
| A-3 | Protocol variants are small in number (input characteristic and handle-shift variants known). | Registry grows; design supports it. |

### 11.2 Open technical questions

| ID | Question | Why it matters | Resolution path | Owner role |
|---|---|---|---|---|
| OQ-01 | Does the controller stream input to macOS without console-style pairing and does macOS ever initiate SMP with it? | Whole connection design. | PoC-BT-01 | Systems Engineer |
| OQ-02 | Which BLE characteristic and init sequence is required on current Pro firmware (C1, C2)? | FR-BT-006, FR-PR-001. | PoC-BT-01 | Protocol Engineer |
| OQ-03 | Can macOS reconnect unattended after link loss and after sleep? | NFR-006, NFR-011. | PoC-BT-01 | Systems Engineer |
| OQ-04 | What is the per-hop cost of actors/AsyncStream on the hot path on Apple Silicon? | ADR-008 performance clause, NFR-004. | PERF-001 benchmark spike | Software Architect |
| OQ-05 | Is the CoreHID restricted entitlement obtainable, and how long/under what conditions? | ADR-006/010. | Capability request; PoC-VH-01 | Release Manager |
| OQ-06 | Do Steam, SDL-based emulators and IOKit consumers enumerate a CoreHID virtual gamepad? | AC-10, AC-11. | PoC-VH-01, PoC-VH-02 | Systems Engineer |
| OQ-07 | Does a gamepad-only `HIDVirtualDevice` trigger the Accessibility prompt? | UX, MAS eligibility. | PoC-VH-01 | Software Architect |
| OQ-08 | What is the BLE HD rumble 16-byte format and does the 5-byte USB encoding apply? | FR-HA-001/002. | PoC-HA-01 | Protocol Engineer |
| OQ-09 | What are the IMU packing, scales and timestamp semantics for BLE report 0x09? | FR-MO-*. | PoC-MO-01 | Protocol Engineer |
| OQ-10 | How is battery level mapped to a percentage? Is the 0-9 level monotonic with voltage? | FR-DV-001. | PoC-BT-01 data collection | Protocol Engineer |
| OQ-11 | Which user-calibration address is correct (C6)? | FR-IN-004. | PoC-BT-01 flash read comparison | Protocol Engineer |
| OQ-12 | Can the connection interval/latency be influenced or observed on macOS? | NFR-005. | PoC-BT-01 measurement | Systems Engineer |
| OQ-13 | Is a sandboxed build viable with CoreBluetooth + CoreHID? | ADR-010, SEC-001. | PoC-VH-01 dry run | Release Manager |

## 12. Proof-of-concept gates

Gates are conditions that must hold before dependent work is declared complete (not start dates). Details and ordering in [ROADMAP-001](../07-Operations/ROADMAP-001-Development-Roadmap.md).

| PoC | Purpose | Exit criteria (pass) | On fail | Unblocks | Affects |
|---|---|---|---|---|---|
| PoC-BT-01 | Connect and initialise a real controller with CoreBluetooth; observe input reports | Scan, identify, connect, discover by UUID, subscribe, receive input reports with correct buttons/sticks; record firmware, advertisement bytes, input characteristic used; observe sleep/disconnect behaviour | Re-plan transport (ADR-003 reversal) or scope; update PRO-001 evidence classes; RISK escalation | P2-P4 completion, all FR-BT/PR/IN | OQ-01..03, 10..12 |
| PoC-VH-01 | CoreHID virtual gamepad visible to IOKit/SDL/Steam | `HIDVirtualDevice` created with entitlement; a test tool and Steam see it and read inputs | Try PoC-VH-03; record AC-10/11 limits | P7 | OQ-05..07; ADR-006/007/010 |
| PoC-VH-02 | GameController framework visibility | Document whether `GCController` enumerates the device (expected: not) | Document limitation in HID-001/QA-001 | AC-10/11 definitions | OQ-06 |
| PoC-VH-03 | DriverKit alternative | Dext published and consumer-visible, entitlements approved | Accept limitation; descope AC-10/11 | ADR-006 closure | OQ-05 |
| PoC-HA-01 | BLE rumble format | Verified actuation using a recorded 16-byte format with controlled amplitude | Sample-playback only haptics | P6 | OQ-08 |
| PoC-MO-01 | IMU packing and scales | Verified decoding with known rotations/gravity vector | Motion marked not verifiable | P5 | OQ-09 |

## 13. Document map and traceability

Authoritative owner of each fact class:

| Fact class | Owner |
|---|---|
| Requirements, acceptance criteria | SRS-001 |
| Decisions | ADR-001 |
| Component structure, lifecycle, concurrency | SDD-001 (this) |
| BLE transport design | BLE-001 |
| Protocol bytes and evidence | PRO-001 |
| Input/Motion/Haptics algorithms | INP-001 / MOT-001 / HAP-001 |
| Virtual device | HID-001 |
| Data model | DATA-001 |
| Interfaces and error catalogue | API-001 |
| Test cases | TST-001 (plans/matrices: QA-001) |
| Requirement-to-artefact matrix | TRACE-001 |
| Risks | RISK-001 |
| Phases and PoC ordering | ROADMAP-001 |

## Sources

| # | Source | Used for |
|---|---|---|
| S1 | SwitchLink master SDD prompt (project input) | Layers, component names, subsystem IDs |
| S2 | https://developer.apple.com/documentation/corehid/hidvirtualdevice | Actor-based virtual device (macOS 15.0+) |
| S3 | https://developer.apple.com/documentation/corebluetooth/cbcentralmanager | Scanning, `connect` without timeout |
| S4 | https://developer.apple.com/documentation/swift/adoptingswift6 | Swift 6 strict concurrency |
| S5 | https://developer.apple.com/documentation/swiftdata | SwiftData macOS 14+ |
| S6 | https://developer.apple.com/forums/thread/820708 , /812774 , /822647 | Entitlement and game-controller visibility constraints |
| S7 | https://github.com/ndeadly/switch2_controller_research (commit a3306b47...) | Protocol facts behind assumptions (class C3) |
| S8 | Local research notes (research/*.md) | Consolidated evidence |

## Revision History

| Version | Date | Author role | Change |
|---|---|---|---|
| 1.0-draft | 2026-12-19 | Software Architect | Initial master architecture: layers, components, lifecycle, concurrency, allocation, open questions, PoC gates. |
