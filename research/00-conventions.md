# SwitchLink documentation — shared conventions (authoring brief, not shipped)

Output root: /Users/jav/workspace/javier/switch-link/SwitchLink-Documentation/
Language: technical English. Markdown. Mermaid diagrams where useful. NO source code (no Swift); only tables, prose, pseudo-structures, state machines, sequence diagrams.
Evidence inputs (read them): research/nintendo-protocol-notes.md, research/apple-apis-notes.md.
Never invent bytes, UUIDs, keys, checksums, OS versions or sensor specs. Anything not in the research notes => "Pending research / NOT FOUND", classified C4 (hypothesis). Cite sources by URL as listed in the notes.

## Product
SwitchLink: native macOS app (Swift 6, SwiftUI, CoreBluetooth, Swift Concurrency/actors, SwiftData, UserDefaults, os.Logger, XCTest) connecting a Nintendo Switch 2 Pro Controller over BLE and republishing it as a virtual gamepad (CoreHID or DriverKit — decided by PoC). Baseline macOS 15+ (CoreHID HIDVirtualDevice is macOS 15.0+), Apple Silicon, dev machine Mac Studio M5. No Electron/RN/Flutter/Node/Python-in-prod/bridges/cloud. Least privilege, no private APIs.
UI never touches hardware directly.

## Document IDs and paths (folder / file)
01-Architecture: SDD-001-System-Architecture.md, ADR-001-Architecture-Decisions.md
02-Requirements: SRS-001-Software-Requirements.md, TRACE-001-Requirements-Traceability.md
03-Hardware-Protocol: BLE-001-Bluetooth-Architecture.md, PRO-001-Nintendo-Protocol-Specification.md
04-Subsystems: INP-001-Input-Engine-Specification.md, MOT-001-Motion-Engine-Specification.md, HAP-001-Haptics-Engine-Specification.md, HID-001-Virtual-Controller-Architecture.md
05-Application: UI-001-User-Interface-Specification.md, DATA-001-Data-Architecture.md, API-001-Internal-Interfaces.md
06-Engineering: SEC-001-Security-and-Permissions.md, PERF-001-Performance-Specification.md, TST-001-Testing-Strategy.md, QA-001-Quality-Assurance.md
07-Operations: REL-001-Release-and-Distribution.md, ROADMAP-001-Development-Roadmap.md, RISK-001-Risk-Register.md
08-Reference: GLOSSARY-001-Technical-Glossary.md
Root: README.md (index, reading order, doc map, status, progress index, conventions)
Cross-links use relative paths, e.g. [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md) and section anchors by ID (e.g. "PRO-001 §4.2" or table row IDs). Do not duplicate specs: reference.

Every document starts with a header table: Document ID, Title, Version (1.0-draft), Status (Draft / Provisional), Owner role, Related docs, Validation status; and ends with Sources and Revision History tables. Include "Validation status" per section where facts are unverified.

