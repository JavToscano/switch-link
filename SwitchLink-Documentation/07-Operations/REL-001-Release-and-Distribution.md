# REL-001 — Release and Distribution

| Field | Value |
|---|---|
| Document ID | REL-001 |
| Title | SwitchLink Release and Distribution Specification |
| Version | 1.0-draft |
| Status | Provisional (distribution depends on ADR-010, itself PROVISIONAL) |
| Owner role | Release Engineer |
| Related docs | [ADR-001](../01-Architecture/ADR-001-Architecture-Decisions.md) (ADR-006, ADR-007, ADR-010), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [QA-001](../06-Engineering/QA-001-Quality-Assurance.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md), [ROADMAP-001](ROADMAP-001-Development-Roadmap.md), [RISK-001](RISK-001-Risk-Register.md), [SDD-001](../01-Architecture/SDD-001-System-Architecture.md) |
| Validation status | Apple-documented facts cited with source; approval-dependent items are UNCONFIRMED. Nothing here has been exercised on a real release. |

## 1. Purpose

Defines release channels, build signing, notarisation, installation, update, data migration, uninstallation, installation of any privileged component, per-macOS compatibility policy and the distribution strategy. Supports NFR-015 (signing and notarisation), AC-17, AC-18 and NFR-016.

## 2. Key Constraints (facts and unknowns)

| ID | Fact / unknown | Status | Source |
|---|---|---|---|
| RD-01 | CoreHID `HIDVirtualDevice` requires macOS 15.0+. | C2 documented | https://developer.apple.com/documentation/corehid/hidvirtualdevice |
| RD-02 | Creating a virtual device needs the restricted entitlement `com.apple.developer.hid.virtual.device`; no development variant exists (per Apple DTS forum answer); needs a paid developer team and a provisioning profile; approval process undocumented. | C2 (Apple-authored forum, not official docs); approval outcome UNCONFIRMED | https://developer.apple.com/forums/thread/820708, /840311 |
| RD-03 | The Developer portal lists a Capability Request "HID Virtual Device - com.apple.developer.hid.virtual.device"; a poster reported status "Submitted" with no documented procedure. | C3, UNCONFIRMED | https://developer.apple.com/forums/thread/840311 |
| RD-04 | DriverKit path needs `com.apple.developer.driverkit` and family/transport HID entitlements requested from Apple, plus the host app's `com.apple.developer.system-extension.install`; extension is delivered inside the app and activated via SystemExtensions; must be Mac App Store distributed or notarised. | C2 (docs) | https://developer.apple.com/documentation/hiddriverkit , SystemExtensions docs |
| RD-05 | Apple DTS discourages DriverKit for virtual devices and recommends CoreHID. | C2 (forum) | https://developer.apple.com/forums/thread/822647 |
| RD-06 | Creating a `HIDVirtualDevice` may trigger the Accessibility (TCC) prompt; apps requiring Accessibility are generally not eligible for the Mac App Store; one sandboxed app was reportedly accepted on a personal account and rejected on a company account. Whether a pure gamepad descriptor avoids the prompt is UNCONFIRMED. | C3, UNCONFIRMED | https://developer.apple.com/forums/thread/822647 |
| RD-07 | Developer ID software built after 1 June 2019 must be notarised; use `notarytool`; staple the ticket; apps, disk images and packages can be notarised. | C2 | https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution |
| RD-08 | Sandbox Bluetooth entitlement `com.apple.security.device.bluetooth`; usage description key `NSBluetoothAlwaysUsageDescription` (macOS 11+). | C2 | Apple docs (see SEC-001) |
| RD-09 | The user approval flow for system extensions in System Settings was not verified in this research. | UNCONFIRMED | n/a |

## 3. Distribution Strategy (decision summary; formal record is ADR-010, PROVISIONAL)

