# RISK-001 — Risk Register

| Field | Value |
|---|---|
| Document ID | RISK-001 |
| Title | SwitchLink Risk Register |
| Version | 1.0-draft |
| Status | Draft |
| Owner role | Technical Program Lead (register); technical owners as listed per risk |
| Related docs | [ROADMAP-001](ROADMAP-001-Development-Roadmap.md), [ADR-001](../01-Architecture/ADR-001-Architecture-Decisions.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md), [PERF-001](../06-Engineering/PERF-001-Performance-Specification.md), [QA-001](../06-Engineering/QA-001-Quality-Assurance.md), [REL-001](REL-001-Release-and-Distribution.md), [TST-001](../06-Engineering/TST-001-Testing-Strategy.md) |
| Validation status | Probabilities and impacts are **initial engineering judgements**, not measured. They are re-scored at each phase gate and after each PoC. |

## 1. Scoring Method

| Scale | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| Probability (P) | Rare | Unlikely | Possible | Likely | Almost certain / already true |
| Impact (I) | Negligible | Minor (workaround) | Moderate (feature degraded) | Major (requirement or acceptance criterion unmet) | Critical (product cannot ship as defined, or user/hardware harm) |

Severity = P x I. Bands: Low 1-5, Medium 6-11, High 12-19, Critical 20-25.

Status values: Open, Mitigating, Monitoring, Realised (occurred), Closed. Owners are roles, not named people.

## 2. Register

