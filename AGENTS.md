# AGENTS.md — SwitchLink

Guidance for AI coding agents working in this repository.

## Project
SwitchLink is a 100% native macOS app (Swift 6, SwiftUI, CoreBluetooth, Swift Concurrency, SwiftData) that connects a Nintendo Switch 2 Pro Controller over BLE and republishes it as a virtual gamepad. No third-party bridge software, no cross-platform frameworks, no Electron/Node/Python in production, no cloud services.

## Current stage
Documentation (P0) is approved. Implementation is approved **up to P4** plus **P7 (Virtual HID)** that the user chose on 2026-12-20 (PoC-BT-01 harness, the Bluetooth Foundation L3, the Protocol Engine L4, the Input Engine L5, and `SwitchLinkHID`). Never weaken SIP/AMFI or other system security to test the virtual device: that is the user's decision. The SwiftUI front end (SwiftPM executable `SwitchLinkApp`: Dashboard, Device Manager, Input Tester, Profiles, Diagnostics, Settings) is also approved; no Xcode project. Hardware commands are approved per command by the user: so far feature select 0x0C, firmware info 0x10, and PoC-MO-01 stage A (battery 0x0B, flash READ 0x02 sub 4 of documented blocks only, LED 0x09, sample 0x0A sub 2); see `research/imu-enable-command-review.md`. Stage B (unknown commands 0x07, 0x16, 0x11, descriptor/characteristic writes) and C (rumble data) need a separate explicit yes. Do not start P5 or later phases until the user approves the next phase. Ask before scaffolding anything beyond the approved scope.

## Code layout and commands
Swift package at the repo root (Swift 6 language mode, macOS 15+, no third-party dependencies):

| Path | Content |
|---|---|
| `Sources/SwitchLinkBluetooth` | L3 connectivity per BLE-001: `BluetoothManager` actor, `BLETransport` seam, `CoreBluetoothTransport` (the only file importing CoreBluetooth), classifier, GATT model, reconnection policy, `SL-BT` errors |
| `Sources/switchlink-poc` | PoC-BT-01 CLI (`scan`, `connect`); records JSONL evidence; sends only the commands PRO-001 §13 allows |
| `Tests/SwitchLinkBluetoothTests` | Swift Testing suites with a scripted `MockBLETransport` (DBL-BLE) |

```bash
swift build
swift test
swift run switchlink-poc scan --seconds 20
```

Code rules: no ATT handles in code (UUIDs only); CoreBluetooth objects never leave their queue; every timeout is a `BTConfig` parameter; protocol bytes come only from PRO-001 and keep their evidence class. Hardware cases (TC-BT-*) stay "not verified" until run against a real controller.

## Source of truth
All specifications live in `SwitchLink-Documentation/`. Start with `SwitchLink-Documentation/README.md` (document map and reading order).

| Topic | Authority |
|---|---|
| Requirements (FR / NFR / AC) | `02-Requirements/SRS-001-Software-Requirements.md` |
| Architecture and layers | `01-Architecture/SDD-001-System-Architecture.md` |
| Decisions (ADR-001…010) | `01-Architecture/ADR-001-Architecture-Decisions.md` |
| Error codes (SL-XX-nnn) | `05-Application/API-001-Internal-Interfaces.md` (unified error catalogue) |
| Test cases (TC-…) | `06-Engineering/TST-001-Testing-Strategy.md` |
| Protocol facts | `03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md` |

Research notes backing the documents are in `research/`.

## Rules for editing documentation
- Write in technical English, Markdown, Mermaid for diagrams.
- Do not duplicate specifications; link to the authoritative document with relative paths.
- Keep identifiers consistent (FR-XX-nnn, NFR-nnn, AC-nn, ADR-nnn, TC-XX-nnn, SL-XX-nnn, RISK-nnn, PoC-XX-nn). The primary test case of FR-XX-nnn is TC-XX-nnn.
- Every new requirement needs a test case, a row in TRACE-001 and a roadmap phase.
- Never invent protocol bytes, UUIDs, keys, checksums, sensor specs or API availability. Classify evidence C1–C4 (see PRO-001); if unknown, write "NOT FOUND" or "Pending PoC".
- Keep provisional decisions (ADR-006, ADR-007, ADR-010) marked Provisional until the named proof of concept passes.
- Do not copy code or tables from community repositories without a license (the main protocol research repo has none): cite them.
- Do not use private Apple APIs or propose bypassing macOS security mechanisms.
- After changes, check that relative links resolve and that every SL code and TC id used is defined in its authority document.

## Git workflow
- Commit and push directly to `main`; no feature branches or PRs unless asked.
- **No AI attribution**: do not add `Co-Authored-By` trailers, "Generated with" lines or any mention of AI/Claude in commit messages, PR descriptions or file headers.
- Commit messages: short imperative summary, optional body.
- Do not commit generated archives (e.g. `SwitchLink-Documentation.zip`).

## Hardware and environment
- Target: macOS 15+ (baseline pending API confirmation), Apple Silicon.
- PoC-BT-01 ran on one real controller (connection, GATT, buttons, sticks, 33 Hz cadence, feature-select ACK): see PRO-001 §18. The IMU and rumble PoCs are still open; the next hardware session is scripted in `research/poc-bt-01-next-session.md`.
