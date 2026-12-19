# MOT-001 Motion Engine Specification

| Field | Value |
|---|---|
| Document ID | MOT-001 |
| Title | Motion Engine Specification (Layer L6) |
| Version | 1.0-draft |
| Status | Provisional (hardware-dependent parts blocked on PoC-MO-01) |
| Owner role | Sensor Systems Engineer |
| Subsystem ID | MO |
| Related docs | [SDD-001](../01-Architecture/SDD-001-System-Architecture.md), [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md), [BLE-001](../03-Hardware-Protocol/BLE-001-Bluetooth-Architecture.md), [INP-001](INP-001-Input-Engine-Specification.md), [HID-001](HID-001-Virtual-Controller-Architecture.md), [DATA-001](../05-Application/DATA-001-Data-Architecture.md), [API-001](../05-Application/API-001-Internal-Interfaces.md), [UI-001](../05-Application/UI-001-User-Interface-Specification.md), [TST-001](../06-Engineering/TST-001-Testing-Strategy.md), [PERF-001](../06-Engineering/PERF-001-Performance-Specification.md), [RISK-001](../07-Operations/RISK-001-Risk-Register.md), [ADR-001](../01-Architecture/ADR-001-Architecture-Decisions.md) |
| Validation status | No sensor data has been captured from hardware. Scale factors below come from a single community source for a *different* report layout and are class C3. The BLE packing of the Pro Controller 2 motion block is NOT FOUND. Everything not in the research notes is marked "pending PoC-MO-01". |

---

## 1. Purpose, Scope and Requirements

### 1.1 Purpose

The Motion Engine turns the controller's inertial measurements into calibrated, filtered, protocol-independent motion data and an orientation estimate, and offers them to the SwitchLink UI (Motion Lab), profiles and (if viable) external applications.

### 1.2 Scope boundaries

| In scope | Out of scope (owner) |
|---|---|
| Sensor models and units, timebase, calibration, bias compensation, filtering, orientation, fusion, sensitivity, enable/disable, API, integration viability, limits | Decoding bytes of the motion block ([PRO-001](../03-Hardware-Protocol/PRO-001-Nintendo-Protocol-Specification.md): the parser delivers integer counts and timing); enabling the sensor on the wire (PRO-001 command 0x0C feature select); buttons and sticks ([INP-001](INP-001-Input-Engine-Specification.md)) |

### 1.3 Requirements covered

| Requirement | Summary | Section |
|---|---|---|
| FR-MO-001 | Read accelerometer | §3.1, §5 |
| FR-MO-002 | Read gyroscope | §3.2, §5 |
| FR-MO-003 | Apply calibration | §7 |
| FR-MO-004 | Compensate bias | §8 |
| FR-MO-005 | Filter noise | §9 |
| FR-MO-006 | Compute orientation | §10 |
| FR-MO-007 | Fuse sensors | §11 |
| FR-MO-008 | Configure sensitivity | §12.2 |
| FR-MO-009 | Expose processed data | §12, §14 |
| FR-MO-010 | Allow disabling sensors | §13 |
| AC-06 | Motion processing (1.0 acceptance) | §20 |
| NFR-004, NFR-005, NFR-007, NFR-008 | Latency, memory, stability | §17, §16 |

Requirement definitions live only in [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md).

---

## 2. Evidence Base

All wire facts are owned by PRO-001; this section lists only what the Motion Engine depends on, with evidence class (C1 verified on hardware, C2 reliable source, C3 inferred by reverse engineering, C4 hypothesis). **No datum is C1.**

| ID | Fact | Value | Class | Source |
|---|---|---|---|---|
| MOT-E01 | Motion enable is feature bit 2 (mask 0x04) of command 0x0C | bit2 = IMU | C3 | ndeadly commands.md |
| MOT-E02 | Report 0x09 (Pro, BLE) motion data length byte at offset 0xE, observed values {0, 30, 40}; data at 0xF up to 0x28 bytes | | C3 | ndeadly hid_reports.md |
| MOT-E03 | Packing of the motion block in report 0x09 | "unknown packed format" | NOT FOUND (documented) | ndeadly |
| MOT-E04 | SDL decodes a packed bit-field quaternion (0x1FFFFFF) and an int32 accelerometer scaled 8 g / INT32_MAX in USB reports; derives gyro by quaternion differences | USB only | C3 for BLE applicability | SDL source |
| MOT-E05 | Report 0x05 (common) motion block: 0x12 bytes at offset 0x2A: timestamp u32 (microseconds), temperature i16, accelerometer 3 x i16, gyroscope 3 x i16, magnetometer 3 x i16 | | C3 | ndeadly |
| MOT-E06 | Accelerometer full scale +/- 8 g; 8.0 / 32767 g per LSB (report 0x05) | | C3; SDL agrees on 8 g / INT16_MAX | ndeadly, SDL |
| MOT-E07 | Gyroscope full scale +/- 2000 dps; 2000 / 32767 dps per LSB (report 0x05). SDL derives a full scale of about 34.8 rad/s (about 1994 dps) | | C3 (agreement of two sources within 0.3 percent) | ndeadly, SDL |
| MOT-E08 | Temperature: deviation from 25 C with resolution 1/126.9 C per LSB (documented wording ambiguous) | | C3 | ndeadly |
| MOT-E09 | Magnetometer 0.15 uT / LSB, enable bit 7; availability on the Pro is NOT FOUND | | C3 (layout), availability NOT FOUND | ndeadly |
| MOT-E10 | Motion timestamp unit is unreliable; SDL probes it and selects a gyro coefficient of 34.8 or 40.0 | | C3 | SDL, ndeadly |
| MOT-E11 | Factory gyro bias: 3 x float32 LE at flash 0x13040 + 4, +8, +12 (units not stated) | | C3 (single source: SDL) | SDL |
| MOT-E12 | Factory accelerometer bias: 3 x float32 LE at flash 0x13100 + 12, +16, +20 (units not stated) | | C3 (single source: SDL) | SDL |
| MOT-E13 | User motion calibration area at flash 0x1FC000, 0x40 bytes; format | NOT FOUND | | ndeadly memory_layout.md |
| MOT-E14 | Sensor axis orientation relative to the controller body, and the sign convention | NOT FOUND | | |
| MOT-E15 | IMU output data rate / report rate for the Pro over BLE | NOT FOUND | | |
| MOT-E16 | Sensor noise density, bias stability, saturation behavior | NOT FOUND | | |
| MOT-E17 | Minimal third-party init for IMU in JoyCon 2: write mask 0xFF then enable; Pro-specific verification | NOT FOUND | | Joycon2forMac |

