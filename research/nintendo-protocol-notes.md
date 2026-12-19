# Nintendo Switch 2 Pro Controller - Protocol Research Notes

Compiled 2026-12-19 from public sources. No hardware was available: NOTHING here is class 1 (verified on hardware by us).
Primary source is ndeadly/switch2_controller_research (commit a3306b473acff0d6844fb1e288883a3940df0baf, README/md files fetched raw). Cross-checks: SDL main (hidapi switch2 driver, USB only), Switch2Bridge (aureliendesert/switch2bridge-macos, commit 809213eb...), Joycon2forMac (commit 65fd964a...), nohzockt/Switch2-Controllers.

Confidence classes: 1 verified on hardware (by us); 2 documented by reliable source (authors claim hardware capture, or two independent implementations agree); 3 inferred by reverse engineering (single source, observed by sniffing/fuzzing); 4 hypothesis (source itself marks it "?"/unknown).
Convention: "Pro" = Pro Controller 2. UUID and ATT handle are kept distinct. Handles are from a firmware dump of the source author; they are NOT guaranteed stable (see Contradictions C3). Multi-byte values little-endian unless stated.
Source tags: [ND] ndeadly repo (file named), [SDL] libsdl SDL_hidapi_switch2.c, [S2B] Switch2Bridge.py, [JC] Joycon2forMac, [N2] nohzockt.

## 1. Identity

| Fact | Value | Evidence | Src | Class |
|---|---|---|---|---|
| USB VID | 0x057E (bytes 7E 05) | USB device descriptors | [ND] descriptors.md; [SDL] usb_ids.h | 2 |
| USB PID Pro Controller 2 | 0x2069 | descriptor, bcdDevice 0x0400 | [ND] descriptors.md; [SDL] USB_PRODUCT_NINTENDO_SWITCH2_PRO | 2 |
| Other PIDs | JoyCon2 R 0x2066, L 0x2067, Joy-Con pair (SDL only) 0x2068, NSO GameCube 0x2073 | descriptors | [ND],[SDL] | 2 |
| Safe-mode PIDs | JC R 0x2070, JC L 0x2071, Pro 0x2072, GC 0x2074 (button combo ZR+PLUS+SYNC for Pro) | USB enumeration | [ND] safe_mode.md | 3 |
| USB interfaces (Pro) | Interface 0 HID (class 03, EP 0x81 IN/0x01 OUT); Interface 1 vendor (class FF, EP 0x02 OUT/0x82 IN) used for commands | config descriptor (JC R shown fully; Pro in file) | [ND] descriptors.md | 2 |
| Factory flash VID/PID | VID at 0x13012 = 7E 05, PID at 0x13014 = 69 20 | flash dump | [ND] memory_layout.md | 3 |
| BT SIG company ID in adv | 0x0553 (wire bytes 53 05), Nintendo | adv capture | [ND] bluetooth_interface.md | 3 |
| Console-side wire VID in adv payload | 0x057E at mfr-data offset 0x5 (wire 7E 05), PID 0x2069 at offset 0x7 (wire 69 20) | adv capture | [ND] | 3 |
| Transport | Bluetooth LE only (no BR/EDR), proprietary GATT, no HID-over-GATT, no standard SMP | analysis | [ND] bluetooth_interface.md | 2 |
| Connection interval | Console uses 5 ms (below 7.5 ms spec minimum) via vendor HCI command; controller never sends a conn-param update request; default stacks (e.g. Windows 60 ms) cap reports at ~16.66 Hz | author analysis | [ND] | 3 |

## 2. BLE advertisement (controller -> console), AD Flags = 0x06, PDU ADV_IND

Manufacturer data (AD type 0xFF), 26 bytes (hex, [ND] bluetooth_interface.md, class 3):
- Standard: `53 05 01 00 03 7e 05 69 20 00 01 00 00 00 00 00 00 00 0f 00 00 00 00 00 00 00`
- Reconnection: `53 05 01 00 03 7e 05 69 20 00 01 00 5f 11 85 eb f1 48 0f 00 ...00`
- Wake console: `53 05 01 00 03 7e 05 69 20 00 01 81 5f 11 85 eb f1 48 0f 00 ...00`

