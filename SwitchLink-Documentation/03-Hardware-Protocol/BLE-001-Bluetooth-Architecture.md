# BLE-001 Bluetooth Architecture

| Field | Value |
|---|---|
| Document ID | BLE-001 |
| Title | Bluetooth Architecture (CoreBluetooth central for the Nintendo Switch 2 Pro Controller) |
| Version | 1.0-draft |
| Status | Draft (parts Provisional, pending PoC-BT-01) |
| Owner role | Systems Engineer (Connectivity) |
| Related docs | [SDD-001](../01-Architecture/SDD-001-System-Architecture.md), [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [PRO-001](./PRO-001-Nintendo-Protocol-Specification.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md), [TST-001](../06-Engineering/TST-001-Testing-Strategy.md), [RISK-001](../07-Operations/RISK-001-Risk-Register.md), [ADR-001](../01-Architecture/ADR-001-Architecture-Decisions.md) (ADR-003), [ROADMAP-001](../07-Operations/ROADMAP-001-Development-Roadmap.md) |
| Validation status | UNVALIDATED. No hardware verification exists. Nothing in this document is evidence class C1. Platform statements marked CONFIRMED come from Apple documentation; statements marked UNCONFIRMED must be settled by PoC-BT-01. |

---

## 1. Purpose and Scope

This document specifies how SwitchLink uses CoreBluetooth to discover, identify, connect to, and maintain a link with a Nintendo Switch 2 Pro Controller, and how that connection is exposed to the protocol layer (L4, see [PRO-001](./PRO-001-Nintendo-Protocol-Specification.md)). It owns the Connectivity layer (L3) of [SDD-001](../01-Architecture/SDD-001-System-Architecture.md):

Bluetooth Manager, BLE Scanner, BLE Connection Manager, GATT Discovery, Characteristic Manager, Notification Manager, Reconnection Manager, Bluetooth Diagnostics.

It does NOT define the contents of commands, reports or calibration data (owned by PRO-001), nor the virtual device (owned by [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md)). Requirements (FR-BT-001..012) are defined only in [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md); this document references them by ID.

Out of scope: BR/EDR (the controller is LE only, PRO-001 §3.1), USB transport, HID-over-GATT (the controller does not expose it), iOS/iPadOS/visionOS APIs.

### 1.1 Evidence discipline

Protocol facts carry the evidence classes defined in PRO-001 §2 (C1 verified on hardware, C2 documented by a reliable source, C3 inferred by reverse engineering, C4 hypothesis). As of this revision no datum is C1. Wherever this document states a numeric protocol fact (UUID, handle, byte) it either quotes PRO-001 or marks it as sourced from the research notes ([ND] = ndeadly/switch2_controller_research; [S2B] = Switch2Bridge; [JC] = Joycon2forMac; see Sources). Timing values that SwitchLink itself chooses (scan timeouts, retry back-off) are design parameters, labelled "provisional design parameter", and are not claims about the hardware.

### 1.2 Platform principle: CoreBluetooth only

SwitchLink is a CoreBluetooth central application (ADR-003, Accepted with limits). CoreBluetooth exposes UUID-addressed services and characteristics, never ATT handles, HCI commands, or raw L2CAP/ACL (see §14). Every operation described in third-party research that relies on handle addressing, HCI vendor commands, or custom link-layer parameter control is treated here as "not available on macOS until proven otherwise" and is not assumed to exist.

---

## 2. Architecture Overview

### 2.1 Component view (L3)

```mermaid
flowchart TB
    subgraph L2[L2 Application]
        CC[Controller Coordinator]
        DLM[Device Lifecycle Manager]
        SM[Session Manager]
    end
    subgraph L3[L3 Connectivity]
        BM[Bluetooth Manager<br/>CBCentralManager owner]
        SC[BLE Scanner]
        CM[BLE Connection Manager]
        GD[GATT Discovery]
        CH[Characteristic Manager]
        NM[Notification Manager]
        RM[Reconnection Manager]
        BD[Bluetooth Diagnostics]
    end
    subgraph L4[L4 Protocol]
        PI[Initialization]
        CD[Command Dispatcher]
        IRP[Input Report Parser]
    end
    CC --> BM
    DLM --> CM
    BM --> SC
    BM --> CM
    CM --> GD --> CH
    CH --> NM
    CM --> RM
    BM --> BD
    CM --> BD
    NM -->|raw notification bytes| IRP
    CD -->|write request| CH
    CH -->|response bytes| CD
    PI --> CD
```

Rules:

1. Exactly one `CBCentralManager` exists per process, owned by the Bluetooth Manager. It is created on a dedicated serial dispatch queue; the actor boundary (ADR-004) converts delegate callbacks into async streams. No other component calls CoreBluetooth.
2. The UI (L1) never touches Bluetooth. It observes state published by L2 (SDD-001 principle "UI never touches hardware directly").
3. L3 delivers raw notification payloads (bytes plus a host monotonic timestamp taken at the callback) to L4. L3 never interprets payload semantics except for the identity filter (§5).
4. Writes flow L4 -> Characteristic Manager. L3 enforces write-type, length and serialization constraints (§9) but does not alter content.

### 2.2 Responsibilities

| Component | Responsibility | Requirement links |
|---|---|---|
| Bluetooth Manager | Owns `CBCentralManager`, tracks Bluetooth power/authorization state, restores nothing across launches (macOS has no state restoration for this use; UNCONFIRMED, see §14) | FR-BT-001, FR-BT-008 |
| BLE Scanner | Scan lifecycle, advertisement capture, de-duplication per peripheral identifier, RSSI tracking | FR-BT-001, FR-BT-002, FR-BT-003, FR-BT-010, FR-BT-011 |
| BLE Connection Manager | Connect/cancel, per-peripheral connection state machine, timeouts, disconnect classification | FR-BT-004, FR-BT-008 |
| GATT Discovery | Service and characteristic discovery by UUID, capability profile construction | FR-BT-005, FR-BT-006 |
| Characteristic Manager | Role binding (logical channel -> discovered characteristic), write queue, read helper | FR-BT-006 |
| Notification Manager | Subscribe/unsubscribe, subscription verification, delivery to L4 | FR-BT-007 |
| Reconnection Manager | Policy for automatic reconnection and wake-from-sleep recovery | FR-BT-009 |
| Bluetooth Diagnostics | Structured event log, RSSI series, error counters, exportable trace | FR-BT-010, FR-BT-012 |

### 2.3 Logical channels

L4 addresses logical channels, not UUIDs or handles. The Characteristic Manager owns the mapping from channel to the characteristic discovered at runtime. Candidate UUIDs and the documented-but-unstable handle numbers are listed side by side in §3.

| Channel ID | Purpose | Candidate characteristic UUID(s) | Required for MVP |
|---|---|---|---|
| CH-IN-A | Input report stream (report 0x09 layout) | `7492866c-ec3e-4619-8258-32755ffcc0f8` or `7492866c-ec3e-4619-8258-32755ffcc0f9` (see CH-IN-COMMON for the other report) | Yes (one of the two) |
| CH-IN-COMMON | Common report 0x05 stream | `ab7de9be-89fe-49ad-828f-118f09df7fd2` | No (fallback / research) |
| CH-CMD | Command channel (write without response) | `649d4ac9-8eb7-4e6c-af44-1ea54fe5f005` | Yes |
| CH-RSP-1 | Command response #1 (notify) | `c765a961-d9d8-4d36-a20a-5315b111836a` | Yes |
| CH-RSP-2 | Command response #2 extended (notify) | `506d9f7d-4278-4e95-a549-326ba77657e0` | Yes (to be confirmed which one carries responses on the target firmware) |
| CH-RUMBLE | Output report 0x02 rumble | `cc483f51-9258-427d-a939-630c31f72b05` | Phase P6 |
| CH-RUMBLE-CMD | Combined rumble + command | `3dacbc7e-6955-40b5-8eaf-6f9809e8b379` | Not planned |
| CH-FW | Chunked large command (firmware update) | `4147423d-fdae-4df7-a4f7-d23e5df59f8d` | Never. SwitchLink 1.0 must not implement firmware update (can brick, PRO-001 §13) |

(The CH-IN-A row deliberately lists the two candidates because which one streams the Pro input report depends on firmware, see Contradiction C2 in PRO-001 §12. Both are treated as one logical channel with a runtime selection rule in §6.4.)

---

## 3. GATT Model (UUIDs and ATT handles kept separate)

Source: [ND] bluetooth_interface.md, derived from a firmware dump of the document author's controllers (class C3). Handles are documented here for diagnostics and cross-referencing only. SwitchLink MUST NOT depend on handle values (CoreBluetooth does not expose them, §14; and they differ by firmware, Contradiction C3). The authoritative GATT table with confidence columns is PRO-001 §5; the tables below are the connectivity-oriented projection.

### 3.1 Services (UUID view)

| Service UUID | Role as documented | Class | Use by SwitchLink |
|---|---|---|---|
| `00c5af5d-1964-4e30-8f51-1956f96bd280` | Unknown service with three characteristics (`...bd281` R, `...bd282` W, `...bd283` R); init writes `01 00` to its middle characteristic, purpose unknown | C3 | Discover only; the `01 00` write is part of the documented console init (PRO-001 §8.1) and its necessity is a PoC question |
| `ab7de9be-89fe-49ad-828f-118f09df7fd0` | Nintendo HID-like service: input, output, command, response characteristics | C3 | Primary service |
| `0x1800` Generic Access | Device Name (0x2A00), Appearance (0x2A01) | C3 | Read device name (value NOT FOUND, PRO-001 §14) for UI display only; never for identity |
| `0x1801` Generic Attribute | Documented with zero child attributes, "can break stacks" | C3 | Ignored |

### 3.2 Characteristics (UUID view)

| Characteristic UUID | Properties as documented | Documented role | Class |
|---|---|---|---|
| `ab7de9be-89fe-49ad-828f-118f09df7fd2` | Read, Notify | Common input report 0x05 (63 bytes) | C3 |
| `7492866c-ec3e-4619-8258-32755ffcc0f8` | Read, Notify | Pro input report 0x09 | C3 |
| `7492866c-ec3e-4619-8258-32755ffcc0f9` | Read, Notify | Pro input 0x09 + headset audio (firmware >= 2.0.0); absent on some units | C3 |
| `cc483f51-9258-427d-a939-630c31f72b05` | Write Without Response | Output report 0x02 (rumble L+R) | C3 |
| `cc483f51-9258-427d-a939-630c31f72b06` | Write Without Response | Headset audio output (Pro fw >= 2.0.0) | C3 |
| `649d4ac9-8eb7-4e6c-af44-1ea54fe5f005` | Write Without Response | Command (8-byte header + data) | C3 |
| `3dacbc7e-6955-40b5-8eaf-6f9809e8b379` | Write Without Response | Rumble + command combined | C3 |
| `3dacbc7e-6955-40b5-8eaf-6f9809e8b380` | Write Without Response | Unknown output + command (fw >= 2.0.0) | C3 |
| `4147423d-fdae-4df7-a4f7-d23e5df59f8d` | Write Without Response | Chunked large command (firmware update) | C3 |
| `c765a961-d9d8-4d36-a20a-5315b111836a` | Notify | Command response #1 | C3 |
| `506d9f7d-4278-4e95-a549-326ba77657e0` | Notify | Command response #2 (extended; 0xE leading zero bytes) | C3 |
| `d3bd69d2-841c-4241-ab15-f86f406d2a80` | Notify | Unknown input | C3 |
| `ab7de9be-89fe-49ad-828f-118f09df7fde` | Read, Notify | Unknown input | C3 |
| `ab7de9be-89fe-49ad-828f-118f09df7fdf` | Write Without Response | Unknown output | C3 |

Descriptor UUIDs `679d5510-5a24-4dee-9557-95df80486ecb` (documented as "Set report rate?", C4) and `b746df8c-f358-495b-9cd2-e3bbeda4f979` (unknown) appear in the dump. Descriptors are reachable through CoreBluetooth (`discoverDescriptors`), and their value-write semantic is a PoC question (§15, PoC-BT-01 step 9).

### 3.3 ATT handles (documentation only, not for implementation)

| Handle (per [ND], factory-era Pro firmware) | Corresponds to UUID | Notes |
|---|---|---|
| 0x0005 | `00c5af5d-...bd282` | Init writes `01 00` here (purpose unknown) |
| 0x000A / CCCD 0x000B | `ab7de9be-...fd2` | |
| 0x000E / CCCD 0x000F | `7492866c-...f8` | |
| 0x0010 | descriptor `679d5510-...` | Init writes `85 00` (meaning NOT FOUND) |
| 0x0012 | `cc483f51-...b05` | |
| 0x0014 | `649d4ac9-...f005` | |
| 0x0016 | `3dacbc7e-...b379` | |
| 0x0018 | `4147423d-...` | |
| 0x001A / CCCD 0x001B | `c765a961-...` | |
| 0x001E / CCCD 0x001F | `506d9f7d-...` | |
| 0x002C, 0x002E / CCCD 0x002F, 0x0032 | `cc483f51-...b06`, `7492866c-...f9`, `3dacbc7e-...b380` | firmware >= 2.0.0 only; later handles shift by +8 |

Hazard (Contradiction C3): [ND] gives the Generic Access range as 0x002B-0x002F, overlapping the Nintendo service range; the +8 shift is stated only in prose. Therefore every handle in this section is "per firmware, unverified". Implementation rule (this document, a design decision not a source fact): discover everything by UUID at runtime; log UUID, properties and (when available from a sniffer, never from CoreBluetooth) handle only in diagnostic exports.

---

## 4. Connection Identity Model

CoreBluetooth identifies a peripheral by a `CBPeripheral.identifier` (UUID) that is stable per host but is not the Bluetooth device address; the public/random address is not exposed (CONFIRMED API shape; the address-hiding behavior is standard CoreBluetooth design and is UNCONFIRMED here against a specific doc page). Consequences:

1. The "known device" key in [DATA-001](../05-Application/DATA-001-Data-Architecture.md) is the CoreBluetooth identifier plus advertised identity data (PID bytes, firmware-reported serial when read, see PRO-001 §10).
2. The host BD address used by the console-style pairing (PRO-001 §7) is not obtainable through CoreBluetooth public API (UNCONFIRMED). This is one reason pairing is out of the 1.0 critical path (§12).
3. Identity validation for FR-BT-003 cannot rely on the address OUI; it relies on advertisement data (§5.2).

---

## 5. Scanning and Identity Validation (FR-BT-001, FR-BT-002, FR-BT-003, FR-BT-010, FR-BT-011)

### 5.1 Scan strategy

The controller advertises manufacturer-specific data; no service UUID in the advertisement is documented (NOT FOUND, PRO-001 §14). Scanning with a service-UUID filter would therefore likely return nothing, so the scanner performs an unfiltered scan (`scanForPeripherals(withServices: nil)`, CONFIRMED to be permitted, with the documented caveat that filtering is recommended; Apple states `nil` returns all advertising peripherals) and filters in software. Consequences: higher CPU load and a noisy device list, mitigated by (a) running the scan only while the user is in the "add device" or "reconnect" flows, (b) a bounded scan duration (provisional design parameter, see §10), (c) discarding non-Nintendo advertisements immediately without logging payloads beyond counters.

Duplicate reporting: the scanner enables the "allow duplicates" option only while RSSI sampling is required (FR-BT-010) and for the shortest possible duration; otherwise each peripheral is reported once. Whether macOS coalesces duplicate advertisements identically in all conditions is UNCONFIRMED.

The scanner must not be left running during an established session (power/CPU, NFR-007) and is stopped before `connect`.

### 5.2 Identity validation rules

Identity is decided from the manufacturer data of the advertisement ("verifiable data", FR-BT-003), not from the local name. Facts from PRO-001 §4:

| Field | Value | Class | Use |
|---|---|---|---|
| Manufacturer data AD type | 0xFF, 26 bytes | C3 | Gate: reject if absent |
| Bytes 0..1 (Company ID), wire `53 05` | 0x0553 | C3 [ND] | Primary key |
| Alternative company ID | 0x057E | C2/C3 ([S2B] accepts both "depending on firmware") | Fallback key, see C1 |
| Bytes at offset 0x5..0x6 | VID 0x057E (wire `7E 05`) | C3 | Corroboration |
| Bytes at offset 0x7..0x8 | PID 0x2069 (wire `69 20`) for Pro Controller 2 | C3 | Model discrimination |
| Local name | contains "Pro Controller" per [S2B] fallback matching; exact string NOT FOUND | C4 | Display / weak last-resort hint only |

How CoreBluetooth presents manufacturer data: the dictionary key `CBAdvertisementDataManufacturerDataKey` returns the raw manufacturer data in which the first two bytes are the company identifier (standard CoreBluetooth behavior; CONFIRMED in general API behavior, UNCONFIRMED for this device until PoC-BT-01 step 2). The scanner must therefore not assume which byte order the first two bytes appear in without capture; the notes record the wire bytes `53 05` which corresponds to little-endian 0x0553.

Decision procedure (state-complete, provisional until PoC-BT-01):

```mermaid
flowchart TD
    A[Advertisement received] --> B{Manufacturer data present?}
    B -- no --> X[Ignore. Count as non-candidate]
    B -- yes --> C{Company ID = 0x0553?}
    C -- yes --> D{PID bytes 69 20 at offset 0x7?}
    C -- no --> E{Company ID = 0x057E<br/>and PID bytes 69 20 present anywhere?}
    D -- yes --> F[Classify: SWITCH2_PRO, confidence HIGH]
    D -- no --> G{PID bytes other known 2066/2067/2068?}
    G -- yes --> H[Classify: OTHER_NINTENDO_SWITCH2<br/>Joy-Con 2 etc. Not supported in 1.0]
    G -- no --> I[Classify: UNKNOWN_NINTENDO. Show with warning]
    E -- yes --> J[Classify: SWITCH2_PRO, confidence MEDIUM<br/>log firmware-variant flag]
    E -- no --> X
```

Rules:

1. Classification outcomes are `SWITCH2_PRO(HIGH)`, `SWITCH2_PRO(MEDIUM)`, `OTHER_NINTENDO_SWITCH2`, `UNKNOWN_NINTENDO`, `NON_CANDIDATE`. Only the first two are offered for connection by default; the others are visible only in Diagnostics.
2. The PID for the Pro Controller 2 is 0x2069 (C2 for USB, C3 for presence in the advertisement). Other PIDs documented for other products are 0x2066 (Joy-Con 2 R), 0x2067 (Joy-Con 2 L), 0x2068 (pair, SDL only), 0x2073 (NSO GameCube). They are NOT supported by SwitchLink 1.0.
3. A second validation stage happens after connection (FR-BT-003 "validate identity via verifiable data"): GATT discovery must find the Nintendo service UUID `ab7de9be-89fe-49ad-828f-118f09df7fd0` and at least one command and one input characteristic. If not, the link is dropped and the device marked `REJECTED_IDENTITY` in the known-device store. This protects against a non-controller advertising a spoofed payload.
4. A third stage (optional, when PoC proves it reliable) reads firmware info through command 0x10 sub 0x01 and checks the type byte equals Pro (0x02 per [ND], C3), noting that the documented sample decodes as a Joy-Con R (Contradiction C9) so this check must not be hard-failing until validated.
5. The advertising "mode" (standard vs reconnection vs wake-console, [ND]) is captured in diagnostics: offset 0xB 0x81 indicates a wake advertisement; offset 0xC..0x11 carries a host address in reconnection advertisements (all C3). SwitchLink does not act on these but records them (PoC-BT-01 step 3) because they influence the reconnection design (§11.2).
6. Multi-device handling (FR-BT-011): the scanner maintains a table keyed by CoreBluetooth identifier containing classification, last RSSI, last-seen time. SwitchLink 1.0 is specified for ONE active controller at a time; discovery of several candidates is shown, and the user selects one. Concurrent multi-controller sessions are not required by SRS and are not designed here (flagged as a future extension in [ROADMAP-001](../07-Operations/ROADMAP-001-Development-Roadmap.md) if added).

### 5.3 Pairing-mode advertising

Per [S2B] README (maintainer claim, C2/C3): advertising in pairing mode starts when the SYNC button is held; the controller then advertises for connection. Whether a controller that was previously paired with a console advertises when merely powered by a button press (reconnection advert) and to whom is documented ([ND] reconnection advert contains the console host address), but the behavior toward an unrelated host is not documented (NOT FOUND). The user-facing flow therefore instructs "hold SYNC" for first connection (see [UI-001](../05-Application/UI-001-User-Interface-Specification.md)), and PoC-BT-01 step 4 documents what an already-console-paired controller does.

### 5.4 RSSI and signal quality (FR-BT-010)

- Before connection: RSSI from the scan callback.
- During connection: periodic `readRSSI()` calls on the connected peripheral at a low rate (provisional design parameter, default once per second, user-configurable in Diagnostics), delivered through the peripheral delegate.
- Display classification into quality bands (Excellent/Good/Fair/Poor) uses thresholds that are a UI design decision defined in UI-001; no thresholds are given by the hardware documentation (NOT FOUND).
- RSSI sampling must not contend with the input path: it is issued from the Bluetooth actor, and its failure is logged but never causes a disconnect.

---

## 6. Connection and Initialization Sequences

### 6.1 Peripheral connection state machine (BLE Connection Manager)

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> Scanning: startScan
    Scanning --> Candidate: SWITCH2_PRO found
    Candidate --> Connecting: user selects / auto-connect
    Connecting --> Discovering: didConnect
    Connecting --> Failed: timeout / didFailToConnect
    Discovering --> Validating: services + characteristics found
    Discovering --> Failed: required UUID missing / discovery error
    Validating --> Subscribing: identity stage 2 OK
    Validating --> Rejected: identity mismatch
    Subscribing --> ProtocolInit: required notifications active
    Subscribing --> Failed: subscription not confirmed
    ProtocolInit --> Ready: PRO-001 init complete (handoff to L4)
    ProtocolInit --> Failed: init timeout / invalid response
    Ready --> Disconnected: didDisconnect (any cause)
    Ready --> Disconnecting: user disconnect
    Disconnecting --> Idle: disconnected
    Disconnected --> Reconnecting: policy allows
    Disconnected --> Idle: policy denies
    Reconnecting --> Discovering: reconnected
    Reconnecting --> Failed: attempts exhausted
    Failed --> Idle: reset
    Rejected --> Idle
```

State definitions:

| State | Entry condition | Exit |
|---|---|---|
| Idle | No peripheral in play | startScan or restore of a known device |
| Scanning | Central manager powered on and authorized | candidate found, user stop, scan timeout |
| Connecting | `connect` issued (never times out by itself per Apple documentation, therefore an external timer is mandatory) | didConnect, failure, timer expiry (cancel connection) |
| Discovering | Connected | all required UUIDs discovered or error |
| Validating | Discovery complete | second-stage identity check |
| Subscribing | Required notify characteristics known | all required CCCD writes confirmed |
| ProtocolInit | Subscriptions active | L4 reports Ready, or timeout |
| Ready | Init done | disconnect |
| Reconnecting | Unexpected disconnect and policy allows | see §11 |

### 6.2 First connection (sequence)

```mermaid
sequenceDiagram
    autonumber
    participant UI as UI (L1)
    participant CC as Controller Coordinator (L2)
    participant BM as Bluetooth Manager
    participant SC as BLE Scanner
    participant CM as Connection Manager
    participant GD as GATT Discovery
    participant NM as Notification Manager
    participant L4 as Protocol (L4)
    participant HW as Pro Controller 2

    UI->>CC: addDevice()
    CC->>BM: ensurePoweredOnAndAuthorized()
    BM-->>CC: ready (or error SL-BT-001/002)
    CC->>SC: startScan(unfiltered)
    HW-->>SC: ADV_IND manufacturer data (SYNC held)
    SC->>SC: classify (identity rules §5.2)
    SC-->>CC: candidate(SWITCH2_PRO, RSSI)
    CC-->>UI: show device (user confirms)
    CC->>SC: stopScan()
    CC->>CM: connect(peripheral)
    CM->>HW: connect request
    HW-->>CM: connected
    CM->>GD: discover(Nintendo service UUID set)
    GD->>HW: service + characteristic discovery
    HW-->>GD: services and characteristics (UUIDs, properties)
    GD-->>CM: capability profile
    CM->>CM: identity stage 2 (§5.2 rule 3)
    CM->>NM: subscribe(required channels)
    NM->>HW: write CCCD (via setNotifyValue)
    HW-->>NM: notification state confirmed
    NM-->>CM: subscriptions active
    CM->>L4: transportReady(capabilities)
    L4->>HW: init sequence (PRO-001 §8)
    HW-->>L4: command responses
    L4-->>CC: protocolReady
    CC-->>UI: connected
```

Notes:

- Step "write CCCD (via setNotifyValue)": CoreBluetooth writes the Client Characteristic Configuration descriptor itself; SwitchLink cannot and must not write CCCD directly (CoreBluetooth restricts direct writes to the CCCD; UNCONFIRMED in the opened pages but standard documented behavior of `setNotifyValue`). The documented console init order requires the command-response notification to be enabled BEFORE the first command and the input notification LAST (PRO-001 §8.1 steps 2 and 23). The Notification Manager therefore subscribes in a configurable order driven by the L4 init plan, not all at once.
- The `01 00` write to the unknown service characteristic (PRO-001 §8.1, step 1) and the `85 00` write to a descriptor (step 22) are handled as "protocol-opaque writes" requested by L4, executed by the Characteristic Manager. Whether these writes are necessary is a PoC question (the third-party minimal sequences in PRO-001 §8.2 do not perform them).

### 6.3 Minimal vs full initialization (design choice)

PRO-001 §8 documents three initialization strategies: A) the full console order (C3), B) the minimal sequences used by Joycon2forMac and Switch2Bridge (C2 claims of working input), and C) the SDL USB sequence (not BLE). Connectivity design requirement: the Connection Manager hands control to L4 with a "transportReady" notification and does NOT hard-code a sequence. PoC-BT-01 determines which of A and B satisfies the acceptance criteria on hardware; the winning plan is then pinned in the Firmware Compatibility Registry (L4).

### 6.4 Input characteristic selection rule (Contradiction C2)

```mermaid
flowchart TD
    A[Discovery complete] --> B{Characteristic ...ffcc0f9 present and notifiable?}
    B -- yes --> C[Select ...f9 as CH-IN-A primary<br/>this is the default in Switch2Bridge; firmware >= 2.0.0]
    B -- no --> D{Characteristic ...ffcc0f8 present and notifiable?}
    D -- yes --> E[Select ...f8 as CH-IN-A<br/>documented Pro 0x09 in ND]
    D -- no --> F{...fd2 common report present?}
    F -- yes --> G[Select ...fd2 CH-IN-COMMON<br/>report 0x05 layout. Degraded mode]
    F -- no --> H[Fail: SL-BT-006 required characteristic missing]
    C --> I[Record selection and firmware context in diagnostics]
    E --> I
    G --> I
```

Rationale: [S2B] subscribes to `...f9` first and falls back to `...f8`; [ND] documents `...f8` as the factory report 0x09 channel and `...f9` as the firmware >= 2.0.0 variant that also carries headset audio bytes. Which characteristic should win when both are present on the same unit is UNKNOWN (PoC-BT-01 step 7 subscribes to both separately, records which one notifies, and compares layouts). The selection order above is the provisional rule inherited from [S2B] and must be revisited after the PoC. The input parser MUST be told which layout it is receiving (PRO-001 §9).

---

## 7. GATT Discovery (FR-BT-005, FR-BT-006)

1. Discovery is by UUID. Services are discovered with a targeted list (the Nintendo service `ab7de9be-...fd0`, the unknown service `00c5af5d-...`, and 0x1800 for the name). A secondary full discovery (all services) runs in Diagnostics mode only, because full discovery traffic is larger and "Generic Attribute with zero children" has been reported to break some stacks (C3, [ND]).
2. After service discovery, characteristics are discovered per service. Only required ones are subscribed; the discovered set is stored as a "Capability Profile" (list of UUID + property flags) and written to the diagnostic log.
3. Descriptor discovery is performed only for `679d5510-...` candidates if the init plan requires descriptor writes.
4. A discovery that returns a characteristic set differing from the expected set is NOT an error unless a required role cannot be satisfied (see §6.4 and §2.3 Required column). Unexpected extra characteristics are logged (they feed firmware compatibility learning, PRO-001 §13).
5. Capability Profile is part of the "firmware context" attached to every session (FR-DV-001..003 in SRS).
6. Discovery timeout is a provisional design parameter (§10). On timeout the connection is cancelled and the failure mapped to SL-BT-005.
7. Service cache: CoreBluetooth caches attributes per peripheral across connections, which can produce stale discovery after a firmware update (standard platform behavior; UNCONFIRMED in the opened Apple pages). Design response: always request discovery on every connection (never skip it based on cached state), and treat the first discovery after a firmware change as a new profile.

---

## 8. Notifications (FR-BT-007)

### 8.1 Subscription model

- Subscription is performed with `setNotifyValue(true, for:)`; the confirmation comes through the peripheral delegate callback for notification state. A subscription is considered active only after this confirmation (never assumed after the call).
- The notification arrival callback carries the characteristic value. The Notification Manager timestamps the arrival with a monotonic host clock at the earliest point (NFR-004, PERF-001) and forwards `(channelID, bytes, hostTimestamp)` through an async stream to L4. No parsing, no allocation beyond the payload copy.
- Back-pressure: input reports are a high-rate stream. The stream between L3 and L4 uses a bounded buffer with a "latest-wins for state, never-drop for commands" policy: the input channel may drop older unprocessed reports under overload (counted and exposed in diagnostics), the response channels must never drop. The specific buffer sizes are owned by [PERF-001](../06-Engineering/PERF-001-Performance-Specification.md).
- Order guarantee: BLE notifications on one characteristic are delivered in order; ordering between different characteristics (for instance a command response versus an input report) is not guaranteed and must not be assumed by L4.

### 8.2 Required notification set

| Order | Channel | Reason | Source |
|---|---|---|---|
| 1 | CH-RSP-2 (`...e57e0`, documented as "extended response") and/or CH-RSP-1 | Responses must be enabled before commands are written | [ND] init step 2 enables the 0x001E response characteristic first. Which of the two response channels carries replies to a given command on a CoreBluetooth client is a PoC question |
| 2 | CH-IN-A | Input stream, enabled last in the documented order | [ND] init step 23 |
| optional | `...fd2` | Research/fallback | |
| not subscribed | unknown inputs `d3bd69d2-...`, `...fde` | Only for research captures, behind a Diagnostics toggle | |

### 8.3 Verification and recovery

- After subscribing to the input channel, the connection manager starts a "first input report" watchdog. If no notification arrives within the watchdog period (§10), the subscription is torn down and re-issued once; a second failure produces SL-BT-007 (notification not received).
- A silent stall (connected but no reports) is detected by L3 as "input stream gap" using the report counter delivered by L4 (the counter field is defined in PRO-001 §9.1) and a host-time gap detector; the policy for what gap length constitutes a stall depends on the achievable report rate (§11.3) and is a provisional parameter.

---

## 9. Writes, MTU and Throughput

### 9.1 Write types

All Nintendo characteristics of interest are documented as Write Without Response (C3). CoreBluetooth's write-without-response path has flow control: `canSendWriteWithoutResponse` and the `peripheralIsReady(toSendWriteWithoutResponse:)` callback exist for this purpose (standard API; the opened Apple pages cover `maximumWriteValueLength` only; the flow-control API presence is UNCONFIRMED against the opened docs but is part of the public API). The Characteristic Manager therefore implements a serialized write queue:

1. A single in-flight writer per characteristic; commands on CH-CMD are strictly serialized, because the protocol is a request/response exchange (PRO-001 §6).
2. If the stack signals it is not ready for write-without-response, the item waits for the "ready" callback. A queue wait longer than the command timeout is an error SL-BT-009.
3. Write payload length must not exceed `maximumWriteValueLength(for: .withoutResponse)` (macOS 10.12+, CONFIRMED). Commands are 8 bytes of header plus data; the documented rumble report is 0x2A bytes (PRO-001 §11); flash read request is 16 bytes. All are expected to fit once the ATT MTU is above the default; the default ATT MTU of 23 (20 bytes payload) is a standard Bluetooth value (not in the opened Apple pages) and would NOT fit the rumble report or a 16-byte-plus-header command. Therefore:

### 9.2 MTU handling

| Aspect | Position |
|---|---|
| Who negotiates the ATT MTU | The OS. CoreBluetooth has no public API to request a specific MTU; the app can only read the result through `maximumWriteValueLength(for:)` (CONFIRMED) |
| Required minimum for SwitchLink | The largest write is the Pro output report 0x02 (0x2A = 42 bytes per [ND] layout of 0x21 + 9 bytes) and the combined rumble+command write (0x21 bytes prefix + 8-byte header + data, C3/C4). The required `maximumWriteValueLength` is therefore at least the length of the largest write the plan uses |
| What if smaller | If `maximumWriteValueLength(.withoutResponse)` < the required length, rumble over BLE and combined writes are disabled, the capability is flagged `RUMBLE_UNAVAILABLE_MTU` in diagnostics, and the user is informed (SL-BT-010). Fragmentation is NOT invented (the protocol documents no fragmentation for normal commands; only the firmware-update characteristic is "chunked") |
| Notification size | Notification payloads are 63 bytes by the documented layout (C3). The size an iOS/macOS central can receive is bounded by the negotiated MTU; whether macOS negotiates a large enough MTU for 63-byte payloads with this peripheral is UNCONFIRMED and is PoC-BT-01 step 6 (record the reported `maximumWriteValueLength` and the length of each received notification) |
| Responses larger than the MTU | Flash read responses are bounded by the documented maximum 0x4F bytes over BLE; if truncated notifications are observed, SL-PR validation (PRO-001 §6) reports the packet invalid and the read plan reduces the chunk size (design option, validate in PoC) |

---

## 10. Timeouts and Provisional Design Parameters

The hardware documentation provides no timeouts (NOT FOUND). SwitchLink defines its own. All values below are "provisional design parameter (PDP)" configured in a single configuration struct, recorded in session logs, and calibrated after PoC-BT-01. They are NOT guarantees and are deliberately given as relative guidance rather than numbers where evidence is nonexistent. Concrete numbers are fixed in [PERF-001](../06-Engineering/PERF-001-Performance-Specification.md) after measurement.

| Parameter ID | Applies to | Rule | Failure code |
|---|---|---|---|
| PDP-BT-01 | Bluetooth power-on wait | Wait for central manager state change after creation; fail if the state is unauthorized or powered off | SL-BT-001 / SL-BT-002 |
| PDP-BT-02 | Scan duration | Bounded; user can extend; scanner stops on candidate selection | SL-BT-003 (no device found) |
| PDP-BT-03 | Connect attempt | External timer cancels the connection (Apple: `connect` never times out) | SL-BT-004 |
| PDP-BT-04 | GATT discovery | Per-phase timer (services, characteristics, descriptors) | SL-BT-005 |
| PDP-BT-05 | Subscription confirmation | Each `setNotifyValue` must confirm | SL-BT-007 |
| PDP-BT-06 | Command response | Per command; owned jointly with PRO-001 (FR-PR-007) and API-001 | SL-PR-xxx / SL-BT-008 |
| PDP-BT-07 | First input report watchdog | After subscribing the input channel | SL-BT-007 |
| PDP-BT-08 | Input stall detection | Gap above N missed expected reports | SL-BT-011 |
| PDP-BT-09 | Reconnect attempt | Per attempt and overall budget | SL-BT-012 |
| PDP-BT-10 | Reconnect target | The SRS target "reconnect < 5 s in favorable conditions" is a TARGET (PERF-001); it is not a verified guarantee |  |

---

## 11. Connection Intervals, Link Behavior and Reconnection

### 11.1 Connection parameters

Documented behavior ([ND], C3): the console uses a 5 ms connection interval, below the 7.5 ms minimum in the Bluetooth core specification, requested through a vendor HCI command; the controller itself never sends a connection-parameter update request; generic stacks that default to 60 ms (the notes cite Windows) cap reports at roughly 16.66 Hz.

CoreBluetooth position:

| Question | Answer |
|---|---|
| Can SwitchLink set the connection interval? | No public API found in the opened Apple documentation (UNCONFIRMED; none in CBCentralManager/CBPeripheral topic lists). SwitchLink cannot request 5 ms, nor any interval |
| Does the controller request one? | [ND] says it does not send a parameter update request (C3) |
| What does macOS choose? | Unknown; platform decides. PoC-BT-01 step 8 measures the notification arrival cadence to infer the effective interval and rate |
| Consequence | The achievable input rate on macOS is UNKNOWN. NFR-004 (P95 internal processing < 10 ms) and NFR-005 (end-to-end < 20 ms) are TARGETS that may be unattainable if the link delivers fewer reports per second than needed; this must be recorded in PERF-001 as "environment dependent, not guaranteed" |
| Does a non-Nintendo-specific accessory design guideline matter? | Apple's Bluetooth Accessory Design Guidelines govern what the peripheral may request (noted in the research); the controller is not an Apple-certified accessory, so negotiation outcome with macOS is not predictable |

Design response: measure and report (Bluetooth Diagnostics publishes observed report rate and inter-arrival jitter histogram); do not promise latency numbers tied to the 5 ms console behavior; keep the L3 -> L4 path allocation-free to avoid adding to the link-imposed latency.

### 11.2 Reconnection policy (FR-BT-008, FR-BT-009)

Two reconnection modes exist and must not be conflated:

| Mode | Description | Mechanism on macOS | Status |
|---|---|---|---|
| Host-initiated reconnection | SwitchLink asks the system to connect to a known peripheral identifier (`retrievePeripherals(withIdentifiers:)` then `connect`) which remains pending until the peripheral advertises (Apple: connect never times out) | CoreBluetooth public API | Primary design; works only if the peripheral advertises in a way the OS can match the identifier |
| Controller-initiated wake | User presses a button; the controller advertises (standard or reconnection advert, which in the console case embeds the console address) | Scanner sees advertisement; matches identifier | Whether the controller advertises to a non-console host after the first session is NOT FOUND; PoC-BT-01 step 4 and step 10 |

Reconnection state diagram:

```mermaid
stateDiagram-v2
    [*] --> Connected
    Connected --> LinkLost: didDisconnect (error or timeout)
    Connected --> UserDisconnected: user request
    LinkLost --> Waiting: policy.autoReconnect = true
    LinkLost --> Idle: policy.autoReconnect = false
    Waiting --> Attempting: backoff elapsed or advertisement seen
    Attempting --> Connected: connected and re-initialized
    Attempting --> Waiting: failure and budget left
    Attempting --> GaveUp: budget exhausted
    GaveUp --> Idle: notify user (SL-BT-012)
    UserDisconnected --> Idle
    Idle --> Attempting: user presses controller button and advertisement seen (auto-detect)
```

Rules:

1. After any unexpected disconnect, L3 notifies L2 immediately with the disconnect cause (error code from the system, or none), and L2 marks the virtual device state per [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md) §10 (neutral report, then removal/hold policy).
2. Reconnect attempts use bounded exponential back-off with jitter (PDP-BT-09), plus an immediate attempt when a matching advertisement is seen.
3. A reconnect is a full session start from "Discovering": discovery and subscription are repeated, and L4 re-runs initialization. No state is assumed to survive on the controller (it is unknown whether the controller keeps feature-enable masks across link loss; NOT FOUND).
4. A user-initiated disconnect disables auto-reconnect for that device until the user reconnects (prevents fighting the user).
5. The 5-second reconnect time in SRS is a target in favorable conditions; time-to-reconnect is measured and published in Diagnostics (TC-NFR-006).

### 11.3 Input stream health

| Signal | Source | Interpretation |
|---|---|---|
| Report counter continuity | PRO-001 §9.1 (u8 counter at offset 0) | Gaps reveal dropped notifications; wrap at 255 is expected |
| Host inter-arrival time | L3 timestamp | Reveals effective report rate and link jitter |
| Subscription silence | Watchdog PDP-BT-07/08 | Stalled link or controller power-down |

---

## 12. Link Security and Pairing

### 12.1 Facts (PRO-001 §7)

- The controller does NOT support standard LE Security Manager Protocol pairing; attempting standard SMP pairing makes the controller drop the link ([ND], C3).
- A custom pseudo-OOB pairing exists using command 0x15 with subcommands exchanging addresses and keys and storing an LTK derived as A1 XOR B1; it is documented as optional for streaming input to a PC/Mac and required for console reconnection/wake ([ND]; [S2B] README claims "no pairing required"; [JC] never pairs).
- Whether the LTK is used for link-layer encryption on reconnect is NOT FOUND (C4).
- The byte order of the keys on the wire is ambiguous (Contradiction C8).

### 12.2 Consequences for CoreBluetooth

| Topic | Position |
|---|---|
| Conventional pairing | CoreBluetooth has no pairing/bonding API; the system prompts for pairing when the app accesses an attribute that requires encryption (UNCONFIRMED, not verified in the opened pages). Because the controller reacts to SMP by disconnecting, any characteristic that triggered an encryption requirement would break the session. The documented characteristics are accessible without SMP in third-party implementations ([JC], [S2B]); PoC-BT-01 confirms this on macOS |
| Custom pairing | Would be implemented entirely in L4 as ordinary writes/reads to the command characteristic. It does not use any CoreBluetooth security feature. It requires the host Bluetooth address, which CoreBluetooth does not provide (§4). Decision: custom pairing is OUT of the SwitchLink 1.0 critical path; the controller is used "unpaired" like [S2B] and [JC]. A future option is documented in [ADR-001](../01-Architecture/ADR-001-Architecture-Decisions.md) (ADR-003 consequences) |
| Link encryption | Unknown. SwitchLink must not claim confidentiality of the controller link (see [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md)). Input data is low sensitivity but spoofing/injection risks should be documented there |
| Console wake advertisements | The reconnection and wake-console adverts embed a host address ([ND]). SwitchLink never transmits (central role only), so no risk of waking a console |
| Key material | If custom pairing is ever implemented, A1/A2/B1/B2/LTK values are secrets, stored in the macOS Keychain (SEC-001), never logged. The sample values in [ND] must never be reused (PRO-001 §7) |

### 12.3 Requirement for host address disclosure

Because the pairing flow writes the host BD address to the controller, SwitchLink 1.0 does not do it. This avoids both an unobtainable value (§4) and an uncontrolled persistent state change on the controller (flash storage at the pairing region, PRO-001 §10).

---

## 13. Sleep, Wake and Bluetooth Power Events

| Event | L3 behavior |
|---|---|
| System sleep | Treated as a link loss. Stop scanning; mark session `SUSPENDED`; do not attempt reconnect while the system is going to sleep |
| System wake | Re-check central manager state; if powered on, evaluate reconnect policy (§11.2). CoreBluetooth may report the peripheral as disconnected after wake; the Reconnection Manager reconciles with the OS-reported state |
| Bluetooth toggled off | `poweredOff` state: all peripherals invalid; surface SL-BT-001; reconnect on `poweredOn` |
| Authorization revoked | `unauthorized`: surface SL-BT-002 with remediation text (System Settings privacy) |
| App termination | Disconnect explicitly (cancel connection) so the controller returns to advertising/sleep; the controller idle behavior is NOT FOUND |

Sleep behavior for the virtual device is the responsibility of HID-001 (§10). The requirement FR-VH-012 (recover from system sleep) depends on this section for a deterministic "link lost" and "link restored" signal.

---

## 14. CoreBluetooth Capabilities and Limitations

This table is the platform reality check. Third-party research (Linux/Windows/ESP/WebBluetooth/Python/Bleak) may use operations that SwitchLink must not assume.

| Capability needed or used by research | CoreBluetooth reality | Status | Impact |
|---|---|---|---|
| Addressing by ATT handle | Not exposed; UUID-addressed objects only | CONFIRMED by API shape; handle absence stated in research notes | All designs by UUID (§3) |
| Raw HCI commands (e.g. console's vendor command to set 5 ms interval) | No public API | UNCONFIRMED in docs opened but no API seen | Cannot reproduce console link timing |
| Connection interval / latency / supervision timeout control | No public API on macOS central | UNCONFIRMED (none seen in topic lists) | Report rate unknown (§11.1) |
| ATT MTU request | No API to request; read result via `maximumWriteValueLength(for:)` | CONFIRMED (macOS 10.12+) | §9.2 |
| Direct L2CAP / ACL access | `CBL2CAPChannel` is LE credit-based channels by PSM, streams only (macOS 10.13+) | CONFIRMED | The controller GATT protocol does not use L2CAP CoC; no use |
| Pairing/bonding control | No API; OS-driven | UNCONFIRMED | §12 |
| `registerForConnectionEvents` | Not available on macOS | CONFIRMED | Cannot be woken by connection events; must rely on scan/connect |
| Background execution modes (iOS `bluetooth-central`) | Not applicable to macOS | CONFIRMED | App must be running (login item/menu bar agent considered in REL-001) |
| State restoration | Not documented for macOS in opened pages | UNCONFIRMED | Do not rely on it |
| Reading advertisement manufacturer data | `CBAdvertisementDataManufacturerDataKey` | Standard API; payload contents for this device UNCONFIRMED | §5.2 |
| Reading scan response data | Merged into advertisement dictionary by CoreBluetooth | UNCONFIRMED | The controller's scan response is NOT FOUND (PRO-001 §14) |
| `connect` timeout | None; never times out | CONFIRMED | External timer (§10) |
| HOGP bonded device hidden from CoreBluetooth | A device claimed by the OS as HID may not be visible | UNCONFIRMED | The controller has no HID-over-GATT, so not expected to apply; verify that a previously "paired through System Settings" controller still appears |
| Privacy of device address | Identifier is app-scoped; real address hidden | UNCONFIRMED against specific page | No address-based identity |
| Descriptor write (non-CCCD) | `writeValue(_:for: CBDescriptor)` exists in the public API; specific restrictions UNCONFIRMED | UNCONFIRMED | The `85 00` write may need PoC validation |

Design principle derived: "If an operation is not in the documented CoreBluetooth surface, SwitchLink does not implement it." The Provisional Risk RISK-003 (CoreBluetooth limits) tracks this ([RISK-001](../07-Operations/RISK-001-Risk-Register.md)).

---

## 15. PoC-BT-01 Plan (connect and initialize on real hardware with CoreBluetooth)

Purpose: convert C3/C4 connectivity facts to C1 (or refute them). Roadmap phase P1 ([ROADMAP-001](../07-Operations/ROADMAP-001-Development-Roadmap.md)). Hardware: Nintendo Switch 2 Pro Controller, Mac Studio M5 (target machine; the laptop is a test bench only). Required instrumentation: a CoreBluetooth logging tool (not production code), optionally an external BLE sniffer (documentation only; no vendor named here) to correlate handle numbers.

| Step | Action | Observe / record | Pass criterion | Settles |
|---|---|---|---|---|
| 1 | Create central, request authorization | Bluetooth state and authorization transitions | State reaches powered on and authorized | FR-BT-001 |
| 2 | Unfiltered scan, hold SYNC on controller | Full advertisement dictionary (manufacturer data hex, local name, service UUIDs, TX power, connectable flag) | Manufacturer data of 26 bytes captured; company ID bytes recorded | C1 (company ID), PRO-001 N-001, N-002; FR-BT-002 |
| 3 | Scan with controller in other states (powered by button on previously console-paired controller; never-paired controller) | Whether and what it advertises; advert type | Documented matrix of states vs adverts | §5.3, §11.2 |
| 4 | Connect, discover all services and characteristics (full discovery in the PoC) | UUID list, properties, descriptors | UUID set compared against §3.2; differences logged | PRO-001 GATT table (C3 -> C1 or refuted) |
| 5 | Verify no pairing prompt and no disconnect on attribute access | Any system dialog; disconnect events | Session survives; or document exact trigger | §12 |
| 6 | Read `maximumWriteValueLength` for both write types; subscribe to input; log each notification length | MTU outcome; payload length | Notification length equals 63 for report characteristic or documented alternative; MTU sufficient for 42-byte write | §9.2 |
| 7 | Subscribe to `...f8`, `...f9`, `...fd2` separately and in combination | Which notifies; layout per characteristic; behavior on the AU-style absent-f9 case if encountered | Decision table for C2 | PRO-001 C2 |
| 8 | Measure notification cadence (inter-arrival histogram for 60 s idle and 60 s active) | Rate, jitter, dependence on distance | Report rate number recorded | §11.1, PERF-001 |
| 9 | Run protocol init Variant B (minimal: [JC]/[S2B] style) then Variant A (full console order) | Command responses on RSP-1/RSP-2; first input reports; LED command effect | At least one variant reaches steady input with buttons and sticks changing | PRO-001 §8, C7 |
| 10 | Disconnect (user), power-cycle controller, observe reconnection behavior and advertising; sleep/wake the Mac mid-session | Reconnect time, advert type, controller state retention | Reconnect works with identifier-based connect, or limitation documented | FR-BT-008/009, §11.2, §13 |
| 11 | Read GAP Device Name | Exact name string | Value recorded (closes NOT FOUND) | PRO-001 N-003 |
| 12 | 1-hour idle-connected soak + RSSI readings | Drops, RSSI series | No unexplained disconnects, or drop causes recorded | NFR-006/008 early signal |

Exit criteria for the PoC: (1) a numbered list of every confirmed UUID and property set; (2) the concrete scan identity rule; (3) the init variant that works; (4) the achieved report rate; (5) the MTU values; (6) the reconnection behavior; (7) an updated PRO-001 with promoted classes. Failure outcomes and fallbacks: if the controller cannot be subscribed from CoreBluetooth at all, the project risk RISK-003 becomes critical; fallback research options are limited to what CoreBluetooth allows (no HCI path on macOS is assumed), and the decision is escalated through ADR-003.

Safety constraints during the PoC: do NOT issue flash write commands (command 0x02 sub 2/3/5), firmware update commands (0x0D), or pairing writes (0x15); only reads, notifications, LED, and sample-vibration commands documented in PRO-001 may be tried. (Flash writes below a documented boundary are rejected with status 0x81 per [ND], but erase/write paths can damage the unit.)

---

## 16. Error Mapping (SL-BT)

The authoritative catalogue lives in [API-001](../05-Application/API-001-Internal-Interfaces.md) (Error Model). This table is the connectivity subset and states intent; on any numbering conflict API-001 prevails.

| Code | Name | Typical cause | Severity | Recovery | FR |
|---|---|---|---|---|---|
| SL-BT-001 | Bluetooth unavailable / powered off | Radio off, hardware missing | Error | Wait for power-on, show instruction | FR-BT-001 |
| SL-BT-002 | Bluetooth not authorized | Privacy permission denied | Error | Guide to System Settings | FR-BT-001 |
| SL-BT-003 | No controller found | Not in pairing mode, out of range | Warning | Retry scan with instructions | FR-BT-001, FR-BT-002 |
| SL-BT-004 | Connection failed / timeout | Interference, controller not connectable | Error | Retry per policy | FR-BT-004 |
| SL-BT-005 | GATT discovery failed | Timeout, stack error | Error | Reconnect, full discovery in diagnostics | FR-BT-005, FR-BT-006 |
| SL-BT-006 | Required characteristic missing | Firmware variant not covered | Error | Record capability profile, report compatibility issue | FR-BT-006 |
| SL-BT-007 | Notification subscription failed | CCCD write not confirmed, no first report | Error | Re-subscribe once, then reconnect | FR-BT-007 |
| SL-BT-008 | Write failed / not ready | Flow control timeout | Error | Retry or reconnect | FR-BT-006 |
| SL-BT-009 | Write queue overflow/timeout | Peripheral not ready | Warning | Drop and log, reconnect if repeated | FR-BT-006 |
| SL-BT-010 | MTU insufficient | Negotiated payload smaller than a required write | Warning | Disable rumble/combined writes | FR-BT-006 |
| SL-BT-011 | Input stream stalled | Link degradation, controller sleep | Warning | Recover (reconnect) | FR-BT-007, FR-BT-008 |
| SL-BT-012 | Reconnection failed | Budget exhausted | Error | Manual reconnect UI | FR-BT-009 |
| SL-BT-013 | Identity validation failed | Advert or GATT mismatch | Error | Reject device, show details | FR-BT-003 |
| SL-BT-014 | Unexpected disconnect | Link loss, controller off | Warning | Reconnection Manager | FR-BT-008 |
| SL-BT-015 | Peripheral not retrievable | Known identifier invalid | Warning | Re-scan | FR-BT-009 |

Every error carries a diagnostic payload (state, peripheral identifier hash, CoreBluetooth error domain/code, last RSSI, session ID) per API-001; peripheral identifiers are hashed in exported logs (SEC-001).

---

## 17. Logging and Diagnostics (FR-BT-012)

Events logged with `os.Logger` (subsystem and category per [SDD-001](../01-Architecture/SDD-001-System-Architecture.md)): central state changes; scan start/stop; each candidate classification and RSSI; connect/disconnect with cause; discovery results (capability profile); subscription confirmations; MTU readings; first input report; reconnect attempts and outcomes; every SL-BT error. Raw advertisement payload hex is stored only in the Diagnostics export when the user opts in (privacy, SEC-001). Persistence: the connection history is recorded through the Diagnostic repository ([DATA-001](../05-Application/DATA-001-Data-Architecture.md)).

---

## 18. Concurrency and Threading

- The CoreBluetooth delegate runs on a private serial queue; an `actor` (Bluetooth Manager) mediates all state (ADR-004).
- Notification handling avoids actor hops on the hot path when possible: the callback copies bytes into a preallocated ring buffer consumed by the protocol actor (PERF-001 defines whether an extra hop meets NFR-004; ADR-008 internal event model is Accepted/Provisional on performance).
- Cancellation: all async operations are cancellable; cancelling a connect issues cancel to CoreBluetooth and returns the state machine to Idle.
- Swift 6 strict concurrency: CoreBluetooth objects are not `Sendable`; they are confined to the actor/queue and never passed outside (design rule; implementation detail left to the development stage).

---

## 19. Requirement Coverage

| Requirement | Section(s) | Test case (rule from conventions) |
|---|---|---|
| FR-BT-001 scan LE | §5.1 | TC-BT-001 |
| FR-BT-002 identify Switch 2 Pro | §5.2 | TC-BT-002 |
| FR-BT-003 validate identity | §5.2 rules 3-4 | TC-BT-003 |
| FR-BT-004 connect | §6.1, §6.2 | TC-BT-004 |
| FR-BT-005 discover services | §7 | TC-BT-005 |
| FR-BT-006 discover characteristics | §3, §7, §9 | TC-BT-006 |
| FR-BT-007 notifications | §8 | TC-BT-007 |
| FR-BT-008 handle disconnects | §11.2, §13 | TC-BT-008 |
| FR-BT-009 auto-reconnect | §11.2 | TC-BT-009 |
| FR-BT-010 RSSI | §5.4 | TC-BT-010 |
| FR-BT-011 multiple discovered devices | §5.2 rule 6 | TC-BT-011 |
| FR-BT-012 log connection events | §17 | TC-BT-012 |
| NFR-006, NFR-004/005, NFR-011 | §10, §11 | TC-NFR-006, TC-NFR-004, TC-NFR-005 |

Full matrix: [TRACE-001](../02-Requirements/TRACE-001-Requirements-Traceability.md).

---

## 20. Open Questions and Provisional Decisions

| ID | Question / provisional decision | Resolution path |
|---|---|---|
| OQ-BT-01 | Advertisement content as presented by CoreBluetooth (company ID byte order, local name) | PoC-BT-01 step 2 |
| OQ-BT-02 | Effective connection interval and report rate on macOS | Step 8 |
| OQ-BT-03 | `...f8` vs `...f9` on a given unit | Step 7 |
| OQ-BT-04 | Does the controller keep state across disconnects | Step 10 |
| OQ-BT-05 | Does the controller advertise to a host after console pairing | Steps 3, 10 |
| OQ-BT-06 | Does CoreBluetooth trigger SMP on any characteristic access | Step 5 |
| OQ-BT-07 | Is the MTU large enough for 42-byte writes and 63-byte notifications | Step 6 |
| PD-BT-01 | Provisional: unfiltered scan plus software filter | Superseded if the advert contains a service UUID |
| PD-BT-02 | Provisional: custom pairing excluded from 1.0 | Revisit with ADR |
| PD-BT-03 | Provisional: single active controller | Revisit with SRS change |

---

## Sources

| # | Source | URL |
|---|---|---|
| S1 | ndeadly/switch2_controller_research (bluetooth_interface.md, commands.md, README) | https://github.com/ndeadly/switch2_controller_research |
| S2 | ndeadly raw files, master (HEAD a3306b47...) | https://raw.githubusercontent.com/ndeadly/switch2_controller_research/master/ |
| S3 | Switch2Bridge (macOS, MIT) | https://github.com/aureliendesert/switch2bridge-macos |
| S4 | Joycon2forMac (MIT) | https://github.com/seitanmen/Joycon2forMac |
| S5 | nohzockt/Switch2-Controllers | https://github.com/nohzockt/Switch2-Controllers |
| S6 | SDL hidapi switch2 driver (zlib) | https://raw.githubusercontent.com/libsdl-org/SDL/main/src/joystick/hidapi/SDL_hidapi_switch2.c |
| S7 | CBCentralManager | https://developer.apple.com/documentation/corebluetooth/cbcentralmanager |
| S8 | scanForPeripherals(withServices:options:) | https://developer.apple.com/documentation/corebluetooth/cbcentralmanager/scanforperipherals(withservices:options:) |
| S9 | maximumWriteValueLength(for:) | https://developer.apple.com/documentation/corebluetooth/cbperipheral/maximumwritevaluelength(for:) |
| S10 | CBL2CAPChannel | https://developer.apple.com/documentation/corebluetooth/cbl2capchannel |
| S11 | NSBluetoothAlwaysUsageDescription | https://developer.apple.com/documentation/bundleresources/information-property-list/nsbluetoothalwaysusagedescription |
| S12 | com.apple.security.device.bluetooth | https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.device.bluetooth |

Licensing note: the ndeadly repository carries no license file; it is cited as a reference and its tables are not copied verbatim into shipped code. See PRO-001 §15.

## Revision History

| Version | Date | Author role | Change |
|---|---|---|---|
| 1.0-draft | 2026-12-19 | Systems Engineer | Initial draft from research notes; no hardware validation |