| ID | Risk | P | I | Sev | Mitigation | Contingency | Technical owner (role) | Status |
|---|---|---|---|---|---|---|---|---|
| RISK-001 | Incomplete proprietary protocol: all facts are community-derived (C2/C3/C4); nothing is C1; important parts NOT FOUND (HD rumble format, motion packing, battery mapping, meaning of several init writes) | 5 | 4 | 20 Critical | Treat protocol as hypotheses; evidence class on every datum; PoC-BT-01, PoC-HA-01, PoC-MO-01 early; capture fixtures on hardware; do not hard-code undocumented behaviour | Reduce scope: features that stay unverified are shipped disabled or marked limited; AC items documented as Blocked | Protocol Engineer | Open |
| RISK-002 | Firmware changes alter protocol or GATT table (f8 vs f9, +8 handle shift, units without f9, new firmware versions) | 4 | 3 | 12 High | Discover by UUID, never hard-code handles; Firmware Compatibility Registry; regression tier R4 on each new firmware; defensive parsing | Registry marks unknown firmware "unverified" with safe minimal mode; ship registry updates | Protocol Engineer | Open |
| RISK-003 | CoreBluetooth limits: no documented control of connection interval or HCI; no ATT handle exposure; no explicit bonding API; `connect` never times out | 4 | 3 | 12 High | Use UUID-only design; own connect timeout; measure actual cadence in PoC-BT-01; document limits in BLE-001 | Accept reduced report rate; escalate to ADR-003 review if cadence unusable | Bluetooth Engineer | Open |
| RISK-004 | CoreHID limits: GameController framework reportedly ignores virtual HID devices (Apple engineer); consumers limited to IOKit HID / SDL / HIDDeviceClient users | 4 | 4 | 16 High | PoC-VH-01 and PoC-VH-02 early; compatibility claims only as matrix shows; document unsupported GC-only apps | Alternative path via DriverKit (PoC-VH-03) if it helps; otherwise documented limitation (AC-10/11 may be affected) | Virtual Device Engineer | Open |
| RISK-005 | DriverKit restrictions and entitlement approval: CoreHID needs restricted `com.apple.developer.hid.virtual.device` with no development variant and an undocumented approval process; DriverKit needs several approved entitlements; DTS discourages DriverKit for virtual devices | 4 | 5 | 20 Critical | Submit capability request at P0; do not plan dates on approval; build all non-virtual features independently of it; track in REL-001 | If refused/never granted: Alpha/Beta only, no Stable with virtual device; re-scope AC-09..AC-11 as unverifiable (documented, never marked complete) | Release Engineer | Open |
| RISK-006 | BLE latency and report rate: console uses a 5 ms interval below spec minimum; default host stacks may cap the rate; macOS behaviour unknown; NFR-004/NFR-005 targets may be environment limited | 3 | 4 | 12 High | Measure in PoC-BT-01; PERF-001 methodology separates internal (controllable) from radio/consumer (observed); budgets per stage | Publish measured numbers only; label NFR-005 environment limited when the floor is the radio | Performance Engineer | Open |
| RISK-007 | App compatibility: Steam, OpenEmu, Dolphin, RetroArch behaviour with a virtual HID gamepad is UNCONFIRMED; Steam Input mechanism not verified | 4 | 4 | 16 High | Compatibility matrix (QA-001); consumer probe; test early after PoC-VH-01; tune descriptor | Document supported consumers; descriptor variants; guidance to users | QA Lead | Open |
| RISK-008 | Permissions: Accessibility (TCC) prompt may appear on virtual device creation; entitlement and provisioning needed; Bluetooth permission; user may deny | 4 | 3 | 12 High | Just-in-time permission flows with clear text (SEC-001); Dashboard shows capability status; observe in PoC-VH-01 | Degraded mode (no virtual device) with explicit guidance | Security Engineer | Open |
| RISK-009 | Distribution: Mac App Store acceptance unconfirmed (Accessibility prompt, restricted entitlement, possible system extension); outside-MAS adds notarisation and update burden | 3 | 3 | 9 Medium | Independent Developer ID distribution (REL-001); re-evaluate MAS after PoC-VH-01 | Remain independent; manual update channel | Release Engineer | Open |
| RISK-010 | Stability: 8-hour soak (NFR-008) may expose leaks, actor deadlocks, queue growth, duplicate events | 3 | 4 | 12 High | Swift 6 strict concurrency, bounded queues, replay soak in CI (TC-ST-02), Instruments, hardware soak TC-ST-01 | Fix-forward; throttle diagnostics; release gate RC-08 blocks | QA Lead | Open |
| RISK-011 | Sleep/resume: Bluetooth link, notification subscriptions and virtual device may not survive sleep; `registerForConnectionEvents` is not available on macOS | 4 | 3 | 12 High | Explicit sleep/wake handling in Device Lifecycle; recreate device and reconnect; TC-VH-012, TC-ST-06 | Prompt user to reconnect; document known gaps | Bluetooth Engineer | Open |
| RISK-012 | Legal and licensing of community research: the ndeadly repository has no license file; cannot copy its tables or captures into shipped artefacts; other sources are MIT or zlib | 3 | 4 | 12 High | Cite, do not copy; independently re-derive from own captures (C1); keep attribution in Sources; legal review before release | Remove any derived content that cannot be cleared; replace by own captures | Product Owner / Legal advisor | Open |
| RISK-013 | Hardware access: no controller available at documentation time; bench plan unconfirmed | 3 | 5 | 15 High | Procure controller (preferably two) before P1; document Blocked cases | Work on doubles; hold P1+ phase acceptance; no AC may be completed without hardware | Technical Program Lead | Open |
| RISK-014 | Pairing/bonding and link encryption unknown: custom pairing (not SMP); standard SMP makes the controller drop the link; whether macOS ever triggers SMP is NOT FOUND; reconnection behaviour on macOS unknown | 3 | 4 | 12 High | PoC-BT-01 observes; do not rely on OS pairing; BLE-001 documents stance; avoid operations that trigger SMP | If macOS forces SMP and breaks the link, escalate; consider documenting unsupported | Bluetooth Engineer | Open |
| RISK-015 | Motion packing and scales unknown for BLE (0x28-byte block "unknown packed format"; timestamp unit unreliable) | 4 | 3 | 12 High | PoC-MO-01; algorithm tests independent of packing; reference implementations cited, not copied | Motion shipped as limited/experimental; AC-06 Blocked if unresolved | Motion Engineer | Open |
| RISK-016 | HD rumble BLE format unknown (16-byte block per side; format NOT FOUND); USB format may not apply; high amplitude may be unsafe/uncomfortable | 4 | 3 | 12 High | PoC-HA-01; amplitude safety cap; start with low amplitude | Use sample-ID haptics only; AC-07 Blocked if unresolved | Haptics Engineer | Open |
| RISK-017 | Controller safety: flash write, firmware-update and unknown commands may corrupt or brick a controller (per research); fuzzing-style probing during PoCs is risky | 2 | 5 | 10 Medium | Allow-list of commands (PRO-001); never send flash writes or firmware commands; read-only flash access; QA S1 rule; review every new command | Stop PoC activity; do not ship the offending command | Protocol Engineer | Open |
| RISK-018 | Research contradictions and doc inconsistencies (C1 company ID, C2 f8/f9, C3 handles, C4/C5 face-button bit order, C6 user stick calibration location, C7 header transport byte, C8 pairing byte order, C9 firmware-info sample, C10 Switch Brew claim) lead to wrong behaviour | 4 | 3 | 12 High | Keep contradictions explicit in PRO-001; test each on hardware; support both variants where cheap; tag C1 on resolution | Support multiple variants; mark unresolved items unverified | Protocol Engineer | Open |
| RISK-019 | macOS changes: new macOS releases may change virtual device, TCC, GameController or Bluetooth behaviour (DTS notes the Accessibility behaviour may change) | 3 | 3 | 9 Medium | Matrix per release; early beta regression (R4); minimal use of fragile APIs; no private APIs | Release patch; document untested versions | QA Lead | Open |
| RISK-020 | Swift 6 concurrency and actor-hop overhead may violate the internal 10 ms P95 target or cause data-race complexity | 2 | 3 | 6 Medium | Hot-path design in SDD-001; PERF-001 stage budgets; measurement from first pipeline; avoid main actor on hot path | Restructure hot path; coalesce reports | Software Architect | Open |
| RISK-021 | Duplicate or conflicting devices: the OS may expose both the physical controller (if bonded) and the virtual device; GameController synthetic HID layer may double events | 3 | 3 | 9 Medium | FR-VH-011 design; counters; consumer probe tests (TC-VH-011); do not bond unnecessarily | Provide option to hide or document behaviour | Virtual Device Engineer | Open |
| RISK-022 | Privacy and secrets: pairing keys and device identifiers could leak through logs, diagnostics or profile export | 2 | 4 | 8 Medium | Never log key material; redaction rules (SEC-001); diagnostic export review; TC-BT-012 and TC-NFR-010 secret scans | Purge logs; patch; notify per policy | Security Engineer | Open |
| RISK-023 | Documentation drift or inconsistency across the 22 documents written concurrently; IDs diverge | 3 | 3 | 9 Medium | Conventions file; TRACE-001 generated last; consistency checklist at end of P0 | Reconcile at P0 gate | Technical Program Lead | Open |
| RISK-024 | Battery mapping unknown: only a 0-9 level nibble and millivolts are documented; no percent mapping (NOT FOUND) | 4 | 2 | 8 Medium | Present level/segments only; percent only after C1 calibration against measurements | AC-08 reported "level only" | Protocol Engineer | Open |

