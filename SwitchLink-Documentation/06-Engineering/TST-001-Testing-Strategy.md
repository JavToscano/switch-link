# TST-001 — Testing Strategy and Test Case Catalogue

| Field | Value |
|---|---|
| Document ID | TST-001 |
| Title | SwitchLink Testing Strategy and Test Case Catalogue |
| Version | 1.0-draft |
| Status | Draft |
| Owner role | Test Architect |
| Related docs | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md) (requirement text), [TRACE-001](../02-Requirements/TRACE-001-Requirements-Traceability.md), [QA-001](QA-001-Quality-Assurance.md), [PERF-001](PERF-001-Performance-Specification.md), [SDD-001](../01-Architecture/SDD-001-System-Architecture.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md), [ROADMAP-001](../07-Operations/ROADMAP-001-Development-Roadmap.md), [RISK-001](../07-Operations/RISK-001-Risk-Register.md) |
| Validation status | Test cases are **designed, not executed**. Every case status is "Not run". Expected results that depend on unverified protocol facts are marked with the dependency and must be re-derived after the relevant PoC (see section 9). |

## 1. Purpose

TST-001 owns the complete test case catalogue (ID, requirement, level, preconditions, input data, expected result, pass criterion). QA-001 owns plans, matrices, defect handling and release criteria and references the IDs defined here. TRACE-001 maps requirements to these IDs. Requirement wording is defined only in SRS-001; this document restates a requirement only by a short label.

## 2. Test Case ID Rule (normative)

| Rule | Form | Example |
|---|---|---|
| Primary case of a functional requirement | `TC-<XX>-<nnn>` where `FR-<XX>-<nnn>` is the requirement | FR-BT-004 -> TC-BT-004 |
| Additional case for the same requirement | primary ID plus lower-case letter suffix | TC-BT-004a |
| Subsystem-level supplementary cases | Defined in the owning subsystem spec (INP-001, MOT-001, HAP-001, HID-001, DATA-001) as lettered variants (e.g. TC-IN-004b) or extra numbers beyond the FR range (e.g. TC-IN-013..015, TC-MO-011, TC-HA-011..013). They refine the primary case and are not required for FR coverage; the primary case of every FR is catalogued in this document. | TC-IN-013 |
| Non-functional requirement | `TC-NFR-<nnn>` | NFR-004 -> TC-NFR-004 |
| Acceptance criterion | `TC-AC-<nn>` | AC-03 -> TC-AC-03 |
| Stress / soak case | `TC-ST-<nn>` | TC-ST-01 |
| Test level | attribute column, never part of the ID | Level = UT |

Levels: **UT** Unit, **PT** Protocol, **HT** Hardware, **IT** Integration, **ST** Stress. Every FR has at least one case; every NFR and AC has exactly one primary case.

## 3. Test Levels

| Level | Code | Scope | Needs hardware | Needs entitled build | Runs in CI | Typical content |
|---|---|---|---|---|---|---|
| Unit | UT | Single type or function in isolation: parsers, calibration math, curves, filters, state machines, repositories | No | No | Yes | Pure logic against fixtures |
| Protocol | PT | Protocol Engine against recorded or synthetic byte streams through the BLE test double; command encode/decode, framing, state machine, firmware variants | No | No | Yes | Replay of fixtures FX-* |
| Hardware | HT | Real Nintendo Switch 2 Pro Controller over real CoreBluetooth | Yes | Depends | No (bench) | Scan, connect, init, input, rumble, battery |
| Integration | IT | Several components across layers; application with virtual device; consumer apps | Mixed | Yes for VH | Partial | Pipeline end to end, Steam / emulators, sleep/wake, persistence |
| Stress | ST | Long-duration, high-rate, fault-injection, resource exhaustion | Mixed | Yes for VH | Partial (synthetic soak only) | 8-hour soak, flapping links, malformed floods |

```mermaid
flowchart TB
    subgraph CI[Runs in CI: no hardware]
        UT[UT unit]
        PT[PT protocol replay]
        ITs[IT synthetic pipeline]
        STs[ST synthetic soak]
    end
    subgraph BENCH[Bench: hardware + entitled build]
        HT[HT real controller]
        ITh[IT real consumers / sleep]
        STh[ST 8 h hardware soak]
    end
    UT --> PT --> ITs --> HT --> ITh --> STh
```

## 4. Test Doubles and Fixture Strategy

SwitchLink's architecture separates the hardware boundary behind protocols (API-001), which makes the following doubles possible. Nothing here is code; it names the artefacts the bench team builds.

| Double ID | Replaces | Behaviour | Used by levels |
|---|---|---|---|
| DBL-BLE | Bluetooth Manager / BLE Scanner / Connection Manager / GATT layer (L3) | Scriptable peripheral: advertises configured data, exposes a configurable GATT table (UUIDs, per-firmware variants), emits notifications on a timeline, injects disconnects, delays and errors | UT, PT, IT, ST |
| DBL-PRO | Controller-side protocol responder | Answers commands (acknowledge, firmware info, flash reads, battery) per fixture; can be set to omit, delay, corrupt or duplicate responses | PT, IT, ST |
| DBL-HID | Virtual HID publisher (L8) | Records published reports and timestamps; can simulate publish failure, device removal, system sleep | UT, IT, ST |
| DBL-CLOCK | Time source | Deterministic clock for timeouts, filters, haptic timing | UT, PT |
| DBL-STORE | SwiftData / UserDefaults | In-memory persistence container; corrupt-store and migration variants | UT, IT |
| DBL-SYS | Sleep/wake and permission events | Fires wake, sleep, Bluetooth-off, permission-denied events | IT |
| Consumer probe | Application that reads the virtual device | A test tool using documented HID client APIs to observe reports; independent of Steam/emulators | IT |

### 4.1 Fixtures