## Requirement IDs (defined ONLY in SRS-001; others reference)
FR-BT-001..012: scan LE; identify Switch 2 Pro; validate identity via verifiable data; connect; discover GATT services; discover characteristics; manage notifications; handle disconnects; auto-reconnect; show signal quality (RSSI); manage multiple discovered devices; log connection events.
FR-PR-001..010: init Nintendo protocol; manage commands; interpret responses; process input reports; validate packets; detect invalid packets; manage timeouts; manage protocol versions; manage firmware differences; recover inconsistent protocol states.
FR-IN-001..012: interpret all buttons; interpret both sticks; normalize analog; apply calibration; configure deadzones; configure sensitivity; configure response curves; invert axes; detect drift; generate input events; visual testing; remap buttons. Buttons: A B X Y L R ZL ZR Plus Minus Home Capture L3 R3 D-pad (+ sticks LX LY RX RY).
FR-MO-001..010: read accelerometer; read gyroscope; apply calibration; compensate bias; filter noise; compute orientation; fuse sensors; configure sensitivity; expose processed data; allow disabling sensors.
FR-HA-001..010: control HD rumble; encode commands; configure intensity; configure frequency; create patterns; play effects; interrupt effects; manage priority; manage effect queue; manual tests. Library: Click, Soft Impact, Heavy Impact, Explosion, Pulse, Continuous, Custom.
FR-DV-001..007: query battery; query charge state when available; identify hardware; record firmware when queryable; maintain connection info; record session history; manage known devices.
FR-VH-001..012: create virtual device; expose buttons; expose sticks; publish input events; keep state in sync; handle disconnects; handle device removal; integrate with macOS; recognized by Steam; recognized by emulators; avoid duplicate events; recover from system sleep.
FR-PF-001..008: create; edit; delete; duplicate; import; export profiles; select active; save per-profile settings. Default profiles: Default, Precision, Racing, Fighting, Motion Gaming, Custom.
NFR-001..016: native architecture; Apple Silicon; non-blocking UI; internal processing P95 <10 ms (target); end-to-end <20 ms (target, environment permitting); auto reconnect; controlled memory; 8-hour stability; local privacy; structured logs; sleep/wake; separation of concerns; maintainability; testability; signing & notarization; no external production dependencies. Always separate TARGETS from VERIFIED guarantees.
Other targets: UI 60 FPS; reconnect <5 s favorable conditions.
Acceptance criteria of 1.0 (AC-01..AC-18): wireless connection; protocol init; all buttons; both sticks; calibration; motion processing; HD rumble; battery if available; functional virtual device; Steam recognition; >=2 emulators; persistent profiles; auto-reconnect; sleep recovery; 8-hour stability; diagnostics; signing+notarization; no bridge software. Items not verifiable due to hardware/API limits must be documented, never marked complete.

## Error codes (unified): SL-BT, SL-PR, SL-IN, SL-MO, SL-HA, SL-VH, SL-DV, SL-DB, SL-SY, format SL-XX-NNN. Catalogue lives in API-001 §Error Model (code, description, severity, cause, recovery, user message, diagnostic info). Others reference codes.

## Subsystems / components (SDD-001 owns; layers)
L1 Presentation (Dashboard, Device Manager, Input Tester, Motion Lab, Haptics Studio, Profiles, Settings, Diagnostics); L2 Application (Application Coordinator, Controller Coordinator, Session Manager, State Manager, Device Lifecycle Manager, Configuration Manager, Event Dispatcher); L3 Connectivity (Bluetooth Manager, BLE Scanner, BLE Connection Manager, GATT Discovery, Characteristic Manager, Notification Manager, Reconnection Manager, Bluetooth Diagnostics); L4 Protocol (Protocol Discovery, Initialization, Command Encoder, Command Dispatcher, Response Parser, Input Report Parser, Protocol State Machine, Firmware Compatibility Registry, Error Recovery); L5 Input; L6 Motion; L7 Haptics; L8 Device Integration (Virtual HID Manager, Virtual Device Descriptor, Input Report Publisher, Device Lifecycle, System Integration, Driver Management); L9 Persistence (Device/Profile/Calibration/HapticPreset/Preferences/Diagnostic repositories).
Subsystem IDs: BT, PR, IN, MO, HA, VH, DV, PF, UI, DB, SY.

## ADRs (all in ADR-001; status Accepted or Provisional)
ADR-001 Swift & native (Accepted); ADR-002 SwiftUI (Accepted); ADR-003 CoreBluetooth (Accepted, with limits); ADR-004 Swift Concurrency (Accepted); ADR-005 SwiftData (Accepted; macOS 14+); ADR-006 CoreHID vs DriverKit (PROVISIONAL, pending PoC-VH-01..); ADR-007 Virtual Controller architecture (PROVISIONAL); ADR-008 Internal event model (Accepted/Provisional on perf); ADR-009 Profile management (Accepted); ADR-010 Distribution & permissions (PROVISIONAL: CoreHID restricted entitlement com.apple.developer.hid.virtual.device approval unconfirmed; Developer ID outside MAS likely).
Format: Context, Problem, Alternatives, Decision, Justification, Consequences, Status.

