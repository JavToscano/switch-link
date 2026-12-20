# INP-001 Input Engine Specification

| Field | Value |
|---|---|
| Document ID | INP-001 |
| Title | Input Engine Specification (Layer L5) |
| Version | 1.0-draft |
| Status | Draft (algorithms: Provisional until PoC-BT-01 supplies real reports) |
| Owner role | Input Systems Engineer |
| Subsystem ID | IN |
| Related docs | [SDD-001](../01-Architecture/SDD-001-System-Architecture.md), [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [MOT-001](MOT-001-Motion-Engine-Specification.md), [HAP-001](HAP-001-Haptics-Engine-Specification.md), [HID-001](HID-001-Virtual-Controller-Architecture.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md), [UI-001](../05-Application/UI-001-User-Interface-Specification.md), [TST-001](../06-Engineering/TST-001-Testing-Strategy.md), [ADR-001](../01-Architecture/ADR-001-Architecture-Decisions.md) |
| Validation status | Nothing in this document is verified on hardware (evidence class C1 = none). Wire-level facts are inherited from PRO-001 with their class. Algorithms and default parameters are SwitchLink design decisions, not device facts. |

---

## 1. Purpose and Scope

### 1.1 Purpose

The Input Engine converts decoded controller input into a **protocol-independent, calibrated, user-tuned normalized input state** and a stream of input events. It is the single place where stick calibration, deadzones, response curves, sensitivity, filtering, drift detection and button remapping are defined. Its output is consumed by the Virtual HID layer ([HID-001](HID-001-Virtual-Controller-Architecture.md)), the Input Tester UI ([UI-001](../05-Application/UI-001-User-Interface-Specification.md)) and diagnostics.

### 1.2 In scope

- Normalized model of buttons, D-pad and sticks (§3).
- Calibration usage and the user calibration procedure (§5, §6).
- Deadzones, response curves, sensitivity, axis inversion/swap (§7 to §9).
- Filtering and drift detection (§10, §11).
- Button processing, remapping (§12, §13).
- Event model, update rate and timing (§14, §15).
- Integration contract with Virtual HID (§16).
- Error codes SL-IN-* (§18), test cases TC-IN-nnn (§19), acceptance criteria (§20).

### 1.3 Out of scope

| Topic | Owner |
|---|---|
| Wire format, byte masks, report layouts, stick bit packing on the wire | [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md) (the Input Report Parser delivers decoded raw fields to this engine) |
| Motion data (accelerometer, gyroscope) | [MOT-001](MOT-001-Motion-Engine-Specification.md) |
| Vibration | [HAP-001](HAP-001-Haptics-Engine-Specification.md) |
| HID report descriptor, quantization to HID resolution, publishing | [HID-001](HID-001-Virtual-Controller-Architecture.md) |
| Persistence of profiles and calibration | [DATA-001](../05-Application/DATA-001-Data-Architecture.md) |
| Error catalogue (authoritative) | [API-001](../05-Application/API-001-Internal-Interfaces.md) §Error Model |

### 1.4 Requirements covered

| Requirement | Summary | Section |
|---|---|---|
| FR-IN-001 | Interpret all buttons | §3.1, §3.2, §12 |
| FR-IN-002 | Interpret both sticks | §3.3, §5 |
| FR-IN-003 | Normalize analog | §5.3 |
| FR-IN-004 | Apply calibration | §5.2, §6 |
| FR-IN-005 | Configure deadzones | §7 |
| FR-IN-006 | Configure sensitivity | §9 |
| FR-IN-007 | Configure response curves | §8 |
| FR-IN-008 | Invert axes | §9.2 |
| FR-IN-009 | Detect drift | §11 |
| FR-IN-010 | Generate input events | §14 |
| FR-IN-011 | Visual testing | §4.3 (pipeline taps), §14.4 |
| FR-IN-012 | Remap buttons | §13 |
| FR-VH-005, FR-VH-006, FR-VH-011 | State sync, disconnect, duplicate avoidance (shared with HID-001) | §16 |
| NFR-004, NFR-005, NFR-013, NFR-014 | Latency targets, separation, testability | §15, §17 |

Requirement definitions live only in [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md).

---

## 2. Design Principles

| ID | Principle | Consequence |
|---|---|---|
| INP-P1 | Protocol independence | Nothing past the parser boundary knows byte offsets, report IDs, UUIDs or command IDs. A different controller or protocol version only requires a different parser. |
| INP-P2 | Hardware independence from UI | UI never touches hardware; the Input Tester reads pipeline taps, not raw reports (SDD-001 separation of concerns, NFR-012). |
| INP-P3 | Deterministic pure pipeline | Each stage is a pure function of (previous stage output, immutable configuration snapshot, bounded state). This makes every stage unit testable without hardware (NFR-014). |
| INP-P4 | Never fabricate device facts | Stick gate shape, factory deadzone values and trigger analog behavior are NOT FOUND in the research notes. Defaults in this document are SwitchLink design parameters, labelled Provisional, to be tuned after PoC-BT-01. |
| INP-P5 | Fail neutral | Any unrecoverable input error produces the neutral state (all buttons released, sticks at 0,0), never a held value (prevents stuck inputs). |
| INP-P6 | Calibration is advisory-safe | Drift detection never silently alters calibration; changes require explicit user action (§11.4). |
| INP-P7 | Allocation-free steady state | The per-report path uses fixed-size values and preallocated buffers, to protect NFR-004 and NFR-007 (verified in [PERF-001](../06-Engineering/PERF-001-Performance-Specification.md)). |

---

## 3. Normalized Data Model

### 3.1 Logical button set

Logical buttons are named identities independent of wire bits. The wire-to-logical bit mapping is owned by PRO-001 (report 0x09 button table, class C2 for the masks per two sources); do not copy masks into this engine.

| Logical ID | Group | Required by FR-IN-001 | Notes |
|---|---|---|---|
| A, B, X, Y | Face | Yes | Position-based naming follows the report 0x09 mapping confirmed by two sources (PRO-001, contradiction C4/C5: do not reuse masks across report types). |
| L, R | Shoulder | Yes | Digital. |
| ZL, ZR | Trigger | Yes | Digital bits in report 0x09. Analog trigger values are documented only for the GameCube controller in report 0x05 (research notes §6.2) and are NOT applicable to the Pro. Analog trigger synthesis is a remap option (§13.4). |
| Plus, Minus | System | Yes | |
| Home, Capture | System | Yes | Delivery to the virtual device may be limited by OS behavior: see HID-001. |
| L3, R3 (stick clicks) | Stick | Yes | |
| DPadUp, DPadDown, DPadLeft, DPadRight | D-pad | Yes | Four independent bits on the wire (research notes §6.1). |
| GL, GR, C | Extended | No (not listed in FR-IN-001) | Present in report 0x09 byte 2 (C2 masks). Parsed and exposed in the normalized model as **extended buttons**; whether and how they are exposed through the virtual device is decided in HID-001. Remappable (§13). |

The set is a closed enumeration of 22 identities (A, B, X, Y, L, R, ZL, ZR, Plus, Minus, Home, Capture, L3, R3, Up, Down, Left, Right, GL, GR, C, plus the reserved identity `None` used as a remap target). Unknown wire bits are **not** silently dropped: they are reported as SL-IN-011 (informational) in diagnostics and excluded from the state.

### 3.2 Button state and D-pad

| Item | Definition |
|---|---|
| ButtonSet | Fixed-width bit set, one bit per logical button. Bit index order is fixed by this document's table order and is part of the internal API (API-001). |
| Button edge | Transition between two consecutive ButtonSets: `pressed = new AND NOT old`, `released = old AND NOT new`. |
| D-pad as hat | Derived view: a 9-state hat (Neutral + 8 directions) computed from the four D-pad bits. HID-001 may choose to publish either the hat or four buttons. |
| Opposing directions (SOCD) | When Up+Down or Left+Right are both set, a configurable policy applies: `Neutral` (both cancel, default), `LastInputWins`, `Passthrough` (hat resolves to nearest legal state; four-button view keeps both). Default: `Neutral` (Provisional design decision; the physical D-pad normally prevents opposing presses, so this handles faults). |

Hat derivation table (after SOCD resolution):

| Up | Down | Left | Right | Hat |
|---|---|---|---|---|
| 0 | 0 | 0 | 0 | Neutral |
| 1 | 0 | 0 | 0 | N |
| 1 | 0 | 0 | 1 | NE |
| 0 | 0 | 0 | 1 | E |
| 0 | 1 | 0 | 1 | SE |
| 0 | 1 | 0 | 0 | S |
| 0 | 1 | 1 | 0 | SW |
| 0 | 0 | 1 | 0 | W |
| 1 | 0 | 1 | 0 | NW |

### 3.3 Stick model

Each stick is a two-axis device. SwitchLink defines four representations of one stick, each with a defined range:

| Representation | Symbol | Type | Range | Meaning |
|---|---|---|---|---|
| Raw | (rx, ry) | unsigned integers | 0..4095 (12-bit) | Values as decoded from the wire. Nominal centre 2048 (class C2, two implementations agree; PRO-001). |
| Calibrated normalized | (cx, cy) | real, single precision | [-1.0, +1.0] | After subtracting the neutral point and dividing by per-direction travel (§5.3). |
| Processed | (px, py) | real | [-1.0, +1.0], radial magnitude <= 1 | After deadzone, curve, sensitivity, inversion, filter (§7 to §10). |
| Output | (ox, oy) | real | [-1.0, +1.0] | After profile remap (axis swap). Handed to HID-001 for quantization. |

Axis sign convention (SwitchLink internal, independent of device): +X = right, +Y = up. The wire Y direction relative to this convention is **Pending PoC-BT-01** (the notes document packing but not physical direction); the Input Report Parser encodes the sign correction so that the engine always receives +Y up. This single correction point is recorded as open item OI-IN-01.

### 3.4 Axis representation

| Aspect | Decision | Status |
|---|---|---|
| Internal numeric type | Single-precision floating point per axis; magnitude computed in single precision. | Accepted design |
| Range | Symmetric [-1, 1]; no separate unsigned representation internally. | Accepted design |
| Output quantization | Not performed by the Input Engine. HID-001 owns quantization to the report descriptor resolution (decision pending in HID-001). | By separation of concerns |
| Resolution headroom | 12-bit raw gives 4096 steps per axis (about 2047 per direction); single precision exceeds this by many orders of magnitude, so no precision is lost before quantization. | Derived |
| Non-finite values | NaN/Inf can arise only from configuration errors (division by zero travel). They are prevented by validation (§6.4) and mapped to SL-IN-004/006 if encountered. | |

### 3.5 NormalizedInputState

The unit of data produced by the engine.

| Field | Type | Meaning |
|---|---|---|
| generation | unsigned 64-bit | Monotonic counter incremented for every produced state (used for duplicate suppression, §16.3). |
| sourceCounter | unsigned 8-bit, optional | Report counter from the device (report 0x09 offset 0x0, +1 per report, class C3). Used for loss detection (§15.3). |
| receivedAt | monotonic timestamp | Host monotonic time at which the BLE notification was delivered to the parser. |
| processedAt | monotonic timestamp | Time the pipeline finished. `processedAt - receivedAt` is the engine's contribution to NFR-004. |
| buttons | ButtonSet | Final logical buttons after remap. |
| hat | enumeration | Derived D-pad view. |
| leftStick, rightStick | pair of real | Output representation (§3.3). |
| changedMask | ButtonSet + flags | Which buttons / which sticks changed since previous state. |
| quality | flags | `calibrationSource` (Factory, User, Fallback), `driftSuspected`, `reportGap`. |

Motion and battery are **not** part of this state; they have separate models ([MOT-001](MOT-001-Motion-Engine-Specification.md), DV requirements in SRS-001). Rationale: different rate, different consumers, optional disabling (FR-MO-010).

### 3.6 Neutral state

Defined as: all buttons released, hat Neutral, both sticks (0, 0), `quality.calibrationSource` unchanged. Emitted on connection loss, sleep, device removal, protocol recovery, and when the engine is stopped (§17.2).

---

## 4. Processing Pipeline

### 4.1 Stage order

```mermaid
flowchart LR
    P[Input Report Parser<br/>L4 PRO-001] -->|DecodedInputFrame| S0[S0 Validate]
    S0 --> S1[S1 Stick decode result<br/>raw 0..4095]
    S1 --> S2[S2 Calibrate and normalize]
    S2 --> S3[S3 Axis invert / swap]
    S3 --> S4[S4 Deadzone]
    S4 --> S5[S5 Response curve]
    S5 --> S6[S6 Sensitivity and clamp]
    S6 --> S7[S7 Filter]
    S7 --> S8[S8 Remap]
    S0 --> B1[B1 Buttons: decode to logical set]
    B1 --> B2[B2 SOCD and hat]
    B2 --> B3[B3 Button remap]
    S8 --> M[Merge into NormalizedInputState]
    B3 --> M
    M --> E[Event generation]
    M --> D[Drift monitor]
    M --> O[State out]
    E --> U[UI and diagnostics]
    O --> H[Virtual HID HID-001]
```

Ordering rationale (all Provisional design decisions, recorded as DEC-IN-01):

| Decision | Choice | Alternatives considered | Why |
|---|---|---|---|
| DEC-IN-01a: invert/swap before deadzone | Inversion is sign-only and commutes with a radial deadzone; applied earlier so axial deadzones apply to the user's logical axes. | After curve | Axial deadzone parameters are per logical axis. |
| DEC-IN-01b: deadzone before curve | Curve operates on the rescaled range [0,1] so the curve domain is fully used. | Curve then deadzone | Avoids a curve that distorts the deadzone boundary. |
| DEC-IN-01c: sensitivity after curve | Sensitivity is a user-facing gain on the final magnitude; keeping it after the curve keeps curve shape independent of gain. | Before curve | Predictable curve editor semantics. |
| DEC-IN-01d: filter last on analog | The filter smooths the user-visible value; running it earlier would be modified by the nonlinear stages and would lag the calibration display. | Filter on raw | Filtering raw would also corrupt drift statistics (the drift monitor taps before the filter). |
| DEC-IN-01e: remap after processing | Remap moves already-processed values between logical slots; per-slot stick parameters follow the **source** stick (physical), not the target. | Remap first | Users tune the physical stick they feel. |

### 4.2 Frame contract between Protocol layer and Input Engine

| Field | Provided by | Notes |
|---|---|---|
| rawLeftStick, rawRightStick | Input Report Parser | Unsigned 12-bit pairs; packing rule is PRO-001 §Input Reports. |
| rawButtons | Input Report Parser | Wire-neutral logical bits already mapped to logical IDs by the parser (so the engine is protocol independent). Unknown bits are reported separately as a count. |
| sourceCounter | Input Report Parser | Optional. |
| receivedAt | Notification Manager | Host monotonic time. |
| calibrationBundle | Controller Coordinator | Factory and/or user calibration for the active device (see §5.2), delivered at session start, not per frame. |

### 4.3 Pipeline taps (supports FR-IN-011)

For the Input Tester, the engine exposes read-only taps. Taps are sampled snapshots, never callbacks inside the pipeline; the UI cannot alter processing timing.

| Tap | Content | Purpose |
|---|---|---|
| T0 | Raw 12-bit pairs and raw buttons | Hardware sanity, calibration wizard |
| T1 | Calibrated normalized (cx, cy) | Verify calibration (§6) |
| T2 | After deadzone | Visualize deadzone |
| T3 | After curve and sensitivity | Visualize curve |
| T4 | Final output (post-filter, post-remap) | What the virtual device receives |

Tap sampling is decoupled from the pipeline by publishing the latest values into a lock-free latest-value slot; UI renders at its own frame rate (target 60 FPS, NFR-003, UI-001).

---

## 5. Decoding, Calibration Sources and Normalization

### 5.1 Raw stick values

Raw values arrive as 12-bit unsigned integers 0..4095. The wire packing (3 bytes per stick: x = b0 | ((b1 & 0x0F) << 8); y = (b1 >> 4) | (b2 << 4)) is documented in PRO-001 (class C2) and implemented by the parser, not this engine. For test purposes the engine specification fixes the **semantic** contract: the parser delivers integers in 0..4095 per axis. Any value outside this range is a parser defect, reported as SL-IN-002.

### 5.2 Calibration sources and precedence

Per stick, three sources are defined, resolved at session start by the Controller Coordinator and passed as a `StickCalibration` value (entity in [DATA-001](../05-Application/DATA-001-Data-Architecture.md) §4.4):

| Priority | Source | Where it originates | Validity test | Evidence |
|---|---|---|---|---|
| 1 | SwitchLink user calibration | Produced by the SwitchLink calibration wizard (§6), stored in SwitchLink's own database | Passes §6.4 plausibility | Design |
| 2 | Controller user calibration | Flash 0x1FC040 area (left stick) per PRO-001; valid only if the 2-byte magic is present (SDL reports `b2 a1`) | Magic OK and block passes §6.4 | C3 location; unresolved discrepancy C6 for the right stick offset (0x1FC060 per ndeadly vs 0x1FC080 per SDL) |
| 3 | Factory calibration | Flash 0x130A8 (left, 9 bytes) and 0x130E8 (right, 9 bytes) per PRO-001 | Passes §6.4 | C2 (two implementations agree on parsing) |
| 4 | Fallback nominal | Built-in constants | Always valid | Design (C4) |

Notes:

- Reading flash is the Protocol layer's concern (PRO-001, command 0x02 sub 0x04). The engine receives already-parsed values.
- Priority 2 vs 1: SwitchLink does not write to controller flash (writes below 0x1F5000 are rejected anyway and flash writes carry brick risk per PRO-001). The controller's user calibration is **read-only input**; SwitchLink's own calibration is stored host-side only.
- The right-stick user calibration offset discrepancy (C6) means source 2 for the right stick is **disabled by default** until PoC-BT-01 resolves it; the engine falls to source 3 for the right stick. The left stick source 2 is permitted but remains class C3.
- If a user wants the controller's own user calibration ignored, the profile setting `useControllerUserCalibration` (default true for left, false for right pending OI-IN-02) controls priority 2.

Calibration block semantics (from notes, class C2/C3): a 9-byte block holds three 12-bit pairs: neutral (x,y), then two pairs interpreted as travel magnitudes relative to centre (the notes record that two implementations treat block[3:6] as positive travel and [6:9] as negative travel, while the ndeadly text names them max and min). Whether those pairs are **absolute extremes** or **offsets from neutral** is ambiguous in the notes. This engine therefore defines its own canonical internal form and requires the parser/calibration loader to convert:

| Canonical field | Meaning |
|---|---|
| neutralX, neutralY | Raw counts at rest |
| travelPosX, travelPosY | Distance in raw counts from neutral to the maximum in the positive direction (> 0) |
| travelNegX, travelNegY | Distance in raw counts from neutral to the extreme in the negative direction (> 0) |

The conversion rule (offset vs absolute) is OI-IN-03, **pending PoC-BT-01**; plausibility ranges below detect a wrong interpretation (an absolute max near 4095 would fail the travel range check if misread as an offset).

### 5.3 Normalization formula

For each axis independently with raw r, neutral n, positive travel Tp, negative travel Tn:

```
d  = r - n
c  = d / Tp      if d >= 0
c  = d / Tn      if d <  0
c  = clamp(c, -1, +1)
```

Properties: continuous at 0; asymmetric travel is supported (each side scales to ±1 independently); values beyond the calibrated extremes saturate rather than overflow.

Optional **gate correction** (Provisional, default off): after per-axis normalization, if radial magnitude m = sqrt(cx^2 + cy^2) > 1 then (cx, cy) is scaled by 1/m. The physical stick gate shape (circular, octagonal) is NOT FOUND; this option guarantees a unit disc and can be enabled by profile. Any octagonal gate mapping is deferred until hardware data exists (OI-IN-04).

### 5.4 Fallback nominal calibration

When no valid calibration exists: neutral = 2048 on both axes, Tp = Tn = 2047. These constants come from the 12-bit nominal range with centre 2048 (class C2 for range/centre, C4 for symmetric travel). A session using the fallback sets `quality.calibrationSource = Fallback` and the UI shows a notice recommending the calibration wizard (SL-IN-004 informational).

---

## 6. Calibration

### 6.1 Calibration objects

| Object | Scope | Persistence |
|---|---|---|
| Factory calibration | Device | Read from controller at connect; cached (DATA-001 StickCalibration, source = Factory). |
| Controller user calibration | Device | As above (source = ControllerUser). |
| SwitchLink calibration | Device | Stored by SwitchLink (source = SwitchLink). Deleting it reverts to the next priority source. |

Calibration is **device bound, not profile bound**: a profile describes feel (deadzone/curve), calibration describes hardware. Profile export excludes calibration (DATA-001 §8).

### 6.2 Calibration wizard (user procedure, FR-IN-004)

State machine:

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> CenterCapture: user starts wizard
    CenterCapture --> RangeSweep: centre stable
    CenterCapture --> Failed: unstable beyond limit
    RangeSweep --> Review: all directions covered
    RangeSweep --> Failed: timeout or insufficient coverage
    Review --> Saved: user accepts
    Review --> RangeSweep: user retries
    Review --> Idle: user cancels
    Saved --> Idle
    Failed --> Idle
```

| Step | Procedure | Computation |
|---|---|---|
| CenterCapture | User releases the stick. Collect N raw samples (T0 tap). Stable when sample standard deviation per axis <= sigma_center. | neutral = mean (rounded), also record noise estimate. |
| RangeSweep | User rotates the stick around the gate fully. The engine tracks min/max per axis and angular sector coverage (e.g. 16 sectors; each sector must have a sample with radial magnitude above a coverage threshold). | travelPos = maxRaw - neutral, travelNeg = neutral - minRaw per axis. |
| Review | Show before/after circle plot. | Must pass §6.4. |

Implementation note (P4): sector coverage is measured relative to the largest radius reached by the stick (a sector is covered when its farthest sample reaches 85 % of it, after a minimum radius of 0.4 of nominal travel). A fixed threshold of 0.85 of nominal travel was dropped because the sticks measured in PoC-BT-01 reach only about 0.84 of 2047 counts (PRO-001 §18, HW-05). Parameters (all Provisional design values pending PoC-BT-01; stored in a configuration table, not hard-coded): N = 64 samples, sigma_center = 6 raw counts, sector count = 16, coverage threshold = 0.85 normalized, sweep timeout = 30 s. These are tuning knobs, not device facts.

### 6.3 Calibration scope limits

- The wizard never writes to the controller (§5.2).
- Calibration of triggers is not applicable (digital).
- Motion calibration is separate ([MOT-001](MOT-001-Motion-Engine-Specification.md) §7).

### 6.4 Plausibility validation

A calibration (any source) is valid iff all hold:

| Check | Rule | Basis |
|---|---|---|
| Neutral range | 1200 <= neutral <= 2900 on each axis | Plausibility range used by an independent implementation (class C2; research notes §7: centre 1200..2900) |
| Travel range | 600 <= each travel <= 2048 | Same source (travel 600..2048) |
| No overflow | neutral + travelPos <= 4095 + margin and neutral - travelNeg >= 0 - margin, margin = 64 | Design; guards offset-vs-absolute misinterpretation |
| Finite | all values finite and travels > 0 | Design |

Failing a check yields SL-IN-003 (block invalid) and fallback to the next source; if all fail, SL-IN-004 (fallback in use).

---

## 7. Deadzones (FR-IN-005)

### 7.1 Parameters

| Parameter | Symbol | Range | Meaning |
|---|---|---|---|
| Mode | | `None`, `Radial`, `Axial` | Deadzone geometry |
| Inner deadzone | d_in | 0.00 to 0.50 | Below this the output is zero |
| Outer deadzone | d_out | d_in + 0.05 to 1.00 | At or above this the output saturates to 1.0 (compensates stick wear or limited gate) |

Validation: 0 <= d_in < d_out <= 1 and d_out - d_in >= 0.05; otherwise SL-IN-006 and the previous valid configuration stays active. Per-stick settings (left and right independent) are required.

### 7.2 Radial deadzone

Input (cx, cy), m = sqrt(cx^2 + cy^2).

```
if m <= d_in:           out = (0, 0)
else:
    s   = min(1, (m - d_in) / (d_out - d_in))
    out = (cx / m, cy / m) * s
```

Preserves direction exactly (no axis snapping), so slow diagonal movement stays diagonal. Recommended default for general use.

### 7.3 Axial deadzone

Applied independently per axis a in {x, y}:

```
if |ca| <= d_in:  oa = 0
else:             oa = sign(ca) * min(1, (|ca| - d_in) / (d_out - d_in))
```

Axial mode removes small off-axis components (useful for steering or menu navigation, at the cost of direction distortion near axes). Selected by the Racing profile (DATA-001 §9).

### 7.4 Interaction with calibration

Deadzone operates on the **calibrated** normalized value, so deadzone is expressed as a fraction of calibrated travel, not raw counts. A recalibration therefore changes effective raw dead area; the UI shows the raw-equivalent for information.

### 7.5 Defaults

No factory deadzone values exist in the sources (NOT FOUND). Defaults are defined per default profile in DATA-001 §9 as Provisional values and are expected to change after hardware tuning (PoC-BT-01 follow-up). Engine-level fallback when a profile is missing: Radial, d_in = 0.10, d_out = 0.98 (design default).

---

## 8. Response Curves (FR-IN-007)

Curves transform the magnitude after deadzone. For radial mode the curve acts on magnitude m' in [0,1] and preserves direction: `out = unit(v) * f(m')`. For axial mode it acts on each axis' |value| with sign preserved.

| Curve | Formula | Parameters | Notes |
|---|---|---|---|
| Linear | f(m) = m | none | Default |
| Power | f(m) = m^p | p in [0.5, 3.0] | p > 1 softens centre (precision); p < 1 sharpens |
| S-curve | f(m) = (1 - s) * m + s * (3m^2 - 2m^3) | s in [0, 1] | Smoothstep blend; flat near 0 and 1 |
| Piecewise-linear (custom) | linear interpolation through control points (m_i, f_i), i = 0..K-1 | 2 <= K <= 8 | Points: m strictly increasing, m_0 = 0, m_(K-1) = 1, f_i in [0,1], f non-decreasing, f_0 = 0 |

Curve validation failures raise SL-IN-007; the previous curve remains active. All curves are evaluated analytically (no tables needed except custom); optional precomputed lookup (e.g. 256 entries with linear interpolation) is an implementation freedom if it keeps error below 1/4096 of the output range (the 12-bit input resolution), verified by TC-IN-007a.

Monotonicity requirement protects against inverse response (a larger physical deflection never yields a smaller output).

---

## 9. Sensitivity, Inversion and Axis Swap

### 9.1 Sensitivity (FR-IN-006)

`f_s(m) = clamp(g * f(m), 0, 1)`, with g in [0.25, 2.0] (design range). g > 1 causes saturation before full deflection; g < 1 caps maximum output. Per-stick settings; default g = 1.0. Sensitivity is applied to magnitude (radial) or per axis (axial) consistently with §7.

An optional per-axis scale (aspect ratio) `gx, gy` is allowed for axial mode only; for radial mode it would deform the circle and is not permitted (validation SL-IN-006).

### 9.2 Axis inversion (FR-IN-008)

Booleans `invertX`, `invertY` per stick: `cx' = -cx`, `cy' = -cy`. Applied at stage S3 (before deadzone). Because a radial deadzone and curve are symmetric under sign change, order has no effect for radial processing; for axial parameters inversion is applied first so the parameters stay attached to the logical axis.

### 9.3 Axis swap

`swapXY` per stick exchanges cx and cy (used for rotated hold orientations). Optional `swapSticks` swaps left and right outputs at the remap stage (§13.3).

---

## 10. Filters

Filters are optional, default off for sticks (to protect latency, NFR-004).

### 10.1 Jitter hysteresis (change gate)

Parameter eps in [0, 0.02]. If `|x_n - y_(n-1)| < eps` for each axis then hold the previous output on that axis. Reduces output chatter near thresholds and prevents redundant HID reports (supports FR-VH-011). Default 0 (disabled in Default profile; Precision profile enables a small value).

### 10.2 Exponential moving average

```
alpha = 1 - exp(-dt / tau)
y_n   = y_(n-1) + alpha * (x_n - y_(n-1))
```

with dt = difference of `receivedAt` between consecutive frames (host monotonic clock) and tau the time constant. Using dt makes the filter independent of report rate (the rate on macOS is unknown, see §15). Added latency is on the order of tau. Allowed tau in [0, 50] ms; 0 disables. When dt exceeds 4 * tau or a gap/neutral event occurs, the filter state is reset to the new input (prevents smearing after reconnect).

### 10.3 Options evaluated

| Filter | Pros | Cons | Decision |
|---|---|---|---|
| None | Zero latency | Noise visible | Default |
| Hysteresis (§10.1) | Trivial, deterministic | Introduces small deadband at output | Available |
| EMA (§10.2) | Simple, rate independent | Lag proportional to tau | Available |
| One-Euro (adaptive cutoff) | Low lag when moving fast, smooth when still | More parameters, harder to test | Deferred beyond 1.0 (candidate) |
| Median filters | Removes single-sample spikes | Adds one-sample latency, nonlinear | Not selected |

### 10.4 Buttons

No filtering or debounce is applied by default: mechanical bounce, if present, is not documented and there is no evidence of need. An optional minimum-press-duration debounce is reserved as profile setting (default 0 ms) and is not part of 1.0 acceptance.

---

## 11. Drift Detection (FR-IN-009)

### 11.1 Definition

Drift: a stick reports a stable non-zero displacement while the user is not touching it. The engine cannot know whether a stick is touched; hence two modes with different confidence.

### 11.2 Passive monitor (advisory, low confidence)

Taps the **calibrated, pre-deadzone** value (T1) so statistics are not distorted by deadzone or filter.

State per stick: ring buffer of the last W samples (value pairs with timestamps).

Candidate drift condition (all must hold continuously for at least T_min):

1. Window covers at least T_min of wall time and at least N_min samples.
2. Stability: for both axes, maximum absolute deviation from the window mean <= sigma_max.
3. Offset: `delta_lo <= |mean| <= delta_hi` where |mean| is the magnitude of the mean vector.
4. Idle context: no other input activity (no button edges, other stick within its own deadzone) during the window.

Outputs a `driftSuspected` flag in `quality` and a diagnostic record (DiagnosticRecord kind `DriftSuspected`, DATA-001) with mean offset and duration. Passive detection can produce false positives (user resting a stick intentionally); therefore it never changes any setting and it is rate limited (at most one notification per stick per session).

Provisional parameter defaults (design; to be tuned on hardware): T_min = 5 s, N_min = 30, sigma_max = 0.01, delta_lo = 0.04, delta_hi = 0.5.

### 11.3 Active test (definitive)

Input Tester offers a guided "Release both sticks" test lasting T_active (Provisional 3 s) that reuses CenterCapture (§6.2). Result classes:

| Result | Condition | Recommendation |
|---|---|---|
| Healthy | |mean| <= d_in_current * 0.5 | None |
| Drifting but compensable | d_in_current * 0.5 < |mean| <= 0.25 | Increase d_in or recalibrate centre |
| Severe drift | |mean| > 0.25 | Controller hardware issue; advise service/replacement |

### 11.4 Rules

- Drift handling never writes calibration or profile without explicit user confirmation (INP-P6).
- Neutral offset reported by the active test is compared with the stored neutral to hint at a calibration change (a shift larger than 3 sigma_center suggests recalibration).
- Drift events appear in diagnostics (FR-IN-009, SL-IN-010 informational).

```mermaid
stateDiagram-v2
    [*] --> Observing
    Observing --> Candidate: stable offset within bounds
    Candidate --> Observing: movement, activity or offset leaves bounds
    Candidate --> Suspected: duration >= T_min
    Suspected --> Observing: input activity or offset gone
    Suspected --> Notified: first time this session
    Notified --> Observing: activity
```

---

## 12. Button Processing

1. Parser delivers wire bits mapped to logical IDs.
2. SOCD resolution for the D-pad (§3.2).
3. Hat derivation.
4. Remapping (§13).
5. Edge computation versus previous output ButtonSet.

Home and Capture are treated as ordinary buttons by the engine; any reservation by macOS or by the virtual device is HID-001's concern.

Simultaneous press of an arbitrary number of buttons is supported (set semantics, no ghosting model).

---

## 13. Remapping (FR-IN-012)

### 13.1 Model

A profile contains a **ButtonMapping** (entity in DATA-001): an ordered set of rules.

| Rule type | Source | Target | Notes |
|---|---|---|---|
| Button to button | one logical button | one logical button or `None` | `None` disables the button. |
| Stick swap | left stick, right stick | exchange outputs | Optional. |
| Button to axis (digital-to-analog trigger synthesis) | ZL or ZR | a virtual analog trigger axis | Output 0.0 or 1.0, optional linear ramp time r in [0, 200] ms (Provisional). Only meaningful if HID-001 exposes analog trigger axes. |
| D-pad to stick | D-pad directions | left stick emulation vectors | Optional, Provisional; subject to SOCD policy. |

### 13.2 Semantics

- Rules are evaluated on the **physical logical** button set; they do not chain (a rule's output is never the input of another rule). This makes mapping a pure function from source set to target set and avoids cycles.
- Many-to-one is allowed (any source pressed activates the target = logical OR). One-to-many is not allowed in 1.0 (SL-IN-008 on import/edit).
- Swapping two buttons is expressed as two independent rules (A to B and B to A) and is valid because rules do not chain.
- Unmapped sources pass through unchanged.

### 13.3 Validation

On save or import: every source and target exists in the enumeration of §3.1; no one-to-many; no duplicate rule for the same source; stick swap at most once. Violations raise SL-IN-008 listing the conflicting rule. Invalid mappings are rejected as a whole; the previously active mapping stays.

### 13.4 Application timing

Mapping is a configuration snapshot swapped atomically at a frame boundary (§17.3). When a mapping changes while a button is held, the engine releases the old target and presses the new target in the next frame with correct edges (no stuck input).

---

## 14. Events

### 14.1 Event types

| Event | Trigger | Payload |
|---|---|---|
| ButtonPressed / ButtonReleased | Edge in final ButtonSet | button, timestamp, generation |
| HatChanged | Hat state changes | old, new |
| StickMoved | Output stick changes by more than eps_event (default: any change after hysteresis) | stick, value, timestamp |
| StateUpdated | Every produced state | NormalizedInputState |
| DriftSuspected | §11.2 | stick, offset |
| CalibrationChanged | New calibration applied | stick, source |
| ReportGap | Counter discontinuity | missed count |
| InputFault | SL-IN-* with severity warning or above | error code |

### 14.2 Delivery channels

| Channel | Semantics | Consumers | Loss policy |
|---|---|---|---|
| State channel | Conflated latest value; consumers always see the newest state. | Virtual HID publisher | Intermediate analog states may be skipped; **button edges are never lost** because the state contains the full ButtonSet (consumer diffs against its last published state). |
| Event channel | Ordered, bounded buffer (Provisional capacity 256 per consumer) | Input Tester, diagnostics, profile tools | Analog-only events dropped oldest-first on overflow; button events are never dropped; overflow is reported once as SL-IN-012 informational. |

This realizes ADR-008 (internal event model) for input; the performance-sensitivity of that ADR is Provisional.

### 14.3 Ordering and timing guarantees

- Within one device, states are produced in the order reports arrive; `generation` increases by exactly 1 per state.
- Events derived from one frame carry the same generation and are delivered in the order: buttons, hat, sticks.
- No guarantee across devices (multi-controller is out of scope for 1.0 unless stated in SRS-001).

### 14.4 Visual testing support (FR-IN-011)

Input Tester displays: all logical buttons (lit while pressed), D-pad hat, both sticks as dot-on-circle for taps T1 to T4 with deadzone and curve overlays, calibrated coordinates numerically, a recent-event list, measured report rate and jitter (§15), and the drift test (§11.3). All data comes from the taps and the event channel; the UI performs no computation beyond drawing.

---

## 15. Update Rate and Timing

### 15.1 Facts and unknowns

| Item | Value | Evidence |
|---|---|---|
| Console uses 5 ms connection interval (below the standard 7.5 ms minimum) via a vendor HCI command | documented | C3 (PRO-001) |
| Default stacks that do not change the interval limit input to about 16.66 Hz (a 60 ms interval example on another OS) | documented | C3 |
| macOS CoreBluetooth gives no public API to set connection interval | per Apple notes: not found in docs | UNCONFIRMED (apple-apis-notes §4) |
| Actual input report rate achievable on macOS | **Not known** | Pending PoC-BT-01 (measure) |

Consequently the engine does **not** assume a fixed rate. It processes each report on arrival and derives time-dependent behavior (filters, drift windows) from timestamps.

### 15.2 Output rate

One NormalizedInputState is produced per accepted frame. Conflation to a lower HID publish rate, if needed, is a consumer decision (HID-001) and must preserve button edges (§14.2).

### 15.3 Loss and gap detection

The u8 report counter increases by one per report (class C3). The expected next counter is `(last + 1) mod 256`. A mismatch means missed reports: emit ReportGap and SL-IN-009 (informational, rate limited). Counter gaps are expected under BLE interference and are not faults. When a gap is detected the filters keep state (button set is a full snapshot, nothing is lost semantically).

### 15.4 Latency budget

NFR-004 targets P95 < 10 ms for internal processing and NFR-005 targets < 20 ms end to end (targets, not guarantees; see SRS-001 and PERF-001). The Input Engine's share is a **proposed allocation** to be validated by PERF-001 measurement: the whole pipeline of this document must be a small fraction (proposed <= 5 percent of the NFR-004 budget, i.e. about 0.5 ms at P95). The pipeline cost is dominated by a few floating-point operations per axis, so this is expected to hold; it is Provisional until measured (TC-NFR-004 in TST-001).

---

## 16. Integration with Virtual HID (HID-001)

### 16.1 Contract

| Direction | Data | Owner of definition |
|---|---|---|
| INP to HID | NormalizedInputState via the state channel | This document §3.5 |
| HID to INP | Quantization request: none (HID-001 quantizes) | HID-001 |
| HID to INP | "Device not available" signal | HID-001 notifies; INP does not need it |
| Controller Coordinator to INP | session start/stop, neutral request | SDD-001 |

### 16.2 Mapping to descriptor

HID-001 owns the report descriptor and the mapping from logical buttons, hat and sticks to HID usages (the descriptor design is pending PoC-VH-01 and the CoreHID vs DriverKit decision, ADR-006/ADR-007 Provisional). The Input Engine supplies stable logical identities so descriptor design never changes input processing.

### 16.3 Duplicate and stuck events (FR-VH-005, FR-VH-006, FR-VH-011)

- `generation` and `changedMask` let HID-001 skip publishing identical states after quantization.
- On disconnect, device removal, protocol recovery and sleep entry, the engine emits the neutral state once; HID-001 publishes it before releasing the virtual device (FR-VH-006, FR-VH-007, FR-VH-012).
- After wake or reconnect the first frame is published as a full state (buttons that are held at that instant are reported as pressed with edges).

### 16.4 Ownership of "who processes"

Remapping and deadzones happen **before** the virtual device. Consumers of the virtual device (games, Steam) see processed values; raw values remain available only inside SwitchLink (taps). Rationale: games cannot be asked to apply SwitchLink calibration.

---

## 17. Concurrency, Lifecycle and Configuration

### 17.1 Execution model

The Input Engine is an isolated actor (ADR-004). All mutable state (calibration, filters, drift buffers, previous ButtonSet) is actor-isolated. Input frames enter as asynchronous messages from the Protocol layer's ordered stream. Back-pressure: if the actor falls behind, frames are conflated by the stream to the newest frame, with button transitions folded into the next frame via the previous-set diff (the same mechanism as §14.2).

### 17.2 Lifecycle

| State | Entered on | Behavior |
|---|---|---|
| Stopped | Initial / device removed | No output |
| Starting | Session start | Load calibration bundle and profile snapshot; validate; emit neutral |
| Running | First valid frame | Normal processing |
| Suspended | Sleep entry, protocol recovery | Emit neutral; discard filter state and drift windows |
| Faulted | Unrecoverable configuration error | Emit neutral; SL-IN-* error; retry on new configuration |

### 17.3 Configuration changes

Configuration (profile, calibration, mapping) is an immutable snapshot. Updates arrive as a message and become active at the next frame boundary; the engine never evaluates a frame with half-old/half-new settings. Invalid snapshots are rejected, the previous remains active, and an error is raised (SL-IN-006/007/008). Profile switching while connected therefore never drops frames.

### 17.4 Failure isolation

Errors never terminate the pipeline: an invalid frame is dropped (SL-IN-001/002) and the previous state is retained **only for up to** the stale limit (Provisional 250 ms), after which neutral is emitted (INP-P5). If the Protocol layer reports link loss, neutral is emitted immediately.

---

## 18. Error Handling

The error catalogue (code, description, severity, cause, recovery, user message, diagnostic info) is authoritative in [API-001](../05-Application/API-001-Internal-Interfaces.md) §Error Model. The codes below are the Input Engine's allocation, proposed here so that API-001 can import them; any divergence is resolved in API-001.

| Code | Meaning | Severity | Engine behavior |
|---|---|---|---|
| SL-IN-001 | Input frame malformed (missing mandatory fields) | Warning | Drop frame, count |
| SL-IN-002 | Raw stick value out of 0..4095 | Warning | Drop frame, count; indicates parser defect |
| SL-IN-003 | Calibration block failed plausibility (§6.4) | Warning | Fall to next calibration source |
| SL-IN-004 | Using fallback nominal calibration | Info | Notify user; session continues |
| SL-IN-005 | Controller user-calibration magic invalid or unreadable | Info | Fall to factory source |
| SL-IN-006 | Invalid deadzone or sensitivity parameters | Error (config) | Reject update, keep previous |
| SL-IN-007 | Invalid response curve definition | Error (config) | Reject update, keep previous |
| SL-IN-008 | Remap conflict or invalid rule | Error (config) | Reject update, keep previous |
| SL-IN-009 | Report counter gap | Info | Emit ReportGap, rate limited |
| SL-IN-010 | Drift suspected | Info | Notify, diagnostic record |
| SL-IN-011 | Unknown button bit set | Info | Ignore bit, log once per bit |
| SL-IN-012 | Event buffer overflow | Info | Drop analog-only events, log once |
| SL-IN-013 | Pipeline exceeded processing time budget | Warning | Log with measured time; PERF diagnostics |
| SL-IN-014 | Input stale, forced neutral | Warning | Emit neutral (§17.4) |

Diagnostic info attached to every error: device identifier (privacy-redacted by default per SEC-001), session ID, generation, relevant parameter names, calibration source. No stick positions are logged by default beyond aggregate statistics (privacy, NFR-009).

---

## 19. Test Cases

Test case ID rule: primary test of FR-IN-nnn is TC-IN-nnn, additional cases use letter suffixes; level attribute (UT unit, PT protocol, HT hardware, IT integration, ST stress) is a column and is catalogued in [TST-001](../06-Engineering/TST-001-Testing-Strategy.md), which owns the full catalogue. This table is the Input Engine's authoritative input to TST-001.

| ID | Requirement | Level | Description | Pass criterion |
|---|---|---|---|---|
| TC-IN-001 | FR-IN-001 | UT | Feed each logical button bit individually; verify the ButtonSet. | Exactly the expected bit set; no other changes. |
| TC-IN-001a | FR-IN-001 | UT | All buttons simultaneously and random combinations. | State equals the input set. |
| TC-IN-001b | FR-IN-001 | UT | D-pad all 16 combinations and hat table (§3.2) with each SOCD policy. | Hat per table; policy behavior as defined. |
| TC-IN-001c | FR-IN-001 | HT | Press every physical button on a real Pro controller. | Input Tester lights each logical button once; Home and Capture noted per HID-001. |
| TC-IN-002 | FR-IN-002 | UT | Raw synthetic stick packs round-trip: raw (2048,2048) yields centre; (0,0), (4095,4095), (4095,0), (0,4095) extremes. | Normalized values within 1e-6 of expected with fallback calibration. |
| TC-IN-002a | FR-IN-002 | HT | Rotate both sticks on hardware. | Plot covers the gate; no axis swap or inversion error. |
| TC-IN-003 | FR-IN-003 | UT | Normalization table (§5.3): negative, positive, asymmetric travel, saturation beyond travel. | Output in [-1, 1], continuous at 0, saturating. |
| TC-IN-003a | FR-IN-003 | UT | Property test: random raw and valid calibration. | Never NaN/Inf; |c| <= 1. |
| TC-IN-004 | FR-IN-004 | UT | Calibration source precedence (§5.2): all combinations of valid/invalid sources. | Expected source chosen and reported. |
| TC-IN-004a | FR-IN-004 | UT | Plausibility checks (§6.4) boundary values. | Valid/invalid per rule table. |
| TC-IN-004b | FR-IN-004 | UT | Wizard state machine with synthetic sample streams (stable, unstable, partial coverage). | State transitions per §6.2; computed neutral and travel within one count of expected. |
| TC-IN-004c | FR-IN-004 | HT | Run wizard on hardware, compare to factory values. | Plausible and reproducible (two runs within tolerance fixed after PoC). |
| TC-IN-005 | FR-IN-005 | UT | Radial and axial deadzone formulas (§7) at boundary points, including d_in, d_out and diagonal. | Output matches formulas within 1e-6; direction preserved in radial mode. |
| TC-IN-005a | FR-IN-005 | UT | Invalid parameters (d_in >= d_out, negative). | SL-IN-006, previous config retained. |
| TC-IN-006 | FR-IN-006 | UT | Sensitivity gain from 0.25 to 2.0. | Output equals clamp(g*f(m)). |
| TC-IN-007 | FR-IN-007 | UT | Each curve (§8) sampled at 0, 0.25, 0.5, 0.75, 1. | Matches formulas; monotone. |
| TC-IN-007a | FR-IN-007 | UT | Lookup-table implementation (if used) versus analytical. | Error < 1/4096. |
| TC-IN-007b | FR-IN-007 | UT | Invalid custom curves (non-monotone, bad endpoints, K out of range). | SL-IN-007. |
| TC-IN-008 | FR-IN-008 | UT | Invert X, Y, both; swap XY. | Signs and axes exchanged exactly. |
| TC-IN-009 | FR-IN-009 | UT | Drift monitor with synthetic streams: stable offset, noisy centre, intentional hold at 0.9, activity breaks. | Suspected only for the stable mid-offset stream; none for others. |
| TC-IN-009a | FR-IN-009 | HT | Active drift test on a healthy controller. | Result Healthy. |
| TC-IN-009b | FR-IN-009 | UT | Passive monitor never modifies calibration or profile. | No configuration writes (spy). |
| TC-IN-010 | FR-IN-010 | UT | Event generation for sequences of states (edges, hat, sticks). | Events match expected list and order. |
| TC-IN-010a | FR-IN-010 | UT | Overflow of the event channel. | Button events retained; SL-IN-012 raised once. |
| TC-IN-010b | FR-IN-010 | UT | Counter gap sequences (including wrap 255 to 0). | ReportGap and SL-IN-009 only on true gaps. |
| TC-IN-011 | FR-IN-011 | IT | Input Tester with simulated pipeline taps T0 to T4. | All taps reflect their stage values within one frame. |
| TC-IN-011a | FR-IN-011 | IT | UI frame rate while input at maximum rate. | Meets UI 60 FPS target (target, see PERF-001). |
| TC-IN-012 | FR-IN-012 | UT | Remap rules: swap A/B, disable button, many-to-one, stick swap. | Output set as defined; no chaining. |
| TC-IN-012a | FR-IN-012 | UT | Invalid maps (one-to-many, duplicates). | SL-IN-008, previous retained. |
| TC-IN-012b | FR-IN-012 | UT | Remap change while a button is held. | No stuck button; edges correct. |
| TC-IN-013 | FR-VH-006 (shared) | IT | Disconnect during held inputs. | Neutral state emitted once; HID-001 releases. |
| TC-IN-014 | NFR-004 (shared) | ST | Per-frame pipeline time distribution at replay rate of at least 1 kHz synthetic input. | P95 within allocation of §15.4 (target; verified by PERF-001). |
| TC-IN-015 | NFR-014 | UT | Replay of recorded frame traces (golden files). | Deterministic identical output. |

TC-IN-013 to TC-IN-015 are cross-cutting cases primarily owned by their respective requirement entries in TST-001; they are listed for completeness.

Golden test vectors (derived from the documented packing formula, synthetic, not captured from hardware): bytes 00 08 80 decode to (2048, 2048); FF 0F 00 to (4095, 0); 00 F0 FF to (0, 4095).

---

## 20. Acceptance Criteria (subsystem level)

| ID | Criterion | Related AC |
|---|---|---|
| ACC-IN-01 | All 18 FR-IN-001 inputs (14 buttons plus the four D-pad directions) are observable in the Input Tester on real hardware, and none are reported when not pressed. | AC-03 |
| ACC-IN-02 | Both sticks cover the full normalized range in the Input Tester with factory or user calibration; centre reads within the configured inner deadzone at rest on a healthy controller. | AC-04 |
| ACC-IN-03 | Calibration wizard completes, persists, survives restart and is applied at next session. | AC-05 |
| ACC-IN-04 | Deadzone, curve, sensitivity, inversion and remap changes take effect without reconnecting and without stuck inputs. | AC-12 |
| ACC-IN-05 | Disconnect, sleep and reconnect produce neutral states and no stuck buttons at the virtual device. | AC-13, AC-14 |
| ACC-IN-06 | Drift test result is available in Diagnostics. | AC-16 |
| ACC-IN-07 | The engine contains no protocol-specific constants (checked by review and by dependency rule in SDD-001). | NFR-012 |

Items depending on hardware not yet available (ACC-IN-01 to ACC-IN-03, -06) cannot be marked complete from unit tests; they stay open until hardware verification (rule: unverifiable items are documented, never marked complete).

---

## 21. Open Items

| ID | Item | Resolution path |
|---|---|---|
| OI-IN-01 | Physical Y direction and sign of raw stick values relative to SwitchLink convention | **Closed for one unit** (PRO-001 HW-16): raw Y is +Y up, no flip needed; `flipWireY` stays false by default and remains as the single correction point |
| OI-IN-02 | Whether to honour controller user calibration for the right stick (location discrepancy C6) | PoC-BT-01 flash-read comparison |
| OI-IN-03 | Interpretation of calibration block pairs (absolute vs offset) | PoC-BT-01 |
| OI-IN-04 | Stick gate shape (circular/octagonal) and need for gate mapping | Hardware measurement |
| OI-IN-05 | Achievable input report rate on macOS and effect on filters/drift windows | PoC-BT-01 |
| OI-IN-06 | Default deadzone/curve values for built-in profiles | Tuning after hardware access |
| OI-IN-07 | Exposure of GL, GR, C buttons in the virtual device | HID-001, PoC-VH-01 |

---

## Sources

| # | Source | Used for |
|---|---|---|
| S1 | Research notes `research/nintendo-protocol-notes.md` sections 6, 7, 10 (button masks, stick packing, calibration blocks, contradictions C4 to C6) | Facts with evidence classes |
| S2 | https://github.com/ndeadly/switch2_controller_research (hid_reports.md, memory_layout.md, commit a3306b47...) | Report 0x09 layout, calibration locations (class C3; repository has no license: cited, not copied) |
| S3 | https://github.com/libsdl-org/SDL/blob/main/src/joystick/hidapi/SDL_hidapi_switch2.c | Stick packing, calibration parsing, magic `b2 a1` (zlib) |
| S4 | https://github.com/aureliendesert/switch2bridge-macos (Switch2Bridge.py) | Stick packing, plausibility ranges (MIT) |
| S5 | `research/apple-apis-notes.md` section 1, 5 | CoreHID virtual device, GameController behavior (consumers of this engine's output) |
| S6 | PRO-001 / HID-001 / DATA-001 / API-001 (this package) | Cross references |

Mathematical formulas in this document (radial/axial deadzone, power/smoothstep curves, EMA) are standard signal-processing constructs defined here; they are design specifications, not device facts.

## Revision History

| Version | Date | Author role | Change |
|---|---|---|---|
| 1.0-draft | 2026-12-19 | Input Systems Engineer | Initial draft |