## 3. Heat Map

Rows: impact (5 top). Columns: probability. Cells list risk numbers (RISK-0xx abbreviated to xx).

| Impact \ Probability | P1 Rare | P2 Unlikely | P3 Possible | P4 Likely | P5 Almost certain |
|---|---|---|---|---|---|
| I5 Critical | | 17 | 13 | 05 | |
| I4 Major | | 22 | 06, 10, 12, 14 | 04, 07 | 01 |
| I3 Moderate | | 20 | 09, 19, 21, 23 | 02, 03, 08, 11, 15, 16, 18 | |
| I2 Minor | | | | 24 | |
| I1 Negligible | | | | | |

The heat map is regenerated from section 2 at each review.

### Severity summary

| Band | Risks |
|---|---|
| Critical (20-25) | RISK-001, RISK-005 |
| High (12-19) | RISK-002, 003, 004, 006, 007, 008, 010, 011, 012, 013, 014, 015, 016, 018 |
| Medium (6-11) | RISK-009, 017, 019, 020, 021, 022, 023, 024 |
| Low (1-5) | none |

## 4. Risk Linkage to Phases and PoCs

| Risk | Resolved or reduced by | Phase |
|---|---|---|
| RISK-001, 014, 018 | PoC-BT-01 | P1 |
| RISK-015 | PoC-MO-01 | P5 |
| RISK-016 | PoC-HA-01 | P6 |
| RISK-004, 005, 007, 008, 021 | PoC-VH-01, PoC-VH-02, PoC-VH-03 | P7 |
| RISK-006 | PoC-BT-01 then PERF-001 measurements | P1, P9 |
| RISK-010, 011 | Soak and sleep tests | P9 |
| RISK-009, 019 | Matrix and release process | P9, P10 |
| RISK-012, 013, 023 | Process and procurement | P0 |

## 5. Review Process

Reviewed at every phase gate and after every PoC. A risk whose probability or impact changes is re-scored with the reason recorded in the revision history of this document. Realised risks become defects or decisions (QA-001, ADR-001).

## Sources

| # | Source | Used for |
|---|---|---|
| 1 | research/nintendo-protocol-notes.md (sections 9, 10, 11) | Protocol, firmware, contradiction and gap items |
| 2 | research/apple-apis-notes.md | CoreHID, DriverKit, CoreBluetooth, distribution items |
| 3 | https://github.com/ndeadly/switch2_controller_research | Class C3 protocol claims; license not found |
| 4 | https://developer.apple.com/forums/thread/812774, /820708, /822647, /840311 | Virtual device, entitlement, Accessibility, MAS (Apple-authored forum) |
| 5 | Project conventions (research/00-conventions.md) | Risk list definition |

## Revision History

| Version | Date | Author role | Change |
|---|---|---|---|
| 1.0-draft | 2026-12-19 | Technical Program Lead | Initial register, 24 risks |
