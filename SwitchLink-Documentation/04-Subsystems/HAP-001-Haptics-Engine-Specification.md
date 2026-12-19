# HAP-001 Haptics Engine Specification

| Field | Value |
|---|---|
| Document ID | HAP-001 |
| Title | Haptics Engine Specification (Layer L7) |
| Version | 1.0-draft |
| Status | Provisional (device encoding blocked on PoC-HA-01) |
| Owner role | Haptics Systems Engineer |
| Subsystem ID | HA |
| Related docs | [SDD-001](../01-Architecture/SDD-001-System-Architecture.md), [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [HID-001](HID-001-Virtual-Controller-Architecture.md), [INP-001](INP-001-Input-Engine-Specification.md), [MOT-001](MOT-001-Motion-Engine-Specification.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md), [UI-001](../05-Application/UI-001-User-Interface-Specification.md), [SEC-001](../06-Engineering/SEC-001-Security-and-Permissions.md), [TST-001](../06-Engineering/TST-001-Testing-Strategy.md), [RISK-001](../07-Operations/RISK-001-Risk-Register.md), [ADR-001](../01-Architecture/ADR-001-Architecture-Decisions.md) |
| Validation status | **The BLE HD rumble payload format is NOT FOUND.** No haptic behavior has been verified on hardware (no class C1 data). This document specifies the device-independent engine, the encoder abstraction and the evidence-collection plan (PoC-HA-01). Library effect parameters are SwitchLink design values, not device facts. |

---

## 1. Purpose, Scope and Requirements

### 1.1 Purpose

The Haptics Engine lets SwitchLink and external sources play vibration effects on the Nintendo Switch 2 Pro Controller. It owns the effect model, scheduling, mixing, priorities, queueing, interruption and safety, and defines an **abstraction layer** between device-independent effects and the (currently unknown) BLE encoding.

### 1.2 Scope boundaries

| In scope | Out of scope (owner) |
|---|---|
| Effect model, internal representation, rendering, priorities, queue, interruption, library, API, safety, manual-test requirements, encoder abstraction and backends | Bytes on the wire, ATT write mechanics, command framing ([PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md)); the Haptics Studio screen ([UI-001](../05-Application/UI-001-User-Interface-Specification.md)); how output reports from games reach the engine ([HID-001](HID-001-Virtual-Controller-Architecture.md)) |

### 1.3 Requirements covered

| Requirement | Summary | Section |
|---|---|---|
| FR-HA-001 | Control HD rumble | §5, §6 |
| FR-HA-002 | Encode commands | §6 |
| FR-HA-003 | Configure intensity | §7.2 |
| FR-HA-004 | Configure frequency | §7.1 |
| FR-HA-005 | Create patterns | §3.3, §10 |
| FR-HA-006 | Play effects | §9, §14 |
| FR-HA-007 | Interrupt effects | §8.4 |
| FR-HA-008 | Manage priority | §8.1 |
| FR-HA-009 | Manage effect queue | §8.3 |
| FR-HA-010 | Manual tests | §12 |
| AC-07 | HD rumble (1.0 acceptance) | §18 |
| NFR-004, NFR-008, NFR-009 | Latency target, stability, privacy | §5, §11, §15 |

Requirement definitions live only in [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md).

---

## 2. Evidence Base

Classes: C1 verified on hardware, C2 reliable source, C3 inferred by reverse engineering, C4 hypothesis. **No item is C1.**

| ID | Fact | Class | Source |
|---|---|---|---|
| HAP-E01 | Pro output report 0x02 is written to the characteristic with UUID `cc483f51-9258-427d-a939-630c31f72b05` (write without response; ATT handle 0x0012 in the author's firmware dump). Layout: byte 0 report ID (`00` on BLE), bytes 0x1..0x10 left LRA data (16 bytes), 0x11..0x20 right LRA data (16 bytes), then reserved bytes | C3 | ndeadly bluetooth_interface.md / hid_reports.md |
| HAP-E02 | The same two 16-byte blocks precede the command on characteristic `3dacbc7e-6955-40b5-8eaf-6f9809e8b379` (handle 0x0016, rumble plus command combined), with report ID byte `00` first | C3 | ndeadly |
| HAP-E03 | The format of the 16-byte "packed HD rumble data" for BLE | **NOT FOUND** | ndeadly |
| HAP-E04 | Command 0x0A subcommand 0x02 plays a built-in sample: data `<id> 00 00 00`; ids 0 silence, 1 low buzz about 1 s, 2 search tone, 3 soft click (connection), 4 low-battery(?), 5 stronger click, 6/7 short beeps | C3 | ndeadly commands.md |
| HAP-E05 | Command 0x0A subcommand 0x08 "send vibration data" with 0x14 bytes; format "not fully understood"; the Pro init trace and SDL send the same constant payload | C3 | ndeadly, SDL |
| HAP-E06 | USB-only reference encoding (SDL): output report 0x02, length 64; byte 1 = 0x50 or (sequence and 0x0F); bytes 2..6 hold a 5-byte HD value in Switch 1 style: `b0 = hf & 0xFF; b1 = ((ha >> 4) & 0xFC) or ((hf >> 8) & 3); b2 = (ha >> 12) or (lf << 4); b3 = (la & 0xC0) or ((lf >> 4) & 0x3F); b4 = la >> 8` where hf/lf are high/low band frequency codes and ha/la high/low band amplitude codes. The byte-1 construction as stated in the notes is ambiguous (the notes write it as `0x50 | (seq & 0xF)`) | C3, USB only; BLE applicability unknown | SDL |
| HAP-E07 | SDL USB defaults: high-band frequency code 0x187, low-band frequency code 0x112, amplitude cap 29000 of 65535 (about 0.4425), commented as "can get so strong it might be dangerous"; send interval 12 ms | C3 | SDL |
| HAP-E08 | Haptic frequency/amplitude tables, LRA resonant frequency, actuator type per side beyond "LRA" labels | **NOT FOUND** | |
| HAP-E09 | Whether vibration persists without periodic refresh, and its auto-stop behavior | **NOT FOUND** | |
| HAP-E10 | Achievable write rate over BLE on macOS | Unknown, pending PoC-BT-01 | |

Consequences: (1) HD effects cannot be encoded for BLE until PoC-HA-01 produces evidence (§6.5); (2) the engine is designed so that the PoC changes one component (the encoder backend) and the frequency map, not the effect model or API; (3) the fallback backend using built-in samples (HAP-E04) allows a degraded but real feedback path earlier.

---

## 3. Effect Model

### 3.1 Concepts

| Concept | Definition |
|---|---|
| Actuator channel | Left or Right (two LRA blocks, HAP-E01). Effects may address one channel or both with a balance. |
| Band | A frequency/amplitude component of an actuator's output. The reference encoding carries two bands per actuator (high and low, HAP-E06). The internal model carries up to two bands; the second is optional and default off. |
| Amplitude | Normalized 0.0 to 1.0, where **1.0 equals the backend's safe amplitude ceiling** (§11.1), not the hardware maximum. |
| Frequency position | Normalized 0.0 to 1.0 across the device's usable frequency range for a band, mapped to physical frequency by a `FrequencyMap` that is unknown until PoC-HA-01 (HAP-E08). Effects are therefore expressed in normalized positions. |
| Segment | Piece of an effect with duration and start/end values for amplitude and frequency position, and an interpolation mode. |
| Envelope | Attack, hold (sustain) and release times applied around the segment sequence. |
| Effect | A named, versioned definition (identifier, kind, tracks of segments per channel, envelope, loop count, default priority). |
| Playback | A running instance of an effect with parameters (intensity scale, balance, priority override). |

### 3.2 Effect definition structure

| Field | Type | Constraint | Meaning |
|---|---|---|---|
| id | stable string identifier | unique; library effects have reserved ids | |
| name | text | 1 to 64 characters | |
| kind | enumeration | Click, SoftImpact, HeavyImpact, Explosion, Pulse, Continuous, Custom (library kinds), External (generated from game rumble) | |
| channels | set of {Left, Right} | non-empty | Channels the tracks drive |
| tracks | per channel: ordered list of segments | at most 64 segments per track | |
| segment.duration | integer ms | 1 to 10000 | Rounded up to the frame period when played |
| segment.amplitudeStart / End | real | 0.0 to 1.0 | |
| segment.frequencyStart / End | real | 0.0 to 1.0 | |
| segment.interpolation | enumeration | Step, Linear, EaseIn, EaseOut | |
| segment.band | enumeration | Primary, Secondary | Secondary is optional |
| envelope.attack / release | integer ms | 0 to 2000 | Linear ramps |
| loops | integer or Infinite | 1 to 1000, or Infinite | Infinite requires the watchdog (§11.3) |
| defaultPriority | enumeration | see §8.1 | |
| totalDuration | derived | at most 60000 ms for finite effects | |

Limits (segments, durations) are design bounds (Provisional); they exist to keep memory bounded and tests exhaustive.

### 3.3 Patterns (FR-HA-005)

A pattern is an effect whose track is a sequence of segments, optionally with a repeat count. Authoring operations: add/remove/reorder segments, copy to other channel, mirror L/R, scale amplitude, stretch time, loop. Persistence as HapticPreset (DATA-001 §4.7). Validation rules are in §3.4.

### 3.4 Validation rules

1. Ranges as in §3.2; frequencies and amplitudes finite.
2. At least one segment on at least one channel.
3. Sum of segment durations > 0; finite effects <= 60000 ms.
4. Infinite loops must have a non-silent track (all-silent infinite effect would pointlessly occupy the queue).
5. Library ids are immutable; custom effects use user ids.
Violations raise SL-HA-001 and the effect is rejected whole.

---

## 4. Internal Vibration Representation

### 4.1 HapticFrame

The renderer produces, at each frame time, a `HapticFrame`: the device-independent, fully mixed output command for both actuators.

| Field | Type | Meaning |
|---|---|---|
| actuator[Left], actuator[Right] | each: bands[2] | Each band: amplitude (0..1) and frequencyPosition (0..1). Secondary band amplitude 0 means unused. |
| frameTime | monotonic timestamp | Intended output time |
| sequence | unsigned counter | Frame counter (wrap defined by backend) |
| stopFrame | boolean | True for the final all-zero frame(s) that guarantee silence |

A silent frame is amplitude 0 in all bands. The frame is an in-memory value; it is converted by the encoder backend to bytes (§6).

### 4.2 Why this representation

- Matches the only known structure of HD rumble (two actuators, two bands per actuator in the USB reference, HAP-E06) without committing to its numeric encoding.
- Normalized amplitude lets the safety ceiling change per backend without changing effects.
- Normalized frequency positions let all library effects remain valid when the real frequency map is discovered (§7.1).

---

## 5. Rendering and Timing

### 5.1 Pipeline

```mermaid
flowchart LR
    API[Haptic Manager API] --> Q[Queue and Priority Arbiter]
    EXT[External rumble input from HID-001] --> Q
    Q --> R[Renderer: segment evaluation + envelope]
    R --> M[Mixer per channel and band]
    M --> S[Safety: intensity, ceiling, watchdog]
    S --> F[HapticFrame]
    F --> E[Encoder Backend selector]
    E --> B1[Backend B1 sample command]
    E --> B2[Backend B2 BLE HD, pending PoC-HA-01]
    E --> B0[Backend B0 null, test]
    B1 --> T[Protocol Command Dispatcher L4]
    B2 --> T
    T --> BLE[BLE Characteristic Manager L3]
```

### 5.2 Frame period

The renderer runs on a fixed **frame period Tf**. The only evidence for a send interval is 12 ms on USB (HAP-E07, C3); the BLE write rate achievable on macOS is unknown (HAP-E10). Tf is therefore a configuration value with initial value 12 ms (design value, Provisional, to be set by PoC-HA-01/PoC-BT-01). Effects are evaluated at frame times; the minimum effective effect duration is one frame.

### 5.3 Active/idle behavior

- While at least one playback is active, frames are produced every Tf and handed to the encoder.
- On the end of the last playback, a stop sequence of `n_stop` silent frames is emitted (`n_stop` Provisional 2; PoC-HA-01 determines the minimum reliable value). Then the renderer idles and no frames are sent (conserving radio and battery).
- Whether the controller keeps vibrating without refresh is unknown (HAP-E09). Until PoC-HA-01, the engine assumes it **does not** need refresh for correctness but also **does not rely on it**: every finite effect ends with explicit stop frames, and infinite effects are refreshed at Tf.
- Late frames: if the transport is not ready, frames for the same actuator are **coalesced** (the newest frame replaces the pending one) rather than queued, so latency does not accumulate; SL-HA-011 info when frames are skipped.

### 5.4 Latency

Haptic trigger latency (API call to first frame handed to the Protocol layer) is part of the NFR-004 internal path where the trigger originates from input events; the engine's own contribution is at most one Tf plus a small constant. A proposed allocation and measurement approach is in PERF-001; physical onset latency on the controller is not controllable.

---

## 6. Encoding Abstraction

### 6.1 Layering

HAP produces `HapticFrame`. The **Encoder Backend** converts frames into protocol operations. The backend contract is defined here; implementation of byte-level framing resides in the Protocol layer's Command Encoder (L4, [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md)). The Haptics Engine never touches CoreBluetooth.

### 6.2 Backend contract

| Element | Description |
|---|---|
| Capabilities | `supportsHD` (bool), `supportsSamples` (bool), `maxFrameRate`, `amplitudeCeiling`, `frequencyMap` availability, `bandsPerActuator` (1 or 2), `needsRefresh` (unknown/true/false) |
| encode(frame) | Pure function: HapticFrame to an opaque operation list (what to write and where, expressed in PRO-001 vocabulary) |
| silence() | Operation(s) guaranteeing silence |
| validate(frame) | Check ranges and rate constraints |
| reset() | Clear sequence counters after reconnect |

### 6.3 Backends

| ID | Backend | Wire mechanism | Status |
|---|---|---|---|
| B0 | Null | none | Available (tests, disabled haptics) |
| B1 | Sample | Command 0x0A subcommand 0x02 (HAP-E04) | Candidate fallback; semantics C3. Supports only a fixed set of built-in samples: limited mapping of library effects (see §6.4). |
| B2 | BLE HD | Output report 0x02 on UUID cc483f51-...05 and/or combined write on 3dacbc7e-...b379 (HAP-E01, E02) | **Blocked: payload format NOT FOUND** (HAP-E03). Specified by contract only. |
| B3 | USB reference | SDL-style 5-byte HD value (HAP-E06/E07) | **Not a product backend** (USB transport not in scope). Used as (a) a test oracle for the encoding math and (b) hypothesis source H-HA-1 for B2. |

### 6.4 Fallback mapping to built-in samples (B1)

Best-effort approximations (class C4 since sample ids are described only loosely by the source):

| Library effect | Sample id | Meaning from the source | Fidelity |
|---|---|---|---|
| Click | 3 (soft click) or 5 (stronger click) by requested intensity | C3 | Low: fixed duration and strength |
| Soft Impact | 3 | C3 | Low |
| Heavy Impact | 5 | C3 | Low |
| Continuous (low) | 1 (low buzz about 1 s; repeated) | C3 | Very low: not intensity controllable |
| Explosion, Pulse, Custom | none | | Not representable; SL-HA-002 (degraded) is reported once per session |

The sample ids 2, 4, 6, 7 include tones or alerts and are not used for effects.

### 6.5 Plan to obtain the BLE HD format (PoC-HA-01)

PoC-HA-01 is an evidence-gathering experiment on real hardware (depends on PoC-BT-01 connection):

| Step | Activity | Output |
|---|---|---|
| 1 | Establish baseline: send an all-zero 16-byte block, observe no vibration; verify the 0x0A sample path works (HAP-E04) | Confirms the write path and report ID rule (`00`) |
| 2 | Hypothesis H-HA-1: the SDL 5-byte structure (HAP-E06) applies within the 16-byte block (position within the block and padding unknown); test with low amplitude codes and the reference default frequency codes (HAP-E07), perceptual observation | Accept/reject H-HA-1 |
| 3 | Systematic exploration: single-byte variations over the 16-byte block with safety-bounded values, one actuator at a time; record the response | Field map |
| 4 | Objective measurement: use a reference (an external accelerometer or a recording of the vibration; the controller's own IMU is a hypothesis, not a fact) to relate codes to amplitude and frequency | Amplitude curve, frequency map (FrequencyMap) |
| 5 | Persistence behavior: send one frame and observe stop time; determine `needsRefresh`, auto-stop, minimum reliable stop sequence | HAP-E09 resolved |
| 6 | Rate: maximum sustainable write rate and latency | Tf, HAP-E10 resolved |
| 7 | Document with captured evidence (class C1 where observed); update PRO-001 | Updated evidence tables |

Safety during the PoC: start at minimal amplitude, step up gradually, never exceed the reference cap (HAP-E07, ratio about 0.4425 of the code range, only as an initial ceiling suggestion), bound test duration, and always send an explicit silence on exit.

The PoC outcome decides whether B2 is implemented with full HD capability, partial capability (single band, limited frequency), or not at all; in the last case the engine keeps B1 and the requirement FR-HA-001/AC-07 are documented as not satisfiable (never marked complete).

---

## 7. Parameters: Frequency, Intensity, Duration

### 7.1 Frequency (FR-HA-004)

| Aspect | Specification |
|---|---|
| Representation | Frequency position 0..1 per band (§3.1) |
| Absolute frequency | Allowed in Custom effects as Hz once a FrequencyMap exists; converted to position; out-of-range values clamped and reported (SL-HA-006 info). Before PoC-HA-01 absolute values are rejected (no map). |
| FrequencyMap | Piecewise-linear table from position to a backend code and physical frequency (unknown). Provided by the backend; absent means positions map linearly onto the backend's reference code range if that is known, otherwise HD frequency control is reported unavailable. |
| UI | Slider labelled "Low to High" with Hz readout only when the map exists. |

### 7.2 Intensity (FR-HA-003)

Output amplitude for a band:

```
A_out = clamp( A_effect(t) * I_playback * I_global * I_channel * I_battery , 0 , 1 )
```

| Factor | Range | Source |
|---|---|---|
| A_effect(t) | 0..1 | Segment/envelope evaluation |
| I_playback | 0..2 | Per playback request (above 1 may saturate at 1.0) |
| I_global | 0..1 | User setting (profile/Settings), 0 = haptics off |
| I_channel | 0..1 | Left/right trim (e.g. balance) |
| I_battery | 0.5..1 | Optional reduction at low battery (§11.4) |

The final clamp enforces the ceiling (normalized 1.0 equals the backend's safe ceiling).

Amplitude perception is not linear in code space; the engine supports an optional `amplitudeCurve` (power exponent, default 1.0) in the backend capability set, to be calibrated by PoC-HA-01.

### 7.3 Duration

- Millisecond resolution at API level, quantized to Tf at rendering (rounded up).
- Minimum 1 ms, maximum 60000 ms for finite effects, Infinite only with watchdog.
- Envelope times count inside the effect duration; release extends playback only when `releaseExtends` is true (default false: release is inside the total).

---

## 8. Priority, Queue and Interruption

### 8.1 Priority classes (FR-HA-008)

| Level | Name | Typical use | Default policy toward lower levels |
|---|---|---|---|
| 0 | Critical | Safety stop, connection fault feedback | Preempt (stop) |
| 1 | System | Connection/pairing feedback, low-battery cue | Preempt |
| 2 | Interactive | Game rumble (external) and in-app interactions | Duck lower levels to 25 percent (Provisional) |
| 3 | Test | Haptics Studio manual tests | Mix with ambient, yield to higher levels |
| 4 | Ambient | Continuous low-level effects | Lowest; stops when preempted |

Rules:

1. At most one playback per priority class is active **per channel** unless the effect declares `mixable` (e.g. two Interactive effects overlap by default: mixed via max).
2. A request with strictly higher priority than an active playback applies the class policy (preempt or duck).
3. Equal priority: `restart` policy for the same effect id, `mix` otherwise (configurable per effect), bounded by `maxConcurrent` (Provisional 4).
4. Lower priority requests while a higher is active are queued if they have `queueable = true`, otherwise rejected (SL-HA-005 info).

### 8.2 Mixing

Per channel and band at each frame: amplitude = max of contributing amplitudes after ducking (default); optional `sum` mode with clamp; frequency position taken from the contributor with the highest amplitude (tie: higher priority). Ducking multiplies lower contributors by the duck factor.

### 8.3 Queue (FR-HA-009)

| Aspect | Specification |
|---|---|
| Structure | One FIFO per priority class, served highest class first |
| Capacity | 16 queued playbacks total (Provisional) |
| Overflow | Drop the oldest entry of the lowest class; SL-HA-004 (warning); never drop Critical |
| Expiry | Queued playback with `maxWait` (default 500 ms) is discarded when expired (stale haptics are worse than none) |
| Start condition | Starts when no higher-or-equal blocking playback is active on its channels |
| Introspection | `queueSnapshot` for UI |

### 8.4 Interruption (FR-HA-007)

| Operation | Behavior |
|---|---|
| stop(playbackId, mode) | Mode `Immediate`: next frame silent for that playback; `Fade`: linear release over `fadeMs` (default 30 ms, Provisional) |
| stopAll(mode) | As above for all playbacks and clears the queue |
| Implicit | Higher-priority preemption, disconnect, sleep, quit, safety watchdog |

After the last playback stops the stop sequence of §5.3 is emitted. Stop requests are idempotent.

### 8.5 Playback state machine

```mermaid
stateDiagram-v2
    [*] --> Requested
    Requested --> Rejected: invalid or priority-rejected
    Requested --> Queued: blocked and queueable
    Requested --> Active: free to start
    Queued --> Active: blocking playback ended
    Queued --> Expired: maxWait elapsed
    Queued --> Dropped: queue overflow
    Active --> Releasing: stop with fade, or end of effect
    Active --> Interrupted: preempted
    Active --> Failed: transport failure or watchdog
    Releasing --> Finished
    Interrupted --> Finished
    Failed --> Finished
    Rejected --> [*]
    Expired --> [*]
    Dropped --> [*]
    Finished --> [*]
```

---

## 9. Default Effect Library (FR-HA-006)

All entries are **device independent** (normalized amplitude and frequency position) and are SwitchLink design values (Provisional), expected to be tuned after PoC-HA-01 by perceptual evaluation. Frequency position 0 is the lowest, 1 the highest usable frequency. Time in ms. Unless noted, effects are mixable, drive both channels equally, and default priority Interactive.

| Effect | Intent | Structure | Amplitude | Frequency position | Duration | Notes |
|---|---|---|---|---|---|---|
| Click | Crisp, short confirmation | One segment, attack 0, release 12 ms | Peak 0.8 to 0 (linear) | 0.75 constant | 15 ms | Duration is about one to two frames |
| Soft Impact | Light thud | Attack 5 ms, release 35 ms | Peak 0.4 | 0.45 constant | 40 ms | |
| Heavy Impact | Strong thud | Attack 3 ms, release 77 ms | Peak 0.9 | 0.15 constant | 80 ms | Lower channel emphasis optional |
| Explosion | Big burst with rumble tail | Segment 1: 0 to 60 ms amplitude 1.0 to 0.9; Segment 2: 60 to 450 ms amplitude 0.7 to 0 (EaseOut) | 1.0 peak | Segment 1: 0.10 to 0.20; Segment 2: 0.10 to 0.05 | 450 ms | Priority Interactive; optionally add a secondary band at 0.8 for the first segment |
| Pulse | Repeating beat | Segment: 40 ms on, 60 ms off, repeated `count` times (default 3) | 0.6 on, 0 off | 0.50 constant | count x 100 ms (default 300) | Parameters: count (1..100), period, on-time |
| Continuous | Sustained rumble | Single infinite segment | Level parameter (default 0.3) | Parameter (default 0.5) | Indefinite | Priority Ambient by default; watchdog applies (§11.3); intensity may be updated while playing |
| Custom | User pattern | User-defined tracks (§3) | User | User | User | Created in Haptics Studio; stored as HapticPreset |

Parameterization: every library effect accepts `intensityScale`, `balance` (-1 left to +1 right), `channels` (Left, Right, Both) and per-kind parameters in the table.

Library versioning: the library has a `libraryVersion`; changes in values bump it; persisted presets store the version used (DATA-001 §4.7).

---

## 10. Custom Effects and Authoring

Authoring features required by FR-HA-005 and FR-HA-010:

| Feature | Description |
|---|---|
| Segment editor | Add, remove, reorder, edit amplitude/frequency/duration/interpolation |
| Per-channel tracks | Independent L/R tracks, mirror and copy |
| Preview | Plays at a limited preview intensity first (safety) |
| Import/export | Presets are included in profile export (DATA-001 §8) |
| Constraints | Validation per §3.4; the editor shows total duration and peak amplitude |

---

## 11. Safety

### 11.1 Amplitude ceiling

Each backend declares an `amplitudeCeiling`. Normalized 1.0 is mapped to that ceiling. The only evidence for a ceiling is the USB reference cap (HAP-E07), flagged by its source as potentially dangerous above it; until PoC-HA-01 sets the B2 ceiling, the default ceiling for any HD backend equals that reference ratio of the code range (if codes are comparable, a hypothesis) or a conservative fraction chosen in the PoC. No effect or user setting can exceed the ceiling.

### 11.2 Fail-safe silence

The engine sends a silence operation on: disconnect detection (if the link is still writable), sleep entry, app termination, engine stop, safety trip, transport error (retry once), and profile change that disables haptics. On reconnect the engine does not resume previous playbacks (stale), except Ambient effects requested again by their owners.

### 11.3 Watchdog

| Rule | Value (Provisional) |
|---|---|
| Infinite effect maximum uninterrupted run without an owner refresh | 30 s; owner (e.g. Haptics Studio) must send keepalive; external rumble owner refresh is handled in §13 |
| Total vibration duty cap | Not specified: no actuator thermal data (NOT FOUND); the PoC checks heating of the controller during sustained effects |
| Trip action | Stop playback, raise SL-HA-009, require a new request |

### 11.4 Battery awareness

Battery level (0 to 9 nibble in report 0x09 byte 1, class C3, PRO-001; percentage mapping NOT FOUND) can attenuate intensity: `I_battery = 0.5` at the lowest level, linearly to 1.0 at level 3 or above (Provisional). If battery information is unavailable the factor is 1.

### 11.5 Accessibility and comfort

Global intensity of 0 disables haptics; a "reduce motion/haptics" system preference may map to a lower global default (UI-001). Effects never start at full amplitude in test mode (ramp over 100 ms).

---

## 12. Manual Tests (FR-HA-010)

Haptics Studio ([UI-001](../05-Application/UI-001-User-Interface-Specification.md)) provides:

| Test | Behavior |
|---|---|
| Library playback | Button per library effect with intensity and balance sliders |
| Channel test | Left only, right only, alternating |
| Parameter sweep | Fixed frequency, amplitude ramp 0 to chosen limit; fixed amplitude, frequency sweep (needs B2) |
| Pattern editor preview | §10 |
| Sample test | Play built-in sample ids 1, 3, 5 (B1) |
| Stop all | Always visible |
| Status | Active backend, capabilities, queue snapshot, last errors |

Safety defaults in tests: start at 25 percent intensity and require the user to raise it, limited test duration of 3 s per press (Provisional).

---

## 13. External Rumble Source

When a game sends rumble through the virtual gamepad, [HID-001](HID-001-Virtual-Controller-Architecture.md) can receive host-to-device reports through the virtual device's Set Report path (CoreHID documents a delegate for Set/Get Report; apple-apis-notes §1). Whether games send rumble to a generic virtual gamepad depends on the descriptor and on the consumer APIs; GameController-based games are likely to ignore virtual HID devices altogether (FORUM 812774, C4). This is unconfirmed (PoC-VH-02).

Contract (so that HID-001 can integrate without design changes):

| Item | Specification |
|---|---|
| Input | `ExternalRumble { lowMotor 0..1, highMotor 0..1, sourceTimestamp }` delivered by HID-001 after parsing the output report defined in its descriptor |
| Mapping | Low-frequency motor drives the low band, frequency position 0.15; high-frequency motor drives the high band at 0.75; left/right channel assignment per the usual dual-motor convention (heavy on the left, light on the right) (Provisional design choice) |
| Playback | Single `External` playback at priority Interactive; updated in place on every report; released if no update arrives within `externalTimeout` (default 250 ms, Provisional) or on an all-zero report |
| Duplicate handling | If values are unchanged, no new frame is needed beyond the refresh cadence |
| Disable | Profile flag `forwardGameRumble` |

---

## 14. Internal API

Authoritative definition: [API-001](../05-Application/API-001-Internal-Interfaces.md). Semantic contract:

| Operation | Description |
|---|---|
| play(effectRef, options) | Returns a playback handle; options: intensityScale, balance, channels, priority override, queueable, maxWait, loops |
| update(handle, parameters) | Change intensity/frequency/level of a running playback (Continuous, External) |
| stop(handle, mode) / stopAll(mode) | §8.4 |
| register(effect) / remove(effectId) | Custom effects (validated) |
| listLibrary() / effectDetails(id) | Library and custom effects |
| capabilities | Backend capabilities (§6.2) |
| status | Active playbacks, queue snapshot, backend, last errors |
| setGlobalIntensity(value) | I_global |
| setEnabled(Bool) | Haptics on/off |
| events | Stream: PlaybackStarted, PlaybackFinished(reason), BackendChanged, HapticsDegraded, Error |

Concurrency: the engine is an isolated actor (ADR-004). The renderer is a timer-driven task owned by the actor; frames are handed to the Protocol layer through an ordered, back-pressured channel (coalescing, §5.3).

---

## 15. Lifecycle and Integration

| Event | Behavior |
|---|---|
| Session start | Query capabilities; select backend (B2 if available and verified, else B1, else B0); load library; apply profile haptic settings |
| Connection lost / sleep | Stop and clear playbacks, emit silence if possible, set `Suspended` |
| Reconnect | `reset()` backend, play optional connection cue (System priority; built-in sample id 3 is what the console uses on connect, class C3, PRO-001) |
| Quit | Silence, flush |
| Profile switch | Apply global intensity and enabled flags; stop effects owned by the old profile |
| Privacy | Effects and their parameters are not logged beyond ids and durations (NFR-009) |

Dependencies: BLE-001 (write readiness and rate), PRO-001 (command and report encoding), HID-001 (external rumble), DATA-001 (HapticPreset), UI-001 (Haptics Studio), PERF-001 (frame timing).

---

## 16. Error Handling

Authoritative catalogue in [API-001](../05-Application/API-001-Internal-Interfaces.md) §Error Model. Proposed allocation:

| Code | Meaning | Severity | Behavior |
|---|---|---|---|
| SL-HA-001 | Invalid effect definition | Error | Reject |
| SL-HA-002 | HD rumble backend unavailable or effect not representable by the active backend (degraded) | Warning | Use B1 fallback if possible, report once per session, UI shows capability limits |
| SL-HA-003 | Haptic transport write failed | Warning | Retry once, coalesce; after repeated failures set backend Suspended |
| SL-HA-004 | Queue overflow | Warning | Drop per §8.3 |
| SL-HA-005 | Playback rejected by priority | Info | Not queued |
| SL-HA-006 | Parameter clamped (amplitude, frequency, duration) | Info | Clamp and continue |
| SL-HA-007 | External rumble timeout | Info | Stop external playback |
| SL-HA-008 | Haptics unsupported by device or firmware | Error | Disable subsystem |
| SL-HA-009 | Safety watchdog trip | Warning | Stop, require new request |
| SL-HA-010 | Sample id not supported by backend B1 | Warning | Reject |
| SL-HA-011 | Frame deadline missed or frames coalesced | Info | Count, report in diagnostics |

---

## 17. Test Cases

FR-HA-nnn maps to TC-HA-nnn (primary); suffix letters add cases. TST-001 owns the catalogue.

| ID | Requirement | Level | Description | Pass criterion |
|---|---|---|---|---|
| TC-HA-001 | FR-HA-001 | HT | On hardware, play a Heavy Impact via the active backend (needs PoC-HA-01 for B2; B1 for fallback). | Subjective confirmation plus logged frames; if B2 unavailable the case is "blocked", not passed |
| TC-HA-001a | FR-HA-001 | HT | Left and right actuators addressed independently. | Correct side vibrates |
| TC-HA-001b | FR-HA-001 | IT | Backend selection logic with capability combinations (HD available, only samples, none). | Expected backend and SL-HA-002 behavior |
| TC-HA-002 | FR-HA-002 | UT | Encoder contract: frame to operation for B0 and B1 (sample ids per §6.4). | Operations equal expected |
| TC-HA-002a | FR-HA-002 | PT | B2 encoder against vectors derived in PoC-HA-01 (and B3 oracle math for the reference structure). | Bytes equal expected; vectors added after PoC |
| TC-HA-002b | FR-HA-002 | UT | Range validation (NaN, negative, above 1). | Rejected or clamped per rule |
| TC-HA-003 | FR-HA-003 | UT | Intensity factor chain (§7.2) including clamp and battery factor. | Exact |
| TC-HA-003a | FR-HA-003 | UT | Ceiling enforcement for all combinations of high factors. | Never above 1.0 normalized |
| TC-HA-004 | FR-HA-004 | UT | Frequency position handling, clamping, absolute Hz rejected without map. | Per §7.1 |
| TC-HA-005 | FR-HA-005 | UT | Pattern validation and rendering (segments, interpolation, loops). | Evaluated envelope equals analytic |
| TC-HA-005a | FR-HA-005 | UT | Limits (64 segments, durations, infinite without sound). | SL-HA-001 as specified |
| TC-HA-006 | FR-HA-006 | UT | Each library effect renders the structure of §9 (sampled at frame times). | Within rounding to Tf |
| TC-HA-006a | FR-HA-006 | HT | Perceptual checklist for the library on hardware (distinguishability of effects). | Reviewer scoring recorded; tuning notes |
| TC-HA-007 | FR-HA-007 | UT | Stop immediate and fade; stopAll; idempotence. | Silence frames emitted; sequence per §5.3 |
| TC-HA-007a | FR-HA-007 | IT | Disconnect, sleep, quit while playing. | Silence emitted; no resumed playback |
| TC-HA-008 | FR-HA-008 | UT | Priority preemption and ducking matrix (all level pairs). | Per §8.1 |
| TC-HA-009 | FR-HA-009 | UT | Queue FIFO per class, capacity overflow, expiry. | Per §8.3 |
| TC-HA-009a | FR-HA-009 | ST | Flood of requests at high rate. | Bounded memory, deterministic drops, no blocking |
| TC-HA-010 | FR-HA-010 | IT | Haptics Studio manual test flows with a simulated backend. | All actions reach the engine; safety defaults honored |
| TC-HA-011 | Safety | UT | Watchdog trip for infinite effect without refresh. | SL-HA-009, silence |
| TC-HA-012 | External rumble | IT | ExternalRumble updates, timeout, zero report. | Per §13 |
| TC-HA-013 | Transport | PT | Back-pressure: frames coalesced under a stalled transport. | Latest frame wins, bounded queue |

Hardware tests that need B2 stay blocked until PoC-HA-01 (documented, not marked complete).

---

## 18. Acceptance Criteria (subsystem level)

| ID | Criterion | Related AC |
|---|---|---|
| ACC-HA-01 | PoC-HA-01 report exists and PRO-001 is updated with a C1/C3 documented HD format, frequency map, ceiling, refresh behavior and rate. | AC-07 |
| ACC-HA-02 | With B2, all library effects play distinguishably on both actuators, with intensity control; stop is immediate and fade works. | AC-07 |
| ACC-HA-03 | Priority, queue and interruption behave per §8 under automated tests and in a manual session. | AC-07 |
| ACC-HA-04 | Silence is guaranteed on disconnect, sleep and quit (no stuck vibration observed in the 8-hour soak). | AC-14, AC-15 |
| ACC-HA-05 | If PoC-HA-01 fails to find the format, the limitation is documented in the release notes and AC-07 is recorded as not satisfied; B1 fallback is described as such. | AC-07 |

---

## 19. Open Items

| ID | Item | Resolution |
|---|---|---|
| OI-HA-01 | BLE HD payload format (HAP-E03) | PoC-HA-01 |
| OI-HA-02 | Frequency map, amplitude curve, safe ceiling | PoC-HA-01 |
| OI-HA-03 | Persistence/refresh behavior and minimum stop sequence | PoC-HA-01 |
| OI-HA-04 | Write rate on macOS; value of Tf | PoC-BT-01, PoC-HA-01 |
| OI-HA-05 | Whether games send rumble to the virtual gamepad | PoC-VH-01/02 |
| OI-HA-06 | Meaning and use of command 0x0A subcommand 0x08 vibration data | PoC-HA-01 |
| OI-HA-07 | Library tuning by perceptual evaluation | After OI-HA-01..03 |

---

## Sources

| # | Source | Used for |
|---|---|---|
| S1 | Research notes `research/nintendo-protocol-notes.md` section 8, 5 (commands 0x0A), 11 | HAP-E01..E10 |
| S2 | https://github.com/ndeadly/switch2_controller_research (bluetooth_interface.md, hid_reports.md, commands.md; commit a3306b47...); no license file: cited, not copied | Output report layout, sample command |
| S3 | https://github.com/libsdl-org/SDL/blob/main/src/joystick/hidapi/SDL_hidapi_switch2.c (zlib) | USB encoding reference, defaults, interval |
| S4 | `research/apple-apis-notes.md` sections 1, 5 (CoreHID delegate Set Report, GameController behavior, FORUM 812774) | External rumble path |
| S5 | PRO-001, HID-001, DATA-001, API-001, UI-001 (this package) | Cross references |

## Revision History

| Version | Date | Author role | Change |
|---|---|---|---|
| 1.0-draft | 2026-12-19 | Haptics Systems Engineer | Initial draft |