| Fixture ID | Content | Provenance and caveat |
|---|---|---|
| FX-ADV-01 | Standard advertisement payload with company ID 0x0553 and VID/PID inside (PID 0x2069) | Derived from ndeadly capture (class C3). Test expectation updated after PoC-BT-01 |
| FX-ADV-02 | Advertisement variant with company ID 0x057E (contradiction C1) | Synthetic; covers Switch2Bridge-observed behaviour (C2/C3) |
| FX-ADV-03 | Advertisement from a different, non-Nintendo device or wrong PID | Synthetic negative |
| FX-ADV-04 | Reconnection / wake advertisement with host address field | From ndeadly capture (C3) |
| FX-GATT-01 | GATT table with characteristic ...f8 only | Matches factory firmware per ndeadly (C3) |
| FX-GATT-02 | GATT table with ...f9 and headset characteristics (firmware >= 2.0.0) | C3 |
| FX-GATT-03 | GATT table without ...f9 (AU-market unit per Switch2Bridge issue) | C3 |
| FX-GATT-04 | Table containing an empty Generic Attribute service | Per ndeadly hazard note (C3) |
| FX-RPT-09-xx | Report 0x09 samples: neutral, all buttons set one at a time, stick extremes, counter wrap, battery bits, motion length 0/30/40 | Constructed from the documented field layout (C3). Real captures replace them after PoC-BT-01 |
| FX-CMD-xx | Command request/response frames (header, ACK byte variants 0x78/0xF8, transport byte 0x00/0x01) | C3 and C7 contradiction |
| FX-CAL-xx | Flash-derived calibration blocks: valid factory, valid user (magic bytes b2 a1), invalid, implausible values | Layout C2 (SDL and Switch2Bridge agree); user-cal location contradiction C6 |
| FX-MOT-xx | Motion samples with known bias and rotation; only for algorithm verification | Algorithm tests are independent of BLE packing (PoC-MO-01) |
| FX-RUM-xx | Haptic effect definitions and expected send schedules | Format NOT FOUND; tests at the effect-model level only until PoC-HA-01 |
| FX-BAD-xx | Truncated, oversized, wrong-length, wrong-ID, random packets | Synthetic |
| FX-STORE-xx | Profile / device stores of schema versions N and N+1, corrupt file | Synthetic |
| FX-HIDDESC-01 | Gamepad HID report descriptor (from HID-001) | Defined in HID-001 |

Rule: fixtures built from the research notes are labelled **C3-derived**; after PoC-BT-01 they are replaced or supplemented by captured traffic from the bench controller (**C1**). Captured traffic is stored with firmware version and capture date. No fixture may include another person's pairing keys; the sample values in the community research are example data and must not be reused (PRO-001).

## 5. Hardware Bench (summary; full plan in QA-001)

| Item | Requirement |
|---|---|
| Controller | At least one Nintendo Switch 2 Pro Controller; ideally two (multi-device FR-BT-011) with known firmware versions, one on older firmware if obtainable (FR-PR-009) |
| Hosts | BENCH-1 Mac Studio (M5, macOS 15+); BENCH-2 second Apple Silicon Mac |
| Consumers | Steam, OpenEmu, Dolphin, RetroArch (versions recorded) plus the consumer probe |
| RF tooling | Optional BLE sniffer to confirm traffic; controlled interference source |
| Latency rig | E2E-A or E2E-B per PERF-001 section 6.3 |
| Power | Charger and ability to drain battery, to test FR-DV-001/002 |

## 6. CI Constraints

| Constraint | Consequence |
|---|---|
| CI hosts have no Switch 2 controller and typically no usable Bluetooth LE radio | Only UT, PT, synthetic IT and synthetic ST run in CI |
| CoreHID virtual device needs a restricted entitlement (`com.apple.developer.hid.virtual.device`) tied to a provisioning profile; no development variant is documented (UNCONFIRMED approval) | A CI runner cannot create a real virtual device unless the entitlement is obtained and the runner provisioned; until then, VH tests run against DBL-HID in CI and against the real device only on the bench |
| macOS 15+ and Apple Silicon required | CI images must be macOS 15+ ARM runners |
| Accessibility (TCC) prompt may appear on virtual device creation (UNCONFIRMED for a pure gamepad) | Bench machines are pre-authorised manually; CI cannot answer the prompt |
| No network in tests | Tests must not require network access (NFR-009, NFR-016) |
| Time-dependent tests | Use DBL-CLOCK; no sleeps in CI |
| Flakiness policy | A test failing intermittently is quarantined with an owner and a defect; quarantined tests are listed in QA-001 and never silently removed |
| Artefacts | Test reports as XCTest result bundles; performance baselines stored per PERF-001 |

## 7. Pass/Fail Conventions

Each case has a **Pass criterion** that is objectively checkable. A case whose pass criterion cannot be evaluated because hardware, an entitlement or a protocol fact is unavailable is **Blocked**, not Passed; QA-001 tracks Blocked cases at the release gate. Acceptance cases (TC-AC) never pass by inference from lower-level cases: they require the stated bench evidence. Cases marked "(needs C1)" assert protocol facts that are unverified (class C3/C4) and are expected to be revised after the bench run.

Legend of precondition shorthand: `HW` real controller; `ENT` entitled build with virtual device; `DBL-x` test double; `PoC-xx` dependency on a proof of concept; `FW-n` firmware variant.

## 8. Test Case Catalogue

All cases: Status = Not run.

### 8.1 Bluetooth (FR-BT) — see BLE-001

