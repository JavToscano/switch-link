# PERF-001 — Performance Specification

| Field | Value |
|---|---|
| Document ID | PERF-001 |
| Title | SwitchLink Performance Specification |
| Version | 1.0-draft |
| Status | Draft |
| Owner role | Systems / Performance Engineer |
| Related docs | [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [SDD-001](../01-Architecture/SDD-001-System-Architecture.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [INP-001](../04-Subsystems/INP-001-Input-Engine-Specification.md), [MOT-001](../04-Subsystems/MOT-001-Motion-Engine-Specification.md), [HID-001](../04-Subsystems/HID-001-Virtual-Controller-Architecture.md), [TST-001](TST-001-Testing-Strategy.md), [QA-001](QA-001-Quality-Assurance.md), [RISK-001](../07-Operations/RISK-001-Risk-Register.md), [ADR-001](../01-Architecture/ADR-001-Architecture-Decisions.md) |
| Validation status | **Nothing in this document is verified.** All numbers are TARGETS or BUDGETS. No measurement on hardware has been made (no class C1 evidence exists, see [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md)). |

## 1. Purpose and Scope

This document defines what SwitchLink measures, how it measures it, which budgets each pipeline stage is allocated, and how a measurement becomes a pass or fail. It owns metric definitions and budgets. Requirement text lives only in SRS-001; test case steps live only in TST-001.

Out of scope: any code, any tuning recipe. Optimisation work is decided after measurement (ROADMAP-001 P9).

## 2. Targets versus Verified Guarantees

SwitchLink distinguishes three states for every performance figure. A figure may only be quoted externally in the highest state it has reached.

| State | Meaning | Allowed wording |
|---|---|---|
| TARGET | Design goal derived from SRS-001. No measurement exists. | "targets P95 < 10 ms" |
| MEASURED | Measured on at least one defined bench configuration (section 6) with a recorded report. Applies only to that configuration. | "measured P95 x ms on configuration BENCH-n" |
| VERIFIED GUARANTEE | Met on all supported configurations over the sample size in section 8, reviewed at a release gate (QA-001). | "guaranteed" (never used before 1.0 release sign-off) |

**Current state of every metric in section 4: TARGET (or "no target set" where noted).** Environment dependence: the 20 ms end-to-end figure is explicitly "environment permitting" (NFR-005); RF conditions, macOS BLE stack scheduling and the controller connection interval are outside SwitchLink control (see section 3).

## 3. Known Platform Constraints Affecting Performance

| ID | Constraint | Evidence | Validation |
|---|---|---|---|
| PC-01 | The Nintendo console reportedly uses a 5 ms BLE connection interval, below the 7.5 ms spec minimum, set by a vendor HCI command; the controller reportedly never requests a parameter update; default host stacks may cap report rate (Windows example: about 16.66 Hz). | C3, ndeadly/switch2_controller_research (bluetooth_interface.md) | Unverified |
| PC-02 | CoreBluetooth exposes no documented API to set connection interval or latency on a macOS central, and no HCI access. | Apple docs review (apple-apis-notes §4), UNCONFIRMED | Needs PoC-BT-01 measurement of actual report cadence |
| PC-03 | `CBPeripheral.maximumWriteValueLength(for:)` reflects negotiated ATT MTU (macOS 10.12+); relevant to command/rumble write sizing. | C2, Apple docs | Needs hardware |
| PC-04 | Whether reports arrive per connection event or are coalesced by the macOS stack is unknown. | C4 | PoC-BT-01 |
| PC-05 | GameController framework reportedly ignores virtual HID devices; consumers that use IOKit HID or SDL are the realistic targets. Delivery latency inside those consumers is outside SwitchLink control. | FORUM 812774 (Apple-authored), C2/UNCONFIRMED | PoC-VH-01, PoC-VH-02 |
| PC-06 | Motion block (0x28 bytes in report 0x09) packing for BLE is NOT FOUND; motion CPU cost cannot be budgeted precisely. | PRO-001 gaps | PoC-MO-01 |
| PC-07 | HD rumble BLE format NOT FOUND; haptic send rate and cost cannot be budgeted. SDL USB path uses a 12 ms send interval (C3, USB only). | PRO-001 §8 | PoC-HA-01 |

Consequence: the BLE-radio portion of latency (stage S1) is **observed, not controlled**; only stages S2 to S6 are budgeted as software-owned.

## 4. Metric Catalogue

All latencies are one-way and expressed as distributions; percentile definitions are in section 8. "Owner" is the technical component per SDD-001 layers.

| Metric ID | Metric | Definition (start event to end event) | Unit | Target | Requirement | Current state |
|---|---|---|---|---|---|---|
| PM-01 | BLE notification latency | Controller button physical actuation (or injected stimulus) to CoreBluetooth `didUpdateValue` callback entry (stage S1). Not directly separable without external instrumentation; see section 6.3. | ms | No target set (environment dependent); observed and reported | NFR-005 (contributes) | TARGET: none; to be MEASURED |
| PM-02 | Report arrival interval | Time between consecutive input notifications (arrival jitter and effective rate). | ms, Hz | Informational baseline; no hard target. Rate must be sufficient for the input rate target PM-07 | NFR-004 | Unknown (PC-01, PC-04) |
| PM-03 | Protocol parse time | Raw notification payload ready to a validated typed report (S2). | µs | Budget in section 5 | NFR-004 | TARGET |
| PM-04 | Internal processing latency | Notification callback entry to the processed input state handed to the HID publisher (S2 to S5 inclusive: parse, input engine, optional motion, dispatch). | ms | P95 < 10 ms | NFR-004 | TARGET |
| PM-05 | HID publish latency | Processed state ready to completion of the system call that publishes the report (S6; CoreHID `dispatchInputReport` return or DriverKit equivalent). | ms | Budget in section 5; no external hard target | NFR-004 (included), FR-VH-004 | TARGET |
| PM-06 | End-to-end latency | Physical input (or hardware-injected stimulus) to observable change in a consumer process reading the virtual device. | ms | < 20 ms, environment permitting | NFR-005 | TARGET |
| PM-07 | Input processing rate | Reports per second the engine sustains with no drops while all features (buttons, sticks, motion) are enabled. | Hz | Must keep pace with the arrival rate observed in PM-02; no fixed absolute target before PoC-BT-01 | NFR-004 | TARGET (relative) |
| PM-08 | CPU usage | Process CPU as percent of one core, measured per scenario (section 9). | % | Controlled; absolute ceiling set after first measurement (see section 5.3) | NFR-007 (resource control) | No target set; to be MEASURED |
| PM-09 | Memory | Resident size and growth rate during soak. | MB, MB/h | Bounded: no unbounded growth over 8 h (NFR-007, NFR-008); absolute ceiling set after first measurement | NFR-007, NFR-008 | TARGET (shape only) |
| PM-10 | Energy impact | Energy Impact (Instruments Energy Log) for idle-connected and active scenarios. | Xcode scale | Must not show sustained "High" while idle-connected; absolute value set after measurement | NFR-007 | TARGET (qualitative) |
| PM-11 | Reconnect time | Controller wake (button press) or link loss to first processed input report after automatic reconnection. | s | < 5 s in favourable conditions | NFR-006, FR-BT-009 | TARGET |
| PM-12 | Packet loss | Missing counter values in the report counter (report 0x09 offset 0x0, u8 counter +1 per report, C3) over a window, expressed as percent of expected reports. Counter wrap-around at 256 handled. | % | No hard target before measurement; reported per RF condition | NFR-004, FR-PR-006 | TARGET: none; to be MEASURED |
| PM-13 | Duplicate events | Reports processed twice, or identical state publishes beyond intended, or double device enumeration by a consumer. | count per hour | 0 duplicate published reports (counter-based), 0 duplicate consumer entries | FR-VH-011 | TARGET (0) |
| PM-14 | UI frame rate | Frame time of the SwiftUI Input Tester / Dashboard under live input. | FPS | 60 FPS | NFR-003 | TARGET |
| PM-15 | UI main-thread stall | Longest main-thread block while hardware and virtual device are active. | ms | No hang beyond the Instruments hang threshold; exact limit set after measurement | NFR-003 | TARGET (qualitative) |
| PM-16 | Wake recovery time | System wake to virtual device operational and controller reconnected. | s | No hard target; informational, reported with PM-11 | NFR-011, FR-VH-012 | No target set |
| PM-17 | Startup time | App launch to Dashboard interactive. | s | No target set | NFR-003 | No target set |

Notes: PM-04 (the 10 ms P95 target) is defined as **internal** latency: it starts when SwitchLink code first receives the bytes and ends when the virtual device publish call returns. It excludes the radio and the consumer. PM-06 (20 ms) includes both radio and consumer, hence its "environment permitting" qualifier.

## 5. Stage Model and Latency Budgets

```mermaid
flowchart LR
    S0[Physical input / stimulus] --> S1[S1 BLE radio + macOS stack]
    S1 --> S2[S2 Notification + protocol parse]
    S2 --> S3[S3 Input engine: calibration, deadzone, curves, remap]
    S3 --> S4[S4 Motion engine, optional]
    S4 --> S5[S5 Event dispatch / state sync]
    S5 --> S6[S6 Virtual HID publish]
    S6 --> S7[S7 Consumer app / OS]
    classDef out fill:#eee,stroke:#999;
    class S1,S7 out;
```

Stages S1 and S7 are outside SwitchLink control. S2 to S6 form the internal path measured by PM-04.

### 5.1 Internal budget (P95, TARGET, provisional allocation)

The allocation below is a **design budget to be revised after PoC-BT-01 and PoC-VH-01**. The sum must stay under the P95 < 10 ms target. Per-stage values are not source facts; they are engineering allocations.

| Stage | Component (SDD-001 layer) | Budget P95 | Rationale | Measured |
|---|---|---|---|---|
| S2 | Notification Manager + Input Report Parser (L3, L4) | 1.0 ms | Fixed-size 63-byte report, bit extraction only | Not measured |
| S3 | Input Engine (L5) | 1.5 ms | Per-axis arithmetic, table lookups | Not measured |
| S4 | Motion Engine (L6), when enabled | 2.5 ms | Filtering + fusion; packing unknown (PC-06), so most uncertain | Not measured |
| S5 | Event Dispatcher / State Manager (L2) incl. actor hops | 2.0 ms | Actor isolation hops, no main-actor involvement on the hot path | Not measured |
| S6 | Virtual HID publish (L8) | 2.0 ms | System call into CoreHID actor (or DriverKit user client); unknown | Not measured |
| Reserve | Scheduler jitter, GC-free runtime variance | 1.0 ms | Margin | n/a |
| **Total** | | **10.0 ms** | Equals NFR-004 target | Not measured |

Rule: if motion is disabled (FR-MO-010), S4 budget returns to the reserve. Rule: no stage may block on UI, logging I/O, or persistence (NFR-003, NFR-012). Persistence and diagnostics writes happen off the hot path (see DATA-001, SDD-001).

### 5.2 End-to-end composition

End-to-end target 20 ms (NFR-005) is composed as: S1 (observed, no budget) + internal 10 ms + S7 consumer (observed). If measured S1 plus S7 exceeds 10 ms in a configuration, the 20 ms target cannot be met by SwitchLink alone; the result is recorded as "environment limited" in QA-001, not as a software defect, provided PM-04 meets target.

### 5.3 Resource budgets

CPU, memory and energy absolute ceilings are intentionally **not set** until first measurement (no invented numbers). The process is:

1. Measure in scenarios SC-01 to SC-06 (section 9) on BENCH-1.
2. Propose ceilings at measured P95 plus margin; record them as ADR or PERF revision.
3. Only then do NFR-007 pass criteria become numeric. Until then NFR-007 is assessed by shape (no growth, no sustained saturation) via TC-NFR-007.

## 6. Measurement Methodology

### 6.1 Instrumentation (software)

| Tool | Use | Notes |
|---|---|---|
| `os_signpost` (OSSignposter, category `perf`) | Interval markers at stage boundaries S2 to S6 keyed by the report counter | Enabled in a dedicated performance build configuration; minimal overhead rules below |
| Instruments: Points of Interest, Time Profiler, Allocations, Leaks, Energy Log, Hangs, System Trace | Stage timing, CPU hot spots, memory, energy, main-thread stalls, thread scheduling | Run on release builds with debug symbols |
| `os.Logger` structured logs | Event correlation only; never inside measured intervals | NFR-010 |
| XCTest `measure` blocks (`XCTClockMetric`, `XCTCPUMetric`, `XCTMemoryMetric`) | Synthetic replay benchmarks (no hardware) | See TST-001 |

Signpost rules: one begin/end pair per stage per report; report counter embedded as the signpost identifier; instrumentation overhead itself must be measured (run with signposts enabled and disabled, difference reported) and must be below 10 percent of the stage budget, otherwise the measurement is invalid.

### 6.2 Clocks

| Clock | Use | Caveat |
|---|---|---|
| Monotonic host clock (mach continuous/absolute time) | All in-process intervals | Do not use wall clock for intervals |
| Controller motion timestamp | Motion sample ordering only | Unit unreliable on some units (C3: ndeadly, SDL probes it); never used for latency |
| Report counter (u8, report 0x09) | Packet loss and ordering | Wraps at 256 |
| External reference (high-speed camera frame clock or hardware timestamp from the loopback rig) | PM-01 and PM-06 | Calibrated per session |

### 6.3 End-to-end measurement approaches (hardware)

Two complementary approaches; both are proposals pending hardware availability (UNCONFIRMED feasibility).

| ID | Approach | Description | Pros | Cons |
|---|---|---|---|---|
| E2E-A | High-speed camera | A camera of known frame rate films the physical button press and a screen region driven by the consumer test app showing the received state. Latency = frame difference times frame period. | No electrical modification of the controller | Resolution limited by camera rate and display refresh; display latency added |
| E2E-B | Electrical button-injection loopback | A microcontroller actuates the button contact (or a solenoid presses it) while recording its own timestamp; a consumer test tool on the Mac emits a signal (for example via GPIO or audio click) when the state change is seen; both timestamps compared on the same clock. | Sub-millisecond resolution, repeatable and automatable | Requires modifying or fixturing the controller, hardware design effort; risk to the unit |
| E2E-C | Consumer-side timestamp only | A test consumer reads the virtual device (HIDDeviceClient / IOKit) and records arrival timestamps, compared to SwitchLink's own S2 entry timestamp. Gives S2 to S7 only. | No external hardware | Excludes radio and physical actuation |

Use E2E-C for continuous regression (internal path plus consumer), and E2E-A or E2E-B for the formal NFR-005 verification. Which of A or B is adopted is open (decision recorded in ADR-001 or QA-001 revision once decided).

### 6.4 Test conditions (apply to every measurement)

| Condition | Specification |
|---|---|
| Hardware | Apple Silicon Mac; primary BENCH-1 = Mac Studio (M5, development machine); a second configuration BENCH-2 on a different Apple Silicon Mac is required before any VERIFIED GUARANTEE. Hardware model strings recorded per run. |
| OS | macOS 15.x minimum (CoreHID `HIDVirtualDevice` is 15.0+); exact point releases recorded; no beta unless labelled. |
| Build | Release configuration, signed as for distribution of the target channel; debugger not attached |
| RF environment | Controller within 1 m line of sight, other 2.4 GHz traffic recorded (Wi-Fi band, other BLE devices count); a "congested" scenario with defined interferers repeated separately |
| Power | Mac on AC and on battery (laptop) reported separately; low power mode off unless the scenario says otherwise |
| Background load | System idle (CPU below 5 percent before start); a "loaded" scenario adds a defined CPU load |
| Controller state | Fully charged, one controller connected, known firmware version recorded (FR-DV-004 where queryable) |
| Consumer | Defined test consumer tool; real apps (Steam, emulators) only in compatibility tests, not latency verification |
| Warm-up | Discard first 30 s of each run |

## 7. Scenarios

| ID | Scenario | Controller activity | SwitchLink state | Duration | Metrics |
|---|---|---|---|---|---|
| SC-01 | Idle-connected | None | Connected, virtual device active, UI hidden | 1 h | PM-08, PM-09, PM-10 |
| SC-02 | Buttons and sticks | Scripted or machine-driven full-rate input | Motion disabled | 10 min | PM-02, PM-03, PM-04, PM-07, PM-12, PM-13 |
| SC-03 | Full features | Buttons, sticks, motion, periodic rumble | Motion and haptics enabled | 10 min | PM-03 to PM-09 |
| SC-04 | UI under load | As SC-02 with Input Tester and Motion Lab visible | Full UI | 10 min | PM-14, PM-15, PM-04 |
| SC-05 | Reconnect cycles | Power-cycle or range-loss repeated | Auto-reconnect on | N cycles (N set in TC-NFR-006) | PM-11 |
| SC-06 | Soak | Mixed realistic activity | Everything enabled | 8 h | PM-08, PM-09, PM-12, PM-13 and stability (NFR-008) |
| SC-07 | Sleep/wake | System sleep and wake repeated | Auto-reconnect on | N cycles | PM-16, PM-11 |
| SC-08 | Congested RF | As SC-02 with interference | | 10 min | PM-02, PM-12 |

## 8. Sampling, Statistics and Pass Criteria

| Rule | Definition |
|---|---|
| Percentiles | P50, P95, P99 and max reported; the requirement percentile (P95 for NFR-004) is the gate. Percentiles computed over the full retained sample (no outlier trimming); outliers are listed, not removed. |
| Minimum sample | At least 10,000 reports per configuration per run for PM-04 (a statistically meaningful P95 tail); at least 3 independent runs on different days or after a restart. Sample counts are TARGET proposals pending first data. |
| Run validity | Run is invalid if packet loss (PM-12) exceeded the scenario tolerance defined in TC-NFR-004, if signpost overhead exceeds the limit in section 6.1, or if the background-load condition is violated. |
| Pass: MEASURED | Gate percentile within target on the defining configuration with a recorded report. |
| Pass: VERIFIED GUARANTEE | Pass on BENCH-1 and BENCH-2, with 3 valid runs, at a release gate review in QA-001. |
| Fail handling | Metric over target: defect per QA-001 severity table; if environment limited (section 5.2) recorded as limitation in release notes rather than silently waived. |
| Regression | The synthetic replay benchmark (TST-001 TC-NFR-004, no hardware) runs on each integration build; regression threshold relative to the stored baseline, set after the baseline exists. |

## 9. Pass Criteria per Requirement

| Requirement | Metrics | Pass criterion (when measurable) | Test cases (TST-001) | Verification possible without hardware |
|---|---|---|---|---|
| NFR-003 Non-blocking UI | PM-14, PM-15 | UI sustains 60 FPS and shows no main-thread hang while SC-04 runs; no hardware, protocol or persistence call executes on the main actor (also checked statically per TC-NFR-012) | TC-NFR-003 | Partial (synthetic event source feeds UI) |
| NFR-004 Internal P95 < 10 ms | PM-03, PM-04, PM-05, PM-07, PM-12 | P95 of PM-04 below 10 ms over the sample in section 8 on SC-02 and SC-03 | TC-NFR-004 | Partial (replay benchmark gives S2 to S5; S6 needs the entitled build) |
| NFR-005 End-to-end < 20 ms | PM-01, PM-06 | PM-06 below 20 ms, or documented as environment limited per section 5.2 | TC-NFR-005 | No (needs hardware and E2E-A or E2E-B) |
| NFR-006 Auto-reconnect | PM-11 | Reconnect without user action in favourable conditions; time below 5 s | TC-NFR-006 | No |
| NFR-007 Controlled memory | PM-08, PM-09, PM-10 | No monotonic growth beyond noise over SC-01 and SC-06; ceilings numeric only after section 5.3 step 3 | TC-NFR-007 | Partial (replay-driven memory soak) |
| NFR-008 8-hour stability | PM-09, PM-12, PM-13 and crash/exception counts | SC-06 completes 8 h with no crash, no unrecovered disconnect, no duplicate events, bounded memory | TC-NFR-008, TC-ST-xx | Partial (synthetic 8 h replay) |

NFR-011 (sleep/wake) performance aspects (PM-16) are covered by TC-NFR-011 and SC-07; NFR-004's claim cannot be turned into a user-facing guarantee until PoC-BT-01 and PoC-VH-01 produce first measurements.

## 10. Risks and Unknowns Linked to Performance

| Unknown | Impact | RISK-001 entry | Resolution |
|---|---|---|---|
| Effective report rate over CoreBluetooth (PC-01, PC-02) | Input rate, latency floor | BLE latency risk | PoC-BT-01 |
| CoreHID dispatch cost and queueing | S6 budget | CoreHID limits | PoC-VH-01 |
| Motion block packing unknown | S4 budget | Incomplete protocol | PoC-MO-01 |
| HD rumble format unknown | Haptic send cost | Incomplete protocol | PoC-HA-01 |
| Consumer apps' own polling latency | PM-06 | App compatibility | E2E measurement |

## 11. Reporting Template (per run)

Each performance run produces a record containing: run ID, date, build identifier, configuration (BENCH-n, macOS point release, hardware model), controller firmware, scenario, sample count, percentile table for each metric, packet loss, environment notes, pass/fail per criterion, evidence class (all runs on real hardware may be labelled C1 only for the facts directly observed). Records are stored with the release evidence pack (REL-001) and summarised in QA-001.

## Sources

| # | Source | Used for |
|---|---|---|
| 1 | https://github.com/ndeadly/switch2_controller_research (bluetooth_interface.md, hid_reports.md) | Connection interval claim, report counter, motion timestamp caveat (class C3) |
| 2 | https://developer.apple.com/documentation/corebluetooth/cbperipheral/maximumwritevaluelength(for:) | MTU-reflecting write length |
| 3 | https://developer.apple.com/documentation/corehid/hidvirtualdevice | Virtual device dispatch |
| 4 | https://developer.apple.com/forums/thread/812774 | GameController ignoring virtual HID (Apple-authored forum, not official docs) |
| 5 | Project research notes: research/nintendo-protocol-notes.md, research/apple-apis-notes.md | All platform and protocol facts above |
| 6 | Apple Instruments / os_signpost documentation (general tool knowledge; page not fetched for this draft) | Methodology tool list. UNCONFIRMED against current docs |

## Revision History

| Version | Date | Author role | Change |
|---|---|---|---|
| 1.0-draft | 2026-12-19 | Performance Engineer | Initial draft: metrics, budgets, methodology, targets only; no measurements |