Interpretation rules for the rest of this document:

1. A scale factor from MOT-E06/E07 is used as the **initial configuration value** of the decoder-to-physical-units step but is flagged `scaleSource = ReportLayout0x05` and must be re-validated by PoC-MO-01 against the Pro's BLE report 0x09 layout (OI-MO-01).
2. Anything classed NOT FOUND is represented in the engine as a **configurable, replaceable parameter or strategy** (not a constant), so that the PoC result changes configuration, not architecture.

---

## 3. Sensor Models

Models are idealized, to be refined by PoC-MO-01. They define symbols used by §7 to §11.

### 3.1 Accelerometer

Measured specific force (reaction to gravity plus linear acceleration) in the sensor frame, in units of standard gravity g (1 g = 9.80665 m/s^2, the defined standard value):

```
a_meas = M_a * (a_true + b_a + n_a)           (conceptual forward model)
```

with b_a a bias vector, n_a measurement noise, M_a a scale/misalignment matrix (identity by default). At rest the output magnitude is approximately 1 g and points **up** in the body frame (specific force). Full scale: +/- 8 g (MOT-E06, C3), so saturation occurs on vigorous shaking; saturated samples are flagged (§16.3).

### 3.2 Gyroscope

Angular rate in the sensor frame, in degrees per second at the interface and in radians per second internally after conversion (factor pi / 180):

```
w_meas = M_g * (w_true + b_g(T) + n_g)
```

with b_g bias (possibly temperature dependent), n_g noise, M_g scale/misalignment (identity by default). Full scale +/- 2000 dps (MOT-E07, C3).

### 3.3 Temperature and magnetometer

| Sensor | 1.0 decision |
|---|---|
| Temperature | Optional input to bias compensation if the Pro's BLE layout carries it (not known: MOT-E08 is for report 0x05). Treated as `unavailable` unless PoC-MO-01 shows otherwise. |
| Magnetometer | **Not used in 1.0.** Availability on the Pro is NOT FOUND (MOT-E09); magnetic fusion requires hard/soft-iron calibration and is easily disturbed. Yaw is therefore relative (§10.4). Candidate for a later version. |

### 3.4 Raw sample record (decoder output, input to the engine)

| Field | Type | Meaning | Status |
|---|---|---|---|
| accelCounts[3] | signed 16-bit (assumed) | Accelerometer counts in sensor axes | Width pending PoC-MO-01 (SDL USB layout uses larger integers, MOT-E04) |
| gyroCounts[3] | signed 16-bit (assumed) | Gyroscope counts | idem |
| deviceTimestamp | unsigned 32-bit, optional | Device timestamp, unit unvalidated | MOT-E05/E10 |
| tempCounts | signed 16-bit, optional | Temperature | unavailable unless PoC shows |
| hostTimestamp | monotonic time | Arrival of the BLE notification | always |
| sampleCountInReport | integer | Number of IMU samples carried by the report | pending PoC-MO-01 (a 30 or 40 byte block might contain more than one sample; unknown) |
| reportCounter | u8 | Parent report counter | C3 |

Decoder contract: the Protocol layer's parser (PRO-001) may carry different packings (quaternion-based, as SDL decodes for USB). To stay independent of packing, the engine defines an **input adapter abstraction** `MotionSampleSource` with two possible payload kinds:

| Payload kind | Content | When used |
|---|---|---|
| `Inertial` | accel counts + gyro counts (+ timestamp) | Preferred; if the BLE format contains direct accel and gyro |
| `AccelPlusOrientation` | accel + device-provided quaternion (SDL-style USB format) | If the BLE format is quaternion based; then gyro is derived from consecutive quaternions and fusion degrades to a quaternion pass-through with gravity cross-check (§11.6) |

The selected kind is a result of PoC-MO-01 (OI-MO-02).

---

## 4. Units and Conventions

| Quantity | Interface unit | Internal unit | Notes |
|---|---|---|---|
| Acceleration | g | g | Convert to m/s^2 only at the API boundary if requested (x 9.80665) |
| Angular rate | deg/s | rad/s | |
| Angle | rad | rad | UI may display degrees |
| Time | s (from monotonic timestamps) | s (double precision for absolute time, single for deltas) | |
| Quaternion | unit, scalar-first (w, x, y, z), Hamilton convention, rotating body vectors into world: v_W = q * v_B * q^-1 | | Defined once here to avoid ambiguity |
| Rotation sign | right-hand rule | | |

---

## 5. Data Acquisition and Timebase

### 5.1 Enabling

Motion data flows only when the IMU feature bit is enabled on the controller (PRO-001, command 0x0C, mask bit 2, MOT-E01). The Motion Engine requests enabling/disabling through the Controller Coordinator; it never writes to the BLE characteristic itself (layer rule).

### 5.2 Rate

The IMU rate and the number of samples per report are unknown (MOT-E15, pending PoC-MO-01). The engine is **rate agnostic**: every integration step uses its own dt (§5.3). Reports may arrive in bursts due to BLE connection event batching; the engine therefore spreads multi-sample reports over their device timestamps rather than treating them as simultaneous.

### 5.3 Timebase selection

Two time sources exist: device timestamp (microsecond unit claimed, but unit unreliable, MOT-E05/E10) and host arrival time (jittered by BLE scheduling). Strategy (DEC-MO-02, Provisional):