| ID | Req | Lvl | Preconditions | Input data | Expected result | Pass criterion |
|---|---|---|---|---|---|---|
| TC-BT-001 | FR-BT-001 | UT | DBL-BLE; Bluetooth powered on state | Start scan command | Scan starts, reports discovered peripherals; stops on request; state "scanning" visible | Scan state transitions Idle->Scanning->Idle; discovered advert delivered to Scanner within callback |
| TC-BT-001a | FR-BT-001 | HT | HW in pairing/advertising state; Bluetooth permission granted | Scan for 30 s | Real controller appears in discovery results | Controller discovered at least once in 3 attempts |
| TC-BT-001b | FR-BT-001 | UT | DBL-BLE; Bluetooth off / unauthorised | Start scan | Error SL-BT code (API-001 catalogue), no crash, UI-safe state | Specific SL-BT error raised; scan not started |
| TC-BT-002 | FR-BT-002 | UT | DBL-BLE | FX-ADV-01, FX-ADV-02, FX-ADV-03 | FX-ADV-01 and -02 classified Switch 2 Pro candidate; -03 rejected | Classification matches; company ID 0x0553 primary, 0x057E tolerated (C1) |
| TC-BT-002a | FR-BT-002 | HT | HW advertising | Live scan | Identified as Switch 2 Pro; record actual company ID and local name (resolves C1, exact name NOT FOUND) | Identification succeeds; observed advert bytes stored as C1 evidence |
| TC-BT-003 | FR-BT-003 | UT | DBL-BLE | Advert with matching company ID but wrong PID; advert with PID 0x2069 at expected offset; truncated advert | Validation accepts only verifiable identity; ambiguous data yields "unverified" not "verified" | Wrong PID rejected; truncated advert rejected without crash |
| TC-BT-003a | FR-BT-003 | HT | HW | Connect and read identity data available over GATT/firmware info (PoC-BT-01) | Identity validated via verifiable data beyond name | Validation passes on real controller; method documented |
| TC-BT-004 | FR-BT-004 | HT | HW; PoC-BT-01 | Connect to discovered controller | Connection established, state Connected, no pairing prompt required (assumption C2/C3) | Connected state reached within 10 s in 3 of 3 attempts; note any system pairing UI observed |
| TC-BT-004a | FR-BT-004 | UT | DBL-BLE | Connect success, failure, and "never completes" scenario | Connection attempt bounded by SwitchLink timeout (CoreBluetooth connect never times out) | Timeout fires per BLE-001 value; state Failed with SL-BT code |
| TC-BT-005 | FR-BT-005 | PT | DBL-BLE with FX-GATT-01, -02, -03, -04 | Connect, discover services | Nintendo service ab7de9be-89fe-49ad-828f-118f09df7fd0 found where present; unexpected tables handled | Service set matches fixture; empty GATT service does not stall discovery |
| TC-BT-005a | FR-BT-005 | HT | HW | Discovery on real controller | Services recorded with UUIDs; handle values not required | UUID list stored as C1 evidence |
| TC-BT-006 | FR-BT-006 | PT | DBL-BLE FX-GATT-01/02/03 | Discover characteristics of Nintendo service | Input characteristic selected: ...f9 preferred if present else ...f8 (per BLE-001 rule, contradiction C2); command, response, rumble characteristics located by UUID | Correct selection for every fixture; missing mandatory char gives SL-BT error |
| TC-BT-006a | FR-BT-006 | HT | HW | Real discovery | Which of f8/f9 exists on the unit recorded | Rule from BLE-001 holds; if not, defect raised against BLE-001 |
| TC-BT-007 | FR-BT-007 | PT | DBL-BLE | Enable notifications on input and response characteristics; deliver reports | Notifications enabled in required order; reports delivered; disable on teardown | Subscription state matches; first report received after enable |
| TC-BT-007a | FR-BT-007 | HT | HW | Subscribe, press buttons | Notifications arrive; measure arrival interval (PERF-001 PM-02) | Reports received; interval recorded |
| TC-BT-008 | FR-BT-008 | PT | DBL-BLE | Inject disconnect (remote), link loss, Bluetooth powered off | Detected, state Disconnected with reason, resources released, no stuck notifications | State change within one callback; no leaked subscriptions (UT assert) |
| TC-BT-008a | FR-BT-008 | HT | HW | Power off controller; walk out of range | Disconnect detected and surfaced | UI/log shows disconnect with reason within defined delay |
| TC-BT-009 | FR-BT-009 | IT | DBL-BLE; reconnect policy | Disconnect then re-advertise; also advertise never | Backoff schedule per BLE-001; reconnect when available; stop after policy limit | Reconnect occurs on re-advert; backoff intervals match policy using DBL-CLOCK |
| TC-BT-009a | FR-BT-009 | HT | HW; controller previously connected | Press a button after power-off (wake advert, FX-ADV-04) | Automatic reconnection without user action | Reconnected; time recorded (PERF-001 PM-11) |
| TC-BT-010 | FR-BT-010 | UT | DBL-BLE | RSSI sequence including spikes and nil | Smoothed signal quality value and bucket; handles missing RSSI | Value in documented range; spike does not flip bucket per smoothing rule |
| TC-BT-010a | FR-BT-010 | HT | HW | Move controller away | Displayed quality degrades monotonically in trend | Observed trend correct over 3 distances |
| TC-BT-011 | FR-BT-011 | UT | DBL-BLE | Three simulated Switch 2 Pro adverts plus one non-Nintendo | Device list keyed by peripheral identifier, no duplicates, only Nintendo candidates listed per filter | List size and identities as expected; re-advertisement does not duplicate |
| TC-BT-011a | FR-BT-011 | HT | Two HW | Scan with both controllers | Both listed distinguishably | Two entries with stable identifiers |
| TC-BT-012 | FR-BT-012 | UT | DBL-BLE, log sink | Run connect, init, disconnect sequence | Structured connection events logged (os.Logger plus diagnostic repository), no secrets | Event sequence and fields as per API-001 event model; no pairing key material in log |
| TC-BT-012a | FR-BT-012 | IT | Persistence DBL-STORE | Run sequence, read diagnostic repository | Events persisted and retrievable | Retrieval returns all events in order |

### 8.2 Protocol (FR-PR) — see PRO-001