| Offset | Len | Meaning | Value |
|---|---|---|---|
| 0x0 | 2 | Company ID | 0x0553 |
| 0x2 | 1 | unknown | 0x01 always |
| 0x3 | 1 | unknown | 0x00 always |
| 0x4 | 1 | unknown | 0x03 always |
| 0x5 | 2 | Vendor ID | 0x057E |
| 0x7 | 2 | Product ID | >= 0x2060; Pro = 0x2069 |
| 0x9 | 1 | unknown | 0x00 |
| 0xA | 1 | unknown | 0x01 |
| 0xB | 1 | wake flag | 0x81 wake advert, else 0x00 |
| 0xC | 6 | host BD address (reversed byte order) | zeros in standard advert |
| 0x12 | 1 | unknown | 0x0F |
| 0x13 | 7 | reserved | 0 |

Note: the doc's offset column labels the last two rows 0x12/0x13 although 0xC+6 = 0x12 and 0x12+1 = 0x13: consistent. The example bytes in the table above are 26 bytes; the table sums to 0x1A = 26. OK.
- Console -> controller wake advert (ADV_NONCONN_IND, Flags 0x18): `53 05 03 00 01 00 80 88 16 c2 55 e2 98 01` (class 3). Doc offsets (0x12) for last byte do not match a 14-byte payload: documentation inconsistency, treat the table as unreliable.
- Pairing-mode advertising is triggered by holding SYNC ([S2B] README, class 2 by maintainers claim). Controller name for Pro contains "Pro Controller" ([S2B] fallback matching; NOT verified as exact string: NOT FOUND exact advertised local name).
- Switch2Bridge matches company ID in {0x0553, 0x057E} and PID bytes `69 20` anywhere in payload; says both IDs seen depending on firmware ([S2B] code comment). Class 2/3; see Contradiction C1.

## 3. GATT database (Pro Controller 2). UUID and handle listed separately.