```mermaid
stateDiagram-v2
    [*] --> Probe
    Probe --> DeviceClock: ratio(deviceDelta x unit, hostDelta) within tolerance for K windows
    Probe --> HostClock: ratio unstable or out of tolerance
    DeviceClock --> HostClock: validation failure (SL-MO-003)
    HostClock --> Probe: periodic re-probe
```

- **Probe**: accumulate (deviceDelta, hostDelta) over windows; compute ratio; a plausible unit (for example the microsecond hypothesis) is accepted if the ratio stays within tolerance for K consecutive windows. Tolerance and K are pending PoC-MO-01.
- **DeviceClock**: dt = deviceDelta x unit. Handles 32-bit wrap-around.
- **HostClock**: dt = low-pass-smoothed host inter-arrival time, distributed across the samples of a report (to avoid burst artifacts). Orientation accuracy degrades; flag `timebase = Host` in quality.
- dt sanity: dt <= 0 or dt > dt_max (pending PoC) skips integration for that sample (SL-MO-009).

---

## 6. Coordinate Systems and Transforms

### 6.1 Frames

| Frame | Definition |
|---|---|
| Sensor frame S | Axes of the IMU chip as reported. **Orientation relative to the controller: NOT FOUND (MOT-E14)**. |
| Body frame B (SwitchLink standard) | Right-handed. +X to the player's right when the controller is held in the normal grip; +Y forward (away from the player, toward the shoulder-button edge); +Z up out of the face with the sticks and buttons. Resting flat face up yields accelerometer reading approximately (0, 0, +1 g). |
| World frame W | Right-handed, +Z opposite to gravity (up). X and Y horizontal; heading reference defined at recentre (§10.4). |

### 6.2 Sensor-to-body transform

`R_SB`: a 3 x 3 signed permutation matrix (rotation, determinant +1) applied to both accelerometer and gyroscope vectors: `v_B = R_SB * v_S`. Determined once by the **axis identification protocol** of PoC-MO-01:

1. Place the controller in six static orientations (each body axis up and down); record the mean accelerometer vector; the axis showing about +1 g identifies which sensor axis corresponds to the body axis pointing up, with sign.
2. Rotate by hand about each body axis in the positive right-hand sense; the gyroscope sign confirms the axis mapping and handedness.
3. Verify determinant +1; a determinant of -1 indicates mixed handedness (reject, SL-MO-005).

Until PoC-MO-01 completes, `R_SB = identity` with `axisMappingConfirmed = false`, and the Motion Lab shows a banner; orientation output is labelled Unverified.

### 6.3 Output frames and Euler convention

| Output | Frame |
|---|---|
| Angular velocity (calibrated) | Body frame B |
| Gravity vector | Body frame B (unit vector pointing up, from the orientation estimate) |
| Linear acceleration | Body frame B, gravity removed (a_B - g_B), in g |
| Orientation quaternion | Rotation from B to W (world-up Z, relative heading) |
| Euler angles | Derived only for display: intrinsic Z-X-Y: yaw about Z, pitch about X, roll about Y (pitch positive = front edge up). Singularity at pitch = +/- 90 degrees; the quaternion is the canonical representation, Euler is never fed back into any filter. |

### 6.4 Optional user orientation presets

A profile setting `holdOrientation` in {Standard, Sideways-left, Sideways-right, Upside-down} adds a fixed rotation `R_hold` after `R_SB` so that gyro aiming works for alternate holds. Default Standard.

---

## 7. Calibration

### 7.1 Calibration data sources

| Source | Content | Evidence |
|---|---|---|
| Factory gyro bias | float32 x 3 at 0x13040 + 4/8/12 | C3 (single source), units pending |
| Factory accel bias | float32 x 3 at 0x13100 + 12/16/20 | C3 (single source), units pending |
| Controller user motion calibration | 0x1FC000, format NOT FOUND | NOT FOUND |
| SwitchLink calibration | computed by §7.2, stored per device (DATA-001 MotionCalibration) | Design |

Use rule: **factory biases are used as the initial prior only if** the loader can express them in the engine's units (resolved by PoC-MO-01: expectation to be tested is that gyro bias is in raw counts or dps and accel bias in raw counts or g; the PoC decides by comparing against measured at-rest means). Otherwise the engine starts from zero bias and relies on §8. The controller's user motion calibration area is never interpreted until its format is found and never written (flash write risk, PRO-001).

### 7.2 SwitchLink at-rest calibration

Procedure (user action in Motion Lab: "Place on a flat surface and do not touch"):

1. Collect samples for a duration T_cal (pending PoC-MO-01) while the stationarity detector (§8.2) is true.
2. Gyro bias estimate: `b_g = mean(w_meas)`; record the noise standard deviation per axis.
3. Accelerometer: with the controller face up and level, the mean of the accelerometer vector estimates `b_a` relative to the ideal (0, 0, 1 g) in body frame: `b_a = mean(a_B) - (0, 0, 1)`; validity requires |mean magnitude| within tolerance of 1 g (pending PoC).
4. Optional six-position procedure (accelerometer scale and misalignment): collect a mean vector in each of six orientations to fit `M_a` and `b_a` by least squares. **Not required for 1.0**; documented as a future extension, recommended only if PoC-MO-01 reveals large scale errors.
5. Save to MotionCalibration, with source = SwitchLink, timestamp, and the quality metrics.

Failure: stationarity not achieved before timeout raises SL-MO-006; implausible results raise SL-MO-005 and are not saved.

### 7.3 Calibration application

```
a_B = R_SB * ( a_counts * k_a ) ;   a_c = M_a * (a_B - b_a)
w_B = R_SB * ( w_counts * k_g ) ;   w_c = M_g * (w_B - b_g)
```