| ID | Req | Lvl | Preconditions | Input data | Expected result | Pass criterion |
|---|---|---|---|---|---|---|
| TC-PR-001 | FR-PR-001 | PT | DBL-BLE, DBL-PRO | Run initialisation sequence per PRO-001 (feature select mask then enable) | Sequence issued in documented order; state machine reaches Ready | Ordered frames match PRO-001 sequence; state Ready |
| TC-PR-001a | FR-PR-001 | HT | HW; PoC-BT-01 | Init on real controller | Controller streams input after init (C1 evidence of the sequence) | Buttons/sticks report received after init; minimal vs full sequence outcome recorded |
| TC-PR-002 | FR-PR-002 | UT | DBL-CLOCK | Queue several commands, concurrent submissions | Command encoder builds correct 8-byte header + data; dispatcher serialises, one outstanding per policy | Encoded bytes equal fixture FX-CMD; ordering preserved |
| TC-PR-002a | FR-PR-002 | PT | DBL-PRO | Header variants: transport 0x00 and 0x01 (C7) | Both accepted by the double; configured variant used | Encoder variant selectable; verified on HT after PoC-BT-01 |
| TC-PR-003 | FR-PR-003 | UT | FX-CMD | Responses with ACK 0x78 and 0xF8, error status, unknown command | Parsed into typed response, matched to request; unknown handled | Match by command/sub ID; no mismatch with late response |
| TC-PR-003a | FR-PR-003 | HT | HW | Firmware-info and battery commands | Real responses parse to plausible values | Values within sane ranges; recorded as C1 |
| TC-PR-004 | FR-PR-004 | UT | FX-RPT-09-xx | Report with each button bit; stick extremes; counter wrap | Fields extracted per PRO-001 report 0x09 layout (buttons 3 bytes at offset 2, sticks 12-bit packed) | Every button maps to expected logical button; stick values 0..4095 exact |
| TC-PR-004a | FR-PR-004 | HT | HW | Press each button; move sticks | Parsed values agree with physical action (confirms or corrects button map, resolves C4/C5) | Map confirmed or defect raised against PRO-001 |
| TC-PR-005 | FR-PR-005 | UT | FX-BAD | Reports with wrong length, unexpected report ID, counter not incrementing | Validation rejects structurally invalid, accepts valid | 100 percent of FX-BAD rejected; valid accepted |
| TC-PR-006 | FR-PR-006 | PT | DBL-PRO | Stream with injected corruption and counter gaps | Invalid packets detected, counted, surfaced as SL-PR diagnostics, not forwarded to Input Engine | Counters equal injected number; none reach DBL-HID |
| TC-PR-007 | FR-PR-007 | PT | DBL-CLOCK, DBL-PRO | Command with no response; late response; response after timeout | Timeout per PRO-001 value, retry policy, SL-PR timeout error | Timeout at configured time; late response discarded safely |
| TC-PR-008 | FR-PR-008 | UT | Registry fixtures | Firmware version values: known, newer, older, unknown | Protocol variant selected by registry; unknown version uses defined safe default and warns | Variant per registry; unknown not treated as verified |
| TC-PR-008a | FR-PR-008 | HT | HW | Read firmware info | Version recorded and mapped | Registry entry exists or "unknown firmware" path taken |
| TC-PR-009 | FR-PR-009 | PT | DBL-BLE FX-GATT-01/02/03 | Firmware variants (f8 only, f9 present, f9 absent, +8 handle shift irrelevant since UUIDs used) | Behaviour adapted per variant without hard-coded handles | Same logical result across variants |
| TC-PR-010 | FR-PR-010 | PT | DBL-PRO | Drop init response mid-sequence; unexpected report in Init state; duplicate response; command storm | Error Recovery restarts or resynchronises state machine per PRO-001; escalates after limit | Returns to Ready or Failed within bound; no deadlock; SL-PR code logged |
| TC-PR-010a | FR-PR-010 | HT | HW | Disconnect mid-init | Clean restart on reconnect | Init completes on second attempt |

### 8.3 Input (FR-IN) — see INP-001

| ID | Req | Lvl | Preconditions | Input data | Expected result | Pass criterion |
|---|---|---|---|---|---|---|
| TC-IN-001 | FR-IN-001 | UT | FX-RPT-09-xx | Each of A B X Y L R ZL ZR Plus Minus Home Capture L3 R3 and four D-pad directions, singly and in combination | Logical button state set exactly; D-pad diagonals | Exactly the pressed buttons reported; no ghost buttons |
| TC-IN-001a | FR-IN-001 | HT | HW | Press every button | Input Tester shows each | All 14 buttons plus D-pad verified on hardware; GL/GR/C buttons documented as additional (not in scope list) per INP-001 |
| TC-IN-002 | FR-IN-002 | UT | FX-RPT, FX-CAL | Stick extremes, centre, diagonals | LX LY RX RY decoded per 12-bit packing | Values match calculated reference |
| TC-IN-003 | FR-IN-003 | UT | FX-CAL valid | Raw values across range | Normalised to -1.0..1.0 using neutral and min/max; clamped | Output within [-1,1]; centre maps to 0 +/- tolerance in INP-001 |
| TC-IN-003a | FR-IN-003 | UT | FX-CAL invalid/implausible | Out-of-range raw, zero travel (division by zero case) | Falls back to safe defaults, flagged | No NaN/inf; fallback flagged |
| TC-IN-004 | FR-IN-004 | UT | FX-CAL factory, user (magic b2 a1) | Both blocks present; only factory; neither | User calibration preferred when valid; fallback to factory; calibration source recorded | Priority order per INP-001; location contradiction C6 handled per INP-001 decision |
| TC-IN-004a | FR-IN-004 | HT | HW | Read calibration from flash via protocol; centre both sticks | Calibrated centre near zero | |value| <= INP-001 centre tolerance after calibration |
| TC-IN-005 | FR-IN-005 | UT | Config deadzone values 0, 0.1, 0.5 | Inputs around centre | Radial/axial deadzone as specified; rescaling continuity | Output zero within deadzone; continuous at boundary |
| TC-IN-006 | FR-IN-006 | UT | Sensitivity 0.5, 1, 2 | Mid-range inputs | Scaling applied, clamped at limits | Output equals reference formula within 1e-6 |
| TC-IN-007 | FR-IN-007 | UT | Curves: linear, and each curve defined in INP-001 | Sweep -1..1 | Monotonic, symmetric, endpoints preserved | Monotonic and endpoint-preserving for all curves |
| TC-IN-008 | FR-IN-008 | UT | Invert X, Y, both | Test vectors | Sign inverted per axis | Exact sign flip |
| TC-IN-009 | FR-IN-009 | UT | Synthetic centred stick with slow offset | Resting values drifting beyond threshold | Drift detected and flagged with magnitude; no false positive on noise within threshold | Detection at documented threshold; false-positive rate zero on noise fixture |
| TC-IN-009a | FR-IN-009 | HT | HW stick untouched | 60 s sampling | Rest noise and offset recorded | Report generated; threshold tuning input (C1) |
| TC-IN-010 | FR-IN-010 | UT | DBL clock | Sequence of state changes | Events generated on change only (edge events), with timestamps; no duplicates for unchanged state | Event count equals number of changes |
| TC-IN-011 | FR-IN-011 | IT | UI with synthetic input | Scripted input stream | Input Tester reflects state in real time without blocking | UI model equals engine state; no main-thread work in the hot path (see TC-NFR-003) |
| TC-IN-011a | FR-IN-011 | HT | HW | Manual walkthrough | All controls light up correctly | Checklist signed |
| TC-IN-012 | FR-IN-012 | UT | Remap table swap A<->B, button to disabled | Input A | Output B; unmapped passes; conflicts rejected by validation | Mapping applied bijectively or rejected per INP-001 |

