# SwitchLink — Engineering Documentation Package

| Field | Value |
|---|---|
| Document ID | README |
| Package | SWITCHLINK-SDD-MASTER |
| Version | 1.0-draft |
| Status | Architecture Planning (Phase P0) — **documentation only; no code exists** |
| Date | 2026-12-19 |
| Validation status | Nothing in this package is verified on hardware. Several decisions are **Provisional** pending proofs of concept (PoC). |

SwitchLink is a 100% native macOS application (Swift 6, SwiftUI, CoreBluetooth, Swift Concurrency, SwiftData) that connects a Nintendo Switch 2 Pro Controller over Bluetooth LE and republishes it to macOS as a virtual gamepad, with no third-party bridge software. This package lets a development team implement it without improvising architecture.

## 1. Document map

| # | ID | Document | Purpose |
|---|---|---|---|
| 1 | README | this file | Index, reading order, status |
| 2 | [SDD-001](01-Architecture/SDD-001-System-Architecture.md) | System Architecture | Layers, components, data flow, concurrency, open questions, PoC gates |
| 3 | [SRS-001](02-Requirements/SRS-001-Software-Requirements.md) | Software Requirements | Single authority for all FR / NFR / AC identifiers |
| 4 | [ADR-001](01-Architecture/ADR-001-Architecture-Decisions.md) | Architecture Decisions | ADR-001…010; provisional ones flagged |
| 5 | [BLE-001](03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md) | Bluetooth Architecture | CoreBluetooth design, sequences, limits |
| 6 | [PRO-001](03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md) | Nintendo Protocol | Evidence-classified protocol data, contradictions, NOT FOUND register |
| 7 | [INP-001](04-Subsystems/INP-001-Input-Engine-Specification.md) | Input Engine | Normalized buttons/sticks, calibration, deadzones |
| 8 | [MOT-001](04-Subsystems/MOT-001-Motion-Engine-Specification.md) | Motion Engine | IMU processing and fusion |
| 9 | [HAP-001](04-Subsystems/HAP-001-Haptics-Engine-Specification.md) | Haptics Engine | Effect model, queue, encoding abstraction |
| 10 | [HID-001](04-Subsystems/HID-001-Virtual-Controller-Architecture.md) | Virtual Controller | CoreHID vs DriverKit, PoC plans |
| 11 | [UI-001](05-Application/UI-001-User-Interface-Specification.md) | User Interface | Eight screens, states, wireframes |
| 12 | [DATA-001](05-Application/DATA-001-Data-Architecture.md) | Data Architecture | Entities, persistence, migrations |
| 13 | [API-001](05-Application/API-001-Internal-Interfaces.md) | Internal Interfaces | Contracts, event model, **unified error catalogue** |
| 14 | [SEC-001](06-Engineering/SEC-001-Security-and-Permissions.md) | Security & Permissions | Entitlements, sandbox, signing, threat model |
| 15 | [TST-001](06-Engineering/TST-001-Testing-Strategy.md) | Testing Strategy | Five test levels and the full test-case catalogue |
| 16 | [QA-001](06-Engineering/QA-001-Quality-Assurance.md) | Quality Assurance | Plans, compatibility matrix, defects, release criteria |
| 17 | [PERF-001](06-Engineering/PERF-001-Performance-Specification.md) | Performance | Metrics, targets vs guarantees, methodology |
| 18 | [REL-001](07-Operations/REL-001-Release-and-Distribution.md) | Release & Distribution | Channels, signing, notarization, privileged components |
| 19 | [ROADMAP-001](07-Operations/ROADMAP-001-Development-Roadmap.md) | Roadmap | Phases P0–P10, no durations |
| 20 | [TRACE-001](02-Requirements/TRACE-001-Requirements-Traceability.md) | Traceability | Requirement → subsystem → doc → ADR → test → phase |
| 21 | [RISK-001](07-Operations/RISK-001-Risk-Register.md) | Risk Register | RISK-001…024 |
| 22 | [GLOSSARY-001](08-Reference/GLOSSARY-001-Technical-Glossary.md) | Glossary | Terminology |

## 2. Suggested reading order
1. README → SDD-001 → SRS-001 → ADR-001 (what and why).
2. BLE-001 → PRO-001 → HID-001 (the three areas that carry technical risk).
3. INP / MOT / HAP, then DATA / API / UI (subsystem and application design).
4. SEC / PERF / TST / QA / REL (engineering and operations).
5. ROADMAP / RISK / TRACE / GLOSSARY.

## 3. Identifier conventions
| Prefix | Meaning | Defined in |
|---|---|---|
| FR-BT/PR/IN/MO/HA/DV/VH/PF-nnn | Functional requirements (81) | SRS-001 |
| NFR-nnn | Non-functional requirements (16) | SRS-001 |
| AC-nn | Product acceptance criteria (18) | SRS-001 |
| ADR-nnn | Architecture decisions | ADR-001 |
| TC-XX-nnn, TC-NFR-nnn, TC-AC-nn, TC-ST-nn | Test cases (primary case of FR-XX-nnn is TC-XX-nnn) | TST-001 |
| SL-BT/PR/IN/MO/HA/VH/DV/DB/SY-nnn | Error codes | API-001 |
| RISK-nnn | Risks | RISK-001 |
| PoC-BT-01, PoC-VH-01/02/03, PoC-HA-01, PoC-MO-01 | Proofs of concept | SDD-001, ROADMAP-001 |
| C1…C4 | Evidence classes (1 hardware-verified … 4 hypothesis) | PRO-001 |
| C1…C10, N-001… (in PRO-001) | Protocol contradictions / NOT-FOUND items | PRO-001 §12, §14 |

Documents reference each other instead of duplicating content; when two documents disagree, the authority above wins.

## 4. Key findings that shape the project
- **Hardware verification is partial.** PoC-BT-01 ran on one Switch 2 Pro Controller: scan, connection, GATT discovery, input without initialization, button and stick layout, report cadence and the feature-select ACK are class C1 (see [PRO-001](03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md) §18). IMU, rumble, battery semantics, pairing and sleep/wake behaviour are still C2–C4.
- **Protocol gaps (NOT FOUND):** BLE HD-rumble format, BLE motion-block packing, battery mapping, advertised name, link-encryption use. Features depending on them are marked conditional.
- **Virtual HID is the critical risk.** CoreHID `HIDVirtualDevice` needs macOS 15+ and the restricted entitlement `com.apple.developer.hid.virtual.device` (approval process undocumented). Apple staff indicate the OS game-controller stack ignores virtual HID devices, so Steam/emulator recognition (AC-10, AC-11) may require IOKit-HID consumers or the DriverKit alternative. ADR-006/007/010 are Provisional until PoC-VH-01/02/03.
- **Licensing:** the main community research repository has no license; it is cited as evidence, never copied.

## 5. Source evidence
Research notes used to write this package are in [`../research/`](../research/): `nintendo-protocol-notes.md`, `apple-apis-notes.md`, and the authoring conventions `00-conventions.md`.

## 6. Progress index
| Document | Written | Cross-checked |
|---|---|---|
| All 22 documents | Yes | Link, ID and test-case coverage checks run (see revision note) |

## 7. Out of scope for this stage
No source code, Xcode project or Swift files. Implementation starts only after the PoC gates and explicit approval.

## 8. Revision History
| Version | Date | Change |
|---|---|---|
| 1.0-draft | 2026-12-19 | Initial documentation package |
