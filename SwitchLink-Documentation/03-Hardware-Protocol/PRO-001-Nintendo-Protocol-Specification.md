# PRO-001 Nintendo Switch 2 Pro Controller Protocol Specification

| Field | Value |
|---|---|
| Document ID | PRO-001 |
| Title | Nintendo Switch 2 Pro Controller Protocol Specification (BLE) |
| Version | 1.0-draft |
| Status | Draft / Provisional (every datum is C2, C3 or C4; nothing is C1) |
| Owner role | Systems Engineer (Protocol) |
| Related docs | [BLE-001](./BLE-001-Bluetooth-Architecture.md), [SRS-001](../02-Requirements/SRS-001-Software-Requirements.md), [SDD-001](../01-Architecture/SDD-001-System-Architecture.md), [INP-001](../04-Subsystems/INP-001-Input-Engine-Specification.md), [MOT-001](../04-Subsystems/MOT-001-Motion-Engine-Specification.md), [HAP-001](../04-Subsystems/HAP-001-Haptics-Engine-Specification.md), [API-001](../05-Application/API-001-Internal-Interfaces.md), [TST-001](../06-Engineering/TST-001-Testing-Strategy.md), [RISK-001](../07-Operations/RISK-001-Risk-Register.md), [GLOSSARY-001](../08-Reference/GLOSSARY-001-Technical-Glossary.md) |
| Validation status | UNVALIDATED. Compiled from public community research; no SwitchLink hardware verification exists. Validation is scheduled in PoC-BT-01, PoC-HA-01, PoC-MO-01 ([ROADMAP-001](../07-Operations/ROADMAP-001-Development-Roadmap.md)). |

---

## 1. Purpose, Scope, Rules of Use

This is the single source of truth for what SwitchLink believes about the wire protocol of the Nintendo Switch 2 Pro Controller ("Pro Controller 2", "Pro") over Bluetooth Low Energy: identifiers, advertisement, GATT layout, command framing, commands, initialization, input reports, calibration, motion, battery, rumble and firmware variance. Other documents reference rows here by ID instead of restating them.

Rules:

1. NOTHING is invented. Each datum is attributed to a source and to an evidence class (§2). Absent information is registered in the NOT FOUND register (§14) and classified C4.
2. UUIDs and ATT handles are different concepts and are kept in separate columns. CoreBluetooth uses UUIDs only ([BLE-001](./BLE-001-Bluetooth-Architecture.md) §14).
3. Multi-byte values are little-endian unless stated (notes convention). "Wire bytes" are shown as hex pairs in transmission order.
4. Byte sequences quoted here are quoted from the research notes (which quote the cited sources) for specification purposes; the ndeadly repository carries no license, so tables are paraphrased and attributed, and shipped code must not copy them verbatim as a data file without legal review (§15).
5. Anything labeled "design" (e.g. recommended parser behavior) is a SwitchLink decision, not a source fact, and is not given an evidence class.

### 1.1 Source tags

| Tag | Source | Licence | Nature |
|---|---|---|---|
| [ND] | ndeadly/switch2_controller_research, commit a3306b47..., files README.md, bluetooth_interface.md, commands.md, descriptors.md, hid_reports.md, memory_layout.md, safe_mode.md | No license file found (NOT FOUND) | Community reverse engineering (sniffing, firmware dump, fuzzing) |
| [SDL] | libsdl-org/SDL `SDL_hidapi_switch2.c`, `usb_ids.h` | zlib | Shipping driver, USB transport only |
| [S2B] | aureliendesert/switch2bridge-macos (Switch2Bridge.py), commit 809213eb... | MIT | macOS BLE bridge, Pro Controller |
| [JC] | seitanmen/Joycon2forMac (Joycon2BLEReceiver.mm), commit 65fd964a... | MIT | macOS BLE receiver, Joy-Con 2 |
| [N2] | nohzockt/Switch2-Controllers | not stated in notes | UUID constants only |

---

## 2. Evidence Model

### 2.1 Classes

| Class | Meaning | Rule for use in SwitchLink |
|---|---|---|
| C1 | Verified on hardware by SwitchLink | May be relied on after regression tests exist (none yet) |
| C2 | Documented by a reliable source (author claims hardware capture or two independent implementations agree) | May be implemented provisionally; must be validated in the PoC listed in the Validation column |
| C3 | Inferred by reverse engineering (single source, sniffed or fuzzed) | May be used for experiments only; implementation behind a feature flag/compatibility registry entry |
| C4 | Hypothesis; the source itself marks it unknown or the datum is an inference of this project | Must not be implemented as behavior; may be probed in the PoC |

Current status: C1 = 0 rows. The "Validation" column names the method (PoC step, capture comparison, unit test with recorded traffic) that would promote the row.

### 2.2 Promotion and demotion

A row moves to C1 only when a PoC log from real hardware (device model, firmware version, macOS version, date) is attached in [TST-001](../06-Engineering/TST-001-Testing-Strategy.md) hardware test records. A row moves to "contradicted" (§12) when hardware observation disagrees; the register keeps both values. Firmware version is part of the evidence key because [ND] documents firmware-dependent layouts (§13).

---

## 3. Device Identity

### 3.1 Identifiers and transport

| ID | Datum | Value | Type / Len | Dir | Meaning | Evidence | Src | Class | Validation |
|---|---|---|---|---|---|---|---|---|---|
| ID-01 | USB Vendor ID | 0x057E (bytes `7E 05`) | u16 / 2 | dev->host | Nintendo USB VID | USB descriptors | [ND] descriptors.md; [SDL] usb_ids.h | C2 | Not applicable to BLE; cross-check in advertisement (ADV-05) |
| ID-02 | USB Product ID, Pro Controller 2 | 0x2069 (bytes `69 20`), bcdDevice 0x0400 | u16 / 2 | dev->host | Model discriminator | Descriptor, SDL constant | [ND],[SDL] | C2 | PoC-BT-01 step 2 (appears in advert) |
| ID-03 | Other PIDs | Joy-Con 2 R 0x2066, L 0x2067, Joy-Con pair (SDL only) 0x2068, NSO GameCube controller 0x2073 | u16 | dev->host | Other products, unsupported | Descriptors | [ND],[SDL] | C2 | Not required |
| ID-04 | Safe-mode PIDs | Joy-Con R 0x2070, L 0x2071, Pro 0x2072, GC 0x2074; Pro enters via button combination ZR+PLUS+SYNC | u16 | USB enumeration | Recovery mode | Enumeration | [ND] safe_mode.md | C3 | Out of scope; not entered by SwitchLink |
| ID-05 | USB interfaces (Pro) | Interface 0 HID (class 03, EP 0x81 IN, 0x01 OUT); Interface 1 vendor class FF (EP 0x02 OUT, 0x82 IN) used for commands | descriptor | n/a | USB only | Config descriptor (Joy-Con 2 R shown fully; Pro in file) | [ND] descriptors.md | C2 | Not applicable to BLE |
| ID-06 | Factory flash VID/PID | VID at flash 0x13012 = `7E 05`; PID at 0x13014 = `69 20` | 2 + 2 | read | Stored identity | Flash dump | [ND] memory_layout.md | C3 | PoC-BT-01 flash read (§10) |
| ID-07 | Transport | Bluetooth Low Energy only, no BR/EDR; proprietary GATT; no HID-over-GATT; no standard SMP | n/a | n/a | Defines architecture | Analysis | [ND] bluetooth_interface.md | C2 | PoC-BT-01 steps 4-5 |
| ID-08 | Connection interval of the console | 5 ms via vendor HCI command, below the 7.5 ms spec minimum; controller never requests connection parameter update; default stacks (Windows 60 ms example) limit reports to ~16.66 Hz | author analysis | n/a | Link timing | Author analysis | [ND] | C3 | PoC-BT-01 step 8 (rate measured on macOS) |

### 3.2 Device name

| ID | Datum | Value | Evidence | Src | Class | Validation |
|---|---|---|---|---|---|---|
| NM-01 | Advertised local name | NOT FOUND (exact). A Switch2Bridge fallback matches names containing "Pro Controller" | [S2B] code | [S2B] | C4 | PoC-BT-01 step 2 |
| NM-02 | GAP Device Name (0x2A00) value | NOT FOUND | n/a | [ND] lists the characteristic only | C4 | PoC-BT-01 step 11 |

---

## 4. BLE Advertisement

### 4.1 Frame properties

Controller to console, AD Flags `0x06`, PDU ADV_IND, one manufacturer-specific data AD (type 0xFF) of 26 bytes; no service UUIDs in the advertisement are documented (NOT FOUND, N-002).

### 4.2 Documented payloads (quoted from [ND] bluetooth_interface.md, class C3)

| Variant | Payload hex |
|---|---|
| Standard | `53 05 01 00 03 7e 05 69 20 00 01 00 00 00 00 00 00 00 0f 00 00 00 00 00 00 00` |
| Reconnection | `53 05 01 00 03 7e 05 69 20 00 01 00 5f 11 85 eb f1 48 0f 00 ... 00` |
| Wake console | `53 05 01 00 03 7e 05 69 20 00 01 81 5f 11 85 eb f1 48 0f 00 ... 00` |

The reconnection and wake variants contain the console host address (reversed byte order) at offset 0xC; the wake variant sets the wake flag. They are quoted for completeness; SwitchLink does not transmit and does not depend on them.

### 4.3 Field table