### 8.4 Motion (FR-MO) — see MOT-001

Cases on the BLE packing of motion data are dependent on PoC-MO-01 (format NOT FOUND). Algorithm cases (calibration, filter, fusion) are independent of packing and use synthetic samples.

| ID | Req | Lvl | Preconditions | Input data | Expected result | Pass criterion |
|---|---|---|---|---|---|---|
| TC-MO-001 | FR-MO-001 | PT | PoC-MO-01; FX-RPT with motion block (needs C1 for packing) | Motion block with known accel values | Accelerometer vector extracted | Values equal expected within scale precision (scale unverified, needs C1) |
| TC-MO-001a | FR-MO-001 | HT | HW flat and still | Motion enabled | Z-axis approx 1 g magnitude, others near 0 | Magnitude within MOT-001 tolerance after calibration |
| TC-MO-002 | FR-MO-002 | PT | PoC-MO-01 | Motion block with known gyro | Gyroscope vector extracted | Equal to expected within scale precision (needs C1) |
| TC-MO-002a | FR-MO-002 | HT | HW rotated at known rate (turntable or fixture) | Rotation | Measured rate approx applied rate | Within MOT-001 tolerance |
| TC-MO-003 | FR-MO-003 | UT | FX-MOT, calibration blocks | Raw samples, factory bias at known offsets | Calibration offsets and scale applied | Output equals reference |
| TC-MO-004 | FR-MO-004 | UT | Stationary sample set with bias | Stream of stationary samples | Bias estimated and removed; converges within MOT-001 time; does not remove real motion | Residual bias below threshold after convergence |
| TC-MO-005 | FR-MO-005 | UT | Noisy synthetic signal | Known noise + signal | Filter attenuates noise, preserves signal band | Noise power reduction >= MOT-001 value; step response within delay bound |
| TC-MO-006 | FR-MO-006 | UT | Known rotation sequences | Gyro-only integration | Orientation matches reference quaternion; normalised | Angular error below MOT-001 bound over sequence |
| TC-MO-007 | FR-MO-007 | UT | Synthetic accel + gyro with drift | Long sequence | Fusion removes gyro drift against gravity; stays normalised | Drift bounded below MOT-001 limit |
| TC-MO-008 | FR-MO-008 | UT | Sensitivity values | Rotation vectors | Scaled output | Equals reference |
| TC-MO-009 | FR-MO-009 | IT | Synthetic pipeline | Samples | Processed data available to Motion Lab and HID layer through documented interface | Consumers receive processed, not raw, values at documented rate |
| TC-MO-010 | FR-MO-010 | IT | Pipeline running | Disable then re-enable sensors | Feature mask updated via protocol, processing stops and resumes, no CPU for motion stage when off | Motion events cease within one report; feature disable command issued (needs C1) |

### 8.5 Haptics (FR-HA) — see HAP-001

HD rumble BLE encoding is NOT FOUND. Until PoC-HA-01, tests operate on the effect model and scheduler; encoding tests are Blocked.

| ID | Req | Lvl | Preconditions | Input data | Expected result | Pass criterion |
|---|---|---|---|---|---|---|
| TC-HA-001 | FR-HA-001 | HT | HW; PoC-HA-01 | Play a basic effect | Controller vibrates | Operator observes vibration on both sides; encoding recorded as C1 |
| TC-HA-002 | FR-HA-002 | UT | PoC-HA-01 for expected bytes | Parameter set (amplitude, frequency) | Encoder produces packet per HAP-001 | Bytes equal fixture (Blocked until format known); length 16 bytes per side per C3 |
| TC-HA-002a | FR-HA-002 | UT | | Out-of-range parameters | Clamped, with safety cap | Never exceeds HAP-001 maximum amplitude |
| TC-HA-003 | FR-HA-003 | UT | | Intensity 0, 0.5, 1 | Scaling monotonic; 0 equals silence | Monotonic; 0 produces silence command |
| TC-HA-004 | FR-HA-004 | UT | | Frequency within and outside allowed range | Valid frequencies accepted, others clamped or rejected | Per HAP-001 range (range itself pending PoC-HA-01) |
| TC-HA-005 | FR-HA-005 | UT | DBL-CLOCK | Pattern definition (sequence of segments) | Pattern expands to timed segments | Segment timing equals definition |
| TC-HA-006 | FR-HA-006 | IT | DBL-PRO, DBL-CLOCK | Each library effect: Click, Soft Impact, Heavy Impact, Explosion, Pulse, Continuous, Custom | Effect scheduled and completed | Schedule equals FX-RUM expectation; completion event emitted |
| TC-HA-006a | FR-HA-006 | HT | HW; PoC-HA-01 | Play each effect | Distinguishable sensations | Each effect observed; subjective notes recorded |
| TC-HA-007 | FR-HA-007 | IT | DBL-CLOCK | Interrupt Continuous mid-play | Stops, final silence packet sent | Silence packet sent within one tick |
| TC-HA-008 | FR-HA-008 | UT | | Overlapping effects with different priorities | Higher priority preempts; equal priority per rule | Order per HAP-001 priority rules |
| TC-HA-009 | FR-HA-009 | UT | | Queue overflow, ordering, cancellation | Bounded queue; policy on overflow applied; no unbounded growth | Queue length never exceeds bound |
| TC-HA-010 | FR-HA-010 | IT | UI + DBL-PRO | Manual test controls in Haptics Studio | Controls trigger effects; stop button | Commands issued; UI non-blocking |
| TC-HA-010a | FR-HA-010 | HT | HW | Manual test with sliders | Operator confirms response | Checklist signed |

### 8.6 Device information (FR-DV) — see API-001 / DATA-001