Source: [ND] bluetooth_interface.md (class 3, firmware dump of author's controllers). Properties as documented.

| Handle | Kind | UUID | Props | Role |
|---|---|---|---|---|
| 0x0001-0x0007 | Primary Service | 00c5af5d-1964-4e30-8f51-1956f96bd280 | - | unknown |
| 0x0003 / 0x0005 / 0x0007 | Char | ...bd281 (R) / ...bd282 (W) / ...bd283 (R) | | unknown. Init writes `01 00` to handle 0x0005 (purpose unknown) |
| 0x0008-0x002a (0x0032 on fw>=2.0.0 Pro) | Primary Service | ab7de9be-89fe-49ad-828f-118f09df7fd0 | - | Nintendo HID-like service |
| 0x000A | Char | ab7de9be-89fe-49ad-828f-118f09df7fd2 | R+N | Input report 0x05 (common, 63 bytes, no report ID) |
| 0x000B | CCCD | 0x2902 | | enable notify for 0x000A |
| 0x000C | Desc | 679d5510-5a24-4dee-9557-95df80486ecb | | "Set report rate?" (class 4) |
| 0x000E | Char | 7492866c-ec3e-4619-8258-32755ffcc0f8 | R+N | Input report 0x09 (Pro) |
| 0x000F | CCCD | 0x2902 | | enable notify for 0x000E |
| 0x0010 | Desc | 679d5510-... | | Set report rate? Init writes `85 00` here (meaning NOT FOUND) |
| 0x0012 | Char | cc483f51-9258-427d-a939-630c31f72b05 | WNR | Output report 0x02 (rumble L+R) |
| 0x0014 | Char | 649d4ac9-8eb7-4e6c-af44-1ea54fe5f005 | WNR | Command (8-byte header + data), response on 0x001A |
| 0x0016 | Char | 3dacbc7e-6955-40b5-8eaf-6f9809e8b379 | WNR | Rumble + command combined |
| 0x0018 | Char | 4147423d-fdae-4df7-a4f7-d23e5df59f8d | WNR | Chunked large command (firmware update) |
| 0x001A | Char | c765a961-d9d8-4d36-a20a-5315b111836a | N | Command response #1 |
| 0x001B | CCCD | 0x2902 | | |
| 0x001C | Desc | b746df8c-f358-495b-9cd2-e3bbeda4f979 | | unknown |
| 0x001E | Char | 506d9f7d-4278-4e95-a549-326ba77657e0 | N | Command response #2 (extended, 0xE leading zero bytes) |
| 0x001F | CCCD | 0x2902 | | |
| 0x0022 | Char | d3bd69d2-841c-4241-ab15-f86f406d2a80 | N | unknown input (CCCD 0x0023) |
| 0x0026 | Char | ab7de9be-89fe-49ad-828f-118f09df7fde | R+N | unknown input (CCCD 0x0027) |
| 0x002A | Char | ab7de9be-89fe-49ad-828f-118f09df7fdf | WNR | unknown output |
| 0x002C | Char | cc483f51-9258-427d-a939-630c31f72b06 | WNR | Headset audio output (Pro fw >= 2.0.0) |
| 0x002E | Char | 7492866c-ec3e-4619-8258-32755ffcc0f9 | R+N | Input 0x09 + headset audio (fw >= 2.0.0); 0x34 audio bytes at offset 0xD |
| 0x002F | CCCD | 0x2902 | | |
| 0x0032 | Char | 3dacbc7e-6955-40b5-8eaf-6f9809e8b380 | WNR | unknown output + command |
| 0x002B-0x002F (fw<2.0.0) | Service 0x1800 | Generic Access; 0x2A00 Device Name (0x002D), 0x2A01 Appearance (0x002F) | | handles shift by +8 starting at 0x0033 on updated Pro. Device-name VALUE: NOT FOUND |
| 0x0030 | Service 0x1801 | Generic Attribute, with zero child attributes | | can break stacks |

Hazard: the table in [ND] lists the Generic Access service range as 0x002b-0x002f which overlaps the Nintendo service range 0x0008-0x002a and the 0x002C/0x002E Pro-only characteristics; the doc states +8 handle offset applies for updated Pro firmware. Treat handles as per-firmware; discover by UUID, never hard-code (recommendation, not source fact).
Hazard: macOS CoreBluetooth does not expose ATT handles; only UUIDs are usable. (Platform fact; handles in this doc come only from capture analysis.)
Which input characteristic to subscribe to: [ND] says ...f8 (handle 0x000E) carries report 0x09; ...f9 (0x002E) is the headset variant on fw >= 2.0.0. [S2B] subscribes to ...f9 first, falls back to ...f8 (needed for an AU-market unit without ...f9). Class 2/3. See C2.

## 4. Pairing / security / authentication (class 3, [ND] bluetooth_interface.md + commands.md Cmd 0x15)

- Standard SMP pairing is NOT supported; attempting it makes the controller drop the link. Pairing is a custom pseudo-OOB exchange via command 0x15. Pairing is optional for streaming input from a PC/Mac ([ND]; [S2B] README claims "no pairing required", [JC] never pairs) but required for console reconnect/wake. Link-layer encryption is not enabled by this procedure as documented (whether the LTK is used for LL encryption on reconnect: NOT FOUND/class 4).
- Steps (command header = `15 91 01 <sub> 00 <len> 00 00`):
  1. sub 0x01 exchange addresses. Req data: `00 <count> <count x 6B host BD addr, reversed>`. Example: `00 02 81 eb 3a eb f1 48 80 eb 3a eb f1 48`. Rsp: `01 04 01 <6B controller addr reversed>`.
  2. sub 0x04 exchange keys. Req data: `00 <A1 16B>`. Rsp: `01 <B1 16B>`. B1 observed fixed = `5CF6EE792CDF05E1BA2B6325C41A5F10` (author's controllers).
  3. LTK = A1 XOR B1 (byte-wise).
  4. sub 0x02 confirm. Req: `00 <A2 16B challenge>`; Rsp: `01 <B2 16B>`; B2 = AES-128-ECB-encrypt(key = reverse(LTK), block = reverse(A2)) per the author's Python (output order not stated; whether B2 is reversed on the wire is ambiguous).
  5. sub 0x03 finalise. Req: `00`; Rsp: `01`. Controller stores addresses + LTK at flash 0x1FA000 (item count byte then 0x28-byte items: host addr at +8 within first item, LTK at +0x1A; second entry = first address with last byte decremented; both share the LTK).
- Doc-internal inconsistency: command table says A1/A2/B1 are "reverse byte-order" on the wire, but the Python example and sample bytes (`35 03 e9 29 ...` equals `3503e929...` hex of A1) use the same order for wire and variable. Byte order must be verified on hardware. Also the Pro init trace shows the 0x02 request header as `15 01 01 02 10 78 ...` (appears to be a response frame pasted into the request column; JoyCon trace shows proper `15 91 01 02 00 11 ...`).
- Samples are example data from the author's console, not secrets, but do not reuse A1/A2 values.
- Pairing record format on JoyCon also sent via command 0x03 sub 0x07 ("send pairing info") + 0x09 ("store"): see [ND] commands.md; semantics class 3. Not seen in Pro trace.

## 5. Command channel (class 3, [ND] commands.md; observed by sniffing console + fuzzing)

Frame: 8-byte header + data. Written to ATT handle 0x0014 (UUID ...f005) or after the rumble data on 0x0016 (Pro: 0x21 bytes rumble then command; report ID byte `00` first). Responses notify on 0x001A (UUID ...c765a961...) and/or 0x001E (extended, 0xE zero bytes prefix).

| Byte | Meaning |
|---|---|
| 0 | Command ID |
| 1 | Direction: 0x91 host->device, 0x01 device->host |
| 2 | Transport: 0x00 USB, 0x01 Bluetooth |
| 3 | Subcommand ID |
| 4 | unknown (0x00 in requests; 0x10 or 0x00 in responses) |
| 5 | Request: data length. Response: ACK (observed 0x78 BLE/0xF8 USB-style) |
| 6-7 | reserved 0 |

Quirk: [S2B] and [SDL] send transport byte 0x00 and (S2B) length byte 0x08 fixed for all commands; devices still answered (S2B: "result byte differs 0xF8 or 0x78"). So byte 2 and the length semantic are not strictly enforced (class 2, observed in two projects, but never tested by us).

Command IDs (known): 0x01 NFC; 0x02 flash (sub 1 read 0x40 block, 2 write block, 3 erase sector, 4 read mem <=0x50 USB/0x4F BLE, 5 write mem (only >= 0x1F5000, else status 0x81)); 0x03 init (BT wake/cancel, USB HID enable, pairing info, select input report sub 0x0A, USB init sub 0x0D); 0x06 shutdown/reboot? (class 4); 0x08 charging grip; 0x09 player LEDs; 0x0A vibration; 0x0B battery; 0x0C feature select; 0x0D firmware update (can brick); 0x10 firmware info; 0x15 BT pairing. 0x04,05,07,0E,0F,11-14,16-18 unknown.

Details:
- 0x09 sub 0x07 set LED pattern: data 8 bytes, byte0 bitmask bits0-3 = LED1-4. Pro init: `09 91 01 07 00 08 00 00 01 00 00 00 00 00 00 00` (LED1). Sub 0x08 flash: byte0 bool. Class 3.
- 0x0A sub 0x02 play sample: data `<id> 00 00 00`; ids 0 silence, 1 low buzz ~1 s, 2 search tone, 3 soft click (connection), 4 low-battery?, 5 stronger click, 6/7 short beeps. Pro init plays `0a 91 01 02 00 04 00 00 03 00 00 00`. Class 3.
- 0x0A sub 0x08 send vibration data: 0x14 bytes, "format not fully understood". Pro init: `0a 91 01 08 00 14 00 00 01 ff ff ff ff ff ff ff ff 35 00 46 00 00 00 00 00 00 00 00`. Same bytes in [SDL] init. Class 3.
- 0x0B sub 0x03 battery voltage: rsp data u16 mV + 2 unknown (sample `a5 0e 00 00` = 3749 mV). Sub 0x04 charge status: `34 00 83 00`. Class 3.
- 0x0C feature select (flags byte, 3 pad bytes): bit0 0x01 buttons, bit1 0x02 sticks, bit2 0x04 IMU, bit3 unused, bit4 0x10 mouse (JoyCon), bit5 0x20 rumble/battery-current, bit6 unused, bit7 0x80 magnetometer. Subs: 01 get info, 02 set mask (must precede 04/05), 03 clear mask, 04 enable, 05 disable, 06 configure. Class 3.
- 0x10 sub 0x01 firmware info: rsp bytes 0-2 fw major.minor.micro, 3 type (00 JC-L, 01 JC-R, 02 Pro, 03 GC), 4-6 BT patch ver, 8-10 DSP fw ver (Pro with updated fw). Sample rsp data `01 00 0e 01 0c 00 00 00 ff ff ff ff` shown for some controller (decoding contradicts: type byte would be 0x01 i.e. JoyCon R; not a Pro). Class 3.
- 0x03 sub 0x0A select USB input report: data `<id> 00 00 00`, id 0x05 or controller-specific; USB only. 0x03 sub 0x0D init USB; sub 0x03 enable USB HID. (USB only.)

### 5.1 Init sequences

A) Pro Controller, official console order over GATT (class 3, [ND] "Initialisation Sequence"; ATT handle; hex data; commands on 0x0016 are prefixed with 0x21 bytes? NOT stated precisely: doc says "prefixed with a number of 00 bytes depending on controller type", consistent with the 0x21-byte rumble area, i.e. 0x21 zeros for Pro; this inference is class 4):
1. write `01 00` -> handle 0x0005 (unknown)
2. write `01 00` -> 0x001F CCCD (enable command-response notifications 0x001E)
3. cmd `07 91 01 01 00 00 00 00` (unknown)
4. cmd read 0x40 @0x13000: `02 91 01 04 00 08 00 00 40 7e 00 00 00 30 01 00`
5. cmd `16 91 01 01 00 00 00 00` (unknown)
6-9. (first pairing only) 0x15 subs 01, 04, 02, 03 as in section 4
10. cmd play connection sample `0a 91 01 02 00 04 00 00 03 00 00 00`
11. cmd LED1 `09 91 01 07 00 08 00 00 01 00 00 00 00 00 00 00`
12. cmd init feature flags `0c 91 01 02 00 04 00 00 2f 00 00 00` (mask 0x2F = buttons|sticks|IMU|mouse-bit|rumble)
13-17. flash reads: 0x40@0x13080, 0x40@0x130C0, 0x40@0x1FC040, 0x10@0x13040, 0x18@0x13100 (all `02 91 01 04 00 08 00 00 <len> 7e 00 00 <addr LE>`)
18. cmd `11 91 01 03 00 00 00 00` (unknown); 19. read 0x20@0x13060
20. cmd send vibration data (see above)
21. cmd confirm/enable features `0c 91 01 04 00 04 00 00 2f 00 00 00`
22. write `85 00` -> 0x0010 (descriptor 679d5510..., meaning unknown)
23. write `01 00` -> 0x000F CCCD (enable input notifications 0x000E)
Feature mask for JoyCon 0x37, GC 0x27, Pro 0x2F (class 3).

B) Minimal sequences used by third parties (class 2, they report working input):
- [JC] Joycon2forMac (JoyCon 2): subscribe ...fd2 (0x000A); write to ...f005 (0x0014) without response: `0c 91 01 02 00 04 00 00 ff 00 00 00` then, 500 ms later, `0c 91 01 04 00 04 00 00 ff 00 00 00` (mask all, enable). Pro-specific verification: NOT FOUND.
- [S2B] Switch2Bridge (Pro): connect (no pairing), start_notify on input char (...f9, fall back ...f8), reads factory stick calibration and sets LED via 0x0014/0x001A. It sends NO feature-enable command and still receives buttons+sticks (claim by project README; not independently verified; class 2). Report 0x09 buttons/sticks seem enabled by default; IMU requires feature bit 2 (class 3).
- [SDL] USB init (class 2, shipping code): `07 91 00 01 00 00 00 00`; `0c 91 00 02 00 04 00 00 27 ...`; `11 91 00 01 ...`; vibration data cmd as above; `0c 91 00 04 ... 27`; `01 91 00 0c ...`; `01 91 00 01 ...`; `08 91 00 02 00 04 00 00 01 00 00 00` (charging grip buttons). Later `0c 91 00 04 00 04 00 00 23 00 00 00` to enable IMU after timestamp unit probe. (Mask 0x27 and 0x23 are what SDL sends; Pro BLE trace uses 0x2F; difference unexplained.)