## Roadmap phases (ROADMAP-001)
P0 Documentation & architecture; P1 Bluetooth research & connection feasibility PoC; P2 Bluetooth Foundation; P3 Protocol Engine; P4 Input Engine; P5 Motion Engine; P6 Haptics Engine; P7 Virtual HID; P8 Dashboard & Profiles; P9 QA; P10 Release 1.0. No fictitious durations. Each: objective, scope, tasks, dependencies, risks, deliverables, acceptance criteria, DoD. Proof-of-concept IDs: PoC-BT-01 (connect+init on real hardware with CoreBluetooth), PoC-VH-01 (CoreHID virtual gamepad visible to IOKit/SDL/Steam), PoC-VH-02 (GameController visibility), PoC-VH-03 (DriverKit path), PoC-HA-01 (BLE rumble format), PoC-MO-01 (IMU packing/scales).

## Risks (RISK-001) IDs RISK-001..: incomplete proprietary protocol; firmware changes; CoreBluetooth limits; CoreHID limits (GCController ignores virtual HID per Apple engineer); DriverKit restrictions/entitlement approval; BLE latency; app compatibility; permissions (Accessibility prompt, entitlement); distribution; stability; sleep/resume; legal/licensing of community research (ndeadly repo has no license — cite, don't copy); plus others. Fields: ID, probability, impact, severity, mitigation, contingency, technical owner (role), status.

## Test cases (TST-001 / QA-001 / TRACE-001)
Levels: Unit, Protocol, Hardware, Integration, Stress. OVERRIDING ID RULE (deterministic, so docs written in parallel agree): the primary test case of requirement FR-XX-nnn is TC-XX-nnn (e.g. FR-BT-004 -> TC-BT-004); extra cases add a letter suffix (TC-BT-004a). NFR-nnn -> TC-NFR-nnn. Acceptance criterion AC-nn -> TC-AC-nn. Stress/soak cases TC-ST-nn. Test LEVEL (UT/PT/HT/IT/ST) is an attribute column in TST-001, not part of the ID. TST-001 owns the full case catalogue (ID, requirement, level, input data, expected result, pass criterion, preconditions); QA-001 owns plans/matrices/defect process and references TST-001 IDs; TRACE-001 is generated last. Every FR has >=1 TC; the TRACE matrix columns: Requirement, Subsystem, Document(s), ADR, Test case(s), Roadmap phase, Status. TRACE must list every FR/NFR/AC with no gaps. Matrix of all ~85 FRs + 16 NFRs + 18 ACs.

## Evidence classes (PRO-001, BLE-001): C1 verified on hardware; C2 documented by reliable source; C3 inferred by reverse engineering; C4 hypothesis pending validation. Currently NOTHING is C1 (no hardware verification yet). UUIDs and ATT handles are distinct concepts — keep in separate columns. Each protocol datum: value, type, length, direction, meaning, evidence, source, confidence, validation method.

## Key research conclusions to carry through (from notes)
- Nintendo BLE company ID 0x0553 vs 0x057E contradiction (see PRO-001 contradictions C1..C10 from notes; reuse their numbering).
- Input char …f8 vs …f9 depends on firmware; pairing is custom (not SMP); BLE HD rumble format NOT FOUND; BLE motion packing NOT FOUND; battery mapping NOT FOUND; link encryption unknown.
- CoreHID HIDVirtualDevice macOS 15.0+, entitlement com.apple.developer.hid.virtual.device restricted, no development variant, approval process undocumented; GCController likely ignores virtual HID; IOKit/SDL consumers unconfirmed. GCVirtualController is on-screen only, not applicable. DriverKit IOUserHIDDevice alternative needs approved DriverKit entitlements + system extension; DTS discourages it for virtual devices.
- SwiftData macOS 14+.