| Topic | Position |
|---|---|
| Primary channel | **Independent distribution outside the Mac App Store** using Developer ID signing and notarisation. |
| Why not Mac App Store (initially) | Doubts recorded in the research notes: Accessibility prompt potentially tied to virtual device creation, restricted entitlement, possible system extension. MAS acceptance is **unconfirmed**; a single sandboxed case was reported accepted on one account type and rejected on another. This is not a prohibition; it is unresolved. |
| MAS reconsideration | Re-evaluated after PoC-VH-01 reveals whether the Accessibility prompt appears for a gamepad descriptor and after entitlement approval; recorded as an ADR-010 revision. A MAS build would need a separate sandboxed configuration and review. |
| Privileged components | Any privileged component (a DriverKit system extension, if ADR-006 selects it) ships **inside the same app bundle**, same Team ID, and is notarised with it. No separate installer package, no helper daemons installed by script. |
| Dependency on Apple approval | The shipping configuration for the virtual device cannot be fixed until the entitlement is granted. Until then, builds without the entitlement can offer everything except the real virtual device, and the product cannot meet AC-09..AC-11. |
| No bridge software | No third-party bridge or driver is bundled or required (AC-18, NFR-016). |

### 3.1 Entitlement-approval dependency

```mermaid
flowchart TD
    A[Request capability com.apple.developer.hid.virtual.device] --> B{Granted?}
    B -- Yes --> C[CoreHID path ADR-006 confirmed after PoC-VH-01]
    B -- No / pending --> D{DriverKit entitlements granted?}
    D -- Yes --> E[DriverKit path PoC-VH-03, ADR-006 revised]
    D -- No --> F[No supported virtual device: ship limited Alpha/Beta only; document limitation]
    C --> G[Provisioning profile with restricted entitlement]
    E --> G
    G --> H[Developer ID sign + notarise]
    F --> I[Developer-only builds; no Stable channel]
```

Consequences: the Stable channel cannot be published without a path in the diagram reaching G. Alpha builds for protocol, input, motion and haptics work do not require the entitlement. The request must be submitted early in P0/P1 because the timeline of approval is unknown and cannot be scheduled (no durations are asserted anywhere in this document).

## 4. Release Channels

| Channel | Audience | Signing | Notarised | Entitlement state | Update source | Entry criteria | Exit criteria |
|---|---|---|---|---|---|---|---|
| Development | Developers | Development / ad hoc; local | No | May lack restricted entitlement (no development variant exists for CoreHID, RD-02); virtual device features may be unavailable | Local build | Compiles; UT/PT pass | n/a |
| Alpha | Internal bench | Developer ID if entitlement exists, else development | Preferably | As available | Manual | Phase gate QA-001 met for the included phases; known limitations listed | Feature set stable |
| Beta | Limited external testers | Developer ID | Yes | Required for virtual device features | Manual or in-app (section 7) | TP-01..TP-08 pass; compatibility matrix partially filled | RC criteria close |
| RC | Final validation | Developer ID | Yes, stapled | Required | Same as Stable path | All QA-001 section 9 criteria except sign-off | Sign-off |
| Stable | Public | Developer ID | Yes, stapled | Required | Defined update mechanism | QA-001 section 9 fully satisfied | n/a |

Version numbering: semantic versioning (major.minor.patch) with channel suffix (for example `1.0.0-beta.2`); build number monotonic. Pre-1.0 channels use 0.x or 1.0.0 pre-release identifiers; the exact scheme is finalised in ROADMAP-001 P10. A Stable build is never produced from a branch with open S1/S2 defects (QA-001 7.2).

## 5. Build, Signing and Notarisation

| Step | Description | Verification |
|---|---|---|
| B1 | Clean build from tagged revision on the release build machine, Release configuration, Apple Silicon (arm64) | Reproducibility notes recorded |
| B2 | Code sign app (and any embedded extension) with Developer ID Application certificate, hardened runtime enabled, secure timestamp | `codesign` verification, entitlements dump matches SEC-001 allow-list |
| B3 | Embed provisioning profile carrying the restricted entitlement(s) where required | Profile contents match requested entitlements |
| B4 | Create distribution container (disk image or installer package) | Container signed |
| B5 | Submit to Apple notary service with `notarytool`; wait for acceptance; inspect log for issues | Accepted status; log archived |
| B6 | Staple ticket to the container and app | Stapler validation |
| B7 | Gatekeeper assessment on a clean macOS machine, with and without network | `spctl` assessment accepts; first launch has no unexpected warning |
| B8 | Archive evidence pack (hashes, notary log, entitlements, version, release notes, QA report) | Stored with the release |

