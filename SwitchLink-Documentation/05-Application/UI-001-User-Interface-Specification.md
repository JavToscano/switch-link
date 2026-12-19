# UI-001 — User Interface Specification

| Field | Value |
|---|---|
| Document ID | UI-001 |
| Title | User Interface Specification (SwiftUI, macOS) |
| Version | 1.0-draft |
| Status | Draft; permission onboarding for virtual-device features is Provisional (pending PoC-VH-01..03) |
| Owner role | UX/UI Architect |
| Related docs | [SDD-001](../01-Architecture/SDD-001-System-Architecture.md), [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [API-001](API-001-Internal-Interfaces.md), [DATA-001](DATA-001-Data-Architecture.md), [INP-001](../04-Subsystems/INP-001-Input-Engine-Specification.md), [MOT-001](../04-Subsystems/MOT-001-Motion-Engine-Specification.md), [HAP-001](../04-Subsystems/HAP-001-Haptics-Engine-Specification.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md), [PERF-001](../06-Engineering/PERF-001-Performance-Specification.md), [TST-001](../06-Engineering/TST-001-Testing-Strategy.md), [TRACE-001](../02-Requirements/TRACE-001-Requirements-Traceability.md) |
| Validation status | Design specification only; no usability testing performed. Items referring to OS behaviour (permission dialogs, Accessibility prompt, system extension approval) are UNCONFIRMED where marked. |

> Scope: this document specifies what the interface shows and how it behaves. It does not contain view code. All hardware access happens through `ControllerSession` streams and operations defined in [API-001](API-001-Internal-Interfaces.md); **the UI never touches hardware directly** (IP-01). All user-facing error text comes from the "User message" column of the unified error catalogue, [API-001 §9](API-001-Internal-Interfaces.md#9-unified-error-catalogue-error-model). Requirement IDs are defined only in [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md).

---

## 1. Design Goals

| ID | Goal | Rationale |
|---|---|---|
| UG-01 | Feels like a native macOS app (sidebar navigation, standard menus, toolbar, system fonts, SF Symbols, standard controls) | ADR-002 (SwiftUI), NFR-001 |
| UG-02 | Dark-first, modern appearance that is fully correct in Light mode and follows the system appearance | Product brief |
| UG-03 | The main window never blocks on hardware or persistence; every long operation shows progress and is cancellable | NFR-003 |
| UG-04 | Real-time visualisations (Input Tester, Motion Lab) hold 60 FPS **target** on Apple Silicon (not verified until TC-NFR-003 / PERF-001 measurements) | Other targets (conventions) |
| UG-05 | Honest status: unknown/unsupported capabilities are shown as such (e.g. "Battery level: unavailable"), never fabricated | API-001 IP-07, FR-DV-001 |
| UG-06 | Errors are specific, actionable and carry the SL code in an expandable "Details" row | API-001 §9 |
| UG-07 | Fully usable with keyboard and VoiceOver | Section 12 |
| UG-08 | Progressive disclosure: simple defaults on Dashboard, advanced controls inside tools | Usability |

---

## 2. Design Language

| Aspect | Specification |
|---|---|
| Appearance | System appearance driven. Dark theme is the reference design; Light theme must be verified on every screen. No custom hard-coded colours for text/background: use semantic system colours; define a small **accent palette** (primary accent, success, warning, error, info) as named colour sets with light/dark variants and verified contrast (section 12). |
| Materials | Sidebar uses the system sidebar material; content area uses window background; cards use grouped-surface style with subtle borders in Dark mode. |
| Typography | System font (SF) with Dynamic-type-like scaling via standard text styles; monospaced digits for live numeric readouts to prevent layout jitter. |
| Iconography | SF Symbols exclusively for UI chrome. Controller artwork (stylised Pro Controller outline) is a custom vector asset; must not copy Nintendo trademarked artwork (see legal note in RISK-001, licensing/branding). |
| Spacing | 8-pt grid; card padding 16; section spacing 24. |
| Corner radius | Consistent 10 pt for cards, 6 pt for controls (design value; adjustable at implementation). |
| Motion | Short, purposeful animations (state transitions, connection progress). Respect "Reduce Motion". Real-time visuals are not animated by interpolation that adds latency; they render the latest state. |
| Density | Comfortable default; compact option for Diagnostics tables. |
| Status colours | Never rely on colour alone: every status has an icon and text label (section 12). |
| Localisation | UI strings externalised; English is the source language (1.0). Additional languages are out of scope for 1.0 unless SRS states otherwise. |

### 2.1 Colour roles

| Role | Dark | Light | Used for |
|---|---|---|---|
| Surface / Elevated surface | System | System | Window, cards |
| Accent | Brand accent (TBD in design pass) | Same hue, adjusted | Primary actions, selection |
| Success | Green family | Darker green | Connected, ready |
| Warning | Amber family | Darker amber | Degraded, drift, reconnecting |
| Error | Red family | Darker red | Failed, critical |
| Info | Blue/neutral | Neutral | Informational notices |
| Live-signal colours | Distinct hues for LX/LY/RX/RY, accel x/y/z, gyro x/y/z | Adjusted | Plots; each also has a pattern/label for colour-blind users |

Exact hex values are intentionally not fixed here (to be defined in the visual design pass, with contrast verification per section 12).

---

## 3. Application Structure and Navigation

### 3.1 Window model

| Window / scene | Purpose | Notes |
|---|---|---|
| Main window | Sidebar + detail content | Single main window; restores last selected section |
| Settings window | Standard macOS Settings window (Cmd+,) | The sidebar entry and the macOS Settings menu item show the same view (single source of truth) — see decision UD-01 |
| Menu bar item | Quick status and actions (section 11) | Optional (user can hide) |
| Onboarding sheet | First-run and permission guidance | Modal sheet over main window |
| Haptics/Calibration wizards | Task sheets | Sheet with cancel |

**UD-01 (design decision, Draft).** There is one Settings view. It is shown in the main window under the "Settings" sidebar entry; the standard "Settings…" menu command (Cmd+,) navigates to that entry. Rationale: avoids two divergent implementations.

### 3.2 Sidebar

| Order | Item | SF Symbol (suggested) | Badge |
|---|---|---|---|
| 1 | Dashboard | `gauge` / `rectangle.grid.2x2` | Session status dot |
| 2 | Device Manager | `gamecontroller` | Count of discovered devices |
| 3 | Input Tester | `slider.horizontal.3` | — |
| 4 | Motion Lab | `gyroscope` | — |
| 5 | Haptics Studio | `waveform` | — |
| 6 | Profiles | `person.crop.rectangle.stack` | Active profile name (tooltip) |
| 7 | Diagnostics | `stethoscope` | Warning/error count |
| 8 | Settings | `gearshape` | Setup-required dot if permissions missing |

(Settings placed last; spec list in the brief orders it before Diagnostics, but macOS convention places Settings last — design decision UD-02, trivial to swap.)

### 3.3 Navigation model

```mermaid
flowchart LR
  SB[Sidebar] --> DASH[Dashboard]
  SB --> DEV[Device Manager]
  SB --> INP[Input Tester]
  SB --> MOT[Motion Lab]
  SB --> HAP[Haptics Studio]
  SB --> PRF[Profiles]
  SB --> DIA[Diagnostics]
  SB --> SET[Settings]
  DASH -- "Connect / Add controller" --> DEV
  DASH -- "Open tester" --> INP
  DEV -- "Calibrate" --> INP
  PRF -- "Test profile" --> INP
  INP -- "Edit mapping" --> PRF
  DIA -- "Permission error link" --> SET
  MENU[Menu bar item] --> DASH
  ONB[Onboarding] -.first run.-> DASH
```

Tools that require a ready session (Input Tester, Motion Lab, Haptics Studio) remain navigable when no controller is connected and show an **empty state** (section 14) with a primary action "Connect a controller".

### 3.4 Global state shown in the window toolbar

| Element | Content |
|---|---|
| Connection pill | Controller name, state from `ConnectionState` (API-001 §3), battery glyph if available |
| Virtual device pill | `unavailable / inactive / active / error` from `VirtualHIDManager.deviceStateStream` |
| Active profile menu | Quick switch (FR-PF-007) |

---

## 4. Presentation Architecture Rules

| Rule | Statement |
|---|---|
| UA-01 | Each screen has one `@MainActor` view model that subscribes to the needed streams; views are pure functions of view-model state. |
| UA-02 | View models consume **conflated** streams (API-001 §6); they never receive raw reports. |
| UA-03 | View models call only `ControllerSession`, `ProfileManager`, `DiagnosticsManager` operations; never `BluetoothManager`/`ProtocolEngine` directly, except Device Manager scanning, which goes through the Application Coordinator facade. |
| UA-04 | Every screen handles four data states: *empty, loading, content, error*; and the app-level states *Bluetooth unavailable* and *permission required*. |
| UA-05 | Destructive actions (delete profile, forget device, clear diagnostics) require confirmation. |
| UA-06 | Settings edits apply immediately where safe (live preview) and are persisted debounced (DATA-001). |

---

## 5. Screen Specifications

Common template for each screen: **Objective, Components, States, Interactions, Validations, Error messages (SL codes), Actions, Dependencies, Associated requirements.**

---

### 5.1 Dashboard

**Objective.** One-glance status of the controller, the virtual device and the active profile, with the shortest path to connect and to test.

**Wireframe (ASCII).**

```
+---------------------------------------------------------------------------+
| ◀ SwitchLink                       [● Connected: Pro Controller] [VD: ●] [Profile: Default ▾] |
+----------+----------------------------------------------------------------+
| Dashboard|  CONTROLLER                       VIRTUAL CONTROLLER           |
| Devices  |  +---------------------------+    +--------------------------+  |
| Input    |  |  (controller outline)     |    | Status: Active           |  |
| Motion   |  |  Battery: level 7/9  ⚡   |    | Visible to: IOKit apps*  |  |
| Haptics  |  |  Signal: ▂▄▆█ (-58 dBm)   |    | *pending verification    |  |
| Profiles |  |  Firmware: x.y.z          |    | [Disable] [Recreate]     |  |
| Diagnos. |  |  Session: 00:42:10        |    +--------------------------+  |
| Settings |  +---------------------------+                                  |
|          |  QUICK ACTIONS: [Open Input Tester] [Test Rumble] [Calibrate]   |
|          |  RECENT EVENTS                                                  |
|          |  12:01 Connected (SL-BT info)   12:00 Init complete             |
+----------+----------------------------------------------------------------+
```

**Components.**

| Component | Content | Data source |
|---|---|---|
| Controller card | Name, state, battery (coarse level or "unavailable"), charging/external-power flags, RSSI bars + dBm, firmware, session timer | `stateStream`, `batterySnapshot`, RSSI events |
| Virtual controller card | State, mechanism (CoreHID/DriverKit — shown only after ADR-006 resolved), compatibility note (SL-VH-008 text), enable/disable toggle, recreate | `deviceStateStream`, availability |
| Active profile chip | Name + quick switch | ProfileManager |
| Quick actions | Open Input Tester, Test rumble (short Click), Calibrate sticks | Session |
| Health strip | Packet validity %, reconnect count (session), latency indicator **only if measured** | Diagnostics `snapshot` |
| Recent events list | Last N lifecycle events (not per-report) | Diagnostics stream |
| Setup banner | Appears when permissions/entitlements are missing; links to onboarding | `vh.availabilityChanged`, `bt.stateChanged` |

**States.**

| State | Presentation |
|---|---|
| Empty (no known controller) | Illustration + "Connect your controller" primary button → Device Manager; short instruction "Hold SYNC until the lights flash" |
| Loading (connecting / initialising) | Stepper showing: Scanning → Connecting → Discovering → Subscribing → Initialising protocol → Ready, current step animated |
| Content | Cards as above |
| Degraded | Warning banner naming the failed capability (e.g. motion unsupported, virtual device unavailable) with the SL code |
| Reconnecting | Amber state with attempt counter and cancel button (SL-BT-008 message) |
| Error | Red banner with message + primary recovery action |

**Interactions.** Click controller card → Device Manager detail. Toggle virtual controller (confirm when disabling while a game may be using it). Switch profile from chip. Keyboard: Cmd+1 selects Dashboard.

**Validations.** Disabling the virtual controller shows a confirmation if active input was seen in the last few seconds. Profile switch is blocked during calibration.

**Error messages.** SL-BT-002, SL-BT-003, SL-BT-008, SL-BT-013, SL-PR-001, SL-PR-011, SL-VH-002, SL-VH-006, SL-VH-013, SL-DV-001 (via canonical user messages).

**Actions.** Connect, Disconnect, Reconnect, Toggle virtual controller, Switch profile, Run haptic click test, Open tools.

**Dependencies.** ControllerSession (state, battery, device info), VirtualHIDManager, ProfileManager, DiagnosticsManager.

**Associated requirements.** FR-BT-004, FR-BT-008, FR-BT-009, FR-BT-010, FR-DV-001, FR-DV-002, FR-DV-003, FR-DV-005, FR-VH-001, FR-VH-004, FR-PF-007, NFR-003, AC-01, AC-08, AC-09.

**Validation status.** Layout: design. Compatibility note text depends on PoC-VH-01/02 outcome (UNCONFIRMED).

---

### 5.2 Device Manager

**Objective.** Discover, identify, connect and manage controllers (known and newly discovered), show signal quality and connection history, and manage the device lifecycle.

**Wireframe.**

```
+-------------------------------------------------------------------+
| Device Manager                           [Scan ▶]  [Stop ■]       |
+-------------------------------------------------------------------+
| DISCOVERED                                                         |
|  ● Pro Controller   RSSI ▂▄▆_ -63 dBm   Identity: Confirmed ✔      |
|     [Connect]   [Details ▾]                                        |
|  ○ Unknown device   RSSI ▂___ -88 dBm   Identity: Rejected ✖       |
| KNOWN DEVICES                                                      |
|  Pro Controller (last seen 2 min ago)  Auto-reconnect [on]  [Forget]|
| DETAILS (selected)                                                 |
|  Identity evidence: company ID bytes, VID/PID bytes (see BLE-001)  |
|  Firmware: x.y.z (type: Pro)   Serial: ******  [Reveal]            |
|  Sessions: 12  Total time: 8h 10m  Last disconnect: link loss      |
+-------------------------------------------------------------------+
```

**Components.**

| Component | Content |
|---|---|
| Scan control | Start/stop scan, scanning indicator, timeout countdown |
| Discovered list | Per device: display name (fallback label if name unavailable, SL-DV-011), RSSI bars + value, identity verdict (`confirmed / probable / unknown / rejected`) with evidence popover, first/last seen |
| Known devices list | Remembered controllers with last-seen, auto-reconnect toggle, forget action, rename (local label) |
| Detail panel | Hardware identity, firmware, capabilities table (supported / unsupported / unknown with evidence class), session history summary (FR-DV-006), connection event log (FR-BT-012), pairing/auto-reconnect behaviour |
| Connection controls | Connect, Disconnect, Reconnect |
| Multiple devices | If more than one candidate is discovered, list all and require explicit selection (SL-DV-010) |

**States.**

| State | Presentation |
|---|---|
| Empty | "No controllers found yet. Hold SYNC on your Pro Controller until the lights flash, then press Scan." (SL-BT-004 text) |
| Scanning | Progress indicator; list updates live; results sorted by RSSI |
| Connecting | Row shows stepper; other rows disabled |
| Error | Inline row banner with SL message; "Details" reveals code and diagnostic summary |
| Bluetooth off / denied | Full-pane message with action (SL-BT-002 / SL-BT-003) |

**Interactions.** Select a row to see details; Connect via button or double-click; context menu: Connect, Copy diagnostic info (redacted), Forget; keyboard: Return = connect selected, Cmd+R = rescan.

**Validations.** Connect disabled for `rejected` identity unless an "Advanced: connect anyway" option is enabled in Settings (policy defined in BLE-001; default off). Forget requires confirmation and is disabled while connected.

**Error messages.** SL-BT-001..007, SL-BT-009..015, SL-DV-004, SL-DV-005, SL-DV-006, SL-DV-010, SL-DV-012.

**Actions.** Scan, Stop scan, Connect, Disconnect, Reconnect, Forget, Rename, Toggle auto-reconnect, Export connection log.

**Dependencies.** BluetoothManager (via coordinator), ControllerSession, ProfileManager (known devices), DiagnosticsManager.

**Associated requirements.** FR-BT-001, FR-BT-002, FR-BT-003, FR-BT-004, FR-BT-008, FR-BT-009, FR-BT-010, FR-BT-011, FR-BT-012, FR-DV-003, FR-DV-004, FR-DV-005, FR-DV-006, FR-DV-007, AC-01, AC-13.

**Validation status.** Evidence display depends on PoC-BT-01 findings (advertisement contents unverified; contradiction C1 in PRO-001).

---

### 5.3 Input Tester

**Objective.** Visual, real-time verification of every button and both sticks, with calibration, deadzone, sensitivity, curve, inversion and remap controls and live preview of their effect (FR-IN-011).

**Wireframe.**

```
+-------------------------------------------------------------------------+
| Input Tester                 Profile: Default ▾   [Calibrate…] [Reset]  |
+--------------------------------------+----------------------------------+
|  ZL ▢  ZR ▢   L ▢  R ▢               |  LEFT STICK        RIGHT STICK   |
|   (controller diagram, pressed       |   ┌─────┐            ┌─────┐      |
|    buttons highlighted)              |   │  ·  │            │ ·   │      |
|  -  ▢   Home ▢ Capture ▢   + ▢       |   └─────┘            └─────┘      |
|  D-pad ▢▢▢▢      A B X Y ▢▢▢▢        |   x:+0.12 y:-0.03    x:...       |
|  L3 ▢     R3 ▢  (GL/GR/C if present) |   raw 2048,2051      raw ...     |
+--------------------------------------+----------------------------------+
| SETTINGS (live)  Deadzone inner/outer [──●────]  Sensitivity [──●──]    |
| Curve [Linear ▾ preview graph]   Invert X ☐ Invert Y ☐   Remap… [Edit]  |
| Drift: none detected | Input rate: ~— Hz | Last event: B down           |
+-------------------------------------------------------------------------+
```

**Components.**

| Component | Content |
|---|---|
| Controller diagram | All buttons from conventions: A, B, X, Y, L, R, ZL, ZR, Plus, Minus, Home, Capture, L3, R3, D-pad (Up/Down/Left/Right). Extra buttons reported by the Pro (C, GL, GR) shown only if enabled/known. Pressed = highlighted + label; supports raw-vs-processed toggle |
| Stick visualisers | Two circular plots: dot position, deadzone ring, calibrated range ring, trail optional; numeric readouts (raw and normalised) |
| Calibration wizard | Steps: centre capture (hands off) → full-range sweep → confirm; progress and cancel (SL-IN-013) |
| Deadzone / sensitivity / curve controls | Sliders with numeric fields; curve preview graph; per-stick |
| Inversion toggles | Per axis |
| Remap editor | Table: physical button → logical output; "listen" mode (press the controller button to select source); conflict detection |
| Drift indicator | Status per stick with measured offset |
| Event log | Rolling list of button/axis events (rate-limited) |
| Raw/processed toggle | Shows raw packet-derived values vs post-processing `InputState` |

**States.**

| State | Presentation |
|---|---|
| Empty (no session) | Controller diagram greyed, "Connect a controller to test inputs" + button |
| Loading | Diagram skeleton while session initialises |
| Content | Live |
| Error | Banner (e.g. SL-IN-001 missing calibration with "Calibrate" action) |
| Paused | User can freeze display (Space) to inspect values; pipeline continues |

**Interactions.** Live updates at display cadence from latest-wins stream. Slider drags apply to the engine immediately (preview) but are saved to the profile only on explicit "Save" or after a debounce (UA-06; DATA-001 decides). Remap "Listen" captures the next button press. Keyboard: Space pause/resume, Cmd+Z undo last setting change.

**Validations.** Deadzone inner < outer; sensitivity within allowed range; curve parameters monotonic; remap conflicts flagged (messages from SL-IN-005, 006, 007, 010, 012).

**Error messages.** SL-IN-001, SL-IN-002, SL-IN-004, SL-IN-005, SL-IN-006, SL-IN-007, SL-IN-010, SL-IN-012, SL-IN-013; session errors from Dashboard.

**Actions.** Calibrate, Reset calibration, Edit mapping, Save to profile, Revert, Toggle raw/processed, Pause.

**Dependencies.** ControllerSession (`inputStream`, `calibrate`, `applyProfile`), ProfileManager.

**Associated requirements.** FR-IN-001..012, AC-03, AC-04, AC-05, NFR-003.

**Validation status.** Button/stick behaviour depends on PRO-001 (C2/C3 data). Display rate is a target (60 FPS).

---

### 5.4 Motion Lab

**Objective.** Visualise and tune accelerometer, gyroscope and fused orientation; calibrate bias; adjust sensitivity and filtering; disable sensors.

**Wireframe.**

```
+-------------------------------------------------------------------------+
| Motion Lab                     Sensors: [x] Accel [x] Gyro   [Calibrate]|
+--------------------------------+----------------------------------------+
|  3D orientation view           |  Accelerometer  (x,y,z) plot ~~~~~     |
|  (controller model rotating)   |  Gyroscope      (x,y,z) plot ~~~~~     |
|  [Reset orientation]           |  Noise: 0.02   Bias: ok   Rate: —Hz    |
+--------------------------------+----------------------------------------+
| Sensitivity [──●──]  Filter strength [──●──]  Fusion: [Complementary ▾] |
| Status: Motion data present ✔ | Saturation: 0 | Timestamp: OK          |
+-------------------------------------------------------------------------+
```

(The fusion algorithm choices in the dropdown are defined by MOT-001; the label above is illustrative.)

**Components.** 3D orientation view (reduced 3D or 2D projection acceptable for 1.0), accelerometer and gyroscope time-series plots (selectable window), numeric readouts with units from MOT-001, sensitivity/filter/fusion controls, bias calibration wizard (place on flat surface; progress; stillness feedback), sensor enable toggles (FR-MO-010), health indicators (data present, timestamp anomaly, saturation), sample-rate indicator.

**States.**

| State | Presentation |
|---|---|
| Empty | "Connect a controller to see motion data." |
| Unsupported | "Motion sensing is not supported for this controller firmware yet." (SL-MO-002) — all plots disabled; remainder of app unaffected |
| Content | Live plots at display cadence |
| Calibrating | Progress ring, "Keep the controller still" |
| Error | SL-MO messages inline |

**Interactions.** Toggle sensors, drag sliders (live), reset orientation (Cmd+0 suggested), freeze plots, export short CSV of plotted window (user-selected location; FR-MO-009 "expose processed data" — export format defined in MOT-001; if not defined, omitted from 1.0).

**Validations.** At least one sensor enabled when motion mapping is active in the profile (warn otherwise); filter/sensitivity ranges (SL-MO-008).

**Error messages.** SL-MO-001..012 (user-visible subset: 001, 002, 003, 004, 007, 008, 010).

**Actions.** Calibrate bias, Reset orientation, Enable/Disable sensors, Save to profile.

**Dependencies.** ControllerSession (`motionStream`, `calibrate`), MotionEngine settings via profile, ProfileManager.

**Associated requirements.** FR-MO-001..010, AC-06, NFR-003.

**Validation status.** Availability of the entire screen's data depends on PoC-MO-01 (BLE motion packing NOT FOUND).

---

### 5.5 Haptics Studio

**Objective.** Test and author haptic effects: play library effects, edit intensity/frequency, build custom patterns, manage queue/priority, and run manual tests (FR-HA-010).

**Wireframe.**

```
+-------------------------------------------------------------------------+
| Haptics Studio                     Capability: HD rumble [unknown ⚠]    |
+----------------------+--------------------------------------------------+
| LIBRARY              |  EFFECT EDITOR                                   |
|  Click      [▶]      |  Intensity [──●───]  Frequency (L) [──●──] (R) [─]|
|  Soft Impact[▶]      |  Duration  [───●──]  Pattern timeline:           |
|  Heavy Impact[▶]     |  |▁▃▅█▅▃▁▁▃▅█▅▃▁|  [+ segment] [- segment]       |
|  Explosion  [▶]      |  Priority [Test ▾]   [Play ▶] [Stop ■] [Save…]   |
|  Pulse      [▶]      |  QUEUE: (1) Pulse (running)  (2) Click (waiting) |
|  Continuous [▶]      |  Global intensity cap [──●──]  Safety limit ON   |
|  Custom ▾            |                                                  |
+----------------------+--------------------------------------------------+
```

**Components.** Effect library list (Click, Soft Impact, Heavy Impact, Explosion, Pulse, Continuous, Custom), play/stop buttons, effect editor (intensity, frequency, duration, left/right actuator balance if supported), pattern timeline editor (segments), queue panel with priorities and interrupt, global intensity slider with safety-cap indicator, presets (save/load/import/export), capability banner stating which path is available: HD rumble (unknown until PoC-HA-01) and built-in sample playback (community-documented, C3).

**States.**

| State | Presentation |
|---|---|
| Empty | "Connect a controller to test haptics." |
| HD rumble unavailable | Banner with SL-HA-001 text; library items needing HD rumble disabled; built-in sample test list shown if available |
| Content | Controls active |
| Playing | Play button toggles to Stop; queue visible |
| Error | Inline SL-HA message |

**Interactions.** Press to play, hold-to-sustain for Continuous (tester mode), Esc = Stop all (silenceAll), drag timeline segments, keyboard shortcut Cmd+. = stop all (macOS convention for cancel).

**Validations.** Intensity within safety cap (clamp with notice SL-HA-004); custom pattern within limits (SL-HA-007); effect parameters in range (SL-HA-002).

**Error messages.** SL-HA-001..012 (user-visible: 001, 002, 004, 005, 007, 008, 011, 012).

**Actions.** Play, Stop, Stop all, Save preset, Import/Export preset, Set global cap.

**Dependencies.** ControllerSession (`runHapticTest`), HapticsEngine, ProfileManager (presets).

**Associated requirements.** FR-HA-001..010, AC-07.

**Validation status.** Entire encoding unknown pending PoC-HA-01; library behaviours are design intent.

---

### 5.6 Profiles

**Objective.** Create, edit, duplicate, delete, import, export, select and test profiles; per-profile settings for input, motion, haptics and virtual-device options.

**Wireframe.**

```
+---------------------------------------------------------------------+
| Profiles                      [+ New] [Duplicate] [Import…] [Export…] |
+------------------+--------------------------------------------------+
| ● Default (active)| Name: Default (built-in)  [read-only: duplicate  |
|   Precision       |  to edit]                                         |
|   Racing          | TABS: Input | Motion | Haptics | Virtual device    |
|   Fighting        |  Deadzone, sensitivity, curves, inversion, remap  |
|   Motion Gaming   |                                                   |
|   Custom          | [Set active]  [Test in Input Tester]              |
|   My profile 1    |                                                   |
+------------------+--------------------------------------------------+
```

**Components.** Profile list (built-ins: Default, Precision, Racing, Fighting, Motion Gaming, Custom; plus user profiles), active indicator, detail editor with tabs (Input, Motion, Haptics, Virtual Device), actions toolbar (new, duplicate, delete, import, export), "Set active" and "Set active for this controller" (per-device assignment, DATA-001), validation summary panel, unsaved-changes indicator.

**States.**

| State | Presentation |
|---|---|
| Empty | Never empty (built-ins always exist); user-profile section shows "No custom profiles yet" |
| Loading | Skeleton while store opens |
| Editing | Dirty marker; Save/Revert |
| Error | SL-DB message; field-level validation |
| Conflict | Name already exists (SL-DB-007) |

**Interactions.** Select to view; edit values; drag to reorder (optional); import via file open panel (user-selected file only; sandbox-friendly); export via save panel; double-click to rename user profiles.

**Validations.** Unique name; built-ins are read-only (SL-DB-011 on delete attempt; "Duplicate to edit" action offered); all numeric ranges as per Input/Motion/Haptics settings; imported schema version supported (SL-DB-010).

**Error messages.** SL-DB-003..011, SL-IN-005..007, SL-IN-010, SL-IN-012, SL-MO-008, SL-HA-011.

**Actions.** Create, Edit, Delete, Duplicate, Import, Export, Set active, Test.

**Dependencies.** ProfileManager, ControllerSession (`applyProfile`).

**Associated requirements.** FR-PF-001..008, AC-12, FR-IN-006, FR-IN-007, FR-IN-012.

**Validation status.** Design; schema in DATA-001.

---

### 5.7 Settings

**Objective.** Application-wide preferences, permission status, advanced options and about/legal.

**Sections.**

| Section | Controls | Notes |
|---|---|---|
| General | Launch at login (SL-SY-013 on failure), show menu bar item, auto-connect to last controller, auto-reconnect default, appearance override (System/Light/Dark) | Appearance follows system by default |
| Controller | Reconnect policy (attempt limits/backoff presets), scan timeout, "Advanced: allow connecting to unrecognised devices" (default off), per-device auto-reconnect | BLE-001 policy |
| Virtual Controller | Enable virtual controller at connect, mechanism information (read-only), compatibility notes, duplicate-event guidance (SL-VH-009), "Recreate virtual device" | Mechanism depends on ADR-006 |
| Permissions | Live status list: Bluetooth, Accessibility (if triggered), System Extension (if DriverKit), with "Open System Settings" buttons | Section 13 |
| Privacy & Data | Statement: all data local, no telemetry; "Reset all data" (confirm), "Export my data" | SEC-001 §10 (NFR-009) |
| Diagnostics | Log level, retain-days, include raw traces default (off), export location | SEC-001 §11 |
| Updates | Update mechanism per REL-001 (UI present only if a mechanism is chosen) | Provisional |
| About | Version, build, licences/acknowledgements (third-party research credits per RISK-001 licensing note), links | — |

**States.** Standard form states; permission rows show *Granted / Not granted / Not required / Unknown*.

**Validations.** Numeric fields within ranges; destructive actions confirmed.

**Error messages.** SL-BT-003, SL-VH-002, SL-VH-006, SL-VH-011, SL-VH-012, SL-DB-013, SL-SY-013, SL-SY-014.

**Actions.** Change settings, Open System Settings panes, Reset data, Export data.

**Dependencies.** ProfileManager (preferences), VirtualHIDManager (availability), System Integration, DiagnosticsManager.

**Associated requirements.** NFR-009, NFR-010, FR-BT-009, FR-VH-004, FR-VH-008, FR-PF-007, AC-13.

**Validation status.** Design.

---

### 5.8 Diagnostics

**Objective.** Make the product supportable and verifiable: live status of every subsystem, connection and protocol statistics, structured logs, trace capture and redacted export (AC-16).

**Wireframe.**

```
+-------------------------------------------------------------------------+
| Diagnostics      [Health ▾] [Logs] [Statistics] [Traces]     [Export…]  |
+-------------------------------------------------------------------------+
| HEALTH   BT ● OK   PR ● OK   IN ● OK   MO ▲ unsupported  HA ▲ unknown   |
|          VH ● active   DB ● OK   SY ● OK                                |
| LOGS  Filter: subsystem [All ▾] severity [≥Info ▾] code [SL-…]  search  |
|  12:01:04.221 BT  Info   bt.connected                                   |
|  12:01:04.870 PR  Info   pr.initCompleted                               |
|  12:03:11.002 PR  Warn   SL-PR-006 counter gap (3)                      |
| STATS  packets valid/invalid | reconnects | drops | latency histogram*  |
|  (*only when measured by build with instrumentation)                    |
+-------------------------------------------------------------------------+
```

**Components.** Subsystem health grid (BT, PR, IN, MO, HA, VH, DV, DB, SY), log viewer (filter by subsystem, severity, SL code, time; search; copy row), statistics view (packet validity, timeouts, reconnects, drops, battery/RSSI trend, latency histograms if instrumentation is enabled), trace capture panel (raw report/command trace, start/stop, size/time bound, default off, warning that traces may contain device identifiers), session history table (FR-DV-006), export dialog (redaction preview; options), error catalogue lookup (type an SL code, see description and recovery from API-001 content bundled as data).

**States.**

| State | Presentation |
|---|---|
| Empty | "No events yet" |
| Loading | Skeleton while loading persisted logs |
| Content | Live-updating (auto-scroll toggle) |
| Capturing trace | Red recording indicator + timer + stop |
| Error | SL-SY-005/006/007/012 messages |

**Interactions.** Filter, search, copy, pause live updates, start/stop trace, export (save panel), clear (confirm). Keyboard: Cmd+F search, Cmd+E export.

**Validations.** Export shows exactly what will be included; unsafe export blocked (SL-SY-012). Trace size/time limits enforced.

**Error messages.** SL-SY-005, SL-SY-006, SL-SY-007, SL-SY-012, SL-DB-004.

**Actions.** Filter, Search, Start/Stop trace, Export bundle, Clear, Copy.

**Dependencies.** DiagnosticsManager, ProfileManager (session history).

**Associated requirements.** FR-BT-012, FR-DV-006, NFR-010, NFR-008 (soak statistics), AC-15 (8-hour stability evidence), AC-16.

**Validation status.** Design; redaction rules owned by SEC-001 §11.

---

## 6. Cross-screen Component Catalogue

| Component | Used by | Description |
|---|---|---|
| ConnectionPill | Toolbar, Dashboard, Menu bar | State + name + battery |
| RSSIIndicator | Dashboard, Device Manager | 4-level bars + dBm tooltip; "no signal data" state |
| BatteryGlyph | Toolbar, Dashboard, Menu bar | Coarse level (0-9 mapped to glyph steps), charging bolt; "?" when unavailable; no percent unless mapping exists |
| ErrorBanner | All | Icon, SL message, expandable Details (code, diagnostics), primary action |
| CapabilityBadge | Device Manager, Haptics, Motion | supported / unsupported / unknown + evidence class tooltip |
| StepProgress | Dashboard, Device Manager, onboarding | Connection steps |
| LiveStickView | Input Tester | Stick plot |
| ControllerDiagram | Input Tester, Dashboard | Vector controller with button highlights |
| SliderField | Input Tester, Motion Lab, Haptics Studio | Slider + numeric entry + reset-to-default |
| Plot | Motion Lab, Haptics Studio | Time-series plot with freeze |
| ConfirmationSheet | Destructive actions | Standard |
| EmptyStateView | All | Illustration, text, primary action |

---

## 7. Interaction Rules

| Rule | Statement |
|---|---|
| UI-R01 | Operations that wait on hardware show progress after 300 ms and offer Cancel; they never freeze the window (NFR-003). |
| UI-R02 | Live values use monospaced digits; plots are rate-limited to display refresh; the pipeline is not slowed by drawing. |
| UI-R03 | Changing a setting never silently discards unsaved edits of another; unsaved indicators are explicit. |
| UI-R04 | Where a feature is unsupported or unknown, show *why* and what, if anything, the user can do; link to the SL code. |
| UI-R05 | No modal alert for transient conditions (reconnecting): use inline banners/toasts. Modal sheets only for destructive confirmation and onboarding. |
| UI-R06 | Never display raw secrets/keys; serial numbers are masked by default (SEC-001 §9). |
| UI-R07 | Logging UI interactions is limited to local diagnostics; no analytics (NFR-009). |

---

## 8. Validation Rules (consolidated)

| Field | Rule | Error |
|---|---|---|
| Profile name | Non-empty, unique, length limit defined in DATA-001 | SL-DB-007 / SL-DB-005 |
| Deadzone | 0 ≤ inner < outer ≤ max (ranges in INP-001) | SL-IN-005 |
| Sensitivity | Within INP-001/MOT-001 limits | SL-IN-010 / SL-MO-008 |
| Curve | Monotonic non-decreasing, defined parameter ranges | SL-IN-006 |
| Remap | Unique targets; allowed sources | SL-IN-007 |
| Axis inversion | Valid axis pair | SL-IN-012 |
| Haptic intensity | ≤ safety cap | SL-HA-004 (clamp) |
| Custom pattern | Segment/duration limits (HAP-001) | SL-HA-007 |
| Import file | Known schema, parseable | SL-DB-008 / SL-DB-010 |
| Scan timeout | Range in BLE-001 | — |

---

## 9. Error Presentation

| Severity | Presentation | Persistence |
|---|---|---|
| Info | Subtle inline note / log only | Log |
| Warning | Banner or toast with action; auto-dismiss when recovered | Log |
| Error | Persistent banner in the relevant screen + Dashboard indicator | Log |
| Critical | Full-pane blocking state with explanation and recovery steps (e.g. Bluetooth denied) | Log |

Every banner contains: icon, message (API-001 §9 "User message"), optional action button, "Details" disclosure showing `SL-XX-NNN`, timestamp and redaction-safe diagnostic info, and "Copy details".

---

## 10. Keyboard Shortcuts

Design proposal (to be conflict-checked with macOS system shortcuts at implementation).

| Shortcut | Action | Context |
|---|---|---|
| Cmd+1 … Cmd+8 | Go to Dashboard, Device Manager, Input Tester, Motion Lab, Haptics Studio, Profiles, Diagnostics, Settings (order per sidebar) | Main window |
| Cmd+, | Open Settings | Global |
| Cmd+R | Rescan / Reconnect (context) | Device Manager / Dashboard |
| Cmd+D | Disconnect (confirm) | Main window |
| Cmd+N | New profile | Profiles |
| Cmd+Shift+D | Duplicate profile | Profiles |
| Cmd+I / Cmd+Shift+E | Import / Export profile | Profiles |
| Space | Pause/resume live display | Input Tester, Motion Lab |
| Cmd+0 | Reset orientation | Motion Lab |
| Cmd+. | Stop all haptics (silenceAll) | Global, highest priority |
| Cmd+F | Search logs | Diagnostics |
| Cmd+E | Export diagnostics | Diagnostics |
| Cmd+Z / Cmd+Shift+Z | Undo/redo last setting change | Editors |
| Cmd+W / Cmd+Q | Close window / quit (quit disconnects cleanly and removes virtual device) | Standard |
| Ctrl+Option+Cmd+B (proposal) | Toggle virtual controller | Global hotkey — **only if** it needs no extra privilege; otherwise omitted (global hotkeys may require permissions: UNCONFIRMED) |

---

## 11. Menu Bar Item

| Aspect | Specification |
|---|---|
| Presence | Optional, on by default after first successful connection; user can disable in Settings |
| Icon | Controller glyph with state variants: connected, connecting/reconnecting, disconnected, error; battery warning overlay |
| Menu content | Status line (name, state, battery level), virtual controller state, active profile submenu (switch), "Reconnect" / "Disconnect", "Stop all haptics", "Open SwitchLink", "Diagnostics…", "Quit" |
| Behaviour | Closing the main window leaves the app running with the menu bar item (so reconnect and virtual device continue); Quit stops everything. If the menu bar item is disabled, closing the last window keeps the app running only while a session is active (decision UD-03, Draft). |
| Implementation note | Use a SwiftUI menu bar scene; verify API availability and behaviour at implementation time (not covered in research notes: UNCONFIRMED here) |
| Accessibility | All items labelled; status exposed as accessible title |

---

## 12. Accessibility

| ID | Requirement |
|---|---|
| AX-01 | All controls have accessibility labels, values and hints; live values announce changes at a throttled rate (not per frame). |
| AX-02 | Full keyboard operability: every action reachable without a pointer; visible focus rings; logical tab order. |
| AX-03 | VoiceOver: controller diagram exposes pressed buttons via accessible text in the event log ("A pressed"); stick plots expose numeric values. Plots provide a data-table alternative. |
| AX-04 | Contrast: text and essential UI meet WCAG 2.1 AA contrast (4.5:1 text, 3:1 large text/UI components) in both Light and Dark appearances; verified by audit (QA-001). |
| AX-05 | Never use colour alone; status uses icon + text + (for plots) line style/pattern. |
| AX-06 | Respect system settings: Reduce Motion, Increase Contrast, Reduce Transparency, Larger Text where supported by macOS. |
| AX-07 | Hit targets large enough for pointer and trackpad use (≥ 24×24 pt for primary controls as a design target). |
| AX-08 | Time-limited toasts are also available in the Diagnostics log; critical errors are not time-limited. |
| AX-09 | Calibration wizards offer non-visual cues (spoken/text instructions) and can be completed with keyboard + controller input. |
| AX-10 | Haptics tests include a visible indicator in addition to physical output (for users who cannot feel/hear the controller). |

Accessibility acceptance is verified under QA-001 / TST-001 (manual audit; Accessibility Inspector-style checks).

---

## 13. Permission Onboarding

First-run and whenever a required capability is missing, SwitchLink shows a step-by-step **Setup** sheet. Steps are conditional on state, so users only see what applies.

```mermaid
flowchart TD
  A[Launch] --> B{Bluetooth authorised?}
  B -- Not determined --> C[Explain why Bluetooth is needed\nthen trigger system prompt]
  B -- Denied --> D[Show SL-BT-003 guidance:\nOpen System Settings > Privacy & Security > Bluetooth]
  B -- Authorised --> E{Bluetooth powered on?}
  E -- No --> F[SL-BT-002: turn on Bluetooth]
  E -- Yes --> G{Virtual controller available?}
  C --> E
  D --> E
  F --> G
  G -- macOS < 15 --> H[SL-VH-013: feature disabled]
  G -- Entitlement missing/unapproved --> I[SL-VH-002: setup-required state]
  G -- CoreHID path ready --> J{Accessibility prompt triggered?\nUNCONFIRMED}
  J -- Yes --> K[SL-VH-006 guidance:\nSystem Settings > Privacy & Security > Accessibility]
  J -- No --> L[Ready]
  G -- DriverKit path --> M[System extension install request]
  M --> N{User approval pending?}
  N -- Yes --> O[SL-VH-011 guidance:\nApprove in System Settings]
  N -- No --> P[SL-VH-012 on failure / Ready]
  K --> L
  O --> L
  H --> L
  I --> L
```

### 13.1 Steps

| Step | Trigger | Content | Notes / status |
|---|---|---|---|
| 1. Welcome | First launch | What SwitchLink does; local-only privacy statement | Static |
| 2. Bluetooth permission | Authorisation not determined | Explanation text consistent with the Info.plist usage string (SEC-001 §3), then triggers the system prompt via first Bluetooth use. The prompt is required on macOS 11+ via `NSBluetoothAlwaysUsageDescription` (https://developer.apple.com/documentation/bundleresources/information-property-list/nsbluetoothalwaysusagedescription) | Documented |
| 3. Bluetooth on | Radio off | Instruct to enable Bluetooth | SL-BT-002 |
| 4. Controller connection tips | Before first scan | "Hold SYNC until lights flash" illustration | Based on community notes (C2/C3): verify in PoC-BT-01 |
| 5. Virtual controller capability | Availability check | Show which capability is available and what is needed | **PROVISIONAL**: content changes with ADR-006/007 outcome |
| 6a. CoreHID path: Accessibility permission | If prompt/denial detected | Explain that macOS may ask for Accessibility permission because virtual input devices can look like keyboards/mice to the OS; link to System Settings pane | **UNCONFIRMED** whether a pure gamepad descriptor triggers it (Apple forum thread 822647); the step is displayed only if triggered |
| 6b. DriverKit path: system extension approval | If DriverKit path adopted | Instruct to approve in System Settings > Privacy & Security; app must be in Applications | **UNCONFIRMED** approval UI details (not verified in research); only if ADR-006 selects DriverKit |
| 7. Completion | All required steps done | Summary with status dots; "Start using SwitchLink" | — |

### 13.2 Rules

| Rule | Statement |
|---|---|
| PO-01 | Never request a permission before explaining it in context (just-in-time). |
| PO-02 | Never block the whole app for missing *virtual device* permissions: connection monitoring, Input Tester and diagnostics still work. |
| PO-03 | Bluetooth denial is the only state that blocks controller features (SL-BT-003, Critical). |
| PO-04 | Re-check permission state whenever the app becomes active, so the UI updates after the user returns from System Settings. |
| PO-05 | Never ask for permissions not listed in SEC-001 (least privilege). |
| PO-06 | Onboarding can be reopened from Settings > Permissions at any time. |

---

## 14. Empty, Loading and Error States (catalogue)

| Context | Empty | Loading | Error |
|---|---|---|---|
| Dashboard | No controller: connect CTA | Connection stepper | Banner + action |
| Device Manager | "No controllers found" with sync tip | Scanning progress | Per-row/pane SL banner |
| Input Tester | Greyed diagram + connect CTA | Skeleton diagram | Missing calibration, etc. |
| Motion Lab | "Connect a controller" | Skeleton plots | Unsupported motion state |
| Haptics Studio | "Connect a controller" | — | Capability banner |
| Profiles | Custom section empty text | Store opening skeleton | Save/import errors |
| Settings | — | — | Permission rows show states |
| Diagnostics | "No events yet" | Loading persisted logs | Export errors |
| Bluetooth off / denied | Full-pane message with action | — | SL-BT-002 / SL-BT-003 |
| Entire app, store failure | Offer continue-with-defaults | — | SL-DB-001 / 002 / 012 |

---

## 15. Requirement Coverage Matrix (UI)

| Screen | FR coverage | NFR / AC |
|---|---|---|
| Dashboard | FR-BT-004, 008, 009, 010; FR-DV-001..003, 005; FR-VH-001, 004; FR-PF-007 | NFR-003; AC-01, 08, 09 |
| Device Manager | FR-BT-001..004, 008..012; FR-DV-003..007 | AC-01, 13 |
| Input Tester | FR-IN-001..012 | NFR-003; AC-03, 04, 05 |
| Motion Lab | FR-MO-001..010 | AC-06 |
| Haptics Studio | FR-HA-001..010 | AC-07 |
| Profiles | FR-PF-001..008 | AC-12 |
| Settings | NFR-009, NFR-010; FR-BT-009; FR-VH-004, 008 | AC-13 |
| Diagnostics | FR-BT-012; FR-DV-006 | NFR-010; AC-15, 16 |
| Onboarding | FR-BT-001 prerequisites; FR-VH-001, 008 prerequisites | NFR-009, NFR-015 (signing context) |

UI tests for these screens are catalogued in [TST-001](../06-Engineering/TST-001-Testing-Strategy.md) under the corresponding FR test IDs (TC-XX-nnn rule); traceability in [TRACE-001](../02-Requirements/TRACE-001-Requirements-Traceability.md).

---

## 16. Open Items

| ID | Item | Depends on |
|---|---|---|
| UO-01 | Final colour palette and contrast verification | Visual design pass |
| UO-02 | Virtual-device onboarding text per final mechanism | PoC-VH-01/02/03, ADR-006/007 |
| UO-03 | Whether Accessibility prompt appears for gamepad descriptors | PoC-VH-01 |
| UO-04 | Which controller buttons beyond the standard list (C, GL, GR) are shown | PRO-001 verification |
| UO-05 | Motion Lab and Haptics Studio feature depth | PoC-MO-01, PoC-HA-01 |
| UO-06 | Menu bar API behaviour and global hotkey privileges | Implementation |
| UO-07 | Update mechanism UI | REL-001 |

---

## Sources

| # | Source | URL |
|---|---|---|
| 1 | `NSBluetoothAlwaysUsageDescription` | https://developer.apple.com/documentation/bundleresources/information-property-list/nsbluetoothalwaysusagedescription |
| 2 | Apple forum: Accessibility prompt when creating HIDVirtualDevice | https://developer.apple.com/forums/thread/822647 |
| 3 | Apple forum: GameController ignores virtual HID devices | https://developer.apple.com/forums/thread/812774 |
| 4 | Apple forum: CoreHID / DriverKit entitlements | https://developer.apple.com/forums/thread/820708 |
| 5 | Installing system extensions and drivers | https://developer.apple.com/documentation/systemextensions/installing-system-extensions-and-drivers |
| 6 | CoreHID `HIDVirtualDevice` | https://developer.apple.com/documentation/corehid/hidvirtualdevice |
| 7 | Community protocol research (sync-mode instruction; unlicensed, cited only) | https://github.com/ndeadly/switch2_controller_research |
| 8 | Switch2Bridge README (sync-mode instruction; MIT) | https://github.com/aureliendesert/switch2bridge-macos |
| 9 | Internal research notes | `research/apple-apis-notes.md`, `research/nintendo-protocol-notes.md` |
| 10 | WCAG 2.1 (contrast criteria referenced by AX-04) | https://www.w3.org/TR/WCAG21/ |

## Revision History

| Version | Date | Author role | Change |
|---|---|---|---|
| 1.0-draft | 2026-12-19 | UX/UI Architect | Initial draft: design language, navigation, eight screens, accessibility, shortcuts, menu bar, onboarding, state catalogue. |
