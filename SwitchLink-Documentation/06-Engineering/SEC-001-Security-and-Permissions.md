# SEC-001 — Security and Permissions

| Field | Value |
|---|---|
| Document ID | SEC-001 |
| Title | Security, Privacy, Permissions, Entitlements and Distribution Security |
| Version | 1.0-draft |
| Status | Draft; sections 4, 5, 6, 7 and 8 are Provisional (depend on PoC-VH-01..03 and Apple entitlement approval) |
| Owner role | Security Engineer / Systems Engineer |
| Related docs | [SDD-001](../01-Architecture/SDD-001-System-Architecture.md), [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [ADR-001](../01-Architecture/ADR-001-Architecture-Decisions.md) (ADR-006, ADR-007, ADR-010), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md), [UI-001](../05-Application/UI-001-User-Interface-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md), [REL-001](../07-Operations/REL-001-Release-and-Distribution.md), [RISK-001](../07-Operations/RISK-001-Risk-Register.md), [TST-001](TST-001-Testing-Strategy.md), [QA-001](QA-001-Quality-Assurance.md), [TRACE-001](../02-Requirements/TRACE-001-Requirements-Traceability.md) |
| Validation status | Apple platform facts: taken from Apple documentation and Apple-staff forum posts as recorded in `research/apple-apis-notes.md` (class C2). Behavioural claims about entitlement approval, Accessibility prompt for gamepad descriptors and system-extension approval UI: **UNCONFIRMED** (marked inline). No item has been verified on hardware or with an Apple Developer account. |

