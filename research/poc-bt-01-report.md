# PoC-BT-01 report (in progress)

Harness: `switchlink-poc` (Sources/switchlink-poc). Host: macOS on Apple Silicon, one Switch 2 Pro Controller, firmware version unknown (not read yet). Evidence class on hardware = C1, valid for this single unit only.

## Run 1 — scan (SYNC mode) and connect with `--init none`

| Question (BLE-001 §15) | Result | Evidence |
|---|---|---|
| Step 2: manufacturer data | 26 bytes, constant over ~300 reports: `53 05 01 00 03 7e 05 69 20 00 01 00 00 00 00 00 00 00 0f 00 00 00 00 00 00 00` | scan output |
| Company ID (PRO-001 contradiction C1) | CoreBluetooth presents wire bytes `53 05` = 0x0553; VID 0x057E at bytes 5-6, PID 0x2069 at bytes 7-8 (matches ndeadly offsets) | scan output |
| Advertised local name | absent in the advertisement (`name=-`); to read from GAP after connect (not done) | scan output |
| RSSI at close range | -40 to -49 | scan output |
| Duplicate reports with `allowDuplicates=false` | macOS still delivered ~10 reports/s of the same advertisement | scan output |
| Step 4: connect + discovery | OK; no pairing prompt observed; no disconnect | connect run |
| GATT table | 14 characteristics in service `AB7DE9BE-...FD0` and 3 in `00C5AF5D-...280`; the UUID set and properties match BLE-001 §3.2 | `gatt` records |
| Both `...f8` and `...f9` present | yes; `f9` selected by the rule in BLE-001 §6.4 | `selected` |
| Step 7: input without any init command | `f9` notifies from the first second with `--init none` (no writes sent) | `input` records |
| Report length on `f9` | 112 bytes, constant over 2059 reports (BLE-001/PRO-001 assumed 63 for the `f8` layout) | cadence `lengths` |
| Byte 0 of the report | increments by 1 per report (counter) | first 20 reports |
| Step 8: cadence over 60 s | 2059 reports; inter-arrival median 30.0 ms, P95 30.4 ms, min 2.1 ms, max 60.0 ms (about 33 reports/s) | `cadence` |
| Step 6: write capacity | 20 bytes read at connect time; likely read before the MTU exchange (a 112-byte notification was received), so re-read added to the harness | `selected` |

Note on run 1: two harness processes (one started by the user, one by the agent in a separate terminal tab) ran at the same time against the same controller. Both connected, subscribed to `f9` and got 2059 reports each with the same 30 ms cadence, so this is one shared link, not two independent reproductions. It also shows that macOS lets two processes subscribe to the same peripheral at once (assumption to confirm in BLE-001 §14).

## Not yet answered
- Which bits are buttons and which bytes are sticks/IMU/battery in the 112-byte `f9` report (needs a capture with button presses: `--log-all`).
- `f8` behaviour when subscribed instead of `f9` (step 7 comparison).
- Pairing behaviour with a console-paired controller, reconnect after power cycle, sleep/wake, 1-hour soak (steps 3, 10, 12).
- Firmware version, GAP device name (step 11), init variants `joycon2` and `pro` (step 9; not needed for input on this unit).
- RISK-003 (CoreBluetooth cannot reach the controller) is not materialized for this unit.

## Run 2 and 3 — full capture with `--log-all` (init none)
Two independent captures (1590 reports in 47.9 s and 2592 reports in 77.9 s). Details were folded into PRO-001 §18 (HW-04..HW-10): 112-byte reports at about 33 Hz, no counter gaps, all 18 button masks matching PRO-001 §9.2, stick packing confirmed, no IMU data without feature enable.

Still open: GL/GR/C identification, discharge/charge battery capture, `--init pro` for IMU and responses (PoC-MO-01), `f8` vs `f9` comparison, reconnect/sleep behaviour, firmware version and GAP name, 1-hour soak.

## Run 4 — `--init pro` (feature select 0x0C, mask 0x2F), 63.6 s, controller moved in the air
- Both commands answered on response channel 1 with ACK 0x78; offset 0xB changed 0x30 -> 0x38 (IR-06 confirmed).
- No motion data on `f9` (offsets 0xC..0x6F constant, length bytes 0). Hypothesis: IMU is on `fd2` (report 0x05) or needs another command. Next capture: `--init pro --extra fd2,f8 --log-all` (the harness now subscribes to extra input characteristics; unit tests: 45 pass).
- A first `--init pro` attempt failed with SL-BT-004 (connect timeout) because the controller was not advertising; this validated the timeout path on hardware.

## Run 5 — `--init pro --extra fd2,f8` (about 63 s, 2108 reports)
`fd2` and `f8` subscribed successfully and stayed silent; only the two command responses (response channel 1) arrived besides `f9`. Still no IMU data anywhere. Remaining hypotheses for PoC-MO-01: (1) the full console order (PRO-001 §8.1) must run first (flash calibration reads, unknown commands 0x07/0x11/0x16, sample vibration, the `85 00` descriptor write at step 22), (2) IMU data lives on `...fde` / `...d3bd...` (unknown inputs), (3) another mask (SDL uses 0x23/0x27) or sub-command is needed. None of these writes beyond the permitted set has been tried yet.

## PoC-BT-01 question checklist (state after run 5)
| Question | Answer |
|---|---|
| Connect via CoreBluetooth without SMP pairing? | Yes, no prompt (one unit) |
| Discover GATT table? | Yes, 14 + 3 characteristics |
| Subscribe and receive input without init? | Yes, on `f9` |
| Report rate | About 33 Hz, median 30.0 ms, P95 about 31 ms |
| f8 or f9? | `f9` carries data; `f8` and `fd2` are silent. A forced comparison on a unit that streams `f8` is not possible here |
| Company ID 0x0553 vs 0x057E | 0x0553 (advertisement `53 05`) |
| Run init and observe | Feature select accepted, ACK 0x78, byte 0xB 0x30 -> 0x38 |
| Minimal vs full init | Minimal (none) is enough for buttons and sticks; full console sequence not tried |
| Pairing behaviour / system prompts | None observed; bonding persistence not tested |
| Firmware version | Not read |
| Soak, sleep/wake, reconnect | Not tested |