Hardened runtime exceptions: none are assumed. Any exception requires an ADR-001 entry and SEC-001 review. Entitlements declared are limited to those in SEC-001 (Bluetooth usage description, and the virtual device entitlement or DriverKit set). Notarisation via altool/Xcode 13 notarisation is closed (since 2023-11-01); `notarytool` is the only path (RD-07).

Signing identities and credentials are held in the Release Engineer's secure keychain / CI secret store and are never committed; this document names no credential.

## 6. Installation

| Aspect | Specification |
|---|---|
| Format | Notarised disk image containing the app, drag to Applications. A package installer is introduced only if required by the system extension flow (UNCONFIRMED). |
| Location | `/Applications`. A system extension must be activated from an app located in an Applications directory (Apple docs for system extensions). |
| First launch | Gatekeeper check; permission requests happen **just in time** with clear explanation: Bluetooth (usage description), and virtual device / Accessibility prompts if triggered (SEC-001). |
| Prerequisites check | App verifies macOS 15.0+ and Apple Silicon at launch; shows an unsupported-system message instead of failing silently (NFR-002). |
| Virtual device readiness | After install, the Dashboard shows the status of the virtual-device capability (available, permission needed, unavailable) per HID-001. |
| No admin script | Installation does not run shell scripts, modify system files, or install launch daemons. |

### 6.1 System extension / driver installation (only if ADR-006 selects DriverKit, or ADR-007 requires it)

| Step | Description | Notes |
|---|---|---|
| E1 | Extension bundle placed in the app at `Contents/Library/SystemExtensions`, named by bundle identifier with `.dext` | Per Apple SystemExtensions documentation |
| E2 | App submits an activation request through the SystemExtensions framework | Requires the system-extension.install entitlement |
| E3 | System prompts the user to approve in System Settings (Privacy & Security) | Exact flow UNCONFIRMED (RD-09); a restart may be needed in some cases (UNCONFIRMED) |
| E4 | App observes request result and updates the Dashboard state | Status states in HID-001 |
| E5 | Removal: deactivation request, and removal on app deletion | `systemextensionsctl list` documented for diagnosis |
| E6 | Development testing needs relaxed system protections (per Apple "Debugging and testing system extensions": SIP changes) | **Developer machines only**; never required of end users |

For the CoreHID path no system extension is installed and E1..E6 do not apply; this is the Apple-recommended path (DTS) and the default expectation pending PoC-VH-01.

## 7. Update Mechanism

| Option | Description | Status |
|---|---|---|
| U-A | Manual: user downloads a new notarised image | Always available; baseline |
| U-B | In-app "check for updates" that contacts a distribution endpoint | Conflicts with NFR-009 (local privacy) and NFR-016 (no external dependencies) unless explicit, opt-in, and free of telemetry; **not decided**; to be decided in an ADR before Beta |
| U-C | Third-party updater framework | Excluded by NFR-016 unless approved by ADR (a third-party dependency) |

Decision rule: until an ADR chooses otherwise, Stable ships with U-A only. Any in-app update check must be opt-in, transmit no user data, verify signatures, and be documented in SEC-001.

Update behaviour independent of mechanism: the app quits cleanly (virtual device removed, controller disconnected gracefully), the new version replaces the old, first launch runs data migration (section 8), the virtual device is recreated, the extension (if any) is upgraded via a new activation request with a higher version.

## 8. Data Migration

| Rule | Description |
|---|---|
| Schema versioning | Persistent schema versions are declared in DATA-001 (SwiftData, macOS 14+). Each release declares its schema version |
| Forward migration | Automatic on first launch after update, with a pre-migration backup of the store in the app container |
| Failure | On failed migration, restore backup, show error SL-DB-xxx (API-001 catalogue), keep the app usable with defaults |
| Downgrade | Not supported; older app refusing a newer schema must say so and not corrupt data |
| Profiles export | Export/import files carry their own format version (FR-PF-005, FR-PF-006) |
| Test | TP-07 and TP-11 in QA-001 exercise migration from every previous schema version using FX-STORE fixtures |