with k_a = 8.0 / 32767 g per count and k_g = 2000 / 32767 dps per count as initial values (class C3, report 0x05 layout, MOT-E06/E07) and a deg-to-rad conversion for the gyro. The pair (k_a, k_g) is part of the configuration (`scaleSource` recorded). If PoC-MO-01 shows the BLE packing differs (for example the SDL 32-bit accelerometer), only k and the decoder change.

---

## 8. Bias Compensation

### 8.1 Why

Gyroscope bias integrates into angle drift; it is the dominant error of orientation (§16). Factory bias is a prior; the true bias changes with temperature, time and power-on.

### 8.2 Stationarity detector

A window of the last W_s seconds is declared **stationary** iff all conditions hold (thresholds pending PoC-MO-01 because noise statistics are NOT FOUND (MOT-E16); the structure is fixed):

1. For each gyro axis: `|w_i - mean| <= sigma_gyro_max` for all samples (max deviation) and `|mean| <= w_rest_max`.
2. Accelerometer magnitude `| |a| - 1 g | <= eps_g` and per-axis deviation <= `sigma_accel_max`.
3. No button edge or stick movement in the window (cross-check with the Input Engine, optional signal `userActive`; a still hand holding the controller is allowed, only abrupt activity is excluded).

### 8.3 Online bias update

While stationary and calibrated mode is `Auto`:

```
b_g <- b_g + gamma * (mean(w_meas) - b_g)      with gamma in (0,1], small
```

Rules: the update is rate limited; reject an update whose jump |mean - b_g| exceeds a bound (pending PoC) to avoid learning a slow rotation as bias (SL-MO-009 info). Bias is **not** updated while any motion is detected. Learned bias is persisted at session end into MotionCalibration (source = SwitchLink-auto) only if it differs significantly from the stored value; the user can reset to factory/zero at any time.

### 8.4 Temperature compensation

If temperature is available (MOT-E08 hypothesis), a linear bias-vs-temperature coefficient can be learned from the online history. **Not part of 1.0 unless PoC-MO-01 shows significant temperature drift and temperature present on the BLE layout**; otherwise the online estimator absorbs the slow drift.

### 8.5 Inside the fusion

Independently of this engine-level estimator, the Mahony integral term (§11.2) adapts residual bias while the orientation is observable from gravity. The two mechanisms are complementary: the stationarity estimator reacts quickly at rest; the filter integral term acts during gentle motion.

---

## 9. Noise Filtering

| Stage | Filter | Applied to | Default |
|---|---|---|---|
| F1 | Outlier/saturation rejection: samples at full scale are flagged; if a sample deviates from the previous by more than a physical bound, it is rejected and the previous is held for one step | accel, gyro | On (bounds pending PoC) |
| F2 | Accelerometer low-pass for **fusion input** only: first-order IIR in dt form: `y += (1 - exp(-dt/tau_a)) * (x - y)` | accel to fusion | tau_a pending PoC; a larger tau reduces linear-acceleration disturbance but lags tilt |
| F3 | Gyro noise gate (rest deadband): if gyro magnitude is below `w_gate` (pending PoC) output is scaled toward zero smoothly (soft knee) | gyro to aiming output | Off for orientation, on for aiming output |
| F4 | Output smoothing for aiming (EMA, as INP-001 §10.2) | aiming output | Off |

The gyro stream used for fusion is **not** low-passed beyond the sensor's internal filtering (added latency would reduce attitude accuracy); noise is handled statistically by the filter gains.

Design rule: filters are expressed in terms of dt, never in sample counts, since the rate is unknown.

---

## 10. Orientation Estimation

### 10.1 Representation

Unit quaternion `q` (B to W), scalar first. Normalization after every step; NaN/Inf triggers estimator reset (SL-MO-008).

### 10.2 Observability

| Quantity | Observable from 6-DoF IMU? | Mechanism |
|---|---|---|
| Pitch, roll | Yes, bounded error | Gravity direction from the accelerometer when linear acceleration is small |
| Yaw (heading) | **No** (relative only, unbounded drift) | Integration of the gyro only; requires magnetometer or other reference for absolute |
| Gyro bias | Partly (via gravity error for pitch/roll components; yaw component unobservable) | Integral term / stationary updates |

### 10.3 Gravity gating

The accelerometer correction is applied only when `| |a_c| - 1 g | <= eps_g` (design parameter pending PoC-MO-01). Otherwise the correction gain is reduced to zero (strict) or scaled smoothly (soft); during gated periods the orientation relies on gyro integration. This is standard practice for handling linear acceleration.

### 10.4 Yaw and recentring

Yaw is **relative to the heading at the last recentre** (initial orientation, or user action "Recentre"). The engine offers:

- `recenterYaw()`: sets the current yaw to zero (pre-multiplies a yaw offset quaternion; no change in pitch/roll).
- Optional automatic yaw stabilization at rest: when stationary (§8.2) and the user enabled it, yaw is frozen (gyro Z contribution forced to zero) to avoid creeping while the controller sits still. Default on in profiles with motion aiming enabled.

### 10.5 Initialization

At first valid sample with gravity valid: initialize pitch/roll from the accelerometer (quaternion that rotates measured gravity to +Z), yaw = 0. If the controller is moving at start, initialization waits for a gravity-valid sample up to a timeout (then SL-MO-012).

---

## 11. Sensor Fusion

### 11.1 Candidates and evaluation

| Criterion (weight) | Complementary (Euler / simple) | Madgwick (gradient descent) | Mahony (PI complementary on SO(3)) | EKF / MEKF |
|---|---|---|---|---|
| Representation robustness (high) | Gimbal singularity if Euler | Quaternion, robust | Quaternion, robust | Quaternion, robust |
| Gyro bias handling (high) | None or ad hoc | Not in the basic form (an extension exists) | Built in via integral gain | Built in as a state |
| Tuning parameters (medium) | 1 | 1 (beta) | 2 (Kp, Ki) | Many (process and measurement covariances) |
| Dependence on unknown noise statistics (high; noise NOT FOUND) | Low | Low | Low | **High** (needs Q, R tuned from sensor noise that is unknown) |
| Compute cost (medium) | Very low | Low | Very low | Moderate to high |
| Testability with synthetic data (high) | Easy | Easy | Easy | Harder (consistency tests, covariance checks) |
| Handling of linear acceleration (medium) | Gating | Gating or adaptive beta | Gating (this spec) | Statistical (better when well tuned) |
| Implementation risk (medium) | Low | Low; check licensing of reference code, implement from the published paper | Low; implement from the published paper | Medium to high |
| 6-DoF only (no magnetometer) support | Yes | Yes (IMU variant) | Yes | Yes |