| ID | Req | Lvl | Preconditions | Input data | Expected result | Pass criterion |
|---|---|---|---|---|---|---|
| TC-DV-001 | FR-DV-001 | UT | FX-RPT battery bits, FX-CMD mV | Level values 0..9; voltage values | Level mapped to display value; percent only if mapping documented (NOT FOUND, so level/segments only) | No percentage shown unless defined; level within 0..9 |
| TC-DV-001a | FR-DV-001 | HT | HW | Read battery | Real level shown | Value plausible; recorded |
| TC-DV-002 | FR-DV-002 | UT | FX-RPT power bits | External power and charging bit combinations | Charge state derived; "unavailable" when not queryable | State per truth table |
| TC-DV-002a | FR-DV-002 | HT | HW on and off charger | Plug/unplug | State changes | Observed change within one report interval |
| TC-DV-003 | FR-DV-003 | UT | | Identity data: VID/PID, name, serial if read | Device identity assembled; absence handled | Fields populated or "unknown" |
| TC-DV-003a | FR-DV-003 | HT | HW | Read | Serial/colour fields if retrievable | Match controller label where available |
| TC-DV-004 | FR-DV-004 | PT | DBL-PRO | Firmware info response | Version recorded; "unavailable" path | Stored version equals response |
| TC-DV-004a | FR-DV-004 | HT | HW | Query | Version visible | Matches expected firmware |
| TC-DV-005 | FR-DV-005 | UT | | Connect/disconnect events | Connection info (RSSI, timestamps, state) maintained | Info reflects latest state |
| TC-DV-006 | FR-DV-006 | IT | DBL-STORE | Several sessions | Session history persisted with start, end, reason | Records retrievable after relaunch |
| TC-DV-007 | FR-DV-007 | IT | DBL-STORE | Known device add, rename, forget | Known devices managed, persist across launch | CRUD results as expected |

### 8.7 Virtual HID (FR-VH) — see HID-001

Cases needing the real virtual device require ENT (entitlement unconfirmed) and PoC-VH-01 (CoreHID) or PoC-VH-03 (DriverKit path). Without ENT these remain Blocked at hardware/system level; UT cases run against DBL-HID.

| ID | Req | Lvl | Preconditions | Input data | Expected result | Pass criterion |
|---|---|---|---|---|---|---|
| TC-VH-001 | FR-VH-001 | IT | ENT; PoC-VH-01 | Create device with descriptor FX-HIDDESC-01 | Virtual device exists and is active | Visible in system HID enumeration; creation error codes handled |
| TC-VH-001a | FR-VH-001 | UT | DBL-HID | Creation failure, entitlement missing | SL-VH error and clear user guidance | No crash; error surfaced |
| TC-VH-002 | FR-VH-002 | UT | | Descriptor and encoder | Report encodes all logical buttons | Round-trip parse of descriptor yields all buttons |
| TC-VH-002a | FR-VH-002 | IT | ENT; consumer probe | Press each button via synthetic source | Consumer sees each button | All buttons observed |
| TC-VH-003 | FR-VH-003 | UT | | Axis values -1..1 | Encoded with descriptor resolution | Full range, centre exact |
| TC-VH-003a | FR-VH-003 | IT | ENT; consumer probe | Axis sweeps | Consumer receives sweeps | Values monotonic within resolution |
| TC-VH-004 | FR-VH-004 | IT | ENT; DBL-HID in CI variant | Burst of states | Reports dispatched in order with timestamps | Count and order equal input; latency per PERF-001 PM-05 |
| TC-VH-005 | FR-VH-005 | UT | | Sequence of partial updates | Published state always equals engine state (no stuck buttons) | After any sequence final published state equals input state |
| TC-VH-005a | FR-VH-005 | IT | ENT | Disconnect while button held | Release published | No stuck button in consumer |
| TC-VH-006 | FR-VH-006 | IT | DBL-BLE, DBL-HID | Controller disconnects | Neutral report published, device policy per HID-001 (kept or removed) | Consumer sees neutral state; behaviour equals HID-001 |
| TC-VH-007 | FR-VH-007 | IT | ENT | Remove device while app runs; app quit | Cleanup; recreation possible; no orphan | Device absent after quit; recreate succeeds |
| TC-VH-008 | FR-VH-008 | IT | ENT | App lifecycle | Integrates per HID-001: permission flow, entitlement, status in UI | Status accurate; permission prompts handled |
| TC-VH-009 | FR-VH-009 | IT | ENT; Steam installed (needs C1) | Connect controller, open Steam controller settings | Steam lists the virtual controller and receives input | Device listed and inputs seen in Steam test view; if not, result recorded as failure with evidence |
| TC-VH-010 | FR-VH-010 | IT | ENT; emulators (needs C1) | Open emulator controller config | Emulator detects device and maps inputs | Detected and all buttons mappable in at least two emulators (see TC-AC-11) |
| TC-VH-011 | FR-VH-011 | IT | ENT; consumer probe | Run input; also enable macOS GameController path (if physical controller is also visible to the OS) | Consumer sees one device; no double events | Event count equals input count; single enumeration (PERF-001 PM-13) |
| TC-VH-012 | FR-VH-012 | IT | ENT; DBL-SYS then real sleep | Sleep and wake | Virtual device recovers or is recreated; controller reconnects | Input works after wake without restart; time recorded (PM-16) |

### 8.8 Profiles (FR-PF) — see DATA-001

| ID | Req | Lvl | Preconditions | Input data | Expected result | Pass criterion |
|---|---|---|---|---|---|---|
| TC-PF-001 | FR-PF-001 | UT | DBL-STORE | Create with name | Profile created with defaults | Present with unique ID |
| TC-PF-001a | FR-PF-001 | UT | | Duplicate name, empty name | Validation | Rejected or renamed per DATA-001 |
| TC-PF-002 | FR-PF-002 | UT | | Edit settings | Changes persist | Reload shows changes |
| TC-PF-003 | FR-PF-003 | UT | | Delete custom; delete active; delete default | Active falls back; defaults protected per rule | No profile active reference dangling |
| TC-PF-004 | FR-PF-004 | UT | | Duplicate | Independent copy | Edits to copy do not affect source |
| TC-PF-005 | FR-PF-005 | UT | FX-STORE | Valid file, malformed, newer schema, malicious large file | Import validates, bounded, versioned | Invalid rejected with SL-DB error; no partial write |
| TC-PF-006 | FR-PF-006 | UT | | Export then import | Round trip identical | Profiles equal after round trip |
| TC-PF-007 | FR-PF-007 | IT | DBL-STORE, pipeline | Switch active profile at runtime | Input engine uses new settings immediately, persists selection | Behaviour changes at next report; selection survives relaunch |
| TC-PF-008 | FR-PF-008 | UT | | Per-profile deadzone, curve, sensitivity, remap, motion, haptic intensity | Settings isolated per profile | Switching restores each profile's own values |
| TC-PF-008a | FR-PF-008 | UT | | Default profiles Default, Precision, Racing, Fighting, Motion Gaming, Custom | Present on first launch | All six exist with documented values (DATA-001) |