## 6. Input report (class 3 documented by [ND]; button map class 2 via [S2B] + [ND] agreement)

### 6.1 Pro-specific report 0x09 (characteristic ...f8, handle 0x000E; no report ID on BLE; length 0x3F = 63 bytes by offsets (last offset 0x37 + 8 reserved))
| Off | Len | Field |
|---|---|---|
| 0x0 | 1 | counter (u8, +1 per report) |
| 0x1 | 1 | power info: bit0 external power, bit1 charging, bits2-5 battery level 0-9, bits6-7 reserved |
| 0x2 | 3 | buttons (below) |
| 0x5 | 3 | left stick, uncalibrated, two packed 12-bit |
| 0x8 | 3 | right stick, same packing |
| 0xB | 1 | 0x38 if feature bit5 set else 0x30 (meaning unknown) |
| 0xC | 1 | NFC state 0x00-0x07, 0=idle |
| 0xD | 1 | headset audio state: 0x07/0x0F headset, 0x05/0x0D headphones, 0 none |
| 0xE | 1 | motion data length, observed {0,30,40} |
| 0xF | 0x28 | motion data (feature bit 2), "unknown packed format" |
| 0x37 | 8 | reserved |

Buttons (3 bytes at 0x2): byte0: 0x80 R-stick click, 0x40 Plus, 0x20 ZR, 0x10 R, 0x08 X, 0x04 Y, 0x02 A, 0x01 B. byte1: 0x80 L-stick click, 0x40 Minus, 0x20 ZL, 0x10 L, 0x08 Up, 0x04 Left, 0x02 Right, 0x01 Down. byte2: 0x10 C, 0x08 GL, 0x04 GR, 0x02 Capture, 0x01 Home.
Cross-check: [S2B] (reads from report offset 2-4) uses identical masks for bytes 2,3 and 4 (0x01 Home, 0x02 Capture, 0x04 GR, 0x08 GL, 0x10 C). Class 2.
Contradiction C4: [S2B] README lists its byte-2/3 button map with the same values but names it "Pro Controller report" while consuming ...f9; consistent with [ND] (0x002E layout shares 0x09 fields up to 0xC; stick offsets 0x5/0x8 match S2B code data[5..10]).