| ID | Offset | Len | Meaning | Value | Dir | Evidence | Src | Class | Validation |
|---|---|---|---|---|---|---|---|---|---|
| ADV-01 | 0x0 | 2 | Company ID (Bluetooth SIG, Nintendo) | 0x0553 (wire `53 05`) | dev->host | Advertisement capture | [ND] | C3 | PoC-BT-01 step 2; see C1 |
| ADV-02 | 0x2 | 1 | unknown | 0x01 always | dev->host | Capture | [ND] | C3 | Capture comparison |
| ADV-03 | 0x3 | 1 | unknown | 0x00 always | dev->host | Capture | [ND] | C3 | Capture comparison |
| ADV-04 | 0x4 | 1 | unknown | 0x03 always | dev->host | Capture | [ND] | C3 | Capture comparison |
| ADV-05 | 0x5 | 2 | Vendor ID in payload | 0x057E (wire `7E 05`) | dev->host | Capture | [ND] | C3 | PoC-BT-01 step 2 |
| ADV-06 | 0x7 | 2 | Product ID | >= 0x2060; Pro = 0x2069 (wire `69 20`) | dev->host | Capture | [ND] | C3 | PoC-BT-01 step 2 |
| ADV-07 | 0x9 | 1 | unknown | 0x00 | dev->host | Capture | [ND] | C3 | Capture comparison |
| ADV-08 | 0xA | 1 | unknown | 0x01 | dev->host | Capture | [ND] | C3 | Capture comparison |
| ADV-09 | 0xB | 1 | Wake flag | 0x81 in wake advert, else 0x00 | dev->host | Capture | [ND] | C3 | PoC-BT-01 step 3 |
| ADV-10 | 0xC | 6 | Host BD address, reversed byte order | zeros in standard advert | dev->host | Capture | [ND] | C3 | PoC-BT-01 step 3 |
| ADV-11 | 0x12 | 1 | unknown | 0x0F | dev->host | Capture | [ND] | C3 | Capture comparison |
| ADV-12 | 0x13 | 7 | Reserved | 0 | dev->host | Capture | [ND] | C3 | Capture comparison |

Offsets sum to 0x1A = 26 bytes, consistent with the payload length.

### 4.4 Console-to-controller wake advertisement

`53 05 03 00 01 00 80 88 16 c2 55 e2 98 01` (ADV_NONCONN_IND, Flags 0x18) [ND], C3. The document's offset column for the last byte (0x12) does not match a 14-byte payload; the offset table for this frame is UNRELIABLE and is not reproduced. SwitchLink never receives or sends this frame as a central.

### 4.5 Matching rules used by third parties