### 11.2 Decision DEC-MO-01 (Provisional)

**Default estimator: Mahony-style nonlinear complementary filter** on unit quaternions with a proportional gain Kp, an integral gain Ki (bias adaptation), accelerometer gravity gating (§10.3), and gain scheduling (high Kp during the first seconds after start for fast convergence, then lower).

Justification: (a) built-in bias estimation, (b) only two parameters with intuitive meanings (time constant of tilt convergence and bias adaptation speed), (c) no dependence on unknown noise covariances, (d) trivial compute cost, (e) testable with synthetic trajectories.

**Alternative kept behind the same abstraction**: Madgwick filter for A/B comparison during PoC-MO-01 offline replay (same recorded data, compare tilt error after known motions, yaw drift after a static hour).

**Rejected for 1.0**: plain Euler complementary filter (gimbal lock; no bias term), EKF/MEKF (needs sensor noise models that are NOT FOUND and tuning effort; reconsider post-1.0 when PoC-MO-01 provides noise statistics).

Status remains **Provisional** until PoC-MO-01 shows acceptable error on real data (acceptance thresholds in §20 are structural, numeric ones come from PoC).

### 11.3 Algorithm (Mahony form, per sample with step dt)

Inputs: calibrated gyro `w` (rad/s, body), calibrated accel `a` (g, body), current `q`, integral term `e_int`, parameters Kp, Ki.

```
1. if |a| invalid or gated:  skip steps 2-3 (error e = 0), keep e_int unchanged
2. a_n  = a / |a|                                (measured up direction, body frame)
   v    = estimated up direction in body frame from q = R(q)^T * (0, 0, 1)
   e    = a_n x v                                (cross product: rotation error axis, body frame)
3. e_int <- e_int + Ki * e * dt                  (clamped to +/- e_int_max to prevent windup)
4. w'   = w + Kp * e + e_int                     (corrected angular rate)
5. q    <- q + 0.5 * q (x) (0, w') * dt          (quaternion kinematics; (x) is quaternion product)
6. q    <- q / |q|
7. yaw hold at rest (optional): if stationary and yawHold enabled, remove the world-Z component of w'
```

All operations in single precision are adequate for these magnitudes; the integration order is first-order (acceptable given the sample rate expectations; the PoC may justify second-order). Kp, Ki, e_int_max, eps_g are configuration parameters pending PoC-MO-01.

### 11.4 Behavior at start and during gating

- First seconds: higher Kp to converge to the gravity direction.
- During gating: Kp scaled to zero; orientation follows the gyro only.
- Long gating periods (vigorous motion) accumulate error; on return to calm, convergence is exponential with time constant approx 1 / Kp (to be verified).

### 11.5 Madgwick alternative

Gradient-descent step on the gravity objective function with gain beta, quaternion derivative from gyro minus beta times normalized gradient. Bias is absent; it relies on the engine-level bias estimator (§8). Included for PoC-MO-01 comparison only.

### 11.6 Quaternion-input mode

If PoC-MO-01 reveals that the BLE report only exposes a device-estimated quaternion (SDL-style, MOT-E04), the engine runs in `DeviceOrientation` mode: the quaternion is validated (unit norm within tolerance), gyro is derived from consecutive quaternions (`w ~ 2 * log(q_k^-1 * q_(k+1)) / dt`), and a gravity cross-check (compare device orientation up vector to the accelerometer) provides a quality flag; the Mahony filter is bypassed. This mode is a contingency (OI-MO-02).

---

## 12. Processed Outputs

### 12.1 Output data model (ProcessedMotion)

| Field | Type | Frame | Unit |
|---|---|---|---|
| angularVelocity | vector3 | B | rad/s (and dps convenience) |
| acceleration | vector3 | B | g, calibrated, gravity included |
| linearAcceleration | vector3 | B | g, gravity removed (using orientation) |
| gravity | vector3 | B | unit vector |
| orientation | quaternion | B to W | unit |
| euler | 3 angles | derived, display only | rad |
| timestamp | monotonic time | | s |
| quality | flags | | `timebase` (Device/Host), `gravityValid`, `saturated`, `calibration` (Factory, SwitchLink, None), `axisMappingConfirmed`, `yawRelative` (always true in 1.0) |

### 12.2 Sensitivity and aiming output (FR-MO-008)

Sensitivity is applied only to **derived control outputs**, never to physical data.

| Output | Formula | Parameters |
|---|---|---|
| Aim rate (2D) | `dx = s_x * g(w_yaw) ; dy = s_y * g(w_pitch)` per unit time, with `g(w) = sign(w) * max(0, |w| - w_dead)` and optional power curve | s_x, s_y (multipliers), w_dead (rad/s), curve exponent p |
| Space | `Local` (gyro axes in body frame) or `PlayerSpace` (yaw measured about world-up gravity axis: `w_yaw = w . gravity`), better for ergonomics | Select per profile |
| Axis inversion | Per axis boolean | |
| Tilt (steering) output | roll or pitch angle normalized by +/- range, optional deadzone | Range in degrees |

Concrete defaults are in the Motion Gaming profile (DATA-001 §9); they are design values, Provisional.

### 12.3 Delivery

| Stream | Content | Policy |
|---|---|---|
| Latest value | ProcessedMotion | Conflated (UI at up to 60 FPS, NFR-003) |
| Full-rate stream | ProcessedMotion per input sample | Bounded; for diagnostics, recorder and export channel (§15) |
| Raw debug stream | RawMotionSample | Only while Motion Lab raw view or recording is active |