Stick packing: 3 bytes -> x = b0 | ((b1 & 0x0F) << 8); y = (b1 >> 4) | (b2 << 4). Range 0..4095 nominal center 2048 ([S2B] code, [SDL] calibration parse identical packing). Class 2.

### 6.2 Common report 0x05 (characteristic ab7de9be-...fd2, handle 0x000A, 63 bytes) - class 3 [ND]
0x0 counter u32; 0x4 buttons 4 bytes (byte0 as above: ZR 0x80,R 0x40,SL-R 0x20,SR-R 0x10,A 0x08,B 0x04,X 0x02,Y 0x01 -- NOTE face button bit order differs from report 0x09: A/B and X/Y swapped by position, see C5); 0x8 2 unknown; 0xA left stick 3; 0xD right stick 3; 0x10 mouse 8 (JoyCon); 0x19 magnetometer 6 (bit7); 0x1F battery voltage u16 mV; 0x21 charging state/rate (settles ~0x34; 0x20 full); 0x22 battery current? u16 (bit5); 0x2A motion 0x12 bytes (bit2); 0x3C/0x3D GC triggers.
Byte1 of 0x4 buttons: C 0x40, Capture 0x20, Home 0x10, L-stick 0x08, R-stick 0x04, Plus 0x02, Minus 0x01. byte2: ZL 0x80, L 0x40, SL-L 0x20, SR-L 0x10, Left 0x08, Right 0x04, Up 0x02, Down 0x01. byte3: Headset 0x10, GL 0x02, GR 0x01.
Motion data in 0x05 (0x12 bytes at 0x2A): ts u32 us; temp i16 (25 C + raw/126.9? doc: "deviation from 25C, 1/126.9 C/LSB"); accel xyz i16 @ +6, FSR +-8 g, 8.0/32767 g/LSB; gyro xyz i16 @ +0xC, FSR +-2000 dps, 2000/32767 dps/LSB; mag i16 x3 0.15 uT/LSB. Class 3 (SDL agrees on accel scale 8 g/INT16_MAX and gyro full scale ~34.8 rad/s = 1994 dps ~ 2000 dps, class 2).
Pitfall: in the 0x09/0x0A/0x07/0x08 reports the 0x28-byte motion block is "unknown packed format" (SDL decodes a packed quaternion for those, see SDL code ~lines 1574-1680: 0x1FFFFFF bit-field quaternion, accel int32 scaled 8g/INT32_MAX; derived gyro is computed from quaternion differences). Format for BLE 0x09: NOT FOUND (documented), SDL's implementation exists for USB (class 3 for BLE applicability). Motion timestamp unit unreliable: SDL probes it (1000 vs other) and picks gyro coeff 34.8 or 40.0 (class 3, SDL).