[S2B] matches company ID in {0x0553, 0x057E} and the PID bytes `69 20` anywhere in the payload, noting both company IDs are seen "depending on firmware" (code comment). See Contradiction C1. Pairing-mode advertising is triggered by holding SYNC ([S2B] README, maintainers' claim, C2).

---

## 5. GATT Database (Pro Controller 2)

Source: [ND] bluetooth_interface.md, from a firmware dump of the author's controllers (C3). UUID and handle are separate columns. Handles are NOT stable across firmware (C3 contradiction in §12) and are never implementation inputs.

Property abbreviations: R read, W write, WNR write without response, N notify.

### 5.1 Services

| ID | Service UUID | Handle range (firmware as dumped) | Role | Class | Validation |
|---|---|---|---|---|---|
| SVC-01 | `00c5af5d-1964-4e30-8f51-1956f96bd280` | 0x0001-0x0007 | Unknown | C3 | PoC-BT-01 step 4 |
| SVC-02 | `ab7de9be-89fe-49ad-828f-118f09df7fd0` | 0x0008-0x002A (0x0032 on Pro firmware >= 2.0.0) | Nintendo HID-like service | C3 | PoC-BT-01 step 4 |
| SVC-03 | 0x1800 Generic Access | 0x002B-0x002F (firmware < 2.0.0); shifts by +8 starting at 0x0033 on updated Pro | Device Name, Appearance | C3 | PoC-BT-01 step 4; see C3 |
| SVC-04 | 0x1801 Generic Attribute | 0x0030 | Zero child attributes; can break stacks | C3 | PoC-BT-01 step 4 |

### 5.2 Characteristics and descriptors

| ID | Characteristic UUID | Handle | Props | Role | Direction | Class | Validation |
|---|---|---|---|---|---|---|---|
| CHR-01 | `00c5af5d-1964-4e30-8f51-1956f96bd281` | 0x0003 | R | Unknown | dev->host | C3 | PoC-BT-01 step 4 |
| CHR-02 | `00c5af5d-1964-4e30-8f51-1956f96bd282` | 0x0005 | W | Unknown; init writes `01 00` (purpose unknown) | host->dev | C3 | PoC-BT-01 step 9 |
| CHR-03 | `00c5af5d-1964-4e30-8f51-1956f96bd283` | 0x0007 | R | Unknown | dev->host | C3 | PoC-BT-01 step 4 |
| CHR-04 | `ab7de9be-89fe-49ad-828f-118f09df7fd2` | 0x000A (CCCD 0x000B) | R+N | Input report 0x05 (common, 63 bytes, no report ID) | dev->host | C3 | PoC-BT-01 step 7 |
| DSC-01 | `679d5510-5a24-4dee-9557-95df80486ecb` | 0x000C | descriptor | "Set report rate?" | n/a | C4 | PoC-BT-01 step 9 |
| CHR-05 | `7492866c-ec3e-4619-8258-32755ffcc0f8` | 0x000E (CCCD 0x000F) | R+N | Input report 0x09 (Pro) | dev->host | C3 | PoC-BT-01 step 7 |
| DSC-02 | `679d5510-...` (same UUID as DSC-01) | 0x0010 | descriptor | "Set report rate?"; init writes `85 00` (meaning NOT FOUND) | host->dev | C4 | PoC-BT-01 step 9 |
| CHR-06 | `cc483f51-9258-427d-a939-630c31f72b05` | 0x0012 | WNR | Output report 0x02 (rumble left+right) | host->dev | C3 | PoC-HA-01 |
| CHR-07 | `649d4ac9-8eb7-4e6c-af44-1ea54fe5f005` | 0x0014 | WNR | Command (8-byte header + data); response on CHR-09 | host->dev | C3 | PoC-BT-01 step 9 |
| CHR-08 | `3dacbc7e-6955-40b5-8eaf-6f9809e8b379` | 0x0016 | WNR | Rumble + command combined | host->dev | C3 | PoC-HA-01 |
| CHR-08b | `4147423d-fdae-4df7-a4f7-d23e5df59f8d` | 0x0018 | WNR | Chunked large command (firmware update); NOT used | host->dev | C3 | Never exercised |
| CHR-09 | `c765a961-d9d8-4d36-a20a-5315b111836a` | 0x001A (CCCD 0x001B) | N | Command response #1 | dev->host | C3 | PoC-BT-01 step 9 |
| DSC-03 | `b746df8c-f358-495b-9cd2-e3bbeda4f979` | 0x001C | descriptor | Unknown | n/a | C3 | Not required |
| CHR-10 | `506d9f7d-4278-4e95-a549-326ba77657e0` | 0x001E (CCCD 0x001F) | N | Command response #2 (extended, 0xE leading zero bytes) | dev->host | C3 | PoC-BT-01 step 9 |
| CHR-11 | `d3bd69d2-841c-4241-ab15-f86f406d2a80` | 0x0022 (CCCD 0x0023) | N | Unknown input | dev->host | C3 | Research only |
| CHR-12 | `ab7de9be-89fe-49ad-828f-118f09df7fde` | 0x0026 (CCCD 0x0027) | R+N | Unknown input | dev->host | C3 | Research only |
| CHR-13 | `ab7de9be-89fe-49ad-828f-118f09df7fdf` | 0x002A | WNR | Unknown output | host->dev | C3 | Research only |
| CHR-14 | `cc483f51-9258-427d-a939-630c31f72b06` | 0x002C | WNR | Headset audio output (Pro fw >= 2.0.0) | host->dev | C3 | Not required |
| CHR-15 | `7492866c-ec3e-4619-8258-32755ffcc0f9` | 0x002E (CCCD 0x002F) | R+N | Input 0x09 plus headset audio (fw >= 2.0.0); 0x34 audio bytes at offset 0xD | dev->host | C3 | PoC-BT-01 step 7 |
| CHR-16 | `3dacbc7e-6955-40b5-8eaf-6f9809e8b380` | 0x0032 | WNR | Unknown output + command | host->dev | C3 | Research only |
| CHR-17 | 0x2A00 Device Name | 0x002D | R | Value NOT FOUND | dev->host | C3 | PoC-BT-01 step 11 |
| CHR-18 | 0x2A01 Appearance | 0x002F | R | Value NOT FOUND | dev->host | C3 | PoC-BT-01 step 11 |

Hazard (C3, §12): the [ND] table lists the Generic Access range 0x002B-0x002F, overlapping the Nintendo service range 0x0008-0x002A/0x0032 and the Pro-only characteristics 0x002C/0x002E; the +8 shift appears in prose. The 0x002D/0x002F handle assignments of CHR-17/18 are therefore applicable only to firmware before 2.0.0 and are not reliable. Design rule: discover by UUID at runtime (see [BLE-001](./BLE-001-Bluetooth-Architecture.md) §3, §7).

### 5.3 Which characteristic to subscribe for input

| Evidence | Statement | Src | Class |
|---|---|---|---|
| E1 | `...f8` carries report 0x09 (works on factory firmware) | [ND] | C3 |
| E2 | `...f9` carries report 0x09 fields plus headset audio bytes (fw >= 2.0.0); layout shares fields up to 0xC; audio length byte at 0xE (0x32) and data at 0xF; motion length at 0x41 | [ND] | C3 |
| E3 | Switch2Bridge subscribes `...f9` first, falls back to `...f8`, because one AU-market unit lacks `...f9` | [S2B] issue reference | C3 |

Resolution: Contradiction C2; selection rule defined in [BLE-001](./BLE-001-Bluetooth-Architecture.md) §6.4.

---

## 6. Command Channel

### 6.1 Framing

Source: [ND] commands.md (observed by sniffing the console and fuzzing). C3. The command is written to CHR-07 (UUID `649d4ac9-...f005`, handle 0x0014); on the combined characteristic CHR-08 (handle 0x0016) the Pro form is a rumble area followed by the command (0x21 bytes of rumble data per [ND]; the zero prefix interpretation is C4, §8.1 note). Responses notify on CHR-09 and/or CHR-10.

Header (8 bytes) then data:

| ID | Byte | Field | Request value | Response value | Class | Validation |
|---|---|---|---|---|---|---|
| FRM-01 | 0 | Command ID | command | echoes | C3 | PoC-BT-01 step 9 |
| FRM-02 | 1 | Direction | 0x91 host->device | 0x01 device->host | C3 | PoC-BT-01 step 9 |
| FRM-03 | 2 | Transport | 0x00 USB, 0x01 Bluetooth | same | C3 | See C7 |
| FRM-04 | 3 | Subcommand ID | subcommand | echoes | C3 | PoC-BT-01 step 9 |
| FRM-05 | 4 | unknown | 0x00 | 0x10 or 0x00 | C3 | Observation |
| FRM-06 | 5 | Request: data length. Response: ACK | length | ACK observed 0x78 (BLE) / 0xF8 (USB-style) | C3 | See C7 |
| FRM-07 | 6-7 | Reserved | 0 | 0 | C3 | Observation |

Quirk (C2, two projects): [S2B] and [SDL] send transport byte 0x00 and, for [S2B], a fixed length byte 0x08 for all commands, and the device still answers ([S2B]: "result byte differs 0xF8 or 0x78"). Therefore bytes 2 and 5 are not strictly enforced by the device in these projects. SwitchLink design: transmit the documented values (transport 0x01 on BLE, true length) while parsing responses tolerantly (do not reject on ACK byte value alone); validate with PoC-BT-01 step 9 whether both forms are accepted.

### 6.2 Request/response discipline (design)

1. One command in flight at a time (serialize at CHR-07).
2. A response is matched by command ID plus subcommand ID plus direction byte; responses on CHR-10 carry 0xE leading zero bytes before the header (C3) and must be normalized before matching.
3. A missing response triggers FR-PR-007 timeout handling per [API-001](../05-Application/API-001-Internal-Interfaces.md); retry rules are owned there; the number of retries is a design parameter.
4. Flash write/erase commands (0x02 sub 2/3/5) and firmware update (0x0D) are forbidden to SwitchLink 1.0 (safety, §13).

### 6.3 Command list

| ID | Command | Value | Dir | Summary | Evidence | Src | Class | Used by SwitchLink | Validation |
|---|---|---|---|---|---|---|---|---|---|
| CMD-01 | NFC | 0x01 | host->dev | NFC operations; USB init uses `01 91 00 0c ...` and `01 91 00 01 ...` in SDL | Sniff | [ND],[SDL] | C3 | No | n/a |
| CMD-02 | Flash | 0x02 | host->dev | Sub 1 read 0x40-byte block; sub 2 write block; sub 3 erase sector; sub 4 read memory (<= 0x50 bytes USB, 0x4F BLE); sub 5 write memory (only addresses >= 0x1F5000, otherwise status 0x81) | Sniff + fuzz | [ND] | C3 | Sub 4 read only | PoC-BT-01 step 9 |
| CMD-03 | Init | 0x03 | host->dev | BT wake/cancel, USB HID enable, send pairing info (sub 0x07), select input report (sub 0x0A, USB only), USB init (sub 0x0D) | Sniff | [ND] | C3 | No (USB/pairing) | n/a |
| CMD-04 | Shutdown/reboot? | 0x06 | host->dev | Unknown | n/a | [ND] | C4 | No | Never |
| CMD-05 | Charging grip | 0x08 | host->dev | Sub 2 sends charging-grip buttons (SDL: `08 91 00 02 00 04 00 00 01 00 00 00`) | SDL code | [SDL] | C3 | No | n/a |
| CMD-06 | Player LEDs | 0x09 | host->dev | Sub 0x07 set LED pattern: 8 data bytes, byte 0 bitmask bits 0-3 = LED1-4. Sub 0x08 flash: byte 0 boolean | Sniff | [ND] | C3 | Yes | PoC-BT-01 step 9 |
| CMD-07 | Vibration | 0x0A | host->dev | Sub 0x02 play sample (see §11.3); sub 0x08 send vibration data (0x14 bytes, "format not fully understood") | Sniff | [ND],[SDL] | C3 | Sample play only (until PoC-HA-01) | PoC-HA-01 |
| CMD-08 | Battery | 0x0B | host->dev | Sub 0x03 battery voltage (rsp u16 mV + 2 unknown bytes); sub 0x04 charge status (sample `34 00 83 00`) | Sniff | [ND] | C3 | Candidate | PoC-BT-01 step 9 |
| CMD-09 | Feature select | 0x0C | host->dev | See §6.4 | Sniff | [ND] | C3 | Yes | PoC-MO-01 |
| CMD-10 | Firmware update | 0x0D | host->dev | Can brick early firmware; Joy-Con fw 1.0.22 added safeguards | n/a | [ND] | C3 | NEVER | n/a |
| CMD-11 | Firmware info | 0x10 | host->dev | Sub 0x01 firmware info (see §6.5) | Sniff | [ND] | C3 | Yes | PoC-BT-01 step 9 |
| CMD-12 | BT pairing | 0x15 | host->dev | Custom pairing (§7) | Sniff | [ND] | C3 | Not in 1.0 | n/a |
| CMD-13 | Unknown observed in init | 0x07 (`07 91 01 01 00 00 00 00`), 0x16 (`16 91 01 01 00 00 00 00`), 0x11 (`11 91 01 03 00 00 00 00`) | host->dev | Purpose unknown; sent in documented console init | Sniff | [ND] | C4 | Only if required by PoC | PoC-BT-01 step 9 |
| CMD-14 | Unassigned | 0x04, 0x05, 0x07 (other subs), 0x0E, 0x0F, 0x11-0x14, 0x16-0x18 | n/a | Unknown | n/a | [ND] | C4 | No | n/a |

### 6.4 Feature select (command 0x0C)

Data: flags byte followed by 3 padding bytes. Subcommands (C3): 0x01 get info; 0x02 set mask (must precede 04/05); 0x03 clear mask; 0x04 enable; 0x05 disable; 0x06 configure.

| Bit | Mask | Feature | Class |
|---|---|---|---|
| 0 | 0x01 | Buttons | C3 |
| 1 | 0x02 | Sticks | C3 |
| 2 | 0x04 | IMU | C3 |
| 3 | 0x08 | unused | C3 |
| 4 | 0x10 | Mouse (Joy-Con) | C3 |
| 5 | 0x20 | Rumble / battery current | C3 |
| 6 | 0x40 | unused | C3 |
| 7 | 0x80 | Magnetometer | C3 |

Masks observed: Joy-Con 0x37, GameCube 0x27, Pro 0x2F (console BLE trace) (C3). [SDL] sends 0x27 for USB init and later 0x23 to enable IMU after a timestamp probe; the difference to 0x2F is unexplained (C4 for any explanation). [JC] sends 0xFF (all) for a Joy-Con 2 (C2 claim of working input; Pro-specific verification NOT FOUND). Observation for SwitchLink: the Pro IMU requires bit 2 (C3); buttons and sticks appear enabled by default per [S2B] (C2 claim, SwitchLink validation required).

### 6.5 Firmware info (command 0x10, sub 0x01)

Response data (C3): bytes 0-2 firmware major.minor.micro; byte 3 controller type (0x00 Joy-Con L, 0x01 Joy-Con R, 0x02 Pro, 0x03 GameCube); bytes 4-6 Bluetooth patch version; bytes 8-10 DSP firmware version (Pro with updated firmware). The only sample in [ND] (`01 00 0e 01 0c 00 00 00 ff ff ff ff`) decodes with type 0x01 (Joy-Con R) and is not from a Pro (Contradiction C9); SwitchLink must not treat the type byte as a hard identity gate until validated.

---

## 7. Pairing, Security and Authentication

Source: [ND] bluetooth_interface.md and commands.md command 0x15 (C3). Policy for SwitchLink 1.0: not used ([BLE-001](./BLE-001-Bluetooth-Architecture.md) §12). Recorded here because it defines the protocol.

| ID | Statement | Class | Validation |
|---|---|---|---|
| SEC-P-01 | Standard SMP pairing is NOT supported; attempting it makes the controller drop the link | C3 | PoC-BT-01 step 5 |
| SEC-P-02 | Pairing is a custom pseudo-OOB exchange through command 0x15 | C3 | Not planned |
| SEC-P-03 | Pairing is optional for streaming input to a PC/Mac ([ND]); [S2B] README says "no pairing required", [JC] never pairs; pairing is required for console reconnect/wake | C2 (two implementations) | PoC-BT-01 step 9 |
| SEC-P-04 | Link-layer encryption is not enabled by the documented procedure; whether the LTK is used for LL encryption on reconnect is NOT FOUND | C4 | Not planned |

Header for the pairing command: `15 91 01 <sub> 00 <len> 00 00`.

| Step | Sub | Request data | Response | Class |
|---|---|---|---|---|
| 1 Exchange addresses | 0x01 | `00 <count> <count x 6-byte host BD address, reversed>`; example in [ND] with count 2 | `01 04 01 <6-byte controller address, reversed>` | C3 |
| 2 Exchange keys | 0x04 | `00 <A1, 16 bytes>` | `01 <B1, 16 bytes>`; B1 observed fixed on the author's controllers | C3 |
| 3 Derive LTK | n/a | LTK = A1 XOR B1 (byte-wise) | n/a | C3 |
| 4 Confirm | 0x02 | `00 <A2, 16-byte challenge>` | `01 <B2, 16 bytes>`; B2 = AES-128-ECB(key = reverse(LTK), block = reverse(A2)) per the author's Python; whether B2 is reversed on the wire is ambiguous | C3 / C4 |
| 5 Finalise | 0x03 | `00` | `01` | C3 |

The controller stores addresses and LTK at flash 0x1FA000 (item count byte, then 0x28-byte items; host address at +8 within the first item; LTK at +0x1A; the second entry is the first address with its last byte decremented; both share the LTK) (C3). Pairing info on Joy-Con is also sent through command 0x03 sub 0x07 and stored with sub 0x09 (C3, not seen in the Pro trace). Sample A1/A2/B1 values in [ND] are example data from the author's console: SwitchLink documentation deliberately does not reproduce them and implementers must never reuse them.

Open inconsistencies: command table says A1/A2/B1 are "reverse byte-order" on the wire, but the Python example and sample bytes use the same order for wire and variable (Contradiction C8). The Pro init trace shows the sub 0x02 request header as `15 01 01 02 10 78 ...`, which looks like a response frame pasted into the request column (JoyCon trace shows `15 91 01 02 00 11 ...`).

---

## 8. Initialization Sequences

### 8.1 Official console order over GATT (Pro Controller)

Source: [ND] "Initialisation Sequence" (C3). Handle numbers are those of the dump; the corresponding UUIDs are in §5. Commands are written to CHR-07 unless stated; the note in [ND] that commands on the combined characteristic are "prefixed with a number of 00 bytes depending on controller type" leads to the inference of a 0x21-byte zero prefix for Pro (C4, inference of this project, not a source statement).

| Step | Action | Data (hex) | Target (UUID / handle) | Purpose | Class |
|---|---|---|---|---|---|
| 1 | Write | `01 00` | CHR-02 `...bd282` / 0x0005 | Unknown | C3 |
| 2 | Write CCCD | `01 00` | CCCD of CHR-10 / 0x001F | Enable command-response notifications | C3 |
| 3 | Command | `07 91 01 01 00 00 00 00` | CHR-07 | Unknown | C3 |
| 4 | Flash read 0x40 @ 0x13000 | `02 91 01 04 00 08 00 00 40 7e 00 00 00 30 01 00` | CHR-07 | Device info/serial, VID/PID, colours | C3 |
| 5 | Command | `16 91 01 01 00 00 00 00` | CHR-07 | Unknown | C3 |
| 6-9 | (first pairing only) 0x15 subs 01, 04, 02, 03 | see §7 | CHR-07 | Pairing | C3 |
| 10 | Play connection sample | `0a 91 01 02 00 04 00 00 03 00 00 00` | CHR-07 | Soft click sample (id 3) | C3 |
| 11 | Set LED1 | `09 91 01 07 00 08 00 00 01 00 00 00 00 00 00 00` | CHR-07 | Player LED | C3 |
| 12 | Feature init | `0c 91 01 02 00 04 00 00 2f 00 00 00` | CHR-07 | Set mask 0x2F | C3 |
| 13-17 | Flash reads | length/address pairs: 0x40@0x13080, 0x40@0x130C0, 0x40@0x1FC040, 0x10@0x13040, 0x18@0x13100; form `02 91 01 04 00 08 00 00 <len> 7e 00 00 <addr LE>` | CHR-07 | Calibration | C3 |
| 18 | Command | `11 91 01 03 00 00 00 00` | CHR-07 | Unknown | C3 |
| 19 | Flash read 0x20 @ 0x13060 | same form | CHR-07 | Unknown data | C3 |
| 20 | Send vibration data | `0a 91 01 08 00 14 00 00 01 ff ff ff ff ff ff ff ff 35 00 46 00 00 00 00 00 00 00 00` | CHR-07 | Rumble parameters (format not fully understood) | C3 |
| 21 | Enable features | `0c 91 01 04 00 04 00 00 2f 00 00 00` | CHR-07 | Enable mask 0x2F | C3 |
| 22 | Write descriptor | `85 00` | DSC-02 (`679d5510-...`) / 0x0010 | Meaning NOT FOUND | C3/C4 |
| 23 | Write CCCD | `01 00` | CCCD of CHR-05 / 0x000F | Enable input notifications | C3 |

Validation for the whole sequence: PoC-BT-01 step 9 (Variant A). Evaluate necessity of steps 1, 3, 5, 18, 22 by omission tests.

### 8.2 Minimal sequences from third parties

| Variant | Source | Steps | Claim | Class |
|---|---|---|---|---|
| B1 | [JC] Joycon2forMac (Joy-Con 2) | Subscribe `...fd2` (0x000A); write without response to `...f005` (0x0014): `0c 91 01 02 00 04 00 00 ff 00 00 00`, then 500 ms later `0c 91 01 04 00 04 00 00 ff 00 00 00` (mask all, enable) | Works for input on Joy-Con 2; Pro verification NOT FOUND | C2 |
| B2 | [S2B] Switch2Bridge (Pro) | Connect without pairing; start notify on `...f9` (fallback `...f8`); read factory stick calibration and set LED via `...f005`/`...c765a961...` | README claims buttons+sticks work without any feature-enable command; independent verification NOT FOUND | C2 |
| C | [SDL] (USB, shipping) | `07 91 00 01 00 00 00 00`; `0c 91 00 02 00 04 00 00 27 ...`; `11 91 00 01 ...`; vibration data command; `0c 91 00 04 ... 27`; `01 91 00 0c ...`; `01 91 00 01 ...`; `08 91 00 02 00 04 00 00 01 00 00 00`; later `0c 91 00 04 00 04 00 00 23 00 00 00` for IMU | Reference only (USB transport) | C2 for USB, C3 for BLE applicability |

### 8.3 SwitchLink initialization state machine (design)

```mermaid
stateDiagram-v2
    [*] --> TransportReady: L3 notifies subscriptions active
    TransportReady --> ProbeFirmware: send firmware info (CMD-11)
    ProbeFirmware --> SelectPlan: response parsed or timeout
    SelectPlan --> RunPlan: plan from Firmware Compatibility Registry
    RunPlan --> ReadCalibration: plan steps complete
    ReadCalibration --> EnableFeatures: calibration blocks read and validated
    EnableFeatures --> EnableInput: feature mask applied
    EnableInput --> Ready: first valid input report counted
    ProbeFirmware --> Degraded: no response (continue with B-variant plan)
    RunPlan --> Recover: invalid/missing response
    Recover --> RunPlan: retry budget left
    Recover --> Failed: budget exhausted (SL-PR error)
    EnableInput --> Failed: no input report in time
    Ready --> [*]
```

The Firmware Compatibility Registry (SDD-001 component) maps `(firmware version, input characteristic UUID present, capability profile)` to an initialization plan. Entries are created only from PoC evidence.

---

## 9. Input Reports

### 9.1 Pro report 0x09 (characteristic `...f8`; no report ID on BLE; 0x3F = 63 bytes by offsets)

Source [ND] hid_reports.md, C3 unless stated. Offsets relative to the notification payload.

| ID | Offset | Len | Field | Type | Meaning | Class | Validation |
|---|---|---|---|---|---|---|---|
| IR-01 | 0x0 | 1 | Counter | u8 | +1 per report | C3 | PoC-BT-01 step 8 |
| IR-02 | 0x1 | 1 | Power info | bitfield | bit0 external power, bit1 charging, bits2-5 battery level 0-9, bits6-7 reserved | C3 | §9.4 |
| IR-03 | 0x2 | 3 | Buttons | 3 bytes | §9.2 | C2 (map agreed by [ND] and [S2B]) | PoC-BT-01 step 9 |
| IR-04 | 0x5 | 3 | Left stick, uncalibrated | two packed 12-bit | §9.3 | C2 | PoC-BT-01 step 9 |
| IR-05 | 0x8 | 3 | Right stick, uncalibrated | two packed 12-bit | §9.3 | C2 | PoC-BT-01 step 9 |
| IR-06 | 0xB | 1 | Unknown | u8 | 0x38 if feature bit 5 set else 0x30 | C3 | Observation |
| IR-07 | 0xC | 1 | NFC state | u8 | 0x00-0x07, 0 = idle | C3 | Not used |
| IR-08 | 0xD | 1 | Headset audio state | u8 | 0x07/0x0F headset, 0x05/0x0D headphones, 0 none | C3 | Not used |
| IR-09 | 0xE | 1 | Motion data length | u8 | Observed {0, 30, 40} | C3 | PoC-MO-01 |
| IR-10 | 0xF | 0x28 (40) | Motion data | bytes | Feature bit 2; "unknown packed format" | C3 / C4 for decoding | PoC-MO-01 |
| IR-11 | 0x37 | 8 | Reserved | bytes | Zero | C3 | n/a |

Payload length 63 is the documented layout size (0x37 + 8 = 0x3F). The notification length actually delivered by CoreBluetooth depends on the negotiated MTU (BLE-001 §9.2).

Header-length variation: the `...f9` variant (firmware >= 2.0.0) shares fields up to offset 0xC, then has the audio length byte (0x32) at 0xE and audio bytes from 0xF, with the motion data length at 0x41 (C3). The parser must therefore be selected by characteristic (BLE-001 §6.4) and, where possible, validated by length; SwitchLink does not support the audio fields.

### 9.2 Button bitmap (report 0x09, bytes at offsets 0x2..0x4)

C2: the masks are given by [ND] and are confirmed by [S2B] code which reads from report offsets 2..4 with identical masks. Consumers: [INP-001](../04-Subsystems/INP-001-Input-Engine-Specification.md) names every control.

| Byte (offset) | Bit mask | Control | Class |
|---|---|---|---|
| Byte 0 (0x2) | 0x80 | R stick click (R3) | C2 |
| | 0x40 | Plus | C2 |
| | 0x20 | ZR | C2 |
| | 0x10 | R | C2 |
| | 0x08 | X | C2 |
| | 0x04 | Y | C2 |
| | 0x02 | A | C2 |
| | 0x01 | B | C2 |
| Byte 1 (0x3) | 0x80 | L stick click (L3) | C2 |
| | 0x40 | Minus | C2 |
| | 0x20 | ZL | C2 |
| | 0x10 | L | C2 |
| | 0x08 | D-pad Up | C2 |
| | 0x04 | D-pad Left | C2 |
| | 0x02 | D-pad Right | C2 |
| | 0x01 | D-pad Down | C2 |
| Byte 2 (0x4) | 0x10 | C button | C2 |
| | 0x08 | GL | C2 |
| | 0x04 | GR | C2 |
| | 0x02 | Capture | C2 |
| | 0x01 | Home | C2 |

Note on contradiction C4/C5: report 0x05 uses a different bit order (§9.5). Masks must never be reused across reports. The Pro has the buttons A B X Y L R ZL ZR Plus Minus Home Capture L3 R3 and the D-pad required by the SRS; the extra bits (C, GL, GR) are documented but are physically additional controls whose presence on the Pro hardware revision is to be verified (C4 for "present on this model"): they are exposed as extra inputs in INP-001 only if the PoC shows they change.

Sticks are 12-bit analog values, not buttons; ZL/ZR are digital bits in this report (analog trigger values are NOT FOUND for the Pro; the GameCube controller has separate trigger bytes in report 0x05 at 0x3C/0x3D, C3, not applicable).

### 9.3 Stick packing and ranges

| ID | Datum | Definition | Class | Validation |
|---|---|---|---|---|
| STK-01 | Packing | 3 bytes b0,b1,b2 yield x = b0 OR ((b1 AND 0x0F) shifted left 8); y = (b1 shifted right 4) OR (b2 shifted left 4) | C2 ([S2B] code and [SDL] calibration parse identical) | PoC-BT-01 step 9 |
| STK-02 | Range | 0..4095 nominal, centre near 2048 | C2 | PoC-BT-01 step 9 |
| STK-03 | Plausibility ranges used by [S2B] for calibration | centre 1200..2900, travel 600..2048 | C2 (single project's heuristic) | Compare against measured calibration |
| STK-04 | Left/right assignment | Left at offset 0x5, right at 0x8 in report 0x09 | C2 | PoC-BT-01 step 9 |
| STK-05 | Dead-zone / gate values | NOT FOUND (N-009) | C4 | Measure |

Normalization after calibration (STK-06, C2): `(raw - neutral) / (max or min)` using the calibration block (§10.2).

### 9.4 Battery

| ID | Datum | Definition | Class | Validation |
|---|---|---|---|---|
| BAT-01 | Power info byte (IR-02) | bit0 external power, bit1 charging, bits2-5 level 0..9 | C3 | PoC-BT-01 step 9 under charge/discharge |
| BAT-02 | Voltage (command 0x0B sub 0x03) | Response data u16 mV plus 2 unknown bytes; sample `a5 0e 00 00` = 3749 mV | C3 | PoC-BT-01 step 9 |
| BAT-03 | Charge status (command 0x0B sub 0x04) | Sample `34 00 83 00`; semantics unknown | C3 / C4 | Observation |
| BAT-04 | Voltage in report 0x05 | u16 mV at offset 0x1F; charging state/rate byte at 0x21 (settles around 0x34; 0x20 full); battery current u16 at 0x22 (feature bit 5) | C3 | Only if report 0x05 is used |
| BAT-05 | Percentage mapping | NOT FOUND (N-007). The level scale 0..9 and mV exist; no percent conversion | C4 | Characterize discharge curve |

FR-DV-001/002 present "battery level (0-9 nibble)" and charging flags as documented, and show a percentage only if later validated; the UI must label unvalidated values accordingly.

### 9.5 Common report 0x05 (characteristic `...fd2`; 63 bytes)

Source [ND] hid_reports.md, C3. Not the primary report for the Pro; kept as fallback (degraded mode).

| Offset | Len | Field | Note |
|---|---|---|---|
| 0x0 | 4 | Counter (u32) | |
| 0x4 | 4 | Buttons | byte0: ZR 0x80, R 0x40, SL-R 0x20, SR-R 0x10, A 0x08, B 0x04, X 0x02, Y 0x01; byte1: C 0x40, Capture 0x20, Home 0x10, L-stick 0x08, R-stick 0x04, Plus 0x02, Minus 0x01; byte2: ZL 0x80, L 0x40, SL-L 0x20, SR-L 0x10, Left 0x08, Right 0x04, Up 0x02, Down 0x01; byte3: Headset 0x10, GL 0x02, GR 0x01 |
| 0x8 | 2 | Unknown | |
| 0xA | 3 | Left stick | packed 12-bit |
| 0xD | 3 | Right stick | packed 12-bit |
| 0x10 | 8 | Mouse | Joy-Con |
| 0x19 | 6 | Magnetometer | bit 7 |
| 0x1F | 2 | Battery voltage u16 mV | |
| 0x21 | 1 | Charging state/rate | settles ~0x34; 0x20 full |
| 0x22 | 2 | Battery current | feature bit 5 |
| 0x2A | 0x12 | Motion | §9.6; feature bit 2 |
| 0x3C / 0x3D | 1 / 1 | GameCube triggers | Not applicable |

Contradiction C4/C5: the face-button order in byte0 here (A 0x08, B 0x04, X 0x02, Y 0x01) differs from report 0x09 (X 0x08, Y 0x04, A 0x02, B 0x01) and the two are not obviously the same physical mapping. The 0x09 map is the one confirmed by [S2B]. Do not reuse masks.

### 9.6 Motion (IMU)

Two documented layouts; neither is verified.

| ID | Datum | Definition | Evidence | Src | Class | Validation |
|---|---|---|---|---|---|---|
| IMU-01 | Report 0x05 motion block | 0x12 bytes at 0x2A: timestamp u32 (microseconds); temperature i16 (deviation from 25 C, 1/126.9 C per LSB per doc); accelerometer xyz i16 at +6; gyroscope xyz i16 at +0xC; magnetometer i16 x3 at 0.15 uT per LSB | [ND] | [ND] | C3 | PoC-MO-01 |
| IMU-02 | Accelerometer scale | Full-scale +-8 g, 8.0 / 32767 g per LSB (report 0x05); [SDL] uses 8 g / INT16_MAX | [ND],[SDL] | | C3 (agreement of [SDL]: C2 on scale) | PoC-MO-01 |
| IMU-03 | Gyroscope scale | Full-scale +-2000 dps, 2000/32767 dps per LSB (report 0x05); [SDL] full scale ~34.8 rad/s (1994 dps ~ 2000 dps) | [ND],[SDL] | | C3 (SDL agreement: C2 on scale) | PoC-MO-01 |
| IMU-04 | Report 0x09 motion block | 0x28 bytes at 0xF; "unknown packed format"; length byte observed in {0, 30, 40} | [ND] | | C3 | PoC-MO-01 |
| IMU-05 | SDL decoding of the 0x28 block (USB) | Packed quaternion using a 0x1FFFFFF bit-field; accelerometer int32 scaled 8 g / INT32_MAX; angular rate derived from quaternion differences | [SDL] approx. lines 1574-1680 | [SDL] | C3 for BLE applicability (USB-only code) | PoC-MO-01 |
| IMU-06 | Timestamp unit | Not reliably microseconds; [SDL] probes (1000 vs other) and selects a gyro coefficient 34.8 or 40.0 | [ND],[SDL] | | C3 | PoC-MO-01 |
| IMU-07 | BLE report 0x09 motion packing | NOT FOUND in [ND] (N-005) | | | C4 | PoC-MO-01 |
| IMU-08 | Bias values | Gyro bias floats at flash 0x13040 (+4,+8,+12), accelerometer bias floats at 0x13100 (+12,+16,+20), 3 x f32 LE each ([SDL]) | [SDL] | | C3 | PoC-MO-01 |
| IMU-09 | User motion calibration | Flash 0x1FC000, 0x40 bytes; format NOT FOUND (N-006) | [ND] | | C4 | PoC-MO-01 |

SwitchLink treats the motion data as a "raw block with unknown packing" until PoC-MO-01 resolves it; [MOT-001](../04-Subsystems/MOT-001-Motion-Engine-Specification.md) implements the processing pipeline conditional on that outcome and defines fallbacks (e.g. report 0x05 layout if accessible).

---

## 10. Calibration and Flash Map

### 10.1 Read command

Flash read via command 0x02 sub 0x04 (C3 [ND]; parse class C2 via [SDL] and [S2B]). Request data: `<len> 7E 00 00 <address u32 LE>`; the response data: `<len> 00 00 00 <address LE> <data>`; maximum length 0x4F over BLE. Responses come over CHR-09 / CHR-10. Flash writes below 0x1F5000 are rejected with status 0x81 (C3); SwitchLink issues no flash writes.

### 10.2 Memory regions

| ID | Address | Length | Content | Src | Class | Validation |
|---|---|---|---|---|---|---|
| FL-01 | 0x13000 | 0x2 + 0x10 | Serial: 16 ASCII bytes at 0x13002 | [ND] | C3 | PoC-BT-01 step 9 |
| FL-02 | 0x13012 / 0x13014 | 2 / 2 | VID / PID | [ND] | C3 | PoC-BT-01 step 9 |
| FL-03 | 0x13019.. | 3 each | Colours: body, button, highlight, grip (RGB) | [ND] | C3 | Cosmetic |
| FL-04 | 0x13040 | 0x10 | Floats; gyro bias at +4, +8, +12 (3 x f32 LE) | [SDL] | C3 | PoC-MO-01 |
| FL-05 | 0x13080 | 0x28 | Unknown; left stick calibration at 0x130A8 (9 bytes) | [ND] | C3 | PoC-BT-01 step 9 |
| FL-06 | 0x130C0 | 0x28 | Unknown; right stick calibration at 0x130E8 (9 bytes) | [ND] | C3 | PoC-BT-01 step 9 |
| FL-07 | 0x13100 | 0x18 | Accelerometer bias at +12, +16, +20 (3 x f32) | [SDL] | C3 | PoC-MO-01 |
| FL-08 | 0x13140 | 2 | GameCube trigger zero values | [SDL] | C3 | Not applicable |
| FL-09 | 0x1FA000 | 0x1000 | Pairing info | [ND] | C3 | Not accessed |
| FL-10 | 0x1FC000 | 0x40 | User motion calibration (format NOT FOUND) | [ND] | C4 | PoC-MO-01 |
| FL-11 | 0x1FC040 | 0xB | User left stick calibration; [SDL]: valid iff bytes[0..1] = `b2 a1`, then 9-byte block at +2 | [ND],[SDL] | C3 | PoC-BT-01 step 9 |
| FL-12 | 0x1FC060 per [ND] / 0x1FC080 per [SDL] | 0xB | User right stick calibration (address disputed, C6) | [ND],[SDL] | C3 / C4 | PoC-BT-01 step 9 |

### 10.3 Stick calibration block (9 bytes)

Per [S2B] code and [SDL] (C2, two independent implementations agree): neutral (x,y), max (x,y), min (x,y); each pair packed as two 12-bit values (same 3-byte packing as STK-01). Normalization `(raw - neutral)/(max or min)`. [S2B] treats block[3:6] as the positive travel and [6:9] as the negative travel, magnitudes relative to centre; [SDL] does the same. Plausibility ranges as STK-03.

Resolution rules (design): prefer user calibration if the magic `b2 a1` is present and values plausible; otherwise use factory calibration; otherwise fall back to a nominal range 0..4095 with centre 2048, flagged "uncalibrated" in the UI. Right-stick user calibration address is chosen by probing both candidate addresses (C6) in PoC; the registry stores whichever is validated.

---

## 11. Rumble and HD Haptics

### 11.1 Output channel

| ID | Datum | Definition | Src | Class | Validation |
|---|---|---|---|---|---|
| RM-01 | Output report 0x02 on CHR-06 (UUID `cc483f51-...05`, handle 0x0012) | byte 0 report ID (`00` on BLE); bytes 0x1..0x10 left LRA data (16 bytes); bytes 0x11..0x20 right LRA data (16 bytes); 0x21.. 9 reserved bytes (total 0x2A) | [ND] | C3 | PoC-HA-01 |
| RM-02 | Same two 16-byte blocks in front of a command on CHR-08 (0x0016) | Pro: 0x21 bytes of rumble then the command (report ID `00` first) | [ND] | C3 | PoC-HA-01 |
| RM-03 | 16-byte packed HD rumble data format over BLE | NOT FOUND in [ND] (N-004) | [ND] | C4 | PoC-HA-01 |
| RM-04 | Frequency/amplitude tables and LRA resonant frequency | NOT FOUND (N-008) | n/a | C4 | PoC-HA-01 |

### 11.2 SDL USB format (applicability to BLE is C3 / C4)

[SDL] sends a USB rumble output report 0x02 of length 64: byte 0 = 0x02; byte 1 = 0x50 OR (sequence AND 0xF); bytes 2-6 a 5-byte HD rumble encoded in Switch-1 style:

| Byte | Formula |
|---|---|
| b0 | `hf AND 0xFF` |
| b1 | `((ha >> 4) AND 0xFC) OR ((hf >> 8) AND 3)` |
| b2 | `(ha >> 12) OR (lf << 4)` |
| b3 | `(la AND 0xC0) OR ((lf >> 4) AND 0x3F)` |
| b4 | `la >> 8` |

(hf high frequency, ha high amplitude, lf low frequency, la low amplitude.) Defaults: hi_freq 0x187, lo_freq 0x112, amplitude cap 29000/65535 ("can get so strong it might be dangerous" per the source comment); send interval 12 ms. Applicability to BLE: C3. This is a Joy-Con single-LRA logic path for report 0x01 as well. Design consequence: [HAP-001](../04-Subsystems/HAP-001-Haptics-Engine-Specification.md) defines an abstract haptic effect model that is independent of this encoding, and an encoder plug-in per validated format. Amplitude capping is mandatory until validated.

### 11.3 Sample playback (low-cost alternative)

Command 0x0A sub 0x02, data `<id> 00 00 00`, IDs (C3): 0 silence; 1 low buzz about 1 s; 2 search tone; 3 soft click (connection); 4 low-battery?; 5 stronger click; 6/7 short beeps. The Pro init plays id 3. Sample IDs may serve as the fallback "Click" effect if HD rumble is not achievable (decision pending PoC-HA-01).

---

## 12. Contradictions Register

Numbering reused from the research notes (C1..C10). Status as of this revision: none resolved.

| ID | Contradiction | Sides | Impact | Working rule | Resolution method | Status |
|---|---|---|---|---|---|---|
| C1 | Company ID in advertisement | 0x0553 ([ND] capture, wire `53 05`) vs 0x057E ([S2B] accepts both "depending on firmware") | Device identification | Primary key 0x0553; fallback 0x057E plus PID `69 20`; log variant | PoC-BT-01 step 2 | Open |
| C2 | Which UUID streams input 0x09 | `...f8` @0x000E ([ND]; factory fw) vs `...f9` @0x002E ([S2B] default; fw >= 2.0.0) | Subscription | Runtime selection (BLE-001 §6.4) | PoC-BT-01 step 7 | Open |
| C3 | Handles are from one firmware; GA range overlaps Nintendo service; +8 shift only in prose | [ND] table vs prose | Handle use | Do not use handles | PoC-BT-01 step 4 | Open |
| C4/C5 | Face-button layout differs between report 0x05 (A 0x08, B 0x04, X 0x02, Y 0x01) and 0x09 (X 0x08, Y 0x04, A 0x02, B 0x01); [S2B] confirms 0x09 | Within [ND] and [S2B] | Button mapping | Per-report masks only; use 0x09 | Hardware button-press test (TC-IN-001) | Open |
| C6 | User stick calibration locations: [ND] 0x1FC040 and 0x1FC060 vs [SDL] 0x1FC040 and 0x1FC080 with magic `b2 a1`; [ND] write example shows `b2 a1` at 0x1FC040 | [ND] vs [SDL] | Calibration | Probe both addresses; trust magic | PoC-BT-01 step 9 | Open |
| C7 | Command header byte 2 transport 0x01 BLE and length byte semantic ([ND]) vs 0x00 and fixed 0x08 sent by [S2B]/[SDL] yet accepted; ACK parsing ignores value 0x78 vs 0xF8 | [ND] vs [S2B]/[SDL] | Command encoding | Send documented values, parse tolerantly | PoC-BT-01 step 9 | Open |
| C8 | Pairing key byte order: table says reverse; code and samples use same order; Pro trace shows response-like frame as request | Within [ND] | Pairing (not in 1.0) | Not implemented | Hardware test if pairing is ever pursued | Open |
| C9 | Firmware-info sample decodes as Joy-Con R (type 0x01) while shown generically | Within [ND] | Identity gate | No hard gating on type byte | PoC-BT-01 step 9 | Open |
| C10 | Switch Brew wiki Pro Controller page (search snippet only, not opened) says protocol "expected to be extremely similar to Switch 1" vs [ND] (BLE, custom GATT, new framing) | Wiki snippet vs [ND] | Do not use | Not used | n/a | Dismissed, unopened source |

---

## 13. Firmware Differences and Safety

| ID | Datum | Evidence | Class | Handling |
|---|---|---|---|---|
| FW-01 | Pro firmware >= 2.0.0 adds headset audio attributes (CHR-14, CHR-15, CHR-16) and shifts later handles by +8 | [ND] | C3 | Discover by UUID; ignore audio |
| FW-02 | Input characteristic `...f9` carries 0x09 fields plus 0x34 audio bytes: audio length byte 0x32 at 0xE, data at 0xF, motion length at 0x41 | [ND] | C3 | Separate parser variant |
| FW-03 | Some units lack `...f9` entirely (AU-market unit, [S2B] issue 15) | [S2B] | C3 | Fallback to `...f8` |
| FW-04 | Bluetooth patch and DSP versions available via command 0x10 | [ND] | C3 | Recorded in session info |
| FW-05 | Early firmware can be bricked by a bad 0x0D command; Joy-Con fw 1.0.22 added safeguards | [ND] | C3 | SwitchLink never sends 0x0D |
| FW-06 | Motion timestamp may not be microseconds on some units | [ND],[SDL] | C3 | Probe |
| FW-07 | Feature mask differs by controller type and trace (Pro 0x2F; SDL 0x27/0x23; [JC] 0xFF) | [ND],[SDL],[JC] | C3 | Registry entry per firmware |

Safety constraints for SwitchLink (design): reads only (flash sub 4), LED, sample vibration, battery/firmware info, feature select. Prohibited by default: command 0x02 sub 1..3 and 5, 0x0D, 0x15, 0x03 sub 0x07/0x09 (pairing record), 0x06. Enabling any prohibited command requires an ADR and a per-command risk acceptance in [RISK-001](../07-Operations/RISK-001-Risk-Register.md).

---

## 14. NOT FOUND / Pending Hardware Validation Register

All entries are class C4 unless noted. "Owner PoC" names the activity that can close the item.

| ID | Item | Why it matters | Owner PoC | Impact on |
|---|---|---|---|---|
| N-001 | Exact advertised local name; scan-response content | Identification, UI naming | PoC-BT-01 | FR-BT-002 |
| N-002 | Service UUIDs in the advertisement (none documented) | Filtered scanning | PoC-BT-01 | FR-BT-001 |
| N-003 | GAP Device Name and Appearance values | UI naming | PoC-BT-01 | FR-DV-003 |
| N-004 | 16-byte packed HD rumble format over BLE; applicability of SDL's 5-byte format | HD rumble | PoC-HA-01 | FR-HA-001..002 |
| N-005 | BLE report 0x09 motion block packing (28/30/40 length meanings) | Motion | PoC-MO-01 | FR-MO-001..002 |
| N-006 | Official gyro/accelerometer calibration format at 0x1FC000 | Motion calibration | PoC-MO-01 | FR-MO-003..004 |
| N-007 | Battery percentage mapping beyond level 0-9 and mV | Battery display | PoC-BT-01 | FR-DV-001 |
| N-008 | Haptic frequency/amplitude tables; LRA resonant frequency | Haptic quality and safety | PoC-HA-01 | FR-HA-003..004 |
| N-009 | Stick dead-zone and gate values | Input defaults | PoC-BT-01 | FR-IN-005 |
| N-010 | Meaning of write `01 00` to CHR-02, `85 00` to DSC-02, commands 0x07, 0x16, 0x11, "Set report rate" descriptor | Minimal init | PoC-BT-01 | FR-PR-001 |
| N-011 | Link-layer encryption / bonding on macOS reconnect; whether CoreBluetooth triggers SMP | Security, reconnect | PoC-BT-01 | FR-BT-009 |
| N-012 | Whether the controller keeps feature masks, LED state, notification state after link loss | Recovery | PoC-BT-01 | FR-PR-010 |
| N-013 | Analog trigger values on Pro (ZL/ZR appear digital) | INP | PoC-BT-01 | FR-IN-003 |
| N-014 | Whether C / GL / GR bits on the Pro change on a physical press | INP | PoC-BT-01 | FR-IN-001 |
| N-015 | Whether the controller advertises to a non-console host after prior console pairing | Reconnect | PoC-BT-01 | FR-BT-009 |
| N-016 | Hardware verification of anything (class C1) | All | PoC-BT-01 and others | All |
| N-017 | Unopened/unverified references: bitaxislabs nintendo-switch-2-controllers-for-web, Switch2BLE, kennethreitz fork, BlueRetro issue 1249, Linux hid-switch2 driver (seen only in search/comments; one claims all four controller types verified, unconfirmed); AUR page blocked; switchbrew page not opened | May accelerate validation | Literature follow-up | RISK-001 |

---

## 15. Licensing and Attribution Note

- [ND] (ndeadly/switch2_controller_research): no license file in the tree (all md, captures, tools). Treat as "all rights reserved". SwitchLink cites facts and URLs, expresses the specification in its own words and structure, and does not copy documents, captures or tools into the product. Raw byte sequences needed to operate the device are functional facts; nonetheless legal review is recommended before shipping any data file mirroring a source table ([RISK-001](../07-Operations/RISK-001-Risk-Register.md), legal risk).
- [S2B] and [JC]: MIT licence; attribution required if code is ever incorporated. SwitchLink is clean-room and does not incorporate their code.
- [SDL]: zlib licence; SDL code is a reference only.
- Trademark: "Nintendo", "Switch" and "Pro Controller" are third-party trademarks; SwitchLink is not affiliated. Naming rules for UI and distribution in [REL-001](../07-Operations/REL-001-Release-and-Distribution.md).
- Samples of pairing keys in sources are not reproduced here.

---

## 16. Requirement Mapping (FR-PR-*)

| Requirement | Satisfied by | Notes |
|---|---|---|
| FR-PR-001 init protocol | §8 | Plan from registry |
| FR-PR-002 manage commands | §6 | Serialized dispatcher |
| FR-PR-003 interpret responses | §6.1, §6.5, §10 | Tolerant parsing |
| FR-PR-004 process input reports | §9 | |
| FR-PR-005 validate packets | §9.1 (length, counter), §6.1 (header) | Parser rules in API-001 |
| FR-PR-006 detect invalid packets | §9.1, §6.2 | Error SL-PR-xxx per API-001 |
| FR-PR-007 manage timeouts | §6.2 | Parameters in BLE-001 §10 / API-001 |
| FR-PR-008 manage protocol versions | §13 | Registry |
| FR-PR-009 firmware differences | §13 | |
| FR-PR-010 recover inconsistent states | §8.3 | Recover state |

Test cases follow the TC-PR-nnn rule ([TST-001](../06-Engineering/TST-001-Testing-Strategy.md)); protocol-level tests use recorded traffic fixtures created from PoC captures, never synthetic bytes invented without a source.

---

## 17. Parser Design Principles (non-normative)

1. All parsers are total functions: any byte sequence yields either a typed value or a typed error (no crashes, no traps).
2. Length checks come first: report 0x09 must be at least 0x3F bytes (63) on `...f8`; other lengths are routed to the characteristic-specific parser or rejected.
3. Counter checks: u8 wraparound; a repeated counter means a duplicate; a gap larger than one means loss (statistics, not errors).
4. Reserved/unknown fields are preserved in the "raw" side channel for diagnostics but never interpreted.
5. Version-sensitive behavior is isolated in registry entries, not scattered conditionals.

---

## 18. PoC-BT-01 Hardware Observations (class C1, single unit)

Source: `switchlink-poc` runs on one Switch 2 Pro Controller (firmware version not yet read), CoreBluetooth on macOS, input characteristic `...f9`, **no initialization command sent**. Raw findings and method: `research/poc-bt-01-report.md`. Class C1 here means "observed on this unit"; promotion of the tables above to C1 for other units/firmware needs more units. Button order below was matched to a scripted press sequence, not to a labelled recording, but all 18 matches agree with the documented masks, which is the strength of the evidence.

| ID | Observation | Compared with | Result |
|---|---|---|---|
| HW-01 | Advertisement manufacturer data is 26 bytes, constant: `53 05 01 00 03 7e 05 69 20 00 01 00 00 00 00 00 00 00 0f 00 00 00 00 00 00 00`; company ID bytes `53 05` = 0x0553, VID 0x057E at bytes 5-6, PID 0x2069 at bytes 7-8; no local name in the advertisement | §4, Contradiction C1 | Confirms 0x0553 as the company ID CoreBluetooth reports on this unit; offsets of VID/PID confirmed |
| HW-02 | Connection and full GATT discovery succeed without a pairing prompt or disconnect; both `...f8` and `...f9` exist; the 14 + 3 characteristics and their properties match §5.2 | §5, §7 | Confirmed for this unit |
| HW-03 | With zero commands written, `...f9` notifies immediately | §8, SEC-P-03 | Input streaming without initialization or pairing works on this unit |
| HW-04 | `...f9` notifications are 112 bytes (constant over more than 6000 reports in four runs) | §9.1 (63 assumed for `...f8`) | Parser for `...f9` must expect 112 bytes; `...f8` length not yet measured |
| HW-05 | Cadence about 33.2 reports/s: median 30.0 ms between reports, P95 30.5-30.9 ms, P99 about 32 ms, max 60-120 ms | PERF-001 | Input rate is about 33 Hz, which bounds latency for NFR-004/005 |
| HW-06 | Counter at offset 0 increments by 1 with no gaps across 1590 and 3078 consecutive reports (two captures, close range) | IR-01 | Confirmed |
| HW-07 | Button bits at offsets 0x2..0x4: all 18 controls A B X Y L R ZL ZR Plus Minus Home Capture L3 R3 and the four D-pad directions toggled exactly the masks in §9.2; reproduced in two independent captures. Byte 0x4 bit 0x08 (documented GL) also appeared once | §9.2 | Confirmed; GL not yet confirmed because the pressed control was not recorded |
| HW-08 | Sticks: left packed at offset 0x5, right at 0x8, 12-bit as in STK-01; observed ranges roughly 350..3780 (left x), 550..3770 (left y), 400..3780 (right) at the extremes; rest values near (2030, 2250) left and (2215, 2065) right | §9.3 | Packing and assignment confirmed; the rest position is not 2048, so calibration is required (FR-IN-004) |
| HW-09 | Offset 0x1 held 0x17 in one session and 0x1b in another, constant within each | IR-02 | Consistent with bits 0-1 set and level nibble 5 then 6; whether the controller was charging is not recorded; discharge capture pending |
| HW-10 | Without feature enable, bytes from offset 0xB onward stay constant (`0x30` at 0xB, zeros elsewhere); no IMU data | IR-06..IR-10 | Motion needs the feature-select commands (PoC-MO-01) |
| HW-11 | Write-without-response capacity read at connect time was 20 bytes; a re-read about 2 s later returned 509 bytes (the first value predates the MTU exchange) | BLE-001 §9.2 | Combined rumble/command writes of tens of bytes fit; SL-BT-010 is not expected on this unit; always re-read after connect |
| HW-12 | `--init pro` (feature select 0x0C: set mask 0x2F, then enable mask 0x2F, written 500 ms apart to `...f005`, write without response) was accepted: each command was answered on `...c765a961...` (response channel 1) with `0c 01 01 <sub> 10 78 00 00 00 00 00 00`; the response header matches FRM-01..06 (direction 0x01, transport 0x01, ACK 0x78) and nothing arrived on response channel 2 | §6.1, §6.4, C7 | Command framing and transport byte 0x01 confirmed on BLE; ACK 0x78 confirmed; commands reach the controller from CoreBluetooth |
| HW-13 | After the enable command, offset 0xB changed from 0x30 to 0x38 within about 0.6 s (20 reports); no other offset beyond 0xB ever changed | IR-06 | Confirms IR-06 ("0x38 if feature bit 5 set") on this unit |
| HW-14 | With mask 0x2F (includes the IMU bit 0x04) and the controller moved in the air for about 60 s, bytes 0xC..0x6F of the 112-byte `...f9` report stayed constant: motion length byte (0xE and 0x41) stayed 0 and no motion data appeared (2098 reports) | IR-09, IR-10, IMU-04, FW-02 | The IMU block is NOT delivered on `...f9` with this mask on this unit. Next hypothesis to test: motion arrives on another characteristic (`...fd2` common report 0x05 at 0x2A, IMU-01) or needs another mask/command (PoC-MO-01) |
| HW-15 | With `--init pro --extra fd2,f8` the manager subscribed to `...f9`, `...fd2` and `...f8` plus both response channels; `transportReady` was reached only after every subscription was confirmed, so all three input characteristics accept notifications. Over about 63 s (2108 reports on `f9`) `...fd2` and `...f8` delivered zero notifications | BLE-001 §6.4, §8.2; PRO-001 §5.3 | The controller streams input on one characteristic at a time on this unit/firmware; `fd2` and `f8` are silent even after feature select. The motion data hypothesis "IMU is on `fd2`" is not supported. The capture does not prove the controller was moved; only small stick and one button changes appear in `f9` |
| HW-16 | In the SwitchLink app (Input Tester) on the same unit, every button was detected, including GL, GR and C (previously the GL bit had appeared once in a capture and was unconfirmed). The left and right sticks move up when pushed up with the raw Y value interpreted as +Y up and no flip (`flipWireY` false). Reported by the user after a manual session; no capture file kept. | C1 (one unit, manual observation) |
| HW-17 | `--init pro --extra fde,d3bd` (45 s, feature mask 0x2F, controller moved after 5 s per the script): both extra characteristics subscribed and produced **no notifications**; the only responses were the two 0x0C ACKs on `...c765a961`. `f9` delivered 1642 reports of 112 B at median 30.0 ms (P95 31.0 ms, max gap 90 ms), motion length byte 0, bytes 0xC..0x6F constant (indicator 0x30 then 0x38 after feature select), only stick noise varying. The IMU is therefore not on `f9` with mask 0x2F nor on `fde`/`d3bd` in this state. Limitation: the PoC `--log-all` rows do not record the channel, but any `fde`/`d3bd` data would have been logged as a `response` row, and there were none. | C1 (one unit) |
| HW-18 | Feature mask 0x23 (`--init mask --mask 23`, set then enable, both ACKed like 0x2F: `0c 01 01 02/04 10 78 ...`): two runs, interrupted by the user after 23.4 s (768 reports) and 10.0 s (334 reports). `f9` stays 112 B, indicator 0x38, motion length byte 0, bytes 0xC..0x6F constant; only counter, buttons (byte 4 took values 0x04 and 0x08, consistent with the GR and GL bits) and sticks varied. Mask 0x23 therefore does not enable IMU data on `f9` either, for as much movement as was applied in the shorter runs (the amount of movement was not recorded). | C1 (one unit, short runs) |
| HW-19 | Feature mask 0x27 (full 45 s run, 1607 reports over 49.2 s of host time including connect; median gap 30.0 ms, P95 32.0 ms, max 88 ms): both writes ACKed as before. `f9` stayed 112 B with motion length byte 0 and bytes 0xC..0x6F constant (indicator 0x30 then 0x38). No IMU data with 0x27 either. | C1 (one unit) |
| HW-20 | Feature mask 0xFF (`--init joycon2`): two runs of about 21 s (684 reports) and 20 s (648 reports), both stopped by the user before the 45 s limit. Both 0x0C writes ACKed (`0c 01 01 02/04 10 78 ...`). `f9` unchanged: 112 B, motion length byte 0, bytes 0xC..0x6F constant. **Summary of HW-14, HW-17..HW-20: with feature masks 0x2F, 0x23, 0x27 and 0xFF and with `fd2`, `f8`, `fde`, `d3bd` subscribed, no IMU data was observed on this unit.** Open: whether the IMU needs commands beyond feature select, or a different report channel, or was not excited by the movement applied (not recorded). | C1 (one unit) |
| HW-21 | First hardware test of the Protocol Engine (`switchlink-poc engine`, 20 s, input-only plan, firmware probe on): command 0x10 sub 0x01 (read only) was answered and decoded: raw response payload `02 01 0b 02 0c 00 00 00 00 02 03 00`, parsed as firmware **2.1.11**, type 2 (parse per PRO-001 §8; the meaning of the remaining bytes is not verified). State reached `ready`, no timeouts, 708 reports parsed, 0 invalid, 0 lost, 0 duplicates. Byte 1 battery level read 8 this time (5 to 6 in earlier captures, unit state differs). Rest sticks about L (2027, 2255) and R (2249, 2081). This is the first command other than 0x0C that the unit has answered, so the command channel accepts the documented read command. | C1 (one unit) |
| HW-22 | PoC-MO-01 stage A (approved read-only and low-risk commands) on firmware 2.1.11, in console order (battery, click, LED 1, set mask 0x2F, flash reads, enable 0x2F). **Every command was answered** with ACK 0x78 and response byte 4 = 0x10: battery voltage `71 0e 00 00` = 3697 mV (u16 LE, BAT-02 confirmed); charge status `00 00 03 00` (semantics unknown); sample click and LED 1 (empty data); feature select set/enable `00 00 00 00`. The click and LED took effect (user-observed). | C1 (one unit) |
| HW-23 | Flash read response layout confirmed: data = `<len> 00 00 00 <address u32 LE> <len bytes>` (so response data length = len + 8). FL-01/02: block 0x13000 holds a 16-byte ASCII serial at +2 (**not recorded here, device identifier**), VID 0x057E and PID 0x2069 at +0x12 and +0x14 (little endian, `7e 05 69 20`), and four RGB colours at +0x19 (body 23 23 23, buttons a0 a0 a0, highlight e6 e6 e6, grips 32 32 32 on this unit). FL-04 gyro bias block (0x13040): payload `22 02 e8 41 | 1f f1 18 bc | b5 4c 0f bb | 80 40 4c bc`: first f32 = 29.0 (probably a temperature in C), then three f32 LE biases -0.00930, -0.00220, -0.01245. FL-07 accelerometer bias (0x13100): f32 LE at +12, +16, +20 = -0.1448, 0.2032, 10.006. Blocks 0x13080 and 0x130C0 carry the same prefix pattern; block 0x13060 and the user calibration at 0x1FC040 are all 0xFF (no user calibration stored, so the magic `b2 a1` is absent). | C1 (one unit) |
| HW-24 | Factory stick calibration (FL-05/FL-06), 9-byte block at +0x28 of 0x13080 (left, `db 17 8a 8e 56 5e 3a 56 65`) and of 0x130C0 (right, `83 c8 82 0e b6 62 13 66 63`), decoded with the 12-bit packing of STK-01 as neutral, max, min pairs: left neutral (2011, 2209), max (1678, 1509), min (1594, 1621); right neutral (2179, 2092), max (1550, 1579), min (1555, 1590). Compared with measured rest positions (left about (2027, 2255), right about (2249, 2081)) the factory neutral differs by up to 70 counts, and the factory travel (about 1500 to 1680) matches the real reach of the sticks (about 0.84 of 2047). Plausible on all counts; the max/min order (above/below centre) follows [S2B] and [SDL] and is not independently verified. | C1 (one unit) |
| HW-25 | Motion with the console order (set mask, flash reads, enable) and feature mask 0x2F: 1067 reports over a 30 s window with the user shaking the controller after 5 s: motion length byte stayed 0 and no byte from 0xC to 0x6F changed. **The IMU does not appear even after the reads and in console order.** The controller does hold IMU calibration (HW-23), so the hardware is present; what enables the data stream remains unknown. Remaining candidates: the unknown console commands (0x07, 0x16, 0x11), the characteristic write `01 00` at step 1, the descriptor write `85 00` at step 22, or vibration data at step 20 (stages B and C of research/imu-enable-command-review.md, not approved). | C1 (one unit) |
| HW-26 | The SwitchLink app (commit `eccb621`) read the factory stick calibration at connect on the test unit and applied it: the user reported that all three checks passed (status shows the factory source, sticks rest near zero without the wizard, no calibration error in the log). Manual observation, no capture kept. | C1 (one unit, manual) |

Contradictions affected: C1 (company ID) resolved for this unit as 0x0553.

## Sources

| # | Source | URL |
|---|---|---|
| S1 | ndeadly/switch2_controller_research | https://github.com/ndeadly/switch2_controller_research |
| S2 | Raw files (README.md, bluetooth_interface.md, commands.md, descriptors.md, hid_reports.md, memory_layout.md, safe_mode.md) | https://raw.githubusercontent.com/ndeadly/switch2_controller_research/master/ |
| S3 | SDL hidapi Switch 2 driver | https://raw.githubusercontent.com/libsdl-org/SDL/main/src/joystick/hidapi/SDL_hidapi_switch2.c |
| S4 | SDL usb_ids.h | https://raw.githubusercontent.com/libsdl-org/SDL/main/src/joystick/usb_ids.h |
| S5 | Switch2Bridge macOS | https://github.com/aureliendesert/switch2bridge-macos |
| S6 | Joycon2forMac | https://github.com/seitanmen/Joycon2forMac |
| S7 | nohzockt/Switch2-Controllers | https://github.com/nohzockt/Switch2-Controllers |
| S8 | Switch-2-Controller-Helper (README, no protocol bytes) | https://github.com/AlexmChadwick/Switch-2-Controller-Helper |

## Revision History

| Version | Date | Author role | Change |
|---|---|---|---|
| 1.0-draft | 2026-12-19 | Systems Engineer | Initial specification from research notes. No C1 data. |