> This document specifies security *requirements and design decisions*. It does not contain code, entitlement plist files or script text. Requirements `NFR-009` (local privacy), `NFR-015` (signing and notarization) and `NFR-016` (no external production dependencies) are defined only in [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md); section 14 shows how this document covers them. Error codes are defined only in [API-001 §9](../05-Application/API-001-Internal-Interfaces.md#9-unified-error-catalogue-error-model).

---

## 1. Purpose and Scope

SwitchLink is a native macOS application that communicates over Bluetooth Low Energy with a Nintendo Switch 2 Pro Controller and republishes it as a virtual HID gamepad. Its security surface is therefore:

1. Access to the Bluetooth radio (TCC-protected permission).
2. Creation of a virtual HID device (restricted entitlement, possibly an Accessibility permission, or a DriverKit system extension).
3. Handling of untrusted input from a wireless peripheral (parsing).
4. Local storage of user configuration, calibration and diagnostics.
5. Distribution and update integrity (signing, notarization).
6. Privacy of user and device data.

In scope: permissions, entitlements, sandboxing posture, signing/notarization, update security, local data protection, privacy, logging redaction, threat model. Out of scope: the content of the Bluetooth/HID protocols (see BLE-001, PRO-001, HID-001), release mechanics (see REL-001).

---

## 2. Security Objectives and Assets

### 2.1 Objectives

| ID | Objective | Linked requirement |
|---|---|---|
| SO-01 | SwitchLink requests only the permissions and entitlements it needs and explains each before use. | NFR-009, least privilege |
| SO-02 | All user and device data stays on the user's Mac; no network egress in 1.0, no telemetry. | NFR-009, NFR-016 |
| SO-03 | The app can only be installed in a form verifiable by macOS (signed, hardened, notarized). | NFR-015 |
| SO-04 | Malformed or hostile Bluetooth data cannot crash the app, corrupt state or escalate privileges. | NFR-008, FR-PR-005, FR-PR-006 |
| SO-05 | A compromised or misbehaving virtual-device client (any local process) cannot cause SwitchLink to perform harmful actions on the controller. | FR-VH-001..012 (API-001 SL-VH-014 handling) |
| SO-06 | Exported diagnostics never leak secrets or unnecessary identifiers. | NFR-010, section 11 |
| SO-07 | No private/undocumented APIs; no code downloaded or executed at runtime from external sources. | NFR-016, section 12 |
| SO-08 | Key material, if ever handled, is never logged and is stored with OS-provided protection. | Section 9.3 |

### 2.2 Assets

| Asset | Sensitivity | Location | Notes |
|---|---|---|---|
| Profiles, calibration, haptic presets | Low | SwiftData store, app container (DATA-001) | User-created settings |
| Known-device records (controller UUID assigned by macOS, label, firmware, optional serial) | Medium (stable device identifier / hardware serial) | SwiftData store | Serial is read from controller flash per PRO-001 (class C3); mask in UI and exclude from default exports |
| Session history (timestamps, durations, reconnect counts) | Low-Medium | SwiftData store | Local only |
| Diagnostic logs and traces | Medium (may contain device identifiers, packet content) | Memory ring buffer + files + `os.Logger` | Redaction required (section 11) |
| Pairing key material (only if the optional pairing exchange is ever enabled) | High | Keychain (proposed) | Default design does **not** perform the pairing exchange (see 9.3) |
| Virtual device channel | Medium (integrity: spoofed input to other apps) | OS HID subsystem | Anyone able to run code as the user can already inject input; entitlement gating is Apple's control |
| Signing identity and notarization credentials | Critical | Developer machine / CI secret store | Operational security (REL-001) |
| Source code and research notes | Medium | Repository | Third-party licence constraints in RISK-001 |

---

## 3. Bluetooth Permission and Info.plist

### 3.1 Platform facts

| Fact | Source | Class |
|---|---|---|
| `NSBluetoothAlwaysUsageDescription` is available on macOS 11.0+ and is **required** if the app uses Bluetooth; the string is shown in the system permission prompt. | https://developer.apple.com/documentation/bundleresources/information-property-list/nsbluetoothalwaysusagedescription | C2 |
| If the app is sandboxed, hardware Bluetooth access needs `com.apple.security.device.bluetooth` (macOS 10.7+). | https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.device.bluetooth | C2 |
| Background-scan modes (`bluetooth-central`) apply to iOS and are not applicable to macOS. | https://developer.apple.com/documentation/corebluetooth/cbcentralmanager/scanforperipherals(withservices:options:) | C2 |
| CoreBluetooth has no public API for explicit pairing/bonding, HCI access or connection-interval control (not seen in documentation reviewed). | `research/apple-apis-notes.md` §4 | C2 (absence not conclusively proven: UNCONFIRMED) |

### 3.2 Info.plist keys required

| Key | Required | Value / policy | Status |
|---|---|---|---|
| `NSBluetoothAlwaysUsageDescription` | Yes | Proposed text below | Documented requirement |
| `NSSystemExtensionUsageDescription` | Only if the DriverKit path is chosen (ADR-006) | Explains why a driver extension is installed (section 7) | Provisional; key documented in SystemExtensions docs (https://developer.apple.com/documentation/systemextensions) |
| Privacy strings for permissions SwitchLink does *not* use (camera, microphone, location, contacts…) | **Must be absent** | Least privilege | Policy |
| `LSMinimumSystemVersion` | Yes | 15.0 (CoreHID baseline; ADR-001/ADR-006) | Consistent with conventions |
| `LSApplicationCategoryType` | Optional | Utilities / Games-related (decide in REL-001) | Provisional |

Exact Info.plist authoring is an implementation task; values here are requirements.

### 3.3 Proposed Bluetooth usage description (requirement text)

> "SwitchLink uses Bluetooth to find and connect to your Nintendo Switch 2 Pro Controller, read its buttons, sticks and sensors, and send vibration feedback. Bluetooth data is processed only on your Mac."

Constraints on the string: factual, no marketing, mentions local processing, localisable. The onboarding explanation in [UI-001 §13](../05-Application/UI-001-User-Interface-Specification.md) must be consistent with this text (UI-001 PO-01: explain before prompting).

### 3.4 Permission lifecycle behaviour

| Event | Required behaviour | Error code |
|---|---|---|
| First Bluetooth use, authorisation not determined | System prompt appears (triggered by creating the central manager and starting use); app shows pre-prompt explanation | — |
| Denied or restricted | Critical blocking state for controller features with deep-link instructions to System Settings > Privacy & Security > Bluetooth; re-check on app activation | SL-BT-003 |
| Bluetooth radio off | Inline guidance; auto-resume when powered on | SL-BT-002 |
| No Bluetooth hardware | Informational dead-end | SL-BT-001 |

TCC-prompt appearance details for unsigned/ad-hoc-signed development builds are not documented in the reviewed sources: **UNCONFIRMED** (verify during PoC-BT-01).

---

## 4. App Sandbox Analysis

**Decision status: PROVISIONAL** (ADR-010). The analysis below lists constraints; the final posture is chosen after PoC-VH-01 and the entitlement approval outcome.

### 4.1 Facts

| Fact | Source |
|---|---|
| `com.apple.security.app-sandbox` exists on macOS 10.7+; Bluetooth under sandbox requires `com.apple.security.device.bluetooth` ("Hardware > Bluetooth"). | https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.device.bluetooth |
| A sandboxed app that creates a `HIDVirtualDevice` exists (forum report); Mac App Store acceptance was inconsistent (accepted for a personal account, rejected for a company account), apparently linked to the Accessibility prompt. DTS notes apps requiring Accessibility are generally not eligible for the Mac App Store. | https://developer.apple.com/forums/thread/822647 (UNCONFIRMED beyond the forum report) |
| Restricted entitlements (CoreHID virtual device, DriverKit) need a provisioning profile from a paid Apple Developer Program team. | https://developer.apple.com/forums/thread/820708 |

### 4.2 Options

| Option | Description | Pros | Cons / open questions | Status |
|---|---|---|---|---|
| S-A | Sandboxed + Developer ID distribution | Strong containment; user-selected-file access only; matches least-privilege principle | Must verify CoreHID virtual device works inside sandbox (forum says one app does); file access for import/export via user-selected entitlement; Accessibility prompt behaviour in sandbox UNCONFIRMED | Preferred target if PoC confirms |
| S-B | Non-sandboxed + Developer ID + hardened runtime + notarization | Fewer entitlement surprises, simplest for DriverKit installer flow | Larger privilege surface; weaker defence in depth | Fallback |
| S-C | Sandboxed + Mac App Store | Broadest distribution, automatic updates | Accessibility-prompt apps are generally not eligible per DTS; DriverKit/System-extension distribution through MAS has additional constraints (system extension must be MAS-distributed or notarized: https://developer.apple.com/documentation/systemextensions/installing-system-extensions-and-drivers); approval uncertain | Not planned for 1.0 (ADR-010) |

**Working decision (Provisional).** Target S-A; fall back to S-B if PoC shows sandbox conflicts. Distribute outside the Mac App Store with Developer ID signing and notarization (REL-001, ADR-010).

### 4.3 Sandbox entitlements required under S-A (candidate list)

| Entitlement | Purpose | Needed? |
|---|---|---|
| `com.apple.security.app-sandbox` | Enable sandbox | Yes (S-A) |
| `com.apple.security.device.bluetooth` | Bluetooth hardware access | Yes |
| `com.apple.security.files.user-selected.read-write` | Import/export of profiles and diagnostic bundles via open/save panels | Yes (feature requirement FR-PF-005/006, FR-BT-012 export). Entitlement name is standard App Sandbox vocabulary; not part of the research notes — verify at implementation (UNCONFIRMED here) |
| Network client/server | — | **No** (no network use in 1.0, section 10) |
| USB, camera, microphone, location, contacts, calendars, printing | — | **No** |

---

## 5. Entitlements Table

Summary of every entitlement the product may require, with decision state.

| Entitlement | Type | Required for | Needed under CoreHID path | Needed under DriverKit path | Availability / approval | Status |
|---|---|---|---|---|---|---|
| `com.apple.security.app-sandbox` | Standard | Sandbox | If S-A | If S-A (app); dext has own constraints | Self-service | Provisional (section 4) |
| `com.apple.security.device.bluetooth` | Standard (sandbox hardware) | BLE central | Yes (if sandboxed) | Yes (if sandboxed) | Self-service in Xcode capabilities (docs: macOS 10.7+) | Documented |
| `com.apple.developer.hid.virtual.device` | **Restricted** (Boolean) | Creating `HIDVirtualDevice` (CoreHID, macOS 15+) | **Yes** | No — and per DTS "does nothing inside a DEXT" | Requested via the developer portal's Capability Requests ("HID Virtual Device"); **no development variant**; approval process undocumented; paid program required | **UNCONFIRMED approval** (https://developer.apple.com/forums/thread/820708, https://developer.apple.com/forums/thread/840311) |
| `com.apple.developer.driverkit` | **Restricted**, request via Apple form | Any DriverKit extension | No | Yes (dext) | Must be requested; tied to team; one group per product; development-only variants exist per DriverKit documentation (https://developer.apple.com/documentation/driverkit/requesting-entitlements-for-driverkit-development) | UNCONFIRMED approval |
| `com.apple.developer.driverkit.transport.hid` | Restricted | HID DriverKit transport | No | Likely (per DriverKit HID docs; exact set to confirm during PoC-VH-03) | Request form | UNCONFIRMED which entitlements the virtual HID dext needs |
| `com.apple.developer.driverkit.family.hid.device` | Restricted | HID family device | No | Likely | Request form | UNCONFIRMED |
| `com.apple.developer.driverkit.family.hid.eventservice` | Restricted | HID event service | No | Possibly | Request form | UNCONFIRMED |
| `com.apple.developer.driverkit.family.hid.virtual.device` | Restricted (legacy doc page; forum reply calls the request path defunct) | Virtual HID DriverKit family | No | Candidate; viability UNCONFIRMED | Doc page references a contact/request URL; a forum reply says it is defunct | UNCONFIRMED (https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.driverkit.family.hid.virtual.device) |
| `com.apple.developer.system-extension.install` | Standard-capability entitlement (documented macOS 10.15+) | Host app installs system extensions | No | Yes (host app) | Documented capability | Provisional |
| Hardened Runtime | Signing option | Notarization prerequisite | Yes | Yes | Self-service | Required (section 8) |
| Network, USB, Apple Events, camera, microphone, JIT, library-validation exceptions | — | — | **Not requested** | **Not requested** | — | Least privilege (section 12) |

Notes:
1. `com.apple.developer.hid.virtual.device` is documented as a Boolean entitlement since macOS 10.15 with the abstract "indicates whether the driver creates a virtual HID device"; the documentation page has no further body text (https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.hid.virtual.device). It is listed under HIDDriverKit although CoreHID (macOS 15+) is where it matters to this product.
2. Restricted entitlements must be authorised by a provisioning profile; building and running a signed app that lacks them yields a failure at device creation. SwitchLink maps this to **SL-VH-002**.
3. Local-development workaround (disabling SIP/AMFI) is mentioned by Apple DTS as the only way to experiment without the entitlement; it is **not recommended** and is prohibited for any distributed build or test environment used for acceptance evidence (policy PS-04).
4. Because there is no development variant, **PoC-VH-01 cannot be completed without Apple approval or a locally weakened-security machine**. This is tracked as a project risk in RISK-001 and as a schedule dependency in ROADMAP-001.

### 5.1 Entitlement decision matrix

| Scenario | Outcome for product | Contingency |
|---|---|---|
| CoreHID entitlement approved | CoreHID path (ADR-006 preferred) | — |
| CoreHID entitlement refused/unanswered; DriverKit entitlements approved | DriverKit dext path (DTS discourages; heavier) | Document limits in HID-001 |
| Neither approved | Product ships without the virtual controller (AC-09, AC-10, AC-11 cannot be met) — per conventions such items must be documented as not verifiable, never marked complete | Reduced scope release or delay; or local-only demo build on a SIP-disabled research machine (not distributable) |
| Approved but GameController ignores virtual device (expected) | Works only with IOKit/CoreHID-based consumers (SDL IOKit backend, possibly Steam: UNCONFIRMED) | Documented compatibility notes in UI (SL-VH-008) |

---

## 6. Accessibility (TCC) Prompt Finding

| Item | Content |
|---|---|
| Finding | Creating a `HIDVirtualDevice` triggers the macOS **Accessibility** permission prompt (TCC). Apple DTS says this is tied to keyboard/mouse/touchpad-type virtual devices rather than general HID, and "may change". Whether a gamepad-only descriptor avoids the prompt is **UNCONFIRMED**. |
| Source | Apple Developer Forums, https://developer.apple.com/forums/thread/822647 (Apple-staff reply; not official documentation) |
| Consequence for Mac App Store | DTS states apps requiring Accessibility are generally not eligible for the Mac App Store; one sandboxed app using the API was accepted on a personal account and rejected on a company account. |
| Security consequence | If Accessibility is granted, the app gains the ability (via other APIs) to observe/control other apps. SwitchLink must **not** use that capability: no use of Accessibility APIs, event taps, or screen reading. The permission is requested only because the OS conflates virtual HID creation with it. This must be disclosed to the user in onboarding text (UI-001 §13 step 6a). |
| Design decisions | (a) Avoid keyboard/mouse usage pages in the report descriptor: the descriptor is gamepad-only (HID-001). (b) Detect and report the prompt state through `VirtualHIDManager.checkAvailability` (API-001 §4.8) → **SL-VH-006**. (c) PoC-VH-01 must record whether the prompt appears for the final descriptor and under which sandbox posture. (d) If the prompt is required, Mac App Store distribution is dropped (already the working decision). |
| Test | TC-VH-001 variants in [TST-001](TST-001-Testing-Strategy.md) record prompt appearance; QA-001 documents the outcome. |
| Validation status | UNCONFIRMED until PoC-VH-01. |

---

## 7. DriverKit and System Extensions (alternative path)

**Status: PROVISIONAL.** Used only if ADR-006 selects DriverKit or CoreHID proves insufficient (PoC-VH-01/02/03).

### 7.1 Facts

| Fact | Source |
|---|---|
| HIDDriverKit: macOS 10.15+/DriverKit 19.0+, C++ classes; `IOUserHIDDevice` is the provider object; a driver supplies device description and report descriptor and is matched through `IOKitPersonalities`; packaged inside an app that installs it through SystemExtensions. | https://developer.apple.com/documentation/hiddriverkit/iouserhiddevice |
| System extension lives in `Contents/Library/SystemExtensions`, file name = bundle identifier + `.dext`, same Team ID as the app; must be Mac App Store distributed or notarized; the app must reside in an Applications folder; activation via an `OSSystemExtensionRequest` submitted to the manager; removed when the app is deleted. | https://developer.apple.com/documentation/systemextensions/installing-system-extensions-and-drivers |
| Host app needs `com.apple.developer.system-extension.install`; Info.plist key `NSSystemExtensionUsageDescription`. | https://developer.apple.com/documentation/systemextensions |
| DriverKit entitlements are requested from Apple, tied to a team and must be one group per product; local testing needs SIP-related relaxation. | https://developer.apple.com/documentation/driverkit/requesting-entitlements-for-driverkit-development |
| DTS is "pretty actively against" DriverKit for a virtual device and recommends CoreHID. | https://developer.apple.com/forums/thread/822647 |
| User approval flow in System Settings (Privacy & Security): not verified in the reviewed pages. | **UNCONFIRMED** |

### 7.2 Security implications of the DriverKit path

| Aspect | Implication | Control |
|---|---|---|
| Privilege | The dext runs in a separate process with its own entitlements but is system-managed; bugs have wider impact | Keep dext minimal: expose a descriptor and forward reports; no parsing of untrusted Bluetooth data inside the dext (parsing remains in the app) |
| IPC (app ↔ dext) | A local channel carrying input state; other local processes might try to talk to it | Authenticate peer (code-signature requirement) or restrict to the app; mechanism PROVISIONAL (HID-001) |
| Installation | Requires user approval, app in /Applications, same Team ID | UI onboarding (UI-001 §13); SL-VH-011/012 |
| Update | dext replacement is mediated by system-extension activation requests | REL-001 |
| Removal | Removed on app deletion | Document in Settings > Privacy & Data; no stray files |
| Attack surface on removal/leftover | Orphaned virtual devices after crash | Startup cleanup (SL-VH-015) |

---

## 8. Signing, Notarization and Updates

### 8.1 Signing and notarization (NFR-015)

| Item | Requirement | Source |
|---|---|---|
| Developer ID signing with Hardened Runtime | Mandatory for distributed builds | Apple notarization requirement (hardened runtime requirement: UNCONFIRMED in the specific page read; the notarization page was read, the Developer ID signing page was not) |
| Notarization | Required for Developer ID software built after June 1, 2019 (macOS 10.15+); use `notarytool` (`altool`/Xcode 13 notarization closed 2023-11-01) | https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution |
| Stapling | Staple the ticket to the distributed artefact (app, disk image or pkg) | Same source |
| Provisioning profile | Needed for restricted entitlements (CoreHID virtual device / DriverKit) | https://developer.apple.com/forums/thread/820708 |
| Verification | Release gate: Gatekeeper assessment and stapler validation pass on a clean Mac; evidence stored in QA-001 | AC-17, TC-NFR-015 |
| Secrets | Signing certificates and notarization credentials never stored in the repository; CI uses the platform secret store; manual releases use the developer keychain | Operational policy |
| Reproducibility | Release build from a tagged commit; build metadata embedded; SBOM is not required but dependency list is (NFR-016) | REL-001 |

### 8.2 Update strategy (Provisional)

| Option | Security properties | Constraint | Status |
|---|---|---|---|
| U-1 Manual download of a new notarized build | No in-app network code; user verifies via Gatekeeper | Violates nothing; simplest; consistent with "no network in 1.0" | **Default for 1.0** |
| U-2 In-app update framework | Needs network client entitlement, signature verification of updates, an external dependency | Conflicts with NFR-016 (no external production dependencies) unless built in-house; adds attack surface | Deferred; decision in REL-001/ADR-010 |
| U-3 Mac App Store updates | Managed by Apple | MAS not planned (section 4) | Not applicable |

Rule: if an update mechanism is ever added, updates must be signature-verified and fetched over TLS; no unsigned code is ever executed; the update check must be opt-in and send no user data (section 10).

### 8.3 Build and supply-chain controls

| Control | Description |
|---|---|
| SC-01 | No third-party production dependencies (NFR-016). Apple frameworks only. |
| SC-02 | Development tools (linters, test helpers) are dev-only and never shipped. |
| SC-03 | Community protocol research is *cited, not copied*: the ndeadly repository carries no licence file; Switch2Bridge/Joycon2forMac are MIT, SDL is zlib (notes §12). Legal review item in RISK-001. |
| SC-04 | Pairing key samples from community documents are never embedded in the product. |
| SC-05 | Dependency inventory (even if empty) and entitlement list reviewed at each release (REL-001 checklist). |

---

## 9. Local Storage and Data Protection

### 9.1 Storage locations

| Data | Store | Protection | Notes |
|---|---|---|---|
| Profiles, calibration, haptic presets, known devices, session history | SwiftData store in the app container (DATA-001; macOS 14+) | macOS file permissions (user-only); FileVault protects at rest if enabled (not controlled by app) | Backup/Time Machine inclusion is a data-policy decision in DATA-001 |
| Preferences | `UserDefaults` | User-only | No secrets stored here |
| Diagnostic logs | `os.Logger` (system log) and an app-managed log directory | Redaction before writing (section 11); capped size and age | Default retention in Settings |
| Raw traces | Memory/temporary files, only when user starts capture | Cleared on stop/quit unless exported; default off | Warns user (UI-001 §5.8) |
| Exports (profiles, diagnostics) | User-selected location | User responsibility after export | Via open/save panels |
| Secrets | Keychain, only if ever needed (9.3) | Keychain access control | Not needed by default |

### 9.2 Data handling rules

| Rule | Statement |
|---|---|
| DS-01 | Never write to locations outside the app container, user-selected files and standard logging. |
| DS-02 | Serial number and hardware identifiers: stored only if needed for known-device matching; masked in UI by default (UI-001 UI-R06); excluded from default diagnostic exports. |
| DS-03 | The CoreBluetooth peripheral identifier is an OS-assigned UUID local to the host; it is stored for reconnection but redacted (hashed or truncated) in exports. |
| DS-04 | Store versioning and migration failures never delete user data silently; a backup copy is kept before migration (SL-DB-002). |
| DS-05 | "Reset all data" removes the store, preferences and logs, and requires confirmation (UI-001 §5.7). |
| DS-06 | Imported profile files are untrusted input: validated against schema and ranges, size-limited, never executed (SL-DB-005, SL-DB-008, SL-DB-010). |

### 9.3 Key material (conditional)

The community research documents an optional custom pairing exchange (command 0x15) that derives a long-term key from two exchanged 16-byte values, and states that pairing is **optional** for streaming input to a PC/Mac and required only for console reconnect/wake (PRO-001, notes §4; class C3, byte-order ambiguity unresolved, contradiction C8).

| Decision | Statement | Status |
|---|---|---|
| KM-01 | SwitchLink 1.0 does **not** perform the pairing exchange by default (`ProtocolEngine.initialize` pairing policy default: off; API-001 §4.2, SL-PR-013). | Provisional pending PoC-BT-01 |
| KM-02 | If an exchange is ever enabled, any derived key is stored only in the Keychain, never in the SwiftData store, defaults or logs. | Design |
| KM-03 | Logs record the *step* and *status* of the exchange, never the exchanged values (SL-PR-013 "no key material logged"). | Design |
| KM-04 | Sample key bytes from community documents are not embedded in code, tests, fixtures or documentation. | Policy (this document honours it) |
| KM-05 | Link-layer encryption behaviour is unknown (NOT FOUND); SwitchLink assumes the radio link may be unencrypted and treats all received data as untrusted (section 13, tampering/spoofing). | Assumption |

---

## 10. Privacy

Covers `NFR-009` (local privacy).

| ID | Statement |
|---|---|
| PV-01 | **Local-only.** All processing and storage occurs on the user's Mac. The 1.0 build requests no network entitlement and performs no network connections. |
| PV-02 | **No telemetry, analytics, crash-report upload or advertising identifiers.** Crash information, if any, remains local (system-generated crash logs stay under system control). |
| PV-03 | No account, sign-in or cloud synchronisation. |
| PV-04 | Data minimisation: store only what features need (profiles, calibration, known devices, local history). |
| PV-05 | Transparency: Settings > Privacy & Data states what is stored and where, and offers "Export my data" and "Reset all data". |
| PV-06 | The app does not read other apps' input, screen content or files. The virtual device is output-only toward the OS: SwitchLink publishes controller state; it does not monitor other apps' use of it beyond Set/Get Report requests addressed to the virtual device (API-001 SL-VH-014). |
| PV-07 | Third-party sharing: none. Diagnostic exports are shared only by explicit user action. |
| PV-08 | App Store privacy "nutrition label"/privacy manifest, if required by the chosen distribution channel, must state "no data collected". Applicability to Developer ID distribution: UNCONFIRMED (REL-001). |
| PV-09 | Children's data: the app collects no personal data and has no accounts (applicability statement only). |

Verification: static check that no networking APIs/entitlements are present in the shipped binary (QA-001 release checklist), and a runtime check that the app generates no outbound traffic during a standard session (TC-NFR-009 in TST-001).

---

## 11. Log Export and Redaction

Covers `NFR-010` (structured logs) from the privacy perspective; log structure is owned by API-001 §3 (`DiagnosticEvent`).

### 11.1 Classification of fields

| Field | Class | Default in export | Redaction method |
|---|---|---|---|
| Timestamp, subsystem, severity, SL code, event kind | Public | Included | — |
| Firmware version, firmware type | Public-technical | Included | — |
| Controller VID/PID (observed) | Public-technical | Included | — |
| Peripheral UUID (OS-assigned) | Device identifier | Included as truncated hash | Salted hash (salt per export) |
| Controller serial number | Hardware identifier | **Excluded** | Replaced by token `[SERIAL-REDACTED]` |
| Host BD address, controller BD address (if ever visible) | Hardware identifier | **Excluded** | Token |
| Raw packet bytes | Potentially sensitive | **Excluded** unless "include raw traces" explicitly enabled; truncated if included | Token / truncation |
| Pairing exchange values, keys | Secret | **Never exported or logged** | Not recorded at all (KM-03) |
| File system paths, user name, Mac hostname | Personal | **Excluded** | Replace home directory with `~`, strip host name |
| Profile names/labels given by the user | Personal-ish | Excluded by default | Token or generic label |
| Free-text user input | Personal | Excluded | — |

### 11.2 Export procedure rules

| Rule | Statement |
|---|---|
| LX-01 | Export is **user-initiated** only, saved to a user-chosen location via the standard save panel (works under the sandbox user-selected-file entitlement). |
| LX-02 | Redaction occurs **before** data is written to the export bundle (not after); if a redaction rule fails, the export is blocked (SL-SY-012). |
| LX-03 | The export dialog shows a preview of included categories and counts; raw traces are opt-in per export with a warning. |
| LX-04 | Redaction rules are versioned and listed in the bundle manifest. |
| LX-05 | `os.Logger` messages use privacy-aware formatting for dynamic values (private by default for identifiers); static message text only for sensitive categories. Exact formatting is an implementation detail verified in code review. |
| LX-06 | Retention: ring buffer in memory; on-disk logs capped by size and age (defaults in DATA-001/Settings); clearing logs from the UI removes files. |
| LX-07 | The bundle never includes the SwiftData store itself. |

---

## 12. Least Privilege and Platform Compliance

| ID | Rule | Verification |
|---|---|---|
| LP-01 | No private APIs or undocumented system interfaces anywhere (CoreBluetooth, CoreHID, GameController, SystemExtensions only through public documentation). `IOHIDUserDevice` (IOKit) is **not** used (no public documentation reachable in research; Apple states faking controllers this way "may be technically possible" but is unsupported: https://developer.apple.com/forums/thread/812774). | Code review checklist; static symbol audit in QA-001 |
| LP-02 | No SIP/AMFI weakening is required for any user. | Release criterion |
| LP-03 | Request only entitlements in section 5 that the chosen path requires. | Entitlement diff check at release |
| LP-04 | No Accessibility API use (section 6), no event taps, no screen recording, no input monitoring, no full-disk access, no automation (Apple Events). | Static check |
| LP-05 | No network entitlements or code in 1.0. | Static + runtime check (PV-01) |
| LP-06 | No code generation/JIT/dynamic code loading; no disabling library validation. | Hardened runtime config check |
| LP-07 | No external runtime (Node, Python, Electron, bridges): NFR-016 and brief. | Dependency inventory |
| LP-08 | Background execution limited to the app's own process lifetime and optional login item (user opt-in, Settings). | UI-001 §5.7 |
| LP-09 | Per-feature permission gating: features dependent on a missing permission degrade; only Bluetooth denial blocks controller functions (UI-001 PO-02/PO-03). | TC-NFR tests |

---

## 13. Threat Model

### 13.1 System context and trust boundaries

```mermaid
flowchart LR
  subgraph External["Untrusted / external"]
    CTRL[Controller\n(BLE peripheral, firmware varies)]
    OTHER[Other BLE devices\nin range]
    GAME[Game/emulator processes\n(HID clients)]
    FILES[Imported profile files]
    USER[User]
  end
  subgraph Host["User's Mac - trust boundary: SwitchLink process"]
    BT[BluetoothManager]
    PE[ProtocolEngine\nparsers]
    ENG[Input/Motion/Haptics]
    VH[VirtualHIDManager]
    PM[ProfileManager\nSwiftData store]
    DM[DiagnosticsManager\nlogs]
  end
  subgraph OS["macOS (trusted platform)"]
    TCC[TCC permissions]
    HIDSYS[HID subsystem]
    SYSEXT[System extension manager]
  end
  CTRL -- BLE notifications --> BT
  OTHER -. advertisements / spoofed identity .-> BT
  BT --> PE --> ENG --> VH
  VH --> HIDSYS --> GAME
  GAME -- Set/Get Report --> VH
  FILES --> PM
  USER --> PM
  ENG --> DM
  TCC -.gates.-> BT
  TCC -.gates.-> VH
  SYSEXT -.alt path.-> VH
```

Trust boundary crossings (TB): TB-1 BLE radio ↔ BluetoothManager; TB-2 virtual device ↔ OS/HID clients; TB-3 files ↔ ProfileManager; TB-4 app ↔ system extension (DriverKit path); TB-5 diagnostics export ↔ outside world.

### 13.2 STRIDE analysis

| ID | STRIDE | Boundary | Threat | Impact | Likelihood (qualitative) | Mitigation | Residual / notes |
|---|---|---|---|---|---|---|---|
| T-01 | Spoofing | TB-1 | A nearby device advertises a forged Switch 2 Pro identity (company ID / VID / PID bytes are plain data; contradiction C1 shows identity data is inconsistent) so SwitchLink connects to a malicious peripheral | Parsing of attacker-controlled data; injected input into the OS via the virtual device | Low-Medium | Identity verdict with evidence (BLE-001); require user selection among candidates (SL-DV-010); "rejected" devices not connectable by default (SL-BT-005); full parser hardening (T-04); user sees which device is connected | Cannot cryptographically authenticate the controller: link encryption unknown (KM-05) |
| T-02 | Spoofing | TB-2 | Another process impersonates the SwitchLink virtual device or a stale device with the same identity | Games read wrong input | Low | Startup cleanup (SL-VH-015); stable identity properties (HID-001) | OS-level limitation |
| T-03 | Tampering | TB-1 | Radio-level modification or injection of notifications (link unencrypted/unknown) | Wrong inputs, crashes | Low | Treat as untrusted; validate lengths and counters (FR-PR-005/006, SL-PR-004..006); sanity-check calibrated ranges | Cannot detect semantic tampering without link authentication |
| T-04 | Tampering / Elevation | TB-1 | Malformed packets exploit parser bugs (buffer handling) | Crash or memory corruption | Medium (any parser) | Memory-safe Swift; bounds-checked parsing; fuzz testing of parsers (TST-001); strict length checks before field extraction; no unsafe pointer parsing without review | Residual: unsafe APIs excluded by policy |
| T-05 | Tampering | TB-3 | Malicious imported profile with extreme values or oversized file | Crash, DoS, harmful haptic intensities | Low-Medium | Schema + range validation (SL-DB-005/008/010), size limits, safety clamp for haptics (SL-HA-004), never execute content | — |
| T-06 | Tampering | Local FS | Local malware modifies the SwiftData store/preferences | Altered settings | Low | OS file permissions; validation on load (SL-DB-012/013); sandbox container | Local malware as the user can do equivalent harm anyway |
| T-07 | Repudiation | Logs | No evidence of what happened during a malfunction | Hard to support | Low | Structured logs with event ids and timestamps (NFR-010); local retention | Logs are local and not tamper-proof (acceptable) |
| T-08 | Information disclosure | TB-5 | Diagnostic export leaks serials, UUIDs, paths, key material | Privacy loss | Medium | Redaction before write, export preview, block on failure (section 11); keys never logged | — |
| T-09 | Information disclosure | Store/Logs | Sensitive data readable by other local users/processes | Privacy | Low | App container permissions; minimal data (PV-04) | — |
| T-10 | Information disclosure | Virtual device | Virtual device reports expose more than controller state (e.g. motion, battery) to any local HID client | Minor | Low | Report descriptor limited to needed controls (HID-001); no secrets in reports | Any HID client can read input: inherent to virtual HID |
| T-11 | Denial of service | TB-1 | Flooding notifications / advertisement floods | UI freeze, high CPU | Medium | Bounded buffers, drop-oldest with counters (API-001 §6); rate-limited logging; non-blocking UI (NFR-003) | — |
| T-12 | Denial of service | TB-2 | A HID client floods Set Report requests | CPU, haptic abuse | Low | Rate-limit and validate incoming reports; haptic safety cap; interrupt on disconnect (SL-VH-014, SL-HA-004, SL-HA-012) | — |
| T-13 | Denial of service | TB-1 | Out-of-range or interference disconnect loop | Reconnect storm | Medium | Backoff with budget (SL-BT-013); user-visible state | — |
| T-14 | Elevation of privilege | TB-4 | Another local process connects to the DriverKit extension IPC and injects input | Input injection | Low (DriverKit path only) | Restrict peer by code-signature requirement; minimal dext surface (section 7.2) | Mechanism PROVISIONAL |
| T-15 | Elevation of privilege | TB-2 | Accessibility permission granted for the virtual device is abused by SwitchLink code (or a future bug) | Broad system observation | Low | No Accessibility API usage (LP-04); code review gate; disclosure to user (section 6) | Permission scope is OS-defined |
| T-16 | Elevation of privilege | Supply chain | Malicious dependency or tampered build | Full compromise | Low | No third-party production deps (SC-01), signed/notarized builds (8.1), CI secret hygiene | — |
| T-17 | Tampering | Updates | Malicious update | Full compromise | Low | No auto-update in 1.0 (U-1); any future mechanism signature-verified over TLS (8.2) | — |
| T-18 | Safety | Haptics | Excessive/continuous rumble damages comfort/hardware (community code caps amplitude as "can get so strong it might be dangerous"; C3, USB) | Physical discomfort / controller wear | Medium (if unclamped) | Hard amplitude cap, maximum continuous duration, `silenceAll` on disconnect/quit, stuck-rumble watchdog (SL-HA-004, SL-HA-012) | Cap values pending PoC-HA-01 |
| T-19 | Tampering / Safety | TB-1 | Application writes to flash or issues firmware-update commands, risking bricking (community notes: bad command 0x0D can brick early firmware; flash writes below a threshold are rejected) | Permanent device damage | Low (only if app sends such commands) | **Command allow-list**: ProtocolEngine only sends commands listed in PRO-001 as permitted; no flash write, no firmware update, no unknown-command fuzzing in the product build (SL-PR-009 guards); fuzzing only in lab builds | Allow-list contents owned by PRO-001 |
| T-20 | Spoofing | TB-1 | Pairing exchange used with attacker device | Key compromise | Low | Pairing off by default (KM-01); keys in Keychain if ever enabled | — |

### 13.3 Abuse cases summarised

| Abuse case | Primary controls |
|---|---|
| Rogue BLE device impersonating the controller | T-01, T-04, T-03 |
| Malicious profile shared online | T-05 |
| Leaky bug report | T-08, section 11 |
| Persistent stuck input/rumble after crash | T-18, API-001 CS-06 (cancellation leaves hardware safe), startup cleanup |
| Brick the controller through a faulty command | T-19 (allow-list) |

---

## 14. Requirement Coverage

| Requirement | Statement (summary; authoritative text in SRS-001) | How this document covers it | Verification (TST-001 IDs) |
|---|---|---|---|
| **NFR-009** Local privacy | User data and processing remain local | PV-01..PV-09 (no network, no telemetry, minimal data), section 9 (storage), section 11 (redaction), LP-05 | TC-NFR-009: static entitlement/network-API audit; runtime traffic check during standard session; export redaction tests |
| **NFR-015** Signing and notarization | Distributed builds are signed and notarized | Section 8.1 (Developer ID, Hardened Runtime, `notarytool`, stapling, restricted-entitlement provisioning), 8.3 supply chain, REL-001 pipeline | TC-NFR-015 / TC-AC-17: Gatekeeper and stapler validation on a clean machine |
| **NFR-016** No external production dependencies | Only Apple platform frameworks in production | SC-01..SC-05, LP-07, section 8.2 (no update framework in 1.0), section 12 (no private APIs, no bridges) | TC-NFR-016: dependency inventory review; binary linkage audit |
| Related: NFR-010 structured logs | Structured, useful, safe logs | Section 11 | TC-NFR-010 |
| Related: NFR-001 native architecture | 100% native Apple | LP-01, LP-07 | TC-NFR-001 |
| Related: AC-17, AC-18 | Signing/notarization; no bridge software | Sections 8, 12 | TC-AC-17, TC-AC-18 |
| Related: FR-VH-001..012 | Virtual device | Sections 5, 6, 7 (entitlement/permission preconditions) | TC-VH-* |
| Related: FR-BT-001..012 | Bluetooth | Section 3 | TC-BT-* |

Items that cannot be verified because they depend on Apple approval (restricted entitlement) must be recorded as *not verifiable* in QA-001, not marked complete.

### 14.1 Error code mapping (security-relevant)

| Condition | Code (API-001 §9) |
|---|---|
| Bluetooth permission denied | SL-BT-003 |
| Link drops during security setup | SL-BT-015 |
| Pairing exchange failure / skipped | SL-PR-013 |
| Entitlement missing/not approved | SL-VH-002 |
| Accessibility permission | SL-VH-006 |
| System extension pending / failed | SL-VH-011 / SL-VH-012 |
| Unsupported macOS | SL-VH-013, SL-SY-001 |
| Redaction failure | SL-SY-012 |
| Export failure | SL-SY-007 |
| Invalid import | SL-DB-005, SL-DB-008, SL-DB-010 |

---

## 15. Security Policies (summary checklist for release)

| ID | Policy | Owner role |
|---|---|---|
| PS-01 | Entitlements in the shipped build equal section 5 list for the chosen path; diff reviewed | Release Engineer |
| PS-02 | No network entitlement or networking symbols in the shipped binary | QA |
| PS-03 | Info.plist contains only the usage descriptions required (section 3.2) | Release Engineer |
| PS-04 | Acceptance evidence is never collected on a machine with SIP/AMFI weakened, except explicitly labelled research PoCs | QA |
| PS-05 | Parsers are fuzzed (lab build) before each minor release | Test Engineer |
| PS-06 | Command allow-list reviewed against PRO-001 | Protocol Engineer |
| PS-07 | Redaction rules tested with seeded sensitive values | Test Engineer |
| PS-08 | Third-party research attribution and licensing verified | Product Owner |
| PS-09 | Notarization, stapling and Gatekeeper check recorded | Release Engineer |

## 16. Open Items

| ID | Item | Resolved by |
|---|---|---|
| SX-01 | Approval path, timeline and conditions for `com.apple.developer.hid.virtual.device` | Apple Developer Program request; PoC-VH-01; ADR-010 |
| SX-02 | Does a gamepad-only descriptor trigger the Accessibility prompt? | PoC-VH-01 |
| SX-03 | Does CoreHID virtual device work in an App Sandbox with the required entitlements? | PoC-VH-01 |
| SX-04 | Exact DriverKit entitlement set for a virtual HID dext | PoC-VH-03, Apple request form |
| SX-05 | System extension approval UI and TCC behaviour | PoC-VH-03 |
| SX-06 | Does CoreBluetooth ever initiate SMP/pairing (which drops the link per community notes)? | PoC-BT-01 |
| SX-07 | Whether `com.apple.security.files.user-selected.read-write` and other sandbox entitlements suffice for import/export | Implementation |
| SX-08 | Privacy manifest/nutrition label obligations for Developer ID distribution | REL-001 |
| SX-09 | Legal/licensing review of community research references | RISK-001 |

---

## Sources

| # | Source | URL |
|---|---|---|
| 1 | `NSBluetoothAlwaysUsageDescription` | https://developer.apple.com/documentation/bundleresources/information-property-list/nsbluetoothalwaysusagedescription |
| 2 | `com.apple.security.device.bluetooth` | https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.device.bluetooth |
| 3 | `com.apple.developer.hid.virtual.device` | https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.hid.virtual.device |
| 4 | `com.apple.developer.driverkit.family.hid.virtual.device` | https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.driverkit.family.hid.virtual.device |
| 5 | Requesting entitlements for DriverKit development | https://developer.apple.com/documentation/driverkit/requesting-entitlements-for-driverkit-development |
| 6 | HIDDriverKit / `IOUserHIDDevice` | https://developer.apple.com/documentation/hiddriverkit/iouserhiddevice |
| 7 | SystemExtensions | https://developer.apple.com/documentation/systemextensions |
| 8 | Installing system extensions and drivers | https://developer.apple.com/documentation/systemextensions/installing-system-extensions-and-drivers |
| 9 | CoreHID `HIDVirtualDevice` | https://developer.apple.com/documentation/corehid/hidvirtualdevice |
| 10 | Notarizing macOS software before distribution | https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution |
| 11 | Apple forum: CoreHID/DriverKit restricted entitlements (DTS) | https://developer.apple.com/forums/thread/820708 |
| 12 | Apple forum: capability request entry for HID Virtual Device | https://developer.apple.com/forums/thread/840311 |
| 13 | Apple forum: Accessibility prompt for HIDVirtualDevice | https://developer.apple.com/forums/thread/822647 |
| 14 | Apple forum: GameController ignores virtual HID; unsupported IOHIDUserDevice route | https://developer.apple.com/forums/thread/812774 |
| 15 | CoreBluetooth `scanForPeripherals(withServices:options:)` | https://developer.apple.com/documentation/corebluetooth/cbcentralmanager/scanforperipherals(withservices:options:) |
| 16 | Community protocol research (pairing, commands, flash; unlicensed — cited only) | https://github.com/ndeadly/switch2_controller_research |
| 17 | SDL hidapi Switch 2 driver (rumble amplitude cap observation; zlib) | https://raw.githubusercontent.com/libsdl-org/SDL/main/src/joystick/hidapi/SDL_hidapi_switch2.c |
| 18 | Switch2Bridge (no pairing required claim; MIT) | https://github.com/aureliendesert/switch2bridge-macos |
| 19 | Internal research notes | `research/apple-apis-notes.md`, `research/nintendo-protocol-notes.md` |

## Revision History

| Version | Date | Author role | Change |
|---|---|---|---|
| 1.0-draft | 2026-12-19 | Security Engineer | Initial draft: Bluetooth permission, entitlements, sandbox analysis, Accessibility finding, DriverKit/system extension, signing/notarization/updates, storage, privacy, redaction, least privilege, STRIDE threat model, NFR-009/015/016 coverage. |