### 6.3 Battery
Report 0x09 byte 0x1: level 0-9 nibble field plus charging/external bits (class 3). Voltage in mV also in command 0x0B/03 and report 0x05 @0x1F. Percent conversion: NOT FOUND.

## 7. Calibration (flash reads via command 0x02 sub 0x04; class 3 [ND], parsing class 2 via [SDL]+[S2B])

Read request data: `<len> 7E 00 00 <addr u32 LE>`; max 0x4F bytes over BLE. Response data: `<len> 00 00 00 <addr LE> <data>`; responses via 0x001A/0x001E.
| Address | Len | Content |
|---|---|---|
| 0x13000 | 0x2+0x10 | serial at 0x13002 (16 ASCII) |
| 0x13012/0x13014 | 2/2 | VID/PID |
| 0x13019.. | 3 each | body, button, highlight, grip colours (RGB) |
| 0x13040 | 0x10 | [SDL]: floats; gyro bias at +4,+8,+12 (3 f32 LE) |
| 0x13080 | 0x28 | unknown; left stick calibration at 0x130A8 (9 B) |
| 0x130C0 | 0x28 | unknown; right stick calibration at 0x130E8 (9 B) |
| 0x13100 | 0x18 | [SDL]: accel bias at +12,+16,+20 (3 f32) |
| 0x13140 | 2 | [SDL]: GC trigger zero values |
| 0x1FA000 | 0x1000 | pairing info |
| 0x1FC000 | 0x40 | user motion calibration (format NOT FOUND) |
| 0x1FC040 | 0xB | user left stick calibration; [SDL] valid iff bytes[0..1] = `b2 a1`, then 9 B block at +2 |
| 0x1FC060 | 0xB | user right stick calibration per [ND]; [SDL] reads 0x1FC080 (offset differs, see C6) |
Stick block (9 B): neutral(x,y), max(x,y), min(x,y), each pair packed as two 12-bit values; value normalisation: (raw - neutral)/(max or min). [S2B] code treats block[3:6] as +travel and [6:9] as -travel (travel magnitudes relative to centre); [SDL] same. Plausibility ranges used by S2B: centre 1200..2900, travel 600..2048. Class 2 (two independent implementations agree). Flash writes below 0x1F5000 rejected (0x81).
Deadzone/stick-gate values: NOT FOUND in sources.