---

## 13. Enabling and Disabling Sensors (FR-MO-010)

| Setting | Effect |
|---|---|
| `motionEnabled` (profile) | When false: the engine requests the Protocol layer to clear the IMU feature bit (PRO-001, command 0x0C subcommand 05/03) so the BLE report carries no motion block (observed length 0, MOT-E02), which reduces radio payload and CPU. |
| `accelerometerEnabled`, `gyroscopeEnabled` | Individual sensors cannot be disabled on the wire in the documented feature mask (a single IMU bit). Disabling a sensor is implemented in software: the stream is discarded and fusion falls back (gyro disabled: tilt only from the accelerometer, no yaw; accelerometer disabled: gyro-only integration with drift). |
| Auto-disable | The engine stops (and disables the feature) when no consumer is subscribed and the Motion Lab is closed and the profile has no motion function mapped. |

State machine:

```mermaid
stateDiagram-v2
    [*] --> Disabled
    Disabled --> Enabling: consumer or profile requires motion
    Enabling --> Acquiring: IMU feature acknowledged and first block received
    Enabling --> Failed: no acknowledge (SL-MO-010)
    Acquiring --> Running: timebase and gravity valid
    Running --> Calibrating: user starts calibration
    Calibrating --> Running: saved or cancelled
    Running --> Suspended: sleep, link loss, protocol recovery
    Suspended --> Acquiring: link restored
    Running --> Disabling: no consumer or user disables
    Disabling --> Disabled
    Failed --> Disabled
```

Re-enabling after reconnect or wake is mandatory: the feature mask is a device state that resets with the link (assumption pending PoC-BT-01; the engine re-sends enable on every session start regardless).

---

## 14. Internal API

Authoritative interface definitions live in [API-001](../05-Application/API-001-Internal-Interfaces.md); this section defines the semantic contract.

| Operation | Purpose | Notes |
|---|---|---|
| start(configuration) | Begin acquisition for the active device session | Idempotent |
| stop() | End acquisition; flush; persist learned bias | |
| setEnabled(flags) | Enable/disable motion, accelerometer, gyroscope | §13 |
| updateConfiguration(MotionConfiguration) | Atomic snapshot swap at next sample (same rule as INP-001 §17.3) | Validation SL-MO-011 |
| calibrateAtRest(duration) | Run §7.2 | Returns result or error |
| resetCalibration(scope) | Factory / SwitchLink / zero | |
| recenterYaw() | §10.4 | |
| latestMotion | Latest-value read | Consumers: UI, profiles |
| motionStream(options) | Full-rate async stream of ProcessedMotion | Bounded; drop-oldest on overflow |
| rawStream() | Debug raw stream | |
| status | State machine state, timebase, quality flags | |

MotionConfiguration (persisted values are described in DATA-001 §4.5 MotionCalibration and the profile motion section §8): scale source and factors, axis mapping R_SB, hold orientation, filter taus, fusion gains, gating tolerance, sensitivity/aim settings, auto-bias on/off, yaw hold on/off.

Concurrency: the engine is an isolated actor (ADR-004); the fusion step is synchronous within the actor; consumers read snapshots asynchronously. UI never calls the sensor path directly.

---

## 15. Integration with External Applications: Viability

SwitchLink's primary external interface is the virtual gamepad ([HID-001](HID-001-Virtual-Controller-Architecture.md)). Whether motion can reach other applications is **not established** and is an explicit open decision (OD-MO-01).

| Path | Description | Evidence | Viability |
|---|---|---|---|
| P1: GameController framework motion (GCMotion) via the virtual device | Apps using GCController would read motion | An Apple engineer states the OS game controller support has checks that ignore virtual HID devices (apple-apis-notes §1, FORUM thread 812774) | **Not viable** (C4 inference, test in PoC-VH-02) |
| P2: HID descriptor with extra axes carrying gyro/accel values | Expose rates as generic axes of the virtual gamepad | CoreHID accepts an arbitrary descriptor (Apple docs); whether consumer apps (SDL, emulators) interpret them as motion is unknown | **Possible but app-dependent**; uses descriptor space and could confuse apps that expect a normal gamepad; decision rests with HID-001 |
| P3: HID Sensor usage collection in the descriptor | Standard sensor usage page | Not investigated; no evidence consumer game apps use it | Unknown, low priority |
| P4: Local motion server (loopback UDP) using a community protocol for emulators | Gyro served to emulators separately from the gamepad | Not in the research notes; the existence of such a protocol and which emulators consume it is general ecosystem knowledge that is **unverified here** (C4). Local-only fits privacy (NFR-009) but needs network entitlements if the app is sandboxed (SEC-001) | **Candidate**, post-1.0 unless SRS-001 raises it |
| P5: Spoofing the controller's USB VID/PID to trigger consumer drivers | Third-party driver expects a USB protocol (SDL's Switch 2 driver is USB only per notes) | | **Rejected**: would not work with the BLE-derived virtual device and misrepresents identity |

Recommendation (Provisional): for 1.0, the engine provides motion to **SwitchLink's own UI and profile functions** (Motion Lab, motion-to-stick or motion-to-mouse mappings if included in the Motion Gaming profile) and keeps P2/P4 as post-PoC options. If P2 or P4 is adopted, record it as a new ADR (numbering by the ADR-001 owner) and update HID-001 or API-001 accordingly. AC-06 (motion processing) is satisfied by processing and display, not by third-party consumption; third-party consumption must not be claimed as met.

Motion-to-stick synthesis (feeding processed motion into the Input Engine as virtual stick values, e.g. gyro aiming on the right stick) is a profile feature under Motion Gaming: `MotionToStick` with a mixing rule (additive, clamped) is delivered to INP-001 as a synthetic input before the output stage; parameters are in DATA-001 §9. Status Provisional.

