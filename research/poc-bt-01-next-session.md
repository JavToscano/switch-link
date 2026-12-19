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