## 8. Rumble / HD haptics

- Output channel: Pro report 0x02 on ATT 0x0012 (UUID cc483f51-...05): byte0 report ID (`00` on BLE), 0x1..0x10 left LRA data (16 B), 0x11..0x20 right LRA data (16 B), 0x21.. 9 reserved (total 0x2A? doc table sums 0x21+9 = 0x2A; OK). Same two 16-byte blocks used in front of command on 0x0016. Class 3 [ND].
- Format of the 16-byte "packed HD rumble data" for BLE: NOT FOUND in [ND].
- [SDL] USB format (class 3 for BLE applicability): rumble output report 0x02 length 64: byte0 = 0x02 (left+right? sets both: copies 6 bytes from 0x01 to 0x11); byte1 = 0x50 | (seq & 0xF); bytes 2-6 = 5-byte HD rumble encoded as Switch 1-style: b0 = hf&0xFF; b1 = ((ha>>4)&0xFC)|((hf>>8)&3); b2 = (ha>>12)|(lf<<4); b3 = (la&0xC0)|((lf>>4)&0x3F); b4 = la>>8. Default hi_freq 0x187, lo_freq 0x112, amplitude cap 29000/65535 ("can get so strong it might be dangerous"). Send interval 12 ms. Class 3 (USB only; single-LRA JoyCon logic for report 0x01).
- Low-cost alternative: `0a 91 01 02` sample IDs (section 5).
- Haptic frequency/amplitude tables, LRA resonant frequency: NOT FOUND.