---

## 16. Limits, Drift and Accuracy

### 16.1 Error sources

| Source | Effect | Mitigation |
|---|---|---|
| Gyro bias | Linear angle drift rate equal to residual bias (all axes) | §8, Mahony integral |
| Gyro scale error | Proportional angle error | Optional calibration (future) |
| No magnetometer | Unbounded yaw drift | Recentre, yaw hold at rest (§10.4); magnetometer deferred |
| Linear acceleration | Tilt error during motion | Gravity gating |
| Timestamp unit/jitter | Integration scale error | §5.3 probing, host fallback |
| Saturation (+/- 2000 dps, +/- 8 g, C3) | Lost rotation, integration error | Flag and skip correction (§16.3) |
| Quantization (16-bit counts) | Small, below other errors | Not mitigated |
| BLE loss/bursts | Missed samples, dt jumps | dt sanity, SL-MO-009 |

### 16.2 Quantitative limits

Numerical accuracy figures (bias stability, noise density, expected yaw drift per minute, tilt accuracy) **cannot be stated**: pending PoC-MO-01 (MOT-E16). The PoC must produce: noise standard deviation at rest for each axis; bias drift over 60 minutes; yaw drift with and without the online estimator; tilt error against a reference (flat table, protractor jig); latency from physical motion to processed output.

### 16.3 Saturation handling

A sample with any axis at the representable extreme is flagged `saturated`. For gyro saturation the integration still uses the clipped value but the accelerometer correction is suspended until N consecutive non-saturated samples (pending PoC); for accelerometer saturation the correction is skipped.

### 16.4 Long-running stability (NFR-008)

The estimator uses fixed memory; quaternion renormalization each step; bias updates are bounded; periodic re-probe of the timebase. Eight-hour soak test TC-ST-01 (TST-001) includes motion enabled with synthetic and real streams.

---

## 17. Performance, Concurrency and Lifecycle

| Aspect | Requirement |
|---|---|
| Per-sample cost | A few dozen floating point operations; target allocation-free steady state (NFR-007) |
| Latency | The engine's share of NFR-004 (P95 < 10 ms internal, target) is proposed as <= 5 percent; verified by PERF-001 |
| Back-pressure | Latest-value consumers never block; full-rate stream bounded (drop-oldest) |
| Sleep/wake | On sleep or link loss: Suspended; filter state kept for short outages (< 1 s, pending) otherwise reset and re-initialize (§10.5); recalibration state preserved |
| Configuration | Immutable snapshot swap at sample boundary |
| Persistence | Learned bias persisted at session end (DATA-001) |

---

## 18. Error Handling

Authoritative catalogue: [API-001](../05-Application/API-001-Internal-Interfaces.md) §Error Model. Proposed allocation:

| Code | Meaning | Severity | Behavior |
|---|---|---|---|
| SL-MO-001 | Motion block length not in the expected set | Warning | Drop block, count; after threshold disable motion and notify |
| SL-MO-002 | Motion packing not supported (decoder missing; BLE format NOT FOUND) | Error | Motion unavailable; UI explains it |
| SL-MO-003 | Device timestamp unreliable; switched to host clock | Info | Degrade, flag quality |
| SL-MO-004 | Factory motion calibration unreadable or unit-mismatched | Info | Start from zero bias |
| SL-MO-005 | Calibration result implausible (magnitude far from 1 g, mixed handedness) | Warning | Not saved |
| SL-MO-006 | Stationarity not achieved during calibration | Warning | Ask user to retry |
| SL-MO-007 | Sensor saturation | Info | Flag, skip correction |
| SL-MO-008 | Estimator divergence (NaN, norm failure) | Error | Reset estimator, re-initialize |
| SL-MO-009 | Timing anomaly (dt <= 0 or too large) or bias update rejected | Info | Skip step |
| SL-MO-010 | IMU enable not acknowledged | Error | Retry once, then disable motion |
| SL-MO-011 | Invalid configuration | Error (config) | Reject, keep previous |
| SL-MO-012 | Gravity not valid at initialization (timeout) | Warning | Start with identity tilt, flagged |

Diagnostic info: timebase mode, calibration source, filter gains in effect, counters of dropped samples. Raw sensor traces are logged only when the user starts a recording (privacy).

---

## 19. Test Cases

Primary rule: FR-MO-nnn to TC-MO-nnn; suffix letters for extra cases. TST-001 owns the catalogue; levels UT/PT/HT/IT/ST are attributes.

