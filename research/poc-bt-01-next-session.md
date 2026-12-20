# PoC-BT-01 / PoC-MO-01 — next hardware session (script)

Controller in SYNC (hold the SYNC button until the LEDs blink) immediately before each command; run one at a time. Peripheral UUID: 9E347BEF-3048-3E7A-4125-E50EFA5FA5D8. Only feature-select (0x0C) writes and notification subscriptions are used; no flash, pairing or unknown commands.

| # | Goal | Command | What to do with the controller |
|---|---|---|---|
| 1 | Is the IMU on the unknown input characteristics (`fde`, `d3bd`)? | `swift run switchlink-poc connect <uuid> --init pro --extra fde,d3bd --seconds 45 --log-all` | Still 5 s, then rotate and shake in the air for 35 s, still 5 s |
| 2 | Does SDL's IMU mask 0x23 enable motion on `f9`? | `swift run switchlink-poc connect <uuid> --init mask --mask 23 --seconds 45 --log-all` | Same movement |
| 3 | Same with mask 0x27 (SDL USB init) | `... --init mask --mask 27 ...` | Same movement |
| 4 | Joy-Con 2 community init (mask 0xFF) | `... --init joycon2 --seconds 45 --log-all` | Same movement |
| 5 | Battery: is byte 1 the charge state? | `... --init none --seconds 30` once with the USB cable connected, once without | Do not touch the buttons |

Replace `<uuid>` with the literal UUID above (not the placeholder). Tell Claude "analiza" after each run, or after all.

## P3 check (Protocol Engine on the real controller)
| # | Goal | Command |
|---|---|---|
| 6 | Engine in input-only mode, firmware probe on (first hardware test of command 0x10 sub 0x01, read only) | `swift run switchlink-poc engine 9E347BEF-3048-3E7A-4125-E50EFA5FA5D8 --seconds 20` (press some buttons and move the sticks) |
| 7 | Engine with feature select 0x2F | `swift run switchlink-poc engine 9E347BEF-3048-3E7A-4125-E50EFA5FA5D8 --mask 2f --seconds 20` |
| 8 | Without the firmware probe, if run 6 reports an init failure | `... engine ... --no-probe` |

Expected: `[init] state=ready` (or `degraded` if the firmware probe is silent), one `[snapshot]` line per second, `[stats]` at the end with `lostReports` near 0.

## UI check (P4 and the app screens)
`swift run SwitchLinkApp` from your own terminal (Bluetooth permission needs it). Press SYNC, then Device Manager > Scan (Cmd+R) > Connect. Tick each item and report what differs.

| # | Screen | Check | Why it matters |
|---|---|---|---|
| U1 | First run | The setup guide appears; Allow Bluetooth shows the system prompt only when pressed | UI-001 PO-01 |
| U2 | Dashboard | Stepper advances to Ready; battery, signal, session timer update; no "degraded" banner (if there is one, note the SL code) | HW firmware probe is off in the app |
| U3 | Input Tester | Every button lights up and appears in the event list, including Home, Capture, L3/R3, and GL/GR/C if you have them | Confirms the 18 masks and the unconfirmed GL bit |
| U4 | Input Tester, stick Y | Push the left stick **up**: does the dot move up? Same for the right stick. If not, tick "Flip raw Y direction" and tell me | Closes OI-IN-01 |
| U4b | Factory calibration | Right after connecting, the Input Tester status row should say Calibration: factory (not nominal) and the left stick should rest near 0,0 without running the wizard; Diagnostics log shows "using the factory stick calibration". Reset Calibration returns to the factory values | HW-24 |
| U5 | Calibration | Press Calibrate…, keep hands off, then rotate both sticks slowly until both bars fill; Accept. The "Calibration" line should change to SwitchLink and the rest drift (about +0.10 on left Y) should vanish | INP-001 wizard; real range is about 0.84 of nominal |
| U6 | Persistence | Quit and reopen, reconnect: calibration is still applied | Interim UserDefaults storage |
| U7 | Dead zone | Move "Inner dead zone" to 0.3 and watch the "After dead zone" view; small movements should read 0 | FR-IN-005 |
| U8 | Remap | Add Mapping: A acts as B; press A and check that B lights up. Remove it | FR-IN-012 |
| U9 | Profiles | Create a second profile, change a setting, switch back: settings follow the profile | FR-PF |
| U10 | Diagnostics | Logs filter and search work; Start Trace, press a few buttons, Stop, then Export with the trace; open the file and check that no UUID appears | SL-SY-012 redaction |
| U11 | Disconnect | Turn the controller off: the app shows the disconnect, the sticks return to neutral, and reconnect works | Stale input safety |
| U12 | Settings | Appearance switch works; "Show Setup Guide…" reopens the guide | |

After each group, tell Claude "analiza" and paste anything odd (screenshot or the Diagnostics export).

## Order that saves time
1. U1 to U6 (10 minutes, no scripts).
2. Runs 1 to 4 (IMU hunt, about 5 minutes each).
3. Run 5 (battery), then runs 6 to 8.
4. U7 to U12.
