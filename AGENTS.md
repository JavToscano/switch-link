# AGENTS.md — SwitchLink

Guidance for AI coding agents working in this repository.

## Project
SwitchLink is a 100% native macOS app (Swift 6, SwiftUI, CoreBluetooth, Swift Concurrency, SwiftData) that connects a Nintendo Switch 2 Pro Controller over BLE and republishes it as a virtual gamepad. No third-party bridge software, no cross-platform frameworks, no Electron/Node/Python in production, no cloud services.

## Current stage
Documentation and architecture only (phase P0). **Do not create Swift files, an Xcode project or any implementation code** until the user explicitly approves moving on. Ask before scaffolding or building anything.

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
- Target: macOS 15+ (baseline pending API confirmation), Apple Silicon. The Mac Studio is the destination machine; the laptop is only a test bench, so keep nothing permanent there.
- No hardware verification exists yet; PoC-BT-01 (real controller connection) is the first gate.