## 9. Uninstallation

| Item | Behaviour |
|---|---|
| App | User drags the app to the Trash; the virtual device disappears when the app quits; no background process remains |
| System extension | Removed by the system on app deletion (Apple docs); verified with `systemextensionsctl list` |
| User data | Profiles, calibration, known devices, diagnostics live in the app container/preferences. Documented removal steps listed; the app offers "Reset all data" in Settings. Uninstall does not silently delete user data unless the user chooses it |
| Bluetooth pairing | SwitchLink does not create persistent OS-level pairings by itself in the minimal flow (assumption pending PoC-BT-01); any OS pairing entry is removed by the user in System Settings |
| Permissions | TCC entries (Bluetooth, Accessibility if granted) remain until the user resets them in System Settings; documented |
| Verification | TP-11 checks no leftover processes, extensions or launch items |

## 10. Per-macOS-Version Compatibility Policy

| macOS | Policy | Notes |
|---|---|---|
| Earlier than 15.0 | Unsupported for the virtual device (CoreHID `HIDVirtualDevice` unavailable). SwitchLink 1.0 declares macOS 15+ as its baseline (conventions) | A DriverKit-only fallback on older systems is not planned; any change requires an ADR |
| 15.x | Supported baseline; tested per QA-001 matrix 6.1 | Point releases recorded |
| Newer major releases | Supported only after matrix 6.1 is filled for that release. Until then labelled "untested" in release notes. Apple may change virtual-device and game-controller behaviour (the Accessibility prompt behaviour is documented by DTS as possibly changing) | Each new macOS beta gets an early run of R4 regression (QA-001) |
| SwiftData | macOS 14+ (satisfied by the 15+ baseline) | |
| Hardware | Apple Silicon only (NFR-002); no Intel/Rosetta support planned | |

## 11. Release Process (checklist outline)

1. Phase gate review complete in QA-001 section 10.
2. Freeze: version and schema version set; release notes drafted with known limitations (QA-001 RC-11).
3. Build and sign (section 5), notarise, staple.
4. Clean-machine installation tests (TP-11) and TC-AC-17, TC-AC-18.
5. QA release gate (QA-001 section 9) with independent reviewer.
6. Publish to the channel; record artefact hashes and the evidence pack.
7. Post-release monitoring through user-submitted diagnostics export only (no telemetry, NFR-009).
8. Rollback: previous notarised image remains available; because downgrade is unsupported (section 8), rollback guidance is "reinstall previous version and restore the pre-migration backup".

## 12. Open Decisions

| ID | Decision | Owner | Dependency |
|---|---|---|---|
| RDEC-01 | Submit entitlement request for `com.apple.developer.hid.virtual.device` | Release Engineer | Apple Developer Program team account |
| RDEC-02 | Choose DMG vs PKG | Release Engineer | Outcome of ADR-006 |
| RDEC-03 | Update mechanism U-A/U-B | Architect | NFR-009, NFR-016 review |
| RDEC-04 | Mac App Store feasibility | Architect | PoC-VH-01 result, Accessibility behaviour |
| RDEC-05 | Distribution website/hosting | Product owner | Outside this documentation |

## Sources

| # | Source | Used for |
|---|---|---|
| 1 | https://developer.apple.com/documentation/corehid/hidvirtualdevice | CoreHID availability |
| 2 | https://developer.apple.com/forums/thread/820708 | Restricted entitlement, no development variant (Apple-authored forum) |
| 3 | https://developer.apple.com/forums/thread/840311 | Capability request entry, CoreHID vs DEXT |
| 4 | https://developer.apple.com/forums/thread/822647 | Accessibility prompt, MAS eligibility, DriverKit discouraged |
| 5 | https://developer.apple.com/documentation/hiddriverkit | DriverKit entitlements |
| 6 | https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution | Notarisation, notarytool |
| 7 | https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.device.bluetooth | Sandbox Bluetooth entitlement |
| 8 | Project research notes: research/apple-apis-notes.md | All of the above |

## Revision History

| Version | Date | Author role | Change |
|---|---|---|---|
| 1.0-draft | 2026-12-19 | Release Engineer | Initial draft; distribution provisional pending ADR-010 |
