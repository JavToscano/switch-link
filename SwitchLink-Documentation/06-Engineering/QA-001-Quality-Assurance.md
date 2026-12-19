# QA-001 — Quality Assurance

| Field | Value |
|---|---|
| Document ID | QA-001 |
| Title | SwitchLink Quality Assurance Plan |
| Version | 1.0-draft |
| Status | Draft |
| Owner role | QA Lead |
| Related docs | [TST-001](TST-001-Testing-Strategy.md) (test case catalogue), [PERF-001](PERF-001-Performance-Specification.md), [SEC-001](SEC-001-Security-and-Permissions.md), [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [TRACE-001](../02-Requirements/TRACE-001-Requirements-Traceability.md), [REL-001](../07-Operations/REL-001-Release-and-Distribution.md), [ROADMAP-001](../07-Operations/ROADMAP-001-Development-Roadmap.md), [RISK-001](../07-Operations/RISK-001-Risk-Register.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md) |
| Validation status | Process document. All compatibility results are **Not tested**. No release criterion has been evaluated. |

## 1. Purpose and Boundaries

QA-001 defines how quality is planned, assessed and gated. It does **not** define individual test cases: those, with their IDs, are owned by [TST-001](TST-001-Testing-Strategy.md) (TC-XX-nnn, TC-NFR-nnn, TC-AC-nn, TC-ST-nn) and are referenced here by ID only. Requirement text is owned by SRS-001; performance metrics and budgets by PERF-001.

## 2. Quality Objectives

| ID | Objective | Basis |
|---|---|---|
| QO-01 | Every functional requirement has an executed, passing case or a documented Blocked/limitation record | FR-*, TRACE-001 |
| QO-02 | No claim is released without evidence of its class (C1 verified on hardware). Unverifiable items are documented, never marked complete | Acceptance rule in SRS-001 |
| QO-03 | Performance figures are published only in the state reached (TARGET / MEASURED / VERIFIED GUARANTEE) | PERF-001 section 2 |
| QO-04 | Compatibility claims limited to what the matrix shows as Passed | section 6 |
| QO-05 | Release candidates are signed, notarised, and installable on a clean machine | NFR-015, AC-17 |

## 3. QA Strategy

```mermaid
flowchart LR
    A[Requirement SRS-001] --> B[Test cases TST-001]
    B --> C[CI: UT/PT/synthetic IT/ST]
    B --> D[Bench: HT/IT/ST with hardware]
    C --> E[Quality gate per phase]
    D --> E
    E --> F[Defect management section 7]
    E --> G[Release criteria section 9]
    F --> C
```

| Principle | Description |
|---|---|
| Shift left | Pure logic (calibration, curves, filters, state machines, parsers) is tested in CI with doubles before hardware exists |
| Evidence classes | Each hardware result is recorded as C1 evidence and fed back to PRO-001 / BLE-001; contradictions in the research (C1..C10 in the protocol notes) are closed only by C1 results |
| Two-environment model | CI (no hardware, no entitlement) and Bench (controller, entitled build, consumer apps) |
| Blocked is visible | Cases blocked by hardware, entitlement or protocol gaps are listed at every gate; they cannot silently pass |
| Independence | Release gate review is performed by a role other than the author of the change |
| Proof-of-concept gates | PoC results (PoC-BT-01, PoC-VH-01/02/03, PoC-HA-01, PoC-MO-01) are QA gates for the corresponding roadmap phases (ROADMAP-001) |

## 4. Test Plans

References are to [TST-001](TST-001-Testing-Strategy.md) section 8 catalogues. A plan lists scope and entry/exit; it does not restate case content.

| Plan ID | Plan | Scope (TST-001 IDs) | Environment | Entry criteria | Exit criteria |
|---|---|---|---|---|---|
| TP-01 | Continuous integration plan | All UT and PT cases; synthetic IT; TC-ST-02, TC-ST-04, TC-ST-07..09, TC-ST-12 (nightly) | CI, macOS 15+, Apple Silicon | Build compiles; fixtures current | All CI cases pass; quarantine list empty or owned |
| TP-02 | Bluetooth and protocol bring-up | TC-BT-001a..012a, TC-PR-001a..010a, TC-DV-* HT | Bench, HW | PoC-BT-01 prepared (ROADMAP-001 P1) | C1 evidence captured; fixtures refreshed |
| TP-03 | Input and calibration | TC-IN-001..012 incl. HT | Bench | P3/P4 build | Calibration centre/range verified; button map confirmed |
| TP-04 | Motion | TC-MO-001..010 | Bench | PoC-MO-01 done | Scales and packing recorded; tolerance met |
| TP-05 | Haptics | TC-HA-001..010 | Bench | PoC-HA-01 done | Effects verified or documented limitation |
| TP-06 | Virtual device | TC-VH-001..012 | Bench with ENT | PoC-VH-01 (or -03) and entitlement path settled | Consumer probe verified; Steam/emulators recorded in matrix |
| TP-07 | Profiles and persistence | TC-PF-001..008, TC-DV-006/007, migrations | CI + bench | Data model frozen for the release | All pass; migration from every prior schema |
| TP-08 | Non-functional | TC-NFR-001..016 | CI + bench | Feature complete | Each NFR Pass, MEASURED, or limitation recorded |
| TP-09 | Acceptance | TC-AC-01..18 | Bench, clean machine | Release candidate built | All Pass or documented Blocked with sign-off (section 9) |
| TP-10 | Stress and soak | TC-ST-01..12 | CI + bench | Feature complete | No crash, bounded resources |
| TP-11 | Install, update, uninstall | Defined in REL-001 section 8; verification by QA | Clean macOS images | RC signed and notarised | Install, upgrade, uninstall clean |
| TP-12 | Security and permissions | SEC-001 checks; TC-NFR-009, TC-NFR-010, TC-NFR-016 | CI + bench | Entitlements configured | No unexpected permission, no data egress |

## 5. Hardware Bench

| Item | Specification | Notes |
|---|---|---|
| BENCH-1 | Mac Studio (M5), macOS 15.x or later, Apple Silicon | Primary development and test machine |
| BENCH-2 | Second Apple Silicon Mac of a different model, macOS 15.x | Required before any VERIFIED GUARANTEE (PERF-001) |
| Controllers | At least one Switch 2 Pro Controller, preferably two; firmware versions recorded; one older-firmware unit if obtainable | FR-BT-011, FR-PR-009 |
| Consumers | Steam, OpenEmu, Dolphin, RetroArch, consumer probe (versions logged) | Section 6 |
| Network isolation | A means to observe network traffic for TC-NFR-009 | |
| Latency rig | E2E-A (high-speed camera) or E2E-B (loopback injector) | PERF-001 6.3 |
| Clean images | Fresh macOS 15.x installs/snapshots with no third-party bridge | TC-AC-18, TP-11 |
| Records | Asset register with serials, firmware, macOS build, app versions, kept with each result | Only technical identifiers, no personal data |

Hardware availability is not yet confirmed. Until hardware exists, TP-02 to TP-06 and acceptance cases remain Blocked (see RISK-001, hardware-access risk).

## 6. Compatibility Matrix

Legend: **Not tested** is the only state at this revision. Future states: Pass, Pass with limitation, Fail, Blocked, N/A. A "Pass" requires the TST-001 case named in the right-hand column.

### 6.1 Virtual device recognition: macOS version x consumer app

macOS 15.0 is the minimum (CoreHID `HIDVirtualDevice` availability). Later releases listed as placeholders; exact point releases to be filled per run. No macOS version other than "15.x minimum" is asserted as supported.

| macOS | Steam | OpenEmu | Dolphin | RetroArch | Consumer probe | TST-001 cases |
|---|---|---|---|---|---|---|
| 15.x (minimum) | Not tested | Not tested | Not tested | Not tested | Not tested | TC-VH-009, TC-VH-010, TC-VH-002a, TC-VH-003a |
| Later 15.x point release(s) | Not tested | Not tested | Not tested | Not tested | Not tested | same |
| Next major macOS release (when available) | Not tested | Not tested | Not tested | Not tested | Not tested | same |

### 6.2 Connection state x consumer app (on macOS 15.x)

| Connection state | Steam | OpenEmu | Dolphin | RetroArch | Consumer probe | TST-001 cases |
|---|---|---|---|---|---|---|
| Controller connected, steady state | Not tested | Not tested | Not tested | Not tested | Not tested | TC-VH-009, TC-VH-010 |
| Consumer launched before controller connects | Not tested | Not tested | Not tested | Not tested | Not tested | TC-VH-010 (variant), TC-VH-008 |
| Consumer launched after controller connected | Not tested | Not tested | Not tested | Not tested | Not tested | TC-VH-010 |
| Controller disconnect and auto-reconnect while consumer open | Not tested | Not tested | Not tested | Not tested | Not tested | TC-VH-006, TC-BT-009a |
| After system sleep and wake | Not tested | Not tested | Not tested | Not tested | Not tested | TC-VH-012 |
| Controller firmware variant (old / new) | Not tested | Not tested | Not tested | Not tested | Not tested | TC-PR-009, TC-BT-006a |
| App restarted (virtual device recreated) | Not tested | Not tested | Not tested | Not tested | Not tested | TC-VH-007 |

### 6.3 Other axes

| Axis | Values | State |
|---|---|---|
| Hardware | Apple Silicon models (BENCH-1, BENCH-2) | Not tested |
| Virtual device mechanism | CoreHID path; DriverKit path (if ADR-006 selects it) | Not tested |
| Game controller APIs | IOKit HID consumer; SDL-based consumer; GameController framework consumer (expected NOT to see virtual HID per Apple statement; UNCONFIRMED) | Not tested |
| Controller count | 1 controller; 2 controllers | Not tested |
| Bluetooth environment | Quiet; congested | Not tested |
| Accessibility permission state | Granted / not granted (if the prompt is triggered; UNCONFIRMED for gamepad descriptors) | Not tested |

## 7. Defect Management

### 7.1 Lifecycle

```mermaid
stateDiagram-v2
    [*] --> New
    New --> Triaged: severity and priority assigned
    Triaged --> InProgress
    InProgress --> InReview
    InReview --> Verified: regression case passes
    Verified --> Closed
    Triaged --> Deferred: with release note
    Triaged --> Rejected: not a defect / duplicate
    Verified --> InProgress: reopened
    Deferred --> Triaged
```

### 7.2 Severity

| Severity | Definition | Examples |
|---|---|---|
| S1 Critical | Data loss, crash on core path, security/privacy breach, bricking risk to controller, system instability caused by SwitchLink (for example stuck system-wide input) | Command sent that can corrupt controller firmware (flash write or firmware-update command misuse); virtual device sends continuous phantom input; secrets in logs |
| S2 Major | Core requirement fails without a workaround | Controller cannot connect; virtual device not recognised by target apps; reconnect fails after sleep |
| S3 Moderate | Requirement partly fails or workaround exists | One button mis-mapped; calibration off by a visible margin; profile import fails for one field |
| S4 Minor | Cosmetic or low-impact | Layout, wording, minor UI glitches |
| S5 Trivial | Suggestion or documentation | Typos |

### 7.3 Priority

| Priority | Meaning |
|---|---|
| P1 | Fix before the next build is accepted |
| P2 | Fix before the current phase gate |
| P3 | Fix before the release candidate |
| P4 | Backlog / may defer with release-note entry |

Severity and priority are independent; triage assigns both. Defects found by tests reference the TST-001 ID, the build, the bench configuration and, for protocol facts, the contradiction ID (C1..C10) or evidence class concerned.

### 7.4 Rules

| Rule | Description |
|---|---|
| Hardware-safety defects | Any defect involving flash-write or firmware commands (PRO-001 marks firmware update as able to brick a controller) is S1 and blocks release; SwitchLink must not issue such commands outside explicitly documented safe operations |
| Root cause tag | Tag each defect: Software, Protocol-spec error, Platform limitation, Environment, Hardware |
| Spec error handling | A defect caused by an incorrect document fact updates the document and is traced in TRACE-001 |
| Reopen policy | Regression failure on a Verified defect reopens it with higher priority |
| Metrics | Open defects by severity, escape rate, mean time to resolve, reported at each gate |

## 8. Regression Strategy

| Tier | Trigger | Content |
|---|---|---|
| R0 | Every commit/PR | UT + PT (TP-01) |
| R1 | Nightly | R0 + synthetic IT + synthetic soak (TC-ST-02) |
| R2 | Before merge of a subsystem phase | Affected subsystem plan (TP-02..TP-07) on bench |
| R3 | Release candidate | Full TP-01..TP-12 plus acceptance TP-09 |
| R4 | macOS or controller firmware change | Compatibility matrix 6.1 and 6.2 re-run; protocol fixtures re-captured; firmware registry check |

Rules: a fixed defect must gain a regression case (new lettered TC under the same requirement ID, per the TST-001 ID rule); performance regression is judged against stored baselines (PERF-001 section 8); a new controller firmware version triggers R4 and a Firmware Compatibility Registry update (FR-PR-008, FR-PR-009).

## 9. Release Criteria

All criteria are evaluated at the release gate by a reviewer independent of the authors. "Pass" requires recorded evidence.

| ID | Criterion | Evidence |
|---|---|---|
| RC-01 | All TC-AC-01..18 are Pass, or each non-passing item is explicitly documented as Blocked/limited with cause (hardware or API limit) and approved; none is marked complete without evidence | Acceptance report |
| RC-02 | All TC for FR/NFR are Pass, or Blocked with documented reason | TST-001 results, TRACE-001 status column |
| RC-03 | No open S1 or S2 defects; S3 only with approved workaround listed in release notes | Defect register |
| RC-04 | Compatibility matrix (6.1, 6.2) filled for the supported macOS versions; every "Pass" claimed externally is supported; "Not tested" cells are not advertised as supported | Matrix |
| RC-05 | PERF-001 metrics reported in their true state (TARGET/MEASURED/VERIFIED). NFR-004 and NFR-005 results either met or documented as environment limited | Performance report |
| RC-06 | Signed with Developer ID, hardened runtime, notarised and stapled; clean-machine install verified (TC-NFR-015, TC-AC-17, TC-AC-18) | REL-001 evidence pack |
| RC-07 | Security and permissions review complete (SEC-001), including the entitlement status and any Accessibility prompt behaviour | SEC-001 checklist |
| RC-08 | 8-hour soak (TC-ST-01) passed on the release candidate build | Soak report |
| RC-09 | Open provisional ADRs (ADR-006, ADR-007, ADR-010) are resolved or the release notes state the provisional outcome | ADR-001 status |
| RC-10 | No unverified protocol fact is presented as verified in user-facing text; evidence-class register current | PRO-001 review |
| RC-11 | Known limitations list published | Release notes |

If hardware or the virtual-device entitlement is unavailable, the release cannot reach Stable: at most an Alpha/Beta channel with explicit limitations (see REL-001).

## 10. Quality Gates by Roadmap Phase

| Phase | Gate | Required QA evidence |
|---|---|---|
| P1 | PoC-BT-01 accepted | C1 capture of connect and init; fixtures refreshed |
| P2 | Bluetooth Foundation | TP-02 BT cases pass |
| P3 | Protocol Engine | TC-PR pass; contradictions C1..C10 each resolved or carried |
| P4 | Input | TP-03 pass |
| P5 | Motion | PoC-MO-01 done; TP-04 pass |
| P6 | Haptics | PoC-HA-01 done; TP-05 pass |
| P7 | Virtual HID | PoC-VH-01/02/03 outcome recorded; TP-06 pass or documented limitation |
| P8 | Dashboard and profiles | TP-07, UI checks |
| P9 | QA | TP-08..TP-12 complete; matrix filled |
| P10 | Release 1.0 | Section 9 criteria |

## 11. Roles

| Role | Responsibility |
|---|---|
| QA Lead | Owns this plan, gate reviews, matrix |
| Test Architect | Owns TST-001 catalogue and doubles |
| Protocol Engineer | Supplies fixtures; closes protocol contradictions with C1 evidence |
| Release Engineer | Signing, notarisation, clean installs (REL-001) |
| Technical owners (RISK-001) | Mitigation verification |

## Sources

| # | Source | Used for |
|---|---|---|
| 1 | TST-001 | Test case IDs |
| 2 | Project conventions (research/00-conventions.md) | Acceptance criteria, phases, PoC IDs |
| 3 | https://github.com/ndeadly/switch2_controller_research (commands.md) | Firmware-update command can brick (class C3), basis for severity rule |
| 4 | https://developer.apple.com/documentation/corehid/hidvirtualdevice | macOS 15.0+ baseline |
| 5 | https://developer.apple.com/forums/thread/812774 | GameController ignoring virtual HID (Apple-authored forum) |
| 6 | https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution | Notarisation requirement |

## Revision History

| Version | Date | Author role | Change |
|---|---|---|---|
| 1.0-draft | 2026-12-19 | QA Lead | Initial plan; all compatibility cells Not tested |
