# DATA-001 Data Architecture

| Field | Value |
|---|---|
| Document ID | DATA-001 |
| Title | Data Architecture (Layer L9 Persistence) |
| Version | 1.0-draft |
| Status | Draft (storage technology choice Accepted per ADR-005; schemas Provisional until subsystems are verified on hardware) |
| Owner role | Data / Persistence Engineer |
| Subsystem IDs | DB, PF (profiles), DV (device records) |
| Related docs | [SDD-001](../01-Architecture/SDD-001-System-Architecture.md), [ADR-001](../01-Architecture/ADR-001-Architecture-Decisions.md) (ADR-005, ADR-009), [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [INP-001](../04-Subsystems/INP-001-Input-Engine-Specification.md), [MOT-001](../04-Subsystems/MOT-001-Motion-Engine-Specification.md), [HAP-001](../04-Subsystems/HAP-001-Haptics-Engine-Specification.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [API-001](API-001-Internal-Interfaces.md), [UI-001](UI-001-User-Interface-Specification.md), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md), [TST-001](../06-Engineering/TST-001-Testing-Strategy.md) |
| Validation status | Schemas are design decisions. Hardware-derived fields (firmware strings, serial, calibration blocks) inherit evidence classes from PRO-001; none is verified on hardware (no C1). Default profile parameter values are Provisional design values. SwiftData migration mechanics are cited from general framework knowledge and must be verified against Apple documentation at implementation time (only the macOS 14.0+ availability was verified in the research notes). |

---

## 1. Purpose, Scope and Requirements

### 1.1 Purpose

DATA-001 defines what SwitchLink stores, where, in what shape, how it evolves, how long it is kept, and how profiles are imported and exported. It is the single owner of entity definitions and of the profile interchange format. Consumers (INP-001, MOT-001, HAP-001, UI-001) reference entities by name and section.

### 1.2 Requirements covered

| Requirement | Summary | Section |
|---|---|---|
| FR-PF-001 | Create profiles | §4.3, §10, §13 (TC-PF-001) |
| FR-PF-002 | Edit profiles | §4.3, §5 |
| FR-PF-003 | Delete profiles | §10.3 |
| FR-PF-004 | Duplicate profiles | §10.3 |
| FR-PF-005 | Import profiles | §8 |
| FR-PF-006 | Export profiles | §8 |
| FR-PF-007 | Select active profile | §4.1, §10.4 |
| FR-PF-008 | Save per-profile settings | §4.3, §9 |
| FR-DV-003 | Identify hardware (stored identity) | §4.1 |
| FR-DV-004 | Record firmware when queryable | §4.1, §4.8 |
| FR-DV-005 | Maintain connection information | §4.1, §4.2 |
| FR-DV-006 | Record session history | §4.2 |
| FR-DV-007 | Manage known devices | §4.1, §10.1 |
| FR-IN-004 | Calibration persistence | §4.4 |
| FR-MO-003 | Motion calibration persistence | §4.5 |
| FR-BT-012 | Log connection events | §4.9 |
| NFR-009 | Local privacy | §11 |
| NFR-010 | Structured logs | §4.9 |
| NFR-013, NFR-014 | Maintainability, testability | §6 |

Requirement definitions live only in [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md).

### 1.3 Out of scope

Algorithms that consume the stored parameters (INP-001, MOT-001, HAP-001); UI layout (UI-001); the error catalogue (API-001); log content policy beyond data shape (SEC-001).

---

## 2. Principles and Persistence Technology Decision

### 2.1 Principles

| ID | Principle |
|---|---|
| DATA-P1 | Local only: no cloud sync, no network, no telemetry (NFR-009, ADR-001 product constraints). |
| DATA-P2 | No credentials: no keys, no pairing material, no tokens are ever persisted (§11). |
| DATA-P3 | Separation: hardware-bound data (calibration, device identity) is kept apart from user-feel data (profiles). Profiles are portable, devices are not. |
| DATA-P4 | Replaceable storage: the application depends on repository abstractions (L9), not on the storage framework (§6.1). |
| DATA-P5 | Versioned everything: store schema, profile format, preferences, haptic library and protocol registry each carry an explicit version (§7). |
| DATA-P6 | Defensive reads: stored values are validated on load; invalid values are corrected or rejected with a defined error, never trusted. |
| DATA-P7 | Bounded growth: every collection has a retention rule (§10.5). |

### 2.2 Technology options

| Option | Strengths | Weaknesses | Use in SwitchLink |
|---|---|---|---|
| SwiftData (macOS 14.0+; verified availability in research notes) | Native, Swift-first models, relationships, query, works with Swift Concurrency, versioned schemas and migration plans | Newer framework; model objects are not Sendable (cross-actor transfer needs value snapshots); smaller community experience | **Relational, user-facing, long-lived data**: devices, sessions, profiles, calibrations, mappings, haptic presets, protocol versions |
| UserDefaults | Trivial, available before the database opens, atomic per key, good for small scalars | No relations, no schema, weak validation, unsuited for lists of structured records | **UserPreferences** (small scalars) and the store-recovery flags |
| Files (JSON, JSON Lines) | Human-inspectable, portable, appendable, independent of the database | Manual integrity and atomicity | **Diagnostics** (rolling JSON Lines), **profile export/import**, **pre-migration backups** (store file copies), exported diagnostic bundles |
| Bundled read-only resources (JSON in the app bundle) | Immutable, signed with the app | Not user-editable | **Default profile templates**, **firmware compatibility registry seed**, **haptic library definitions** |
| Core Data (direct) | Mature | SwiftData is the Apple-recommended Swift-native layer and sits on top of it; adding a second API adds cost | Not used |
| Direct SQLite | Full control | External dependency/maintenance, violates the minimal dependency stance (NFR-016: no external production dependencies beyond Apple frameworks) | Not used |

### 2.3 Decision DEC-DATA-01 (implements ADR-005, Accepted)

Hybrid persistence per the table above. The macOS 14 SwiftData baseline is already below the project baseline (macOS 15+), so no availability conflict exists. The main risk (framework maturity, non-Sendable models) is contained by the repository layer (§6.1) and by the independent JSON export of profiles, which doubles as a user-controlled backup and as the fallback if the store must be rebuilt.

---

## 3. Entity Overview

### 3.1 Entity list

| ID | Entity | Storage | Purpose |
|---|---|---|---|
| DE-01 | ControllerDevice | SwiftData | A controller SwitchLink has connected to ("known device") |
| DE-02 | ControllerSession | SwiftData | One connection period of a device |
| DE-03 | ControllerProfile | SwiftData (+ built-in templates from bundle) | Feel and behavior settings |
| DE-04 | StickCalibration | SwiftData | Calibration of one stick of one device from one source |
| DE-05 | MotionCalibration | SwiftData | Motion calibration of one device |
| DE-06 | ButtonMapping | SwiftData (owned by a profile) | Remap rules |
| DE-07 | HapticPreset | SwiftData | Haptic settings and custom effects |
| DE-08 | ProtocolVersion | SwiftData (seeded from bundle registry) | Known/observed protocol and firmware combinations |
| DE-09 | DiagnosticRecord | Files (JSON Lines) | Structured log entries and diagnostic events |
| DE-10 | UserPreferences | UserDefaults | Application-level preferences |

### 3.2 Entity-relationship diagram

```mermaid
erDiagram
    ControllerDevice ||--o{ ControllerSession : "has sessions"
    ControllerDevice ||--o{ StickCalibration : "has"
    ControllerDevice ||--o{ MotionCalibration : "has"
    ControllerDevice }o--o| ProtocolVersion : "last observed"
    ControllerDevice }o--o| ControllerProfile : "preferred profile"
    ControllerSession }o--o| ControllerProfile : "profile at start"
    ControllerSession }o--o| ProtocolVersion : "protocol used"
    ControllerProfile ||--|| ButtonMapping : "owns"
    ControllerProfile }o--o| HapticPreset : "uses"
    DiagnosticRecord }o..o| ControllerSession : "references by id (no FK)"
    UserPreferences }o..o| ControllerProfile : "default profile id (no FK)"

    ControllerDevice {
        UUID id
        UUID peripheralIdentifier
        string displayName
        int productID
        string serialNumber
        string firmwareVersion
        date firstConnectedAt
        date lastConnectedAt
    }
    ControllerSession {
        UUID id
        date startedAt
        date endedAt
        string endReason
        int reconnectCount
    }
    ControllerProfile {
        UUID id
        string name
        bool isBuiltIn
        string templateKey
        int settingsVersion
    }
    StickCalibration {
        UUID id
        string stick
        string source
        int neutralX
        int neutralY
    }
    MotionCalibration {
        UUID id
        string source
        int axisMappingCode
    }
    ButtonMapping {
        UUID id
        bool stickSwap
    }
    HapticPreset {
        UUID id
        string name
        double globalIntensity
    }
    ProtocolVersion {
        UUID id
        string firmwareVersion
        string compatibility
    }
    DiagnosticRecord {
        UUID id
        date timestamp
        string errorCode
        string level
    }
    UserPreferences {
        string key
        string value
    }
```

Relationship notes:

- Deleting a ControllerDevice cascades to its ControllerSession, StickCalibration and MotionCalibration records.
- Deleting a ControllerProfile nullifies references from devices and sessions (they fall back per §10.4); sessions keep the profile **name** snapshot for readable history (field `profileNameSnapshot`).
- ButtonMapping exists only with its profile (cascade).
- HapticPreset is shared by reference; deleting a preset in use is refused unless replaced (§10.3).
- DiagnosticRecord and UserPreferences hold identifiers by value; they are intentionally not foreign-keyed (lifetime independence).

---

## 4. Entity Specifications

Conventions: "Req." marks mandatory fields; types are logical (implementation chooses concrete numeric widths that satisfy the stated range); optional fields are nil when unknown. "Evidence" gives the class from PRO-001 for hardware-derived data.

### 4.1 ControllerDevice (DE-01)

| Property | Type | Req. | Validation | Notes / Evidence |
|---|---|---|---|---|
| id | UUID | Yes | unique | Internal identity |
| peripheralIdentifier | UUID | No | unique when present | Opaque identifier provided by CoreBluetooth for the peripheral on this Mac; the Bluetooth address itself is not assumed to be available to apps (platform behavior to be confirmed in BLE-001). Used for fast reconnection. Valid only on this host and may change; never exported |
| displayName | text | Yes | 1..40 chars, trimmed | Defaults to "Pro Controller"; user editable. The exact advertised name is NOT FOUND (PRO-001) |
| advertisedName | text | No | 0..64 chars | Last observed name |
| vendorID | integer | No | 0..65535 | Value 0x057E is the documented USB VID and the VID inside the advertisement payload (C3); not authoritative for identification (see PRO-001 contradiction C1) |
| productID | integer | No | 0..65535 | 0x2069 for the Pro Controller 2 (C2 USB, C3 advertisement) |
| serialNumber | text | No | 0..32 ASCII | 16 ASCII at flash 0x13002 per notes (C3). Sensitive: stored locally only, excluded from exports and redacted in diagnostics by default (§11) |
| firmwareVersion | text | No | `major.minor.micro` | Command 0x10 sub 0x01 response bytes 0..2 (C3), only when queryable (FR-DV-004) |
| btPatchVersion, dspVersion | text | No | | Same command (C3); DSP only on updated firmware |
| inputCharacteristic | enumeration | No | {variantF8, variantF9, unknown} | Which input characteristic carried reports (PRO-001 contradiction C2); informational |
| lastBatteryLevel | integer | No | 0..9 | Raw level nibble (C3); percentage mapping NOT FOUND |
| lastChargingState | enumeration | No | {unknown, discharging, charging, externalPower} | From report power bits (C3) |
| bodyColor and other cosmetic colours | 3-byte RGB | No | | Flash 0x13019.. (C3); optional cosmetic use only |
| firstConnectedAt | date | Yes | <= lastConnectedAt | Set at first successful connection |
| lastConnectedAt | date | Yes | | |
| lastDisconnectedAt | date | No | | |
| isKnown | boolean | Yes | | True after a successful connection; false never persisted (scan-only devices are not stored: §10.1) |
| autoReconnect | boolean | Yes | default true | Per-device override of the global preference |
| preferredProfileRef | reference to ControllerProfile | No | | §10.4 |
| lastProtocolVersionRef | reference to ProtocolVersion | No | | |
| notes | text | No | 0..200 chars | User text |

Not stored: RSSI (transient), link state (runtime), pairing keys (never; §11).

### 4.2 ControllerSession (DE-02)

| Property | Type | Req. | Validation | Notes |
|---|---|---|---|---|
| id | UUID | Yes | unique | |
| deviceRef | reference | Yes | | Cascade with device |
| startedAt | date | Yes | | |
| endedAt | date | No | >= startedAt | Nil while open |
| endReason | enumeration | No | {userDisconnect, linkLoss, sleep, deviceRemoved, protocolError, appQuit, interrupted} | `interrupted` is set at next launch for sessions left open by a crash or kill (FR-DV-006) |
| connectDurationMs | integer | No | >= 0 | Time from connect start to ready |
| reconnectCount | integer | Yes | >= 0 | Automatic reconnects during the session (FR-BT-009 evidence) |
| profileRef | reference | No | | Profile active at start |
| profileNameSnapshot | text | No | | For history after profile deletion |
| protocolVersionRef | reference | No | | |
| reportsReceived | integer | No | >= 0 | |
| reportGaps | integer | No | >= 0 | INP-001 §15.3 |
| meanRssi, minRssi | integer | No | -127..20 (dBm) | Aggregated signal quality (FR-BT-010 evidence) |
| errorCounts | map from error code (SL-XX-NNN) to integer | No | codes must match the pattern | Aggregate only |
| internalLatencyP50Ms, P95Ms | real | No | >= 0 | Aggregates measured by the pipeline (NFR-004 evidence, PERF-001) |
| batteryLevelStart, batteryLevelEnd | integer | No | 0..9 | |
| summary | text | No | 0..500 | Generated, no user data |

### 4.3 ControllerProfile (DE-03)

A profile is a self-contained set of settings that define how the controller behaves. Nested groups are stored as embedded value structures inside the profile (not separate tables) so a profile can be versioned, copied and exported as one unit.

| Group / Property | Type | Req. | Validation | Used by |
|---|---|---|---|---|
| id | UUID | Yes | unique | |
| name | text | Yes | 1..40 chars, trimmed, unique among profiles (case-insensitive) | UI |
| kind | enumeration | Yes | {builtIn, user} | |
| templateKey | enumeration | No | {default, precision, racing, fighting, motionGaming, custom} | Identifies the default template (§9); nil for ordinary user profiles |
| isBuiltIn | boolean | Yes | true => read only except for `custom` (§10.3) | |
| createdAt, modifiedAt | date | Yes | modifiedAt >= createdAt | |
| settingsVersion | integer | Yes | >= 1 | Version of the settings structure (§7) |
| notes | text | No | 0..300 | |
| **sticks.left / sticks.right** | | | | INP-001 §7 to §10 |
| deadzoneMode | enumeration | Yes | {none, radial, axial} | |
| innerDeadzone | real | Yes | 0.0..0.5 | |
| outerDeadzone | real | Yes | innerDeadzone + 0.05 .. 1.0 | |
| curveType | enumeration | Yes | {linear, power, sCurve, custom} | |
| curveExponent | real | When power | 0.5..3.0 | |
| curveBlend | real | When sCurve | 0.0..1.0 | |
| curvePoints | list of (m, f) pairs | When custom | 2..8 points, monotone, endpoints per INP-001 §8 | |
| sensitivity | real | Yes | 0.25..2.0 | |
| invertX, invertY, swapXY | boolean | Yes | | |
| filterType | enumeration | Yes | {none, hysteresis, ema} | |
| hysteresis | real | When hysteresis | 0.0..0.02 | |
| emaTauMs | real | When ema | 0..50 | |
| gateCorrection | boolean | Yes | | INP-001 §5.3 |
| useControllerUserCalibration | boolean | Yes | | INP-001 §5.2 |
| **dpad.socdPolicy** | enumeration | Yes | {neutral, lastInputWins, passthrough} | INP-001 §3.2 |
| **motion** | | | | MOT-001 |
| enabled | boolean | Yes | | FR-MO-010 |
| accelerometerEnabled, gyroscopeEnabled | boolean | Yes | | |
| holdOrientation | enumeration | Yes | {standard, sidewaysLeft, sidewaysRight, upsideDown} | |
| aimSensitivityX, aimSensitivityY | real | Yes | 0.0..10.0 | MOT-001 §12.2 |
| aimDeadRotation | real (rad/s) | Yes | >= 0 | |
| aimCurveExponent | real | Yes | 0.5..3.0 | |
| aimSpace | enumeration | Yes | {local, playerSpace} | |
| aimInvertX, aimInvertY | boolean | Yes | | |
| autoBias | boolean | Yes | | MOT-001 §8.3 |
| yawHoldAtRest | boolean | Yes | | MOT-001 §10.4 |
| motionToStick | optional group {target stick, gain, mixing} | No | gain 0..2 | MOT-001 §15 |
| **haptics** | | | | HAP-001 |
| hapticPresetRef | reference | No | refers to an existing preset | If nil, the built-in default preset is used |
| **buttonMappingRef** | reference to ButtonMapping | Yes | | §4.6 |

Embedded versus entity: motion and haptic *calibration* are device data and live in DE-04/DE-05; the settings above are feel data.

### 4.4 StickCalibration (DE-04)

| Property | Type | Req. | Validation | Notes |
|---|---|---|---|---|
| id | UUID | Yes | | |
| deviceRef | reference | Yes | | Cascade |
| stick | enumeration | Yes | {left, right} | |
| source | enumeration | Yes | {factory, controllerUser, switchLink} | INP-001 §5.2 |
| neutralX, neutralY | integer | Yes | 0..4095, plausibility 1200..2900 | Raw counts |
| travelPosX, travelPosY, travelNegX, travelNegY | integer | Yes | plausibility 600..2048 | Canonical offset form (INP-001 §5.2); conversion pending OI-IN-03 |
| noiseEstimate | real | No | >= 0 | From wizard |
| capturedAt | date | Yes | | |
| firmwareVersionAtCapture | text | No | | For invalidation after firmware change |
| isValid | boolean | Yes | | Result of INP-001 §6.4 at save time |

Uniqueness: (deviceRef, stick, source). Saving a new SwitchLink calibration replaces the previous one of the same key. Factory and controller-user records are caches of controller data and may be refreshed at each connect.

### 4.5 MotionCalibration (DE-05)

| Property | Type | Req. | Validation | Notes |
|---|---|---|---|---|
| id | UUID | Yes | | |
| deviceRef | reference | Yes | | Cascade |
| source | enumeration | Yes | {factory, switchLink, switchLinkAuto} | MOT-001 §7, §8.3 |
| gyroBias | 3 reals (rad/s, body frame) | Yes | finite | After scale and axis mapping |
| accelBias | 3 reals (g, body frame) | Yes | finite | |
| axisMappingCode | integer | Yes | 0..23 | Index of one of the 24 proper-rotation signed permutations (determinant +1); identity = reserved code defined in MOT-001 once PoC-MO-01 fixes the table |
| axisMappingConfirmed | boolean | Yes | | False until PoC-MO-01 procedure completed |
| scaleSource | text | Yes | | E.g. the report layout from which k factors were taken (MOT-001 §7.3) |
| accelScale, gyroScale | real | Yes | > 0 | k factors in effect |
| noiseGyro, noiseAccel | 3 reals | No | >= 0 | |
| temperatureAtCapture | real | No | | Only if available |
| capturedAt | date | Yes | | |
| firmwareVersionAtCapture | text | No | | |

Uniqueness: (deviceRef, source).

### 4.6 ButtonMapping (DE-06)

| Property | Type | Req. | Validation | Notes |
|---|---|---|---|---|
| id | UUID | Yes | | |
| profileRef | reference | Yes | one-to-one | Cascade |
| rules | ordered list | Yes | 0..64 rules, validation of INP-001 §13.3 | |
| rule.kind | enumeration | Yes | {buttonToButton, buttonToAxis, dpadToStick} | |
| rule.source | logical button id | Yes | in INP-001 §3.1 enumeration | |
| rule.target | logical button id or None, or axis id | Yes | | |
| rule.rampMs | integer | When buttonToAxis | 0..200 | |
| stickSwap | boolean | Yes | | INP-001 §13.1 |

### 4.7 HapticPreset (DE-07)

| Property | Type | Req. | Validation | Notes |
|---|---|---|---|---|
| id | UUID | Yes | | |
| name | text | Yes | 1..40, unique | |
| isBuiltIn | boolean | Yes | | Built-in presets come from the bundle |
| libraryVersion | integer | Yes | >= 1 | HAP-001 §9 |
| enabled | boolean | Yes | | |
| globalIntensity | real | Yes | 0.0..1.0 | HAP-001 §7.2 |
| forwardGameRumble | boolean | Yes | | HAP-001 §13 |
| effectOverrides | map from library effect id to {intensityScale 0..2, balance -1..1, channels} | No | ids must exist | |
| customEffects | list of effect definitions | No | at most 32; each valid per HAP-001 §3.4 | |

### 4.8 ProtocolVersion (DE-08)

Describes protocol/firmware combinations. The **registry seed** ships in the app bundle (Firmware Compatibility Registry, L4); the SwiftData entity records combinations actually observed on this machine.

| Property | Type | Req. | Validation | Notes |
|---|---|---|---|---|
| id | UUID | Yes | | |
| protocolFamily | text | Yes | e.g. "switch2-ble" | |
| firmwareVersion | text | No | `major.minor.micro` | C3 source |
| btPatchVersion, dspVersion | text | No | | |
| gattVariant | enumeration | No | {inputF8, inputF9, unknown} | PRO-001 contradiction C2 |
| hasHeadsetAttributes | boolean | No | | Firmware >= 2.0.0 per notes (C3) |
| compatibility | enumeration | Yes | {supported, provisional, unsupported, unknown} | Unknown until verified on hardware |
| evidenceClass | enumeration | Yes | {C1, C2, C3, C4} | Highest evidence for the compatibility claim |
| firstObservedAt, lastObservedAt | date | Yes | | |
| observedCount | integer | Yes | >= 1 | |
| notes | text | No | | |

### 4.9 DiagnosticRecord (DE-09)

Stored as **rolling JSON Lines files**, not in the database (append-only, bounded, survives a corrupt store). Mirrors the content sent to `os.Logger` (NFR-010) so a persisted trail exists for the diagnostics export.

| Property | Type | Req. | Validation | Notes |
|---|---|---|---|---|
| id | UUID | Yes | | |
| timestamp | date (UTC, millisecond precision) | Yes | | |
| monotonicTimestamp | real (s since app start) | Yes | | For ordering |
| level | enumeration | Yes | {debug, info, notice, warning, error, fault} | |
| subsystem | enumeration | Yes | {BT, PR, IN, MO, HA, VH, DV, PF, UI, DB, SY} | |
| category | text | No | | |
| errorCode | text | No | pattern `SL-[A-Z]{2}-[0-9]{3}` | API-001 catalogue |
| event | text | Yes | short identifier | |
| message | text | Yes | 0..500; redacted | |
| sessionRef | UUID | No | | By value |
| deviceRef | UUID | No | internal id only | Never the serial or the peripheral identifier |
| context | map of text to text/number | No | max 16 keys, values 0..200 | Sanitized by the redactor (§11) |

Files: `Diagnostics/diagnostic-YYYYMMDD-NN.jsonl`; rolling by size and date (§10.5). Read access: Diagnostics screen (UI-001), export bundle.

### 4.10 UserPreferences (DE-10)

UserDefaults entries (keys namespaced with the application identifier prefix; exact keys defined at implementation), each with a default, range and validation. All values are Provisional design defaults.

| Key (logical) | Type | Default | Validation | Used by |
|---|---|---|---|---|
| preferencesVersion | integer | 1 | >= 1 | §7 |
| defaultProfileID | UUID text | built-in Default | must exist, else reset | §10.4 |
| autoReconnect | boolean | true | | FR-BT-009 |
| reconnectWindowSeconds | integer | 120 | 10..3600 | BT; target <5 s for reconnect is a performance target, not this setting |
| autoConnectOnLaunch | boolean | true | | |
| showSignalQuality | boolean | true | | FR-BT-010 |
| virtualDeviceEnabled | boolean | true | | HID-001 |
| logLevel | enumeration | info | | NFR-010 |
| diagnosticsRetentionDays | integer | 7 | 1..30 | §10.5 |
| redactIdentifiers | boolean | true | cannot be disabled in release builds without explicit export step | §11 |
| appearance | enumeration | system | {system, light, dark} | UI |
| menuBarItem | boolean | false | | UI |
| launchAtLogin | boolean | false | | SY |
| hapticsGlobalEnabled | boolean | true | | HAP-001 |
| firstRunCompleted | boolean | false | | Onboarding (permissions) |
| lastKnownStoreSchema | integer | current | | §7 recovery detection |
| updateCheck | omitted | n/a | | No update network checks (privacy stance); distribution per REL-001 |

---

## 5. Validation Rules

### 5.1 Layers of validation

| Layer | Where | Behavior |
|---|---|---|
| Domain validators | Pure functions in the Configuration Manager, shared by UI, import and migration | Return a list of violations with field paths |
| Repository save | Before any write | Reject invalid entities (SL-DB-005) |
| Load-time defensive check | After reading from storage | Out-of-range numeric values are clamped to the nearest valid value; invalid enumerations reset to default; the correction is logged (SL-DB-013 / SL-DB-014) |
| Cross-entity | On delete, import and migration | See §5.2 |

### 5.2 Cross-entity rules

1. A profile referencing a missing haptic preset falls back to the built-in default preset.
2. At most one SwitchLink-source calibration per (device, stick) and one per (device, motion source).
3. `ControllerProfile.name` unique (case-insensitive, trimmed). Import conflicts are renamed with a numeric suffix (§8.5).
4. Built-in profiles (`kind = builtIn`) cannot be edited or deleted (SL-DB-009); `custom` is editable but not deletable (reset to template available).
5. Parameter relations: outerDeadzone > innerDeadzone + 0.05; custom curve monotone; remap rules per INP-001 §13.3; haptic limits per HAP-001 §3.4. These are the same validators used by the subsystems, to guarantee that stored data is always loadable by the engines.
6. Dates monotone (endedAt >= startedAt, modifiedAt >= createdAt).
7. Text fields are trimmed and normalized (Unicode NFC) before uniqueness checks.

---

## 6. Persistence Architecture

### 6.1 Repositories (L9)

Per SDD-001 layer L9: Device, Profile, Calibration, HapticPreset, Preferences, Diagnostic repositories. Each exposes an asynchronous interface defined in [API-001](API-001-Internal-Interfaces.md) and returns **value snapshots** (immutable structures), never storage model objects, so the rest of the application is independent of the framework and of actor isolation (Swift 6 strict concurrency).

| Repository | Backing | Concurrency |
|---|---|---|
| Device repository | SwiftData (DE-01, DE-02, DE-08) | Dedicated persistence actor |
| Profile repository | SwiftData (DE-03, DE-06) + bundled templates | Same container, own actor |
| Calibration repository | SwiftData (DE-04, DE-05) | Same |
| HapticPreset repository | SwiftData (DE-07) + bundled presets | Same |
| Preferences repository | UserDefaults (DE-10) | Main-actor-safe wrapper; change notifications as an async stream |
| Diagnostic repository | JSON Lines files (DE-09) | Serial writer actor with bounded buffer |

UI never reads storage directly; the Configuration Manager mediates (SDD-001).

### 6.2 Store location and protection

| Aspect | Decision |
|---|---|
| Location | The application's Application Support directory (inside the sandbox container if sandboxed): `Store/`, `Diagnostics/`, `Backups/`, `Exports/` (default suggested folder only) |
| Sandbox | If App Sandbox is enabled, user-chosen import/export files require a user-selected file access entitlement; decided in SEC-001 |
| Cloud | No CloudKit, no iCloud sync (DATA-P1) |
| Encryption | Not applied: nothing sensitive is stored (§11); file permissions restrict to the user account |
| Backup | Diagnostics and Exports are marked excluded from system backup if supported; the Store is included (user profiles are valuable) |
| Concurrency of processes | Single instance of the app per user is assumed (enforced by SY); no multi-process access |

### 6.3 Write policy

- Writes triggered by high-frequency events (RSSI, counters) are aggregated in memory and flushed at session end or at most every N seconds (Provisional 30 s) to bound disk activity.
- Critical writes (profile save, calibration save) are immediate and acknowledged to the caller only after the save succeeds.
- Autosave of profile edits is debounced (Provisional 500 ms) with explicit "revert" support in UI.

### 6.4 Seeding

At first launch and after store recovery the repository seeds the six built-in profiles (§9) and built-in haptic presets from bundled templates. Seeds are idempotent, keyed by `templateKey`. App updates that change template values do **not** overwrite user-modified `custom` profiles; built-in profiles are replaced by the new template and `settingsVersion` bumped.

---

## 7. Versioning and Migrations

### 7.1 Version axes

| Axis | Current | Stored where | Changes when |
|---|---|---|---|
| Store schema (SwiftData) | V1 | Store versioned schema; `lastKnownStoreSchema` in preferences | Entities (DE-01..08) change shape |
| Profile settings structure | settingsVersion 1 | Each profile | Settings group changes |
| Profile export format | formatVersion 1 | Exported file | §8 |
| Preferences | preferencesVersion 1 | UserDefaults | Keys change |
| Haptic library | libraryVersion 1 | HapticPreset | Library values change |
| Protocol registry | registryVersion 1 | Bundled registry | New firmware knowledge |

### 7.2 Store migration policy (SwiftData versioned schemas)

SwiftData supports versioned schemas and a migration plan with lightweight stages (automatic, for additive or simple changes) and custom stages (code). This capability is cited from general framework knowledge and is to be verified against Apple documentation when implementing (research notes verify only macOS 14.0+ availability).

| Change type | Stage kind | Examples |
|---|---|---|
| Add optional property, add entity | Lightweight | New optional diagnostics field |
| Rename, retype, split, merge | Custom stage with data transformation | Changing calibration representation after OI-IN-03 |
| Remove property | Lightweight with data loss warning in release notes | |

Procedure at launch:

```mermaid
flowchart TD
    A[Launch] --> B[Read lastKnownStoreSchema and store version]
    B --> C{Store version equals current?}
    C -- yes --> OK[Open store]
    C -- older --> D[Copy store to Backups tagged with version]
    D --> E[Run migration plan]
    E -- success --> OK
    E -- failure --> F[Restore backup; open read-only or recover]
    C -- newer than app --> G[Refuse to modify: SL-DB-004; offer open-new-store or quit]
    OK --> H[Validate and reseed built-ins]
    F --> H2[Quarantine failed store; create fresh store; reseed; notify user]
```

Rules:

1. A backup copy precedes every migration; the last two backups are retained, older ones deleted.
2. Migrations are deterministic and covered by fixtures of each historical schema (TC-PF-008b).
3. Migration never deletes calibration silently; invalid calibrations are marked `isValid = false` and re-evaluated.
4. If recovery is needed, the user is told and offered import of profiles from exports (§8).
5. The app never downgrades a newer store (SL-DB-004).

### 7.3 Profile settings migration

`settingsVersion` governs a pure function chain `vN to vN+1` applied on load and on import. Import accepts any `formatVersion` up to the current major version; newer majors are rejected (SL-DB-007).

### 7.4 Preferences migration

On `preferencesVersion` mismatch, a migration function maps old keys to new ones and sets defaults for missing keys; unknown keys are ignored.

---

## 8. Profile Import and Export Format

### 8.1 Design

| Aspect | Decision |
|---|---|
| Encoding | UTF-8 JSON, one profile per file, extension `.switchlink-profile.json` (suggested; final naming in UI-001) |
| Self-contained | The haptic preset used by the profile and the button mapping are embedded |
| Excluded | Calibration (device-bound), device identifiers, serial numbers, peripheral identifiers, session data, diagnostics, user preferences |
| Size limit | 1 MiB (rejected above with SL-DB-006) |
| Parsing | Strict JSON; duplicate keys rejected; no comments; numbers finite |
| Trust | Imported files are untrusted input: validated entirely before any state change; no code, scripts or references to external resources are accepted |
| Forward compatibility | Unknown keys ignored with a warning; missing optional keys receive defaults; `formatVersion` newer major is rejected |

### 8.2 Envelope

| Field | Type | Req. | Constraints | Description |
|---|---|---|---|---|
| format | text | Yes | exactly `switchlink.profile` | Format identifier |
| formatVersion | integer | Yes | >= 1; supported: 1 | Major version |
| exportedAt | text | No | ISO 8601 UTC | Informational |
| exportedBy | text | No | 0..64 | App version string, informational |
| profile | object | Yes | §8.3 | The profile |

### 8.3 Profile object

| Field path | Type | Req. | Constraints | Default if absent |
|---|---|---|---|---|
| profile.name | text | Yes | 1..40 | none (reject) |
| profile.notes | text | No | 0..300 | empty |
| profile.settingsVersion | integer | Yes | 1.. | none (reject) |
| profile.templateKey | text | No | one of the six keys, informational | none |
| profile.sticks.left, profile.sticks.right | object | Yes | §8.4 | none (reject) |
| profile.dpad.socdPolicy | text | No | neutral, lastInputWins, passthrough | neutral |
| profile.motion | object | No | §8.5 | motion disabled, other motion fields per Default template |
| profile.mapping | object | No | §8.6 | identity mapping |
| profile.haptics | object | No | §8.7 | built-in default preset values |

### 8.4 Stick object

| Field | Type | Constraints |
|---|---|---|
| deadzoneMode | text | none, radial, axial |
| innerDeadzone | number | 0.0..0.5 |
| outerDeadzone | number | inner + 0.05 .. 1.0 |
| curve.type | text | linear, power, sCurve, custom |
| curve.exponent | number | 0.5..3.0 (power) |
| curve.blend | number | 0.0..1.0 (sCurve) |
| curve.points | array of [m, f] | 2..8 pairs, monotone, endpoints per INP-001 §8 (custom) |
| sensitivity | number | 0.25..2.0 |
| invertX, invertY, swapXY | boolean | |
| filter.type | text | none, hysteresis, ema |
| filter.hysteresis | number | 0.0..0.02 |
| filter.emaTauMs | number | 0..50 |
| gateCorrection | boolean | |
| useControllerUserCalibration | boolean | |

### 8.5 Motion object

| Field | Type | Constraints |
|---|---|---|
| enabled, accelerometerEnabled, gyroscopeEnabled | boolean | |
| holdOrientation | text | standard, sidewaysLeft, sidewaysRight, upsideDown |
| aim.sensitivityX, aim.sensitivityY | number | 0.0..10.0 |
| aim.deadRotation | number | >= 0 (rad/s) |
| aim.curveExponent | number | 0.5..3.0 |
| aim.space | text | local, playerSpace |
| aim.invertX, aim.invertY | boolean | |
| autoBias, yawHoldAtRest | boolean | |
| motionToStick | object or null | target stick, gain 0..2 |

### 8.6 Mapping object

| Field | Type | Constraints |
|---|---|---|
| stickSwap | boolean | |
| rules | array of objects | 0..64 |
| rules[].kind | text | buttonToButton, buttonToAxis, dpadToStick |
| rules[].source | text | logical button id per INP-001 §3.1 |
| rules[].target | text | logical button id, `None`, or axis id |
| rules[].rampMs | integer | 0..200 (buttonToAxis) |

Semantic validation per INP-001 §13.3 (no one-to-many, no duplicate sources).

### 8.7 Haptics object

| Field | Type | Constraints |
|---|---|---|
| enabled | boolean | |
| globalIntensity | number | 0.0..1.0 |
| forwardGameRumble | boolean | |
| libraryVersion | integer | >= 1 |
| effectOverrides | object (id to {intensityScale, balance, channels}) | ids from library |
| customEffects | array of effect objects | at most 32; effect fields per HAP-001 §3.2 (id, name, channels, tracks, segments, envelope, loops, defaultPriority) |

### 8.8 Import procedure and conflict policy

```mermaid
sequenceDiagram
    participant U as User
    participant UI as Profiles screen
    participant CM as Configuration Manager
    participant V as Validators
    participant R as Profile Repository
    U->>UI: Choose file
    UI->>CM: importProfile(file contents)
    CM->>CM: size check, strict JSON parse
    CM->>V: envelope and version check
    CM->>V: migrate settings to current settingsVersion
    CM->>V: validate all fields (section 5)
    alt any violation
        CM-->>UI: error SL-DB-006/007 with field paths
    else valid
        CM->>CM: new id, kind=user, isBuiltIn=false, resolve name conflict
        CM->>R: save profile, mapping, preset
        R-->>CM: saved
        CM-->>UI: success, profile summary
    end
```

Conflict policy: a name collision appends " (2)", " (3)", etc.; a preset collision (by name) creates a distinct copy; the import never overwrites an existing profile. Partial application is impossible (all-or-nothing transaction).

### 8.9 Export procedure

Export serializes the profile and its embedded mapping and preset using the field order and names above, omitting excluded data, with stable key ordering (deterministic output for tests and diffs). Failure to write raises SL-DB-008. The user chooses the destination (file chooser); SwitchLink never exports silently.

---

## 9. Default Profiles

All parameter values are **Provisional design values**: no source gives factory deadzones or curve preferences (NOT FOUND, INP-001 §7.5), and motion and haptic scales are not known before PoC-MO-01 and PoC-HA-01. They are a coherent starting point to be tuned (OI-IN-06, OI-HA-07).

### 9.1 Template summary

| Key | Name | Intent | Edit rule |
|---|---|---|---|
| default | Default | Balanced general use | Read only |
| precision | Precision | Fine aiming and slow control | Read only |
| racing | Racing | Smooth steering on the left stick | Read only |
| fighting | Fighting | Fast, accurate directional input | Read only |
| motionGaming | Motion Gaming | Gyro-assisted aiming | Read only |
| custom | Custom | User-owned, initially a copy of Default | Editable, not deletable, resettable |

### 9.2 Stick parameters (left / right where they differ)

| Parameter | Default | Precision | Racing | Fighting | Motion Gaming | Custom (initial) |
|---|---|---|---|---|---|---|
| deadzoneMode | radial | radial | left axial, right radial | radial | radial | radial |
| innerDeadzone | 0.10 | 0.12 | left 0.04, right 0.10 | 0.06 | 0.10 | 0.10 |
| outerDeadzone | 0.98 | 0.95 | left 0.97, right 0.98 | 0.92 | 0.98 | 0.98 |
| curveType | linear | power | left sCurve, right linear | linear | linear | linear |
| curve parameter | n/a | exponent left 1.4, right 1.8 | left blend 0.4 | n/a | n/a | n/a |
| sensitivity | 1.0 | left 1.0, right 0.85 | 1.0 | 1.0 | 1.0 | 1.0 |
| invertX / invertY / swapXY | false | false | false | false | false | false |
| filterType | none | hysteresis 0.004 | none | none | none | none |
| gateCorrection | false | false | false | false | false | false |
| useControllerUserCalibration | left true, right false (pending OI-IN-02) | same | same | same | same | same |

### 9.3 D-pad, motion, mapping, haptics

| Parameter | Default | Precision | Racing | Fighting | Motion Gaming | Custom (initial) |
|---|---|---|---|---|---|---|
| dpad.socdPolicy | neutral | neutral | neutral | neutral | neutral | neutral |
| motion.enabled | false | false | false | false | true | false |
| motion.accelerometerEnabled / gyroscopeEnabled | true / true | true / true | true / true | true / true | true / true | true / true |
| motion.holdOrientation | standard | standard | standard | standard | standard | standard |
| motion.aimSensitivityX / Y | 1.0 / 1.0 | 1.0 / 1.0 | 1.0 / 1.0 | 1.0 / 1.0 | 1.0 / 1.0 | 1.0 / 1.0 (multipliers; physical meaning calibrated after PoC-MO-01) |
| motion.aimDeadRotation | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 (tune after PoC-MO-01) | 0.0 |
| motion.aimSpace | playerSpace | playerSpace | playerSpace | playerSpace | playerSpace | playerSpace |
| motion.autoBias / yawHoldAtRest | true / true | true / true | true / true | true / true | true / true | true / true |
| motion.motionToStick | none | none | none | none | none | none |
| mapping | identity | identity | identity | identity | identity | identity |
| haptics.enabled | true | true | true | true | true | true |
| haptics.globalIntensity | 0.8 | 0.6 | 1.0 | 0.8 | 0.8 | 0.8 |
| haptics.forwardGameRumble | true | true | true | true | true | true |

Notes: (1) Racing emphasizes steering: axial deadzone and S-curve on the left stick; (2) Fighting uses a smaller deadzone and earlier saturation for quick directional commands; (3) Precision softens the response around the centre and lowers right-stick gain; (4) Motion Gaming enables motion and keeps stick settings neutral; (5) all values are subject to hardware tuning and will be versioned via `settingsVersion`/`registryVersion` rather than silently replaced on user-modified copies.

### 9.4 Template storage

Templates are bundled as read-only JSON in the same structure as §8 (reusing the importer's validators so templates and imports share one code path). Seeding is described in §6.4.

---

## 10. Lifecycle and Retention

### 10.1 Devices

| Event | Effect |
|---|---|
| First successful connection | Create ControllerDevice (isKnown = true); read identity data when queryable |
| Scan only | Nothing is persisted (privacy: neighbouring controllers are not recorded) |
| Reconnect | Update lastConnectedAt, firmware, battery, characteristic variant |
| Forget (user action) | Delete the device with cascades (sessions, calibrations); confirmation required; irreversible |
| Firmware change detected | Mark calibrations `isValid` for re-evaluation; record ProtocolVersion |

### 10.2 Sessions

Created at connection start; closed on disconnect. Aggregates updated in memory and persisted at close (and periodically, §6.3). At next launch any open session is closed with `endReason = interrupted`.

### 10.3 Profiles and presets

| Operation | Rules |
|---|---|
| Create (FR-PF-001) | From a template or blank copy of Default; name required and unique |
| Edit (FR-PF-002) | Validated; autosave debounced; built-in read only except `custom` |
| Delete (FR-PF-003) | User profiles only; if the profile is the active or default profile, selection falls back per §10.4; confirmation in UI |
| Duplicate (FR-PF-004) | New id, name "<name> copy" (unique), kind user, content copied including mapping; haptic preset shared by reference unless the user chooses to copy it |
| Import/Export | §8 |
| Reset | `custom` and built-in templates can be restored to template values |
| Haptic preset deletion | Refused while referenced (SL-DB-005) unless the user selects a replacement |

### 10.4 Active profile selection (FR-PF-007)

Resolution order at session start: (1) the device's `preferredProfileRef`, if valid; (2) `defaultProfileID` in preferences, if valid; (3) built-in Default. A user selection in the UI sets the active profile for the current session and, if "remember for this controller" is on, updates `preferredProfileRef`. Changing the active profile is applied as an atomic configuration snapshot to the engines (INP-001 §17.3, MOT-001 §14, HAP-001 §15).

### 10.5 Retention

| Data | Rule (Provisional) | Mechanism |
|---|---|---|
| Sessions | Keep at most 500 per device and at most 180 days; older removed first | Pruned at launch and after session close |
| DiagnosticRecord files | `diagnosticsRetentionDays` (default 7) and a total size cap (default 50 MiB); oldest files deleted first | Rolling files |
| Store backups (pre-migration) | Last two | §7.2 |
| Calibrations | Until reset or device forgotten | |
| Profiles, presets | Until deleted by user | |
| Protocol observations | Unbounded count but tiny; merge by combination key | |

Retention operations never touch profiles or calibrations.

---

## 11. Privacy and Sensitive Data

| Topic | Rule |
|---|---|
| No credentials | SwitchLink never persists link keys, pairing material (the proprietary pairing exchange of PRO-001 §4: key exchange values, derived key, challenge/response), tokens, passwords or API keys. If pairing is ever implemented, those values stay in memory for the duration of the exchange only. |
| Identifiers | Controller serial number and peripheral identifier are local-only, excluded from profile exports and from diagnostic exports by default (redactIdentifiers = true). |
| Logs | The redactor removes serial numbers, peripheral identifiers, host Bluetooth addresses and file paths from messages and context before persistence; stick positions and button streams are not logged beyond aggregates. |
| Network | None. No analytics, no crash upload. |
| Data portability | Profiles via export; the Diagnostics screen can export a sanitized bundle on demand. |
| Deletion | "Forget device" and "Reset all data" remove corresponding records; "Reset all data" deletes the store, diagnostics and preferences and reseeds. |

Detailed policy: [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md).

---

## 12. Error Handling

Authoritative catalogue in [API-001](API-001-Internal-Interfaces.md) §Error Model. Proposed allocation for DB:

| Code | Meaning | Severity | Behavior |
|---|---|---|---|
| SL-DB-001 | Store cannot be opened | Error | Attempt recovery (§7.2), else fresh store with notification |
| SL-DB-002 | Store integrity failure (corruption detected) | Error | Quarantine, restore latest backup or fresh store |
| SL-DB-003 | Migration failed | Error | Restore pre-migration backup; read-only mode; notify |
| SL-DB-004 | Store schema newer than this app | Error | Refuse modification; offer open-new-store or quit |
| SL-DB-005 | Entity validation failed (save rejected) | Warning | Reject save, report field paths |
| SL-DB-006 | Import: invalid JSON, size, or schema | Warning | Reject whole import, report paths |
| SL-DB-007 | Import: unsupported formatVersion | Warning | Reject |
| SL-DB-008 | Export failed (I/O or permission) | Warning | Report; nothing partially written (write to temp then move) |
| SL-DB-009 | Modification of built-in profile denied | Info | Offer duplicate |
| SL-DB-010 | Profile or preset name conflict | Info | Suggest unique name |
| SL-DB-011 | Disk full or write failure | Error | Keep in-memory state, retry, notify |
| SL-DB-012 | Retention pruning failed | Info | Retry next launch |
| SL-DB-013 | Stored calibration invalid (load-time correction or invalidation) | Warning | Mark invalid, fall back (INP-001 / MOT-001) |
| SL-DB-014 | Preference value invalid, reset to default | Info | Reset key |
| SL-DB-015 | Diagnostic log write failure | Warning | Drop to os.Logger only |

---

## 13. Test Cases

Primary rule: FR-PF-nnn maps to TC-PF-nnn; suffix letters add cases. TST-001 owns the catalogue.

| ID | Requirement | Level | Description | Pass criterion |
|---|---|---|---|---|
| TC-PF-001 | FR-PF-001 | UT | Create profile from each template and blank; unique name enforcement. | Stored, equals template; duplicate name rejected |
| TC-PF-001a | FR-PF-001 | UT | Name validation (empty, 41 chars, whitespace, Unicode normalization, case-insensitive duplicate). | As §5 |
| TC-PF-002 | FR-PF-002 | UT | Edit each field group within and outside ranges. | Valid saved, invalid rejected with field path (SL-DB-005) |
| TC-PF-002a | FR-PF-002 | IT | Edit active profile while connected. | Engine receives new snapshot at next frame; no dropped frames |
| TC-PF-002b | FR-PF-002 | UT | Built-in profile edit attempt. | SL-DB-009; `custom` editable |
| TC-PF-003 | FR-PF-003 | UT | Delete user profile; delete active/default profile. | Deleted; selection falls back to Default; references nullified; history keeps name snapshot |
| TC-PF-003a | FR-PF-003 | UT | Delete built-in or `custom`. | Refused |
| TC-PF-004 | FR-PF-004 | UT | Duplicate profile with mapping and preset. | New ids, unique name, equal content |
| TC-PF-005 | FR-PF-005 | UT | Import valid file for each default template round trip. | Profile equal to exported (excluding id, timestamps) |
| TC-PF-005a | FR-PF-005 | UT | Import malformed inputs: bad JSON, oversize, duplicate keys, wrong format id, newer formatVersion, out-of-range values, one-to-many mapping, unknown keys. | Rejections with SL-DB-006/007 or accepted with warnings for unknown keys; no state change on failure |
| TC-PF-005b | FR-PF-005 | UT | Name conflicts on import. | Suffix applied; nothing overwritten |
| TC-PF-006 | FR-PF-006 | UT | Export deterministic output; excluded fields absent (no serial, no identifiers, no calibration). | Byte-identical on repeat; schema fields only |
| TC-PF-006a | FR-PF-006 | UT | Export I/O failure. | SL-DB-008, no partial file |
| TC-PF-007 | FR-PF-007 | UT | Active profile resolution order (§10.4) across all combinations of valid/missing references. | Expected profile |
| TC-PF-007a | FR-PF-007 | IT | Switching profile while connected and across reconnect. | Applied atomically; persisted if remembered |
| TC-PF-008 | FR-PF-008 | IT | Settings of each profile persist across app restart. | Equal after relaunch |
| TC-PF-008a | FR-PF-008 | UT | Default profile values equal the tables of §9. | Exact match (guards accidental drift) |
| TC-PF-008b | FR-PF-008 | UT | Migration from each historical schema fixture. | Data preserved; backup created; failure path restores backup |
| TC-PF-008c | FR-PF-008 | UT | Store newer than app, corrupted store, disk full. | SL-DB-004 / 002 / 011 behaviors |
| TC-PF-008d | FR-PF-008 | UT | Retention pruning (sessions, diagnostics, backups). | Bounds respected; profiles untouched |
| TC-DV-006a | FR-DV-006 | IT | Open session left by crash is closed as `interrupted` at launch. | As §10.2 (case referenced; catalogued in TST-001) |
| TC-DV-007a | FR-DV-007 | UT | Scan-only devices are not persisted; forget device cascades. | As §10.1 |
| TC-IN-004d | FR-IN-004 | IT | Calibration persists, is applied after restart, invalidated on firmware change. | As §4.4 (case referenced; catalogued in TST-001) |
| TC-NFR-009a | NFR-009 | UT | Search store, exports and logs for serial numbers, peripheral identifiers and key material. | None in exports or redacted logs; no key material anywhere |

TC-DV-006a, TC-DV-007a, TC-IN-004d and TC-NFR-009a are suffix cases of primary tests owned by other requirements; they are listed here because their subject is persistence, and TST-001 remains the owner of the catalogue.

---

## 14. Acceptance Criteria (subsystem level)

| ID | Criterion | Related AC |
|---|---|---|
| ACC-DB-01 | All six default profiles are present on first launch and match §9. | AC-12 |
| ACC-DB-02 | User profiles and calibrations persist across restarts, reboot and app update (migration tested). | AC-05, AC-12 |
| ACC-DB-03 | Import/export round trip works for all profiles; malformed files never change state. | AC-12 |
| ACC-DB-04 | Session history and diagnostics are available in the Diagnostics screen and exportable without identifiers by default. | AC-16 |
| ACC-DB-05 | No credential or pairing material exists in the store, files or logs (verified by TC-NFR-009a). | NFR-009 (local privacy) |
| ACC-DB-06 | Store recovery (corruption, newer schema, migration failure) leaves the app usable with built-in profiles and explains what happened. | AC-15 |

---

## 15. Open Items

| ID | Item | Resolution |
|---|---|---|
| OI-DB-01 | Verify SwiftData versioned schema and migration plan APIs and constraints | Implementation spike against Apple docs |
| OI-DB-02 | Whether CoreBluetooth provides stable per-device identity across app launches and Bluetooth resets | BLE-001, PoC-BT-01 |
| OI-DB-03 | Calibration record shape after OI-IN-03 | PoC-BT-01 (custom migration may be needed) |
| OI-DB-04 | Motion axis mapping code table (24 rotations) | MOT-001 after PoC-MO-01 |
| OI-DB-05 | File access entitlements for import/export under sandbox | SEC-001 |
| OI-DB-06 | Retention defaults (counts, days, MiB) | Review after soak tests (PERF-001) |
| OI-DB-07 | Default profile values | After hardware tuning |

---

## Sources

| # | Source | Used for |
|---|---|---|
| S1 | `research/apple-apis-notes.md` section 7: SwiftData macOS 14.0+ (https://developer.apple.com/documentation/swiftdata); Swift 6 strict concurrency (https://developer.apple.com/documentation/swift/adoptingswift6) | Storage choice, concurrency stance |
| S2 | `research/nintendo-protocol-notes.md` sections 1, 6, 7, 9 (identity, serial at 0x13002, firmware command 0x10, battery bits, calibration blocks, firmware variants; contradictions C1, C2, C6) | Entity fields and evidence classes |
| S3 | ndeadly/switch2_controller_research (https://github.com/ndeadly/switch2_controller_research, commit a3306b47...; no license: cited, not copied) | Same facts |
| S4 | SDL SDL_hidapi_switch2.c and Switch2Bridge (plausibility ranges, calibration parse) | Calibration validation |
| S5 | INP-001, MOT-001, HAP-001 (this package) | Parameter ranges and validators |
| S6 | ADR-001 (ADR-005 SwiftData, ADR-009 profile management), SDD-001 (L9) | Architecture |

## Revision History

| Version | Date | Author role | Change |
|---|---|---|---|
| 1.0-draft | 2026-12-19 | Data / Persistence Engineer | Initial draft |