| ID | Requirement | Level | Description | Pass criterion |
|---|---|---|---|---|
| TC-MO-001 | FR-MO-001 | UT | Decode synthetic accelerometer counts to g with scale k_a (incl. +/-full-scale and zero). | Exact conversion; sign preserved |
| TC-MO-001a | FR-MO-001 | HT | Six static orientations on hardware (needs PoC-MO-01 decoder). | Each axis shows about +/-1 g; magnitude within PoC-defined tolerance |
| TC-MO-002 | FR-MO-002 | UT | Gyro counts to rad/s with k_g incl. full scale. | Exact conversion |
| TC-MO-002a | FR-MO-002 | HT | Known rotation (turntable or hand rotation by 90 degrees) integrates to expected angle after calibration. | Within PoC-defined tolerance |
| TC-MO-003 | FR-MO-003 | UT | Calibration application formulas (§7.3) with synthetic bias, scale, mapping matrices. | Output equals analytic result |
| TC-MO-003a | FR-MO-003 | UT | R_SB determinant check and axis identification procedure with synthetic data. | Mixed handedness rejected (SL-MO-005) |
| TC-MO-003b | FR-MO-003 | UT | Factory bias loader with float32 inputs (including NaN, Inf). | Invalid values rejected (SL-MO-004) |
| TC-MO-004 | FR-MO-004 | UT | Stationarity detector against synthetic still, slow-rotation and noisy streams. | Stationary only for the still stream |
| TC-MO-004a | FR-MO-004 | UT | Online bias update converges to injected bias; rejects jumps; never updates during motion. | Error below tolerance; jump rejected |
| TC-MO-005 | FR-MO-005 | UT | Filter responses (dt based) at different sample rates. | Same time-domain response regardless of rate |
| TC-MO-005a | FR-MO-005 | UT | Spike and saturation handling. | Flags raised, no divergence |
| TC-MO-006 | FR-MO-006 | UT | Orientation from synthetic static tilts (accelerometer only init). | Pitch/roll within tolerance |
| TC-MO-006a | FR-MO-006 | UT | Quaternion invariants: unit norm after 10^6 steps; Euler conversion round trip away from singularities. | Norm error below tolerance |
| TC-MO-007 | FR-MO-007 | UT | Fusion on synthetic trajectories (known rotation + noise + bias + linear acceleration). | Tilt error bounded; bias estimated; gating works (thresholds from DEC-MO-01 evaluation) |
| TC-MO-007a | FR-MO-007 | UT | Mahony vs Madgwick on the same traces. | Report comparison metrics (informational) |
| TC-MO-007b | FR-MO-007 | HT | Recorded real trace replay (PoC-MO-01). | Metrics within PoC-defined bounds |
| TC-MO-008 | FR-MO-008 | UT | Aim output sensitivity, dead rotation, inversion, space (local vs player). | Per formulas §12.2 |
| TC-MO-009 | FR-MO-009 | IT | Processed motion reaches Motion Lab and API consumers with quality flags. | All fields present, units correct |
| TC-MO-010 | FR-MO-010 | IT | Enable/disable transitions (state machine), enable on reconnect. | Transitions per §13; IMU bit sent per PRO-001 |
| TC-MO-010a | FR-MO-010 | HT | Disable motion on hardware. | Motion block length 0 observed; CPU lower |
| TC-MO-011 | Timebase | UT | Timebase probe state machine with synthetic clocks (correct unit, wrong unit, jitter, wrap). | Selection per §5.3 |
| TC-ST-01 (motion part) | NFR-008 | ST | Eight-hour motion stream. | No memory growth, no divergence |

---

## 20. Acceptance Criteria (subsystem level)

| ID | Criterion | Related AC |
|---|---|---|
| ACC-MO-01 | PoC-MO-01 documents the BLE motion packing, scales, axis mapping and timestamp unit, and this document is updated from "pending" to evidence (class C1). Until then AC-06 is not satisfiable. | AC-06 |
| ACC-MO-02 | Motion Lab shows calibrated accelerometer and gyro values and orientation with quality flags; at rest the gravity magnitude is within PoC-defined tolerance of 1 g. | AC-06 |
| ACC-MO-03 | At-rest calibration reduces gyro rest output to within PoC-defined bound. | AC-06 |
| ACC-MO-04 | Orientation pitch and roll follow physical tilt; yaw documented as relative and drifting; recentre works. | AC-06 |
| ACC-MO-05 | Motion can be disabled and re-enabled, including after reconnect and wake. | AC-13, AC-14 |
| ACC-MO-06 | Third-party motion consumption is documented as viable or non-viable (OD-MO-01) and never claimed without test. | AC-06 |

---

## 21. Open Items

| ID | Item | Resolution |
|---|---|---|
| OI-MO-01 | Validate k_a, k_g, sample width and layout for the BLE 0x09 motion block | PoC-MO-01 |
| OI-MO-02 | Direct accel/gyro vs device quaternion payload | PoC-MO-01 |
| OI-MO-03 | Axis mapping and handedness (R_SB) | PoC-MO-01 axis identification |
| OI-MO-04 | IMU rate, samples per report, timestamp unit | PoC-MO-01 |
| OI-MO-05 | Noise statistics and all numeric thresholds in §8, §9, §10, §11 | PoC-MO-01 |
| OI-MO-06 | Units/validity of factory biases; user motion calibration format | PoC-MO-01 |
| OI-MO-07 | Magnetometer availability on Pro | PoC-MO-01 (feature bit 7 test) |
| OD-MO-01 | External motion export channel (§15) | PoC-VH-01/02, then ADR if adopted |

---

## Sources

| # | Source | Used for |
|---|---|---|
| S1 | Research notes `research/nintendo-protocol-notes.md` section 6.2, 7, 11 | MOT-E01..E17 |
| S2 | https://github.com/ndeadly/switch2_controller_research (hid_reports.md, memory_layout.md, commands.md; commit a3306b47...). No license file: cited, not copied | Motion layout in report 0x05, scales, temperature, magnetometer, user calibration area |
| S3 | https://github.com/libsdl-org/SDL/blob/main/src/joystick/hidapi/SDL_hidapi_switch2.c (zlib) | Accel scale, gyro coefficient, packed quaternion (USB), timestamp probe, factory bias offsets |
| S4 | https://github.com/seitanmen/Joycon2forMac (MIT) | Minimal IMU enable sequence (JoyCon 2) |
| S5 | `research/apple-apis-notes.md` sections 1, 5 (CoreHID, GameController behaviors, FORUM 812774) | Integration viability |
| S6 | R. Mahony, T. Hamel, J.-M. Pflimlin, "Nonlinear Complementary Filters on the Special Orthogonal Group", IEEE Transactions on Automatic Control, 53(5), 2008 | Fusion algorithm (literature; not in research notes; implement independently from the paper) |
| S7 | S. O. H. Madgwick, "An efficient orientation filter for inertial and inertial/magnetic sensor arrays", University of Bristol technical report, 2010 | Fusion alternative (literature; check reference-code licensing, implement independently) |
| S8 | Standard gravity 9.80665 m/s^2 (CGPM definition) | Unit conversion |

The characterization of fusion alternatives in §11 is an engineering assessment, not a measurement on this hardware.

## Revision History

| Version | Date | Author role | Change |
|---|---|---|---|
| 1.0-draft | 2026-12-19 | Sensor Systems Engineer | Initial draft |