### 8.9 Non-functional (TC-NFR) — see PERF-001, SEC-001

| ID | Req | Lvl | Preconditions | Input data | Expected result | Pass criterion |
|---|---|---|---|---|---|---|
| TC-NFR-001 | NFR-001 native architecture | IT | Source/build inspection | Dependency list, binary inspection, project settings | Only Apple frameworks and Swift; no Electron/RN/Flutter/Node/Python; no bridge | Dependency audit report shows zero disallowed runtimes |
| TC-NFR-002 | NFR-002 Apple Silicon | IT | Release build | Architecture check, run on Apple Silicon | arm64 slice runs natively, not via Rosetta | `arm64` present; process not translated |
| TC-NFR-003 | NFR-003 non-blocking UI | IT | Synthetic input, UI running | SC-04 | 60 FPS, no hangs, no hardware/protocol call on main actor | PERF-001 PM-14/PM-15 criteria and static isolation check pass |
| TC-NFR-004 | NFR-004 internal P95 < 10 ms | IT | Replay benchmark (synthetic) and HW with ENT | SC-02, SC-03 per PERF-001 | PM-04 P95 below target | P95 < 10 ms over >= 10,000 reports on defined configuration; otherwise Fail/limitation |
| TC-NFR-005 | NFR-005 end-to-end < 20 ms | HT | HW, ENT, latency rig (E2E-A/B) | PERF-001 section 6.3 | PM-06 below target, or environment limited | PM-06 < 20 ms or documented environment limit with PM-04 passing |
| TC-NFR-006 | NFR-006 auto reconnect | HT | HW | Repeated power off/on and range loss | Auto reconnect without user action, < 5 s favourable | >= 95 percent of N cycles reconnect within 5 s (N and rate to be confirmed in QA-001; proposal) |
| TC-NFR-007 | NFR-007 controlled memory | ST | Replay + HW | SC-01, SC-06 shape | Bounded memory/CPU | No growth trend beyond noise; ceilings per PERF-001 5.3 |
| TC-NFR-008 | NFR-008 8-hour stability | ST | HW, ENT | SC-06 | 8 h without crash or unrecovered fault | See TC-ST-01; zero crashes, zero unrecovered disconnects |
| TC-NFR-009 | NFR-009 local privacy | IT | Network monitor | Full workflow run | No outbound network connections; no telemetry; local data only | Zero network connections observed; data stored only in app container |
| TC-NFR-010 | NFR-010 structured logs | UT | | Run workflows | Logs structured (subsystem/category), levels, no secrets | Log schema checked; secret-scan finds none |
| TC-NFR-011 | NFR-011 sleep/wake | IT | HW, ENT | Sleep/wake cycles | Recovery within policy | See TC-VH-012; N cycles succeed |
| TC-NFR-012 | NFR-012 separation of concerns | UT | Static analysis | Module graph | UI has no import of hardware/protocol modules; layer rules enforced | Dependency check reports zero violations of SDD-001 layering |
| TC-NFR-013 | NFR-013 maintainability | UT | Static analysis | Metrics, lint, docs coverage | Complexity/lint/doc thresholds per QA-001 | Thresholds met; thresholds defined in QA-001 |
| TC-NFR-014 | NFR-014 testability | UT | Coverage + doubles | Coverage report | Each layer testable with doubles; coverage targets per QA-001 | Coverage target met; each layer has a double |
| TC-NFR-015 | NFR-015 signing and notarisation | IT | Release candidate | `codesign` verify, notarisation, Gatekeeper assessment | Signed with Developer ID, hardened runtime, notarised, stapled | Verification commands succeed on clean machine (REL-001) |
| TC-NFR-016 | NFR-016 no external prod dependencies | IT | Build manifest | Dependency inventory | No third-party runtime dependency | Inventory empty or approved list in ADR-001 |

### 8.10 Acceptance (TC-AC) — acceptance criteria of release 1.0

An acceptance case passes only with bench evidence; inability to test is reported as Blocked, never Passed.

| ID | Req | Lvl | Preconditions | Input data | Expected result | Pass criterion |
|---|---|---|---|---|---|---|
| TC-AC-01 | AC-01 wireless connection | HT | HW | Fresh scan and connect | Wireless connection established | TC-BT-004 passes on bench; evidence attached |
| TC-AC-02 | AC-02 protocol init | HT | HW | Full init | Protocol initialised, streaming | TC-PR-001a passes |
| TC-AC-03 | AC-03 all buttons | HT | HW | Press all buttons | All recognised | TC-IN-001a checklist complete |
| TC-AC-04 | AC-04 both sticks | HT | HW | Sweep sticks | Both sticks full range | TC-IN-002 + TC-IN-004a evidence |
| TC-AC-05 | AC-05 calibration | HT | HW | Calibrate | Calibrated centre/range | Centre error below INP-001 tolerance |
| TC-AC-06 | AC-06 motion processing | HT | HW; PoC-MO-01 | Rotate/tilt | Motion processed and displayed | TC-MO-001a/002a pass |
| TC-AC-07 | AC-07 HD rumble | HT | HW; PoC-HA-01 | Library effects | HD rumble works | TC-HA-006a pass; else Blocked |
| TC-AC-08 | AC-08 battery if available | HT | HW | Read battery | Battery shown or "unavailable" documented | Value shown, or documented limitation (never silent) |
| TC-AC-09 | AC-09 functional virtual device | IT | ENT | Consumer probe | Virtual device functional | TC-VH-001..004 pass on bench |
| TC-AC-10 | AC-10 Steam recognition and (via AC-11) emulators | IT | ENT, Steam | Open Steam | Steam recognises device | TC-VH-009 pass |
| TC-AC-11 | AC-11 at least two emulators | IT | ENT, two of OpenEmu/Dolphin/RetroArch | Configure | At least two emulators recognise and map | TC-VH-010 pass with >= 2 |
| TC-AC-12 | AC-12 persistent profiles | IT | | Restart app | Profiles persisted | TC-PF-001..008 pass incl. relaunch |
| TC-AC-13 | AC-13 auto-reconnect | HT | HW | Cycles | Auto-reconnect | TC-NFR-006 pass |
| TC-AC-14 | AC-14 sleep recovery | IT | HW, ENT | Sleep/wake | Recovery | TC-VH-012 pass |
| TC-AC-15 | AC-15 8-hour stability | ST | HW, ENT | Soak | Stable | TC-ST-01 pass |
| TC-AC-16 | AC-16 diagnostics | IT | | Run diagnostics export | Diagnostics available, without secrets | Export produced and reviewed; TC-NFR-010 pass |
| TC-AC-17 | AC-17 signing + notarisation | IT | RC | | Signed, notarised | TC-NFR-015 pass |
| TC-AC-18 | AC-18 no bridge software | IT | Clean machine | Run with no other software | Works without third-party bridge | Run on a clean macOS install with no Switch2Bridge / Joycon2forMac / similar present |

