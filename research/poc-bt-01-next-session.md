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

## UI check
`swift run SwitchLinkApp`, then Scan for Controllers (Cmd+R), SYNC on the controller, Connect. Check: Input Tester shows every button you press (and the event list), sticks move, input rate near 33 Hz, Diagnostics shows lost reports near 0. Note anything that looks wrong, including which way the sticks move (axis direction is unverified).
