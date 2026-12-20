# ROADMAP-001 — Development Roadmap

| Field | Value |
|---|---|
| Document ID | ROADMAP-001 |
| Title | SwitchLink Development Roadmap |
| Version | 1.0-draft |
| Status | Draft |
| Owner role | Technical Program Lead |
| Related docs | [SDD-001](../01-Architecture/SDD-001-System-Architecture.md), [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [ADR-001](../01-Architecture/ADR-001-Architecture-Decisions.md), [TRACE-001](../02-Requirements/TRACE-001-Requirements-Traceability.md), [TST-001](../06-Engineering/TST-001-Testing-Strategy.md), [QA-001](../06-Engineering/QA-001-Quality-Assurance.md), [PERF-001](../06-Engineering/PERF-001-Performance-Specification.md), [REL-001](REL-001-Release-and-Distribution.md), [RISK-001](RISK-001-Risk-Register.md) |
| Validation status | Planning document. **No durations or dates are given by design**; ordering is by dependency only. Phase content depends on PoC outcomes not yet known. |

## 1. Principles

| ID | Principle |
|---|---|
| RP-01 | Order by dependency and evidence, not by calendar. No fictitious durations, effort estimates or dates. |
| RP-02 | Reduce unknowns first: the proof-of-concept gates (section 3) precede the phases that depend on them. |
| RP-03 | A phase is complete only when its Definition of Done (section 5) and acceptance criteria are evidenced; items blocked by hardware or API limits are documented, never marked complete. |
| RP-04 | Architecture decisions marked PROVISIONAL (ADR-006, ADR-007, ADR-010) are resolved by PoC results; roadmap tasks that depend on them are labelled. |
| RP-05 | UI never touches hardware directly; each phase delivers a layer behind its protocol boundary (SDD-001). |
| RP-06 | Requirements are referenced by ID only (SRS-001); tests by TST-001 IDs. |

## 2. Phase Overview and Dependency Graph

| Phase | Name | Main outcome |
|---|---|---|
| P0 | Documentation and architecture | Approved document set; entitlement request submitted |
| P1 | Bluetooth research and connection feasibility PoC | PoC-BT-01 result; first C1 evidence |
| P2 | Bluetooth Foundation | Production connectivity layer (L3) |
| P3 | Protocol Engine | Production protocol layer (L4) |
| P4 | Input Engine | Buttons, sticks, calibration, profiles-ready input pipeline (L5) |
| P5 | Motion Engine | Motion pipeline (L6) |
| P6 | Haptics Engine | HD rumble and effects (L7) |
| P7 | Virtual HID | Virtual gamepad publishing (L8) |
| P8 | Dashboard and Profiles | UI (L1), persistence (L9), profiles |
| P9 | QA | Full verification, compatibility matrix, performance measurement |
| P10 | Release 1.0 | Signed, notarised release |

```mermaid
flowchart TD
    P0[P0 Documentation & architecture] --> P1[P1 BLE feasibility PoC]
    P0 --> E[Entitlement request submitted]
    P1 --> P2[P2 Bluetooth Foundation]
    P2 --> P3[P3 Protocol Engine]
    P3 --> P4[P4 Input Engine]
    P3 --> P5[P5 Motion Engine]
    P3 --> P6[P6 Haptics Engine]
    P4 --> P7[P7 Virtual HID]
    E --> P7
    P5 --> P8[P8 Dashboard & Profiles]
    P6 --> P8
    P7 --> P8
    P4 --> P8
    P8 --> P9[P9 QA]
    P9 --> P10[P10 Release 1.0]

    P1 -.gate.-> G1((PoC-BT-01))
    P5 -.gate.-> G5((PoC-MO-01))
    P6 -.gate.-> G6((PoC-HA-01))
    P7 -.gate.-> G7((PoC-VH-01 / 02 / 03))
```

PoCs may be started earlier than their phase if hardware and entitlement allow (for example PoC-VH-01 needs only the entitlement and no controller, and can run in parallel with P1 once the entitlement exists). The graph shows the **latest** acceptable point of each gate, not a schedule.

## 3. Proof-of-Concept Gates

| PoC | Question answered | Needs | Blocks | Outcome consumed by | Fallback if negative |
|---|---|---|---|---|---|
| PoC-BT-01 | Can CoreBluetooth connect to the Switch 2 Pro, discover the GATT table, subscribe, run the init sequence and receive input reports without SMP pairing? What report rate occurs? Which of f8/f9? Company ID 0x0553 vs 0x057E? | Controller, macOS 15+ | P2 onwards | PRO-001, BLE-001 (evidence C1), PERF-001 | If connection is impossible via CoreBluetooth (for example forced SMP, RISK-014) escalate: ADR-003 review, no lower-level alternative is documented |
| PoC-VH-01 | Does a CoreHID `HIDVirtualDevice` gamepad become visible to IOKit HID clients, SDL and Steam? Does it trigger the Accessibility prompt? Is the entitlement obtainable? | Restricted entitlement (unconfirmed), macOS 15+ | P7 | ADR-006, ADR-007, ADR-010, HID-001 | Go to PoC-VH-03 |
| PoC-VH-02 | Is the virtual device visible to the GameController framework? (expected no, per Apple engineer statement) | PoC-VH-01 done | P7 (scope of compatibility claims) | HID-001, QA-001 matrix | Document that GameController-only apps are unsupported |
| PoC-VH-03 | Does the DriverKit `IOUserHIDDevice` path work as an alternative? | DriverKit entitlements (unconfirmed), system extension approval | P7 if PoC-VH-01 fails | ADR-006 | If both fail: no virtual device, limited releases only (REL-001 diagram) |
| PoC-HA-01 | What is the BLE HD rumble format (16-byte block per side per the research, format NOT FOUND)? | Controller | P6 | HAP-001 | Fall back to sample-ID haptics (command 0x0A sub 0x02) documented as limitation |
| PoC-MO-01 | How is the IMU block packed over BLE report 0x09 and what are the scales? | Controller | P5 | MOT-001 | Motion marked unverified; AC-06 reported as Blocked |

## 4. Phases

Each phase lists objective, scope, tasks, dependencies, risks (RISK-001 IDs), deliverables, acceptance criteria and DoD pointer (section 5). Requirement IDs are those defined in SRS-001.

### P0 — Documentation and architecture

| Item | Content |
|---|---|
| Objective | Produce and approve the full engineering documentation so implementation needs no ad hoc architecture decisions |
| Scope | The 22 documents listed in README.md; consistency review; research notes consolidated |
| Tasks | Write and cross-check all documents; resolve contradictions or carry them as explicit open items; register risks; submit the entitlement capability request (REL-001 RDEC-01); define bench and tooling needs |
| Dependencies | None |
| Risks | RISK-001, RISK-012, RISK-013, RISK-018, RISK-023 |
| Deliverables | Documentation set; TRACE-001 with no gaps; RISK-001 baseline |
| Acceptance criteria | Cross-references resolve; IDs consistent; every FR/NFR/AC appears in TRACE-001 and has a TST-001 case; provisional decisions identified |
| DoD | Section 5 common items plus review sign-off |

### P1 — Bluetooth research and connection feasibility PoC

| Item | Content |
|---|---|
| Objective | Turn the core protocol assumptions from C3/C4 into C1 evidence on real hardware |
| Scope | Throwaway-quality PoC (not production code) for PoC-BT-01; optionally PoC-VH-01 in parallel (no controller needed) |
| Tasks | Obtain controller; scan; capture advertisement; connect; discover services and characteristics; subscribe; run init; capture input reports and cadence; test minimal vs full init; observe pairing behaviour and any system prompts; record firmware version; log everything as evidence |
| Dependencies | P0 (hardware procured per RISK-013) |
| Risks | RISK-001, RISK-003, RISK-006, RISK-013, RISK-014, RISK-017 |
| Deliverables | PoC-BT-01 report; first captured fixtures; updates to PRO-001/BLE-001 evidence class; resolution notes for contradictions C1, C2, C7 where observable |
| Acceptance criteria | Documented answer to every PoC-BT-01 question; if a question is not answered it is listed as open |
| DoD | PoC report reviewed; no unverified fact promoted without evidence; flash-write/firmware commands not exercised (RISK-017) |
| Progress | **Partly done.** Answered on one unit: connect via CoreBluetooth without SMP or prompt; full GATT table; input on `f9` without init; 112-byte reports at about 33 Hz; company ID 0x0553; buttons and sticks layout; feature-select ACK ([PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md) §18). **Open:** `f8` comparison, IMU location, firmware version, pairing/reconnect/sleep/soak behaviour, minimal vs full init. Scripted next session: `research/poc-bt-01-next-session.md` |

### P2 — Bluetooth Foundation

| Item | Content |
|---|---|
| Progress | Implemented in `Sources/SwitchLinkBluetooth` (actor over a transport seam, mock transport, 45 tests passing); not yet validated beyond the PoC runs on one controller |
| Objective | Production connectivity layer L3 |
| Scope | FR-BT-001..012; DBL-BLE double; Bluetooth diagnostics |
| Tasks | Scanner; identity validation; connection manager with timeout; GATT discovery by UUID; notification manager; disconnect handling; reconnection manager; RSSI; multi-device list; connection event log; error codes SL-BT-* |
| Dependencies | P1 (PoC-BT-01) |
| Risks | RISK-003, RISK-006, RISK-011, RISK-014, RISK-021 |
| Deliverables | L3 implementation per BLE-001; TC-BT-* implemented and run |
| Acceptance criteria | TC-BT-001..012 pass (hardware cases on bench); TP-02 exit |
| DoD | Common DoD |

### P3 — Protocol Engine

| Item | Content |
|---|---|
| Progress | **Started.** `Sources/SwitchLinkProtocol`: command codec (only safe commands are expressible, RISK-017), response matching with one command in flight, input report parser for `f9`/`f8` (all 18 button masks and stick packing checked against captures), counter tracking, init and recovery state machine, empty firmware registry; 34 tests with a fake link. **Not done (facts missing):** calibration reads (C6), motion decoding (PoC-MO-01), rumble, pairing, FR-PR-008 profile selection beyond the registry stub. Hardware check of the engine: `switchlink-poc engine <uuid>` |
| Objective | Production protocol layer L4 |
| Scope | FR-PR-001..010, firmware registry, DV queries (FR-DV-003/004 foundation) |
| Tasks | Command encoder/dispatcher; response parser; input report parser; state machine; timeouts; validation and invalid-packet handling; firmware compatibility registry; error recovery; replace C3 fixtures with captured ones; resolve remaining contradictions (C4/C5, C6, C7, C8) or document |
| Dependencies | P2 |
| Risks | RISK-001, RISK-002, RISK-017, RISK-018, RISK-022 |
| Deliverables | L4 per PRO-001; fixtures; updated PRO-001 evidence classes |
| Acceptance criteria | TC-PR-001..010 pass; TP-02 exit for protocol; no pairing key material logged |
| DoD | Common DoD |

### P4 — Input Engine

| Item | Content |
|---|---|
| UI progress | SwiftUI app (`SwitchLinkApp`): Dashboard, Device Manager, Input Tester (with calibration wizard, stick controls and button remapping), Profiles (named, persisted interim in `UserDefaults`), Diagnostics (subsystem health, filterable log, statistics, bounded raw-report trace capture, redacted text export), Settings, first-run guide, menu bar item. Motion Lab and Haptics Studio are honest placeholders until IMU and rumble data exist. Not visually reviewed with a controller yet |
| Progress | **Implemented** in `Sources/SwitchLinkInput` (pure `InputEngine` value type): logical buttons, hat and SOCD, calibration with plausibility checks and a two-phase wizard, normalisation, invert/swap, radial and axial dead zones, curves, sensitivity, hysteresis and EMA filters, remap, passive drift monitor, events; 34 tests. Wired into the Input Tester with live controls. **Factory stick calibration** is now read from the controller (two read-only flash reads, HW-23/HW-24, decoded and tested against real captured blocks) and used when the user has not run the wizard; reset returns to it. **Not done:** user calibration stored in the controller (empty on the test unit; right-stick address disputed, C6), profiles and persistence (calibration is stored interim in `UserDefaults`), the active drift test, stale-input neutral timer (SL-IN-014), analog trigger synthesis. Open: raw Y direction (OI-IN-01) |
| Objective | Normalised, calibrated input pipeline L5 |
| Scope | FR-IN-001..012 (profile settings consumed through a configuration interface) |
| Tasks | Button model; stick decoding; calibration load and fallback; normalisation; deadzone, sensitivity, curves, inversion, remap; drift detection; event generation |
| Dependencies | P3 |
| Risks | RISK-018, RISK-020 |
| Deliverables | L5 per INP-001; Input Tester model |
| Acceptance criteria | TC-IN-001..012 pass; TC-AC-03/04/05 evidence on bench |
| DoD | Common DoD |

### P5 — Motion Engine

| Item | Content |
|---|---|
| Objective | Motion pipeline L6 |
| Scope | FR-MO-001..010 |
| Tasks | PoC-MO-01 (packing, scales); calibration; bias; filtering; orientation; fusion; exposure; enable/disable via feature mask |
| Dependencies | P3 (PoC-MO-01 hardware) |
| Risks | RISK-015, RISK-018, RISK-020 |
| Deliverables | L6 per MOT-001; PoC-MO-01 report |
| Acceptance criteria | TC-MO-001..010 pass or Blocked with documentation; TC-AC-06 |
| DoD | Common DoD; if PoC-MO-01 negative: AC-06 reported Blocked |

### P6 — Haptics Engine

| Item | Content |
|---|---|
| Objective | HD rumble layer L7 |
| Scope | FR-HA-001..010 |
| Tasks | PoC-HA-01; encoding; intensity; frequency; effect library (Click, Soft Impact, Heavy Impact, Explosion, Pulse, Continuous, Custom); patterns; priority and queue; interruption; manual tests; amplitude safety cap |
| Dependencies | P3 |
| Risks | RISK-016, RISK-017 |
| Deliverables | L7 per HAP-001; PoC-HA-01 report |
| Acceptance criteria | TC-HA-001..010 pass or Blocked; TC-AC-07 |
| DoD | Common DoD; if PoC-HA-01 negative: sample-ID fallback documented |

### P7 — Virtual HID

| Item | Content |
|---|---|
| Objective | Publish the controller as a virtual gamepad |
| Scope | FR-VH-001..012, Virtual Device Descriptor, Input Report Publisher, Driver Management |
| Tasks | PoC-VH-01/02 (and 03 if needed); resolve ADR-006/007; descriptor design; publisher; state synchronisation; disconnect and removal behaviour; duplicate-event avoidance; sleep/wake recovery; Steam and emulator verification; permission flow |
| Dependencies | P4 (input), entitlement approval (external, unconfirmed), P1 for hardware |
| Risks | RISK-004, RISK-005, RISK-007, RISK-008, RISK-009, RISK-011, RISK-021 |
| Deliverables | L8 per HID-001; ADR-006/007/010 status updated; first compatibility results |
| Acceptance criteria | TC-VH-001..012 pass or documented limitation; TC-AC-09..11, TC-AC-14 |
| Progress | **Partly implemented, blocked on the entitlement.** `SwitchLinkHID`: descriptor, report packing, lifecycle manager (neutral first, coalescing, grace, sleep/wake, re-creation), backend seam, CoreHID backend, 26 tests with a fake backend; the app has the toggle and honest states. PoC-VH-01 V0 fails on the development Mac without the entitlement (HID-001 VH-R1). Not done: V1 to V12 (consumer tests), output reports/rumble pass-through, DriverKit alternative, identity decision (P1 neutral placeholder VID/PID 0). Next external step: Apple Capability Request or a SIP/AMFI test bench (decision pending) |
| DoD | Common DoD; if no virtual-device path is available the phase closes as "documented limitation" and the release stays pre-Stable |

### P8 — Dashboard and Profiles

| Item | Content |
|---|---|
| Objective | User interface and persistence |
| Scope | UI-001 screens (Dashboard, Device Manager, Input Tester, Motion Lab, Haptics Studio, Profiles, Settings, Diagnostics); persistence (L9); FR-PF-001..008; FR-DV-001..007 presentation |
| Tasks | SwiftUI screens bound to state through interfaces; SwiftData models; repositories; default profiles (Default, Precision, Racing, Fighting, Motion Gaming, Custom); import/export; migrations; diagnostics export; accessibility basics |
| Dependencies | P4, P5, P6, P7 (UI may begin earlier on doubles) |
| Risks | RISK-010, RISK-020 |
| Deliverables | L1, L9 per UI-001 and DATA-001 |
| Acceptance criteria | TC-PF-001..008, TC-DV-006/007, TC-NFR-003, TC-AC-12, TC-AC-16 |
| DoD | Common DoD |

### P9 — QA

| Item | Content |
|---|---|
| Objective | Verify the whole product against QA-001 release criteria |
| Scope | TST-001 complete catalogue; compatibility matrix; performance measurement; stress; security review |
| Tasks | Run TP-01..TP-12; fill matrix; measure PERF-001 metrics; 8-hour soak; fix defects; regression R3 |
| Dependencies | P8 |
| Risks | RISK-006, RISK-007, RISK-010, RISK-011, RISK-019 |
| Deliverables | QA report, performance report, filled matrix, limitations list |
| Acceptance criteria | QA-001 section 9 criteria evaluated |
| DoD | Common DoD |

### P10 — Release 1.0

| Item | Content |
|---|---|
| Objective | Release SwitchLink 1.0 |
| Scope | REL-001 process |
| Tasks | Final signing and notarisation; clean-machine install tests; release notes with limitations; evidence pack; publication |
| Dependencies | P9; entitlement in place |
| Risks | RISK-005, RISK-008, RISK-009, RISK-019 |
| Deliverables | Signed notarised build, evidence pack |
| Acceptance criteria | All AC-01..AC-18 evidenced or documented as unverifiable; TC-AC-17, TC-AC-18 |
| DoD | Common DoD plus release sign-off |

## 5. Definition of Done (common)

A phase is Done when all hold:

1. All tasks completed or explicitly de-scoped by a recorded decision.
2. Acceptance criteria evidenced with TST-001 results; Blocked cases listed with reason.
3. No open S1/S2 defects for the phase scope (QA-001 7.2).
4. Documents updated: specification changes, evidence classes, ADR status, TRACE-001 status column.
5. New or changed risks recorded in RISK-001.
6. Test doubles and fixtures updated; CI green for UT/PT.
7. No private APIs, no new external production dependency without ADR (NFR-016).
8. Peer review by a role other than the author; QA gate (QA-001 section 10) passed.

## 6. Requirement Coverage by Phase (summary; TRACE-001 is authoritative)

| Phase | Requirements |
|---|---|
| P2 | FR-BT-001..012 |
| P3 | FR-PR-001..010, FR-DV-003/004 (query) |
| P4 | FR-IN-001..012, partial FR-PF-008 |
| P5 | FR-MO-001..010 |
| P6 | FR-HA-001..010 |
| P7 | FR-VH-001..012 |
| P8 | FR-PF-001..008, FR-DV-001, 002, 005, 006, 007, NFR-003 |
| P9 | NFR-004..008, 011, 013, 014, AC verification |
| P10 | NFR-015, AC-17, AC-18 |
| Cross-cutting | NFR-001, 002, 009, 010, 012, 016 |

## Sources

| # | Source | Used for |
|---|---|---|
| 1 | Project conventions (research/00-conventions.md) | Phases, PoC IDs, requirement list |
| 2 | research/nintendo-protocol-notes.md; research/apple-apis-notes.md | Unknowns driving the PoC gates |
| 3 | https://developer.apple.com/forums/thread/812774, /820708, /822647, /840311 | Virtual device constraints (Apple-authored forum) |

## Revision History

| Version | Date | Author role | Change |
|---|---|---|---|
| 1.0-draft | 2026-12-19 | Technical Program Lead | Initial roadmap; no durations |