(AC-01..AC-18 numbering follows the order in the project brief; SRS-001 is authoritative for wording. TC-AC-10 and TC-AC-11 must be re-aligned if SRS-001 numbers Steam and emulators differently.)

### 8.11 Stress and soak (TC-ST)

| ID | Req | Lvl | Preconditions | Input data | Expected result | Pass criterion |
|---|---|---|---|---|---|---|
| TC-ST-01 | NFR-008, AC-15 | ST | HW, ENT | 8 h mixed activity (SC-06) | No crash, bounded memory, no duplicate events, all features work at end | Zero crashes; memory growth within PERF-001; final functional check passes |
| TC-ST-02 | NFR-008, NFR-007 | ST | DBL-BLE, DBL-HID | 8 h synthetic stream at maximum rate (CI nightly) | As above for synthetic | No leaks (Instruments/allocations), no queue growth |
| TC-ST-03 | FR-BT-008/009 | ST | DBL-BLE | 1,000 random disconnect/reconnect cycles | State machine always returns to a valid state | No deadlock, no stuck subscriptions |
| TC-ST-04 | FR-PR-005/006 | ST | DBL-PRO | Flood of malformed packets at high rate plus valid | Valid still processed; app stable; diagnostics bounded | No crash; processing P95 within PERF-001 for valid |
| TC-ST-05 | FR-PR-010 | ST | DBL-PRO | Random fault injection during init | Recovers or fails safely | No undefined state |
| TC-ST-06 | NFR-011 | ST | HW, ENT | 100 sleep/wake cycles | Recovery each time | >= defined success rate (QA-001), no degradation |
| TC-ST-07 | FR-HA-009 | ST | DBL-CLOCK | Effect flood | Queue bounded | No growth beyond bound |
| TC-ST-08 | NFR-007 | ST | DBL-STORE | Large diagnostic log, many sessions | Bounded storage with retention policy | Storage below DATA-001 limit |
| TC-ST-09 | FR-VH-004 | ST | DBL-HID | Publish failures injected | Publisher recovers | No stuck state |
| TC-ST-10 | FR-BT-011 | ST | DBL-BLE | 50 simulated devices | UI and scanning remain responsive | No UI hang |
| TC-ST-11 | NFR-004 | ST | HW | Congested RF (SC-08) | Degradation graceful; loss counted | PM-12 recorded; no crash |
| TC-ST-12 | FR-PF-005 | ST | FX-STORE | Large/hostile profile import | Bounded memory/time | Rejected within limit |

## 9. Evidence-Dependent Case Register

The following cases assert facts not yet verified (class C3/C4) or require an unconfirmed external capability. They are **Blocked** or **expected to change** until the named PoC runs.

| Dependency | Cases |
|---|---|
| PoC-BT-01 (connect and init on real hardware) | TC-BT-002a..006a, TC-PR-001a, TC-PR-003a, TC-PR-004a, TC-DV-* HT cases, TC-AC-01..05 |
| PoC-VH-01 (CoreHID virtual gamepad) and entitlement | TC-VH-001..012 real-device parts, TC-AC-09..11, TC-AC-14 |
| PoC-VH-02 (GameController visibility) | TC-VH-011 variant |
| PoC-VH-03 (DriverKit path) | Re-run of VH cases if the DriverKit path is selected (ADR-006) |
| PoC-HA-01 (BLE rumble format) | TC-HA-001, TC-HA-002, TC-HA-004, TC-HA-006a, TC-AC-07 |
| PoC-MO-01 (IMU packing/scales) | TC-MO-001, -002, -001a, -002a, TC-AC-06 |

## 10. Coverage Summary (generated against SRS-001 IDs)

| Group | Requirements | Primary TC range | Count of primary TC |
|---|---|---|---|
| FR-BT | 001..012 | TC-BT-001..012 | 12 |
| FR-PR | 001..010 | TC-PR-001..010 | 10 |
| FR-IN | 001..012 | TC-IN-001..012 | 12 |
| FR-MO | 001..010 | TC-MO-001..010 | 10 |
| FR-HA | 001..010 | TC-HA-001..010 | 10 |
| FR-DV | 001..007 | TC-DV-001..007 | 7 |
| FR-VH | 001..012 | TC-VH-001..012 | 12 |
| FR-PF | 001..008 | TC-PF-001..008 | 8 |
| NFR | 001..016 | TC-NFR-001..016 | 16 |
| AC | 01..18 | TC-AC-01..18 | 18 |
| Stress | n/a | TC-ST-01..12 | 12 |

Total primary cases: 81 FR + 16 NFR + 18 AC = 115, plus 12 stress cases = 127. Lettered cases add coverage but are not counted. TRACE-001 is generated from this catalogue.

## Sources

| # | Source | Used for |
|---|---|---|
| 1 | Project conventions (research/00-conventions.md) | ID rule, levels, requirement list |
| 2 | https://github.com/ndeadly/switch2_controller_research | Protocol-derived fixtures (class C3); no license listed, cited not copied |
| 3 | https://github.com/aureliendesert/switch2bridge-macos (MIT) | f8/f9 behaviour, button map cross-check (C2) |
| 4 | https://github.com/libsdl-org/SDL (hidapi switch2 driver, zlib) | Calibration parse cross-check |
| 5 | https://developer.apple.com/forums/thread/820708, /822647, /812774 | Entitlement, Accessibility prompt, GameController behaviour (Apple-authored forum) |
| 6 | https://developer.apple.com/documentation/corehid/hidvirtualdevice | Virtual device |

## Revision History

| Version | Date | Author role | Change |
|---|---|---|---|
| 1.0-draft | 2026-12-19 | Test Architect | Initial catalogue: all FR, NFR, AC and stress cases designed; none executed |