## 9. Firmware differences
- Pro fw >= 2.0.0 adds headset audio attributes (chars 0x002C, 0x002E, 0x0032) and shifts later handles by +8 ([ND], class 3). Input char ...f9 (0x002E) carries 0x09 fields + 0x34 audio bytes: layout in [ND] shows audio data length byte 0x32 at 0xE and data at 0xF; motion data length at 0x41.
- Some units lack ...f9 entirely (AU-market unit, [S2B] issue #15; class 3).
- Bluetooth patch/DSP versions via cmd 0x10. Early firmware can be bricked by bad 0x0D command; JoyCon fw 1.0.22 added safeguards ([ND]).
- Motion timestamp may not be microseconds on some units ([ND], [SDL]).

## 10. Contradictions and doc inconsistencies
- C1: Company ID 0x0553 ([ND] adv capture) vs 0x057E ([S2B] accepts both "observed in the wild depending on firmware"). Wire bytes in [ND] clearly show `53 05` first. Treat 0x0553 as primary key and PID/VID inside payload as fallback.
- C2: Which UUID streams 0x09: ...f8 @0x000E ([ND] input report 0x09; works on factory fw) vs ...f9 @0x002E ([S2B] default; fw >= 2.0.0). Discover characteristics at runtime.
- C3: Handles are from one firmware; Generic Access range in [ND] table (0x002b-0x002f) overlaps Nintendo service (up to 0x002a/0x0032) and states a +8 shift only in prose.
- C4/C5: [ND] face-button layout in report 0x05 byte0 (A 0x08, B 0x04, X 0x02, Y 0x01) vs report 0x09 byte0 (X 0x08, Y 0x04, A 0x02, B 0x01) are not obviously the same physical mapping; the 0x09 map is what [S2B] confirms. Do not reuse bit masks across reports.
- C6: User stick calibration locations: [ND] 0x1FC040 (primary) and 0x1FC060 (secondary) vs [SDL] 0x1FC040 and 0x1FC080 with 2-byte magic `b2 a1` prefix. [ND] memory-write example also shows `b2 a1` at 0x1FC040 after the 0x40 write, suggesting the magic is part of the user-cal format and 0x1FC060 may be wrong or a different layout (SDL's 0x40-byte read from 0x1FC080 differs). Unresolved.
- C7: [ND] command header says byte 2 = transport 0x01 for BLE, byte 5 length; [S2B]/[SDL] send 0x00 and fixed length yet work. S2B's SPI reply parser ignores byte 5 value (0x78 vs 0xF8).
- C8: Pairing byte order (see section 4).
- C9: [ND] fw-info sample decodes as JoyCon (R) while shown generically.
- C10: Switch Brew wiki Pro Controller page (not opened; only seen in search snippet) claims protocol "expected to be extremely similar to Switch 1" - contradicted by [ND] (BLE LE, custom GATT, new command framing). Not used.

## 11. Gaps (NOT FOUND)
- Exact advertised local name / scan-response; service UUIDs in ADV (none listed).
- Meaning of write `01 00` to 0x0005, `85 00` to 0x0010, commands 0x07/0x16/0x11, "Set report rate" descriptor.
- Motion block packing for BLE report 0x09 (28/30/40 length meanings); official gyro/accel calibration format at 0x1FC000.
- 16-byte HD rumble format for BLE; whether SDL 5-byte format applies.
- Link-layer encryption / bonding behavior on macOS reconnect; whether CoreBluetooth ever triggers SMP (which makes the controller disconnect, [ND]).
- Battery percentage mapping beyond 0-9 level and mV.
- Our own hardware verification (class 1): none.
- GitHub bitaxislabs/nintendo-switch-2-controllers-for-web, Switch2BLE, kennethreitz fork, BlueRetro issue 1249, Linux hid-switch2 driver: seen only in search results/code comments, not opened (AUR page blocked by Anubis). Several are claimed to be hardware-verified (WebBluetooth impl claims all four controller types verified) but I could not confirm.

## 12. Sources actually opened (fetched/cloned)
1. https://github.com/ndeadly/switch2_controller_research (README, via WebFetch) and raw files under https://raw.githubusercontent.com/ndeadly/switch2_controller_research/master/ : README.md, bluetooth_interface.md, commands.md, descriptors.md (grepped), hid_reports.md, memory_layout.md, safe_mode.md (HEAD a3306b47...)
2. https://raw.githubusercontent.com/libsdl-org/SDL/main/src/joystick/hidapi/SDL_hidapi_switch2.c and .../src/joystick/usb_ids.h
3. https://github.com/aureliendesert/switch2bridge-macos (cloned; Switch2Bridge.py, README; MIT) -- the in-code issue URLs point at mlstr0m/switch2bridge-macos (upstream/rename; not opened)
4. https://github.com/AlexmChadwick/Switch-2-Controller-Helper (README via WebFetch; no protocol bytes; macOS app, untested, WIP)
5. https://github.com/seitanmen/Joycon2forMac (cloned; Joycon2BLEReceiver.mm)
6. https://github.com/nohzockt/Switch2-Controllers (cloned; README, NS2-Connect.py UUID constants only)
Opened but failed: https://aur.archlinux.org/cgit/aur.git/tree/hid-switch2.c (Anubis block); https://bit-axis-labs.pages.dev/blog/switch-2-ble-controllers.html (DNS failure).
Seen in search only (not opened): switchbrew Switch_2:_Pro_Controller, espp/switch2_pro (ESP-IDF emulator), tv/switch2-wake-up, dekuNukem Switch 1 RE repo, ndeadly/MissionControl issue 1002.
Local copies (scratchpad, not for distribution): /private/tmp/claude-501/s/782798798487/scratchpad/nd and .../other.
Licensing note: [S2B],[JC] are MIT; [ND] repo has no license file listed in the tree (all files are md/captures/tools; license NOT FOUND) - cite, do not copy tables verbatim into shipped code; [SDL] is zlib.
