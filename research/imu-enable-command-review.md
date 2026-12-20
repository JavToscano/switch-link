# IMU enable: command review for approval (PoC-MO-01, step 2)

Status: **stage A approved by the owner; stages B and C still need an explicit yes.** Run it with `swift run switchlink-poc stage-a <uuid> --seconds 30` (writes `poc-stage-a-*.jsonl`).
Evidence base: PRO-001 §6.3, §6.4, §8, §13 and §18 (HW-14, HW-17 to HW-21). One unit, firmware 2.1.11.

## Why this is needed

The IMU bit (0x04) was already included in every feature mask tried (0x2F, 0x23, 0x27, 0xFF) and each was ACKed, yet `f9` kept motion length 0 and bytes 0xC..0x6F constant (HW-14, HW-17 to HW-20). `fd2`, `f8`, `fde` and `d3bd` stayed silent. The command channel does work: command 0x10 sub 0x01 was answered (HW-21). So what is missing is something else in the console's init that SwitchLink has not sent.

## What the documented console sequence contains (PRO-001 §8.1) and what SwitchLink has sent so far

| Step | Command | Sent so far | Effect (as documented) | Risk class |
|---|---|---|---|---|
| 1 | write `01 00` to `...bd282` | no | Unknown | **Unknown** |
| 2 | enable notifications on command responses | yes | Responses visible | Safe |
| 3 | `07 91 01 01 00 00 00 00` | no | Unknown (CMD-13, C4) | **Unknown** |
| 4 | flash read 0x40 @ 0x13000 (cmd 0x02 sub 4) | no | Device info, serial, colours | Read only |
| 5 | `16 91 01 01 00 00 00 00` | no | Unknown (CMD-13, C4) | **Unknown** |
| 6-9 | pairing (0x15) | no | Pairing | **Forbidden** (§13) |
| 10 | `0a 91 01 02` sample playback id 3 | no | Soft click vibration | Low (you will feel a click) |
| 11 | `09 91 01 07` LED pattern | no | Player LED 1 | Low (visible, reversible) |
| 12 | `0c ... 02 ... 2f` set mask | yes | Mask set | Done |
| 13-17 | flash reads (calibration, IMU bias @ 0x13040 and 0x13100) | no | Calibration blocks | Read only |
| 18 | `11 91 01 03 00 00 00 00` | no | Unknown (CMD-13, C4) | **Unknown** |
| 19 | flash read 0x20 @ 0x13060 | no | Unknown data | Read only |
| 20 | `0a 91 01 08` vibration data (0x14 bytes) | no | Rumble parameters, format not understood | **Unknown** (could vibrate) |
| 21 | `0c ... 04 ... 2f` enable | yes | Features enabled | Done |
| 22 | write `85 00` to descriptor `679d5510-...` | no | Meaning not found (C3/C4) | **Unknown** |
| 23 | enable input notifications | yes | Input | Done |

Never to be sent (PRO-001 §13, RISK-017): flash write or erase (0x02 sub 2, 3, 5), firmware update (0x0D), pairing (0x15 and 0x03 sub 7/9), shutdown (0x06), NFC (0x01), charging grip (0x08). None of these is on this list.

## Proposed stages

**Stage A: read-only and low-risk (recommend approving).** All are documented, reversible and already half-implemented or trivial.
1. Battery voltage and charge status (0x0B sub 3, sub 4). Read only. Also answers the charging-bit question.
2. Flash reads (0x02 sub 4 only, never write) of the blocks in steps 4, 13-17 and 19. These are what a console reads. They give the factory stick calibration (replacing the wizard defaults), the gyro and accelerometer bias, and device info. Read only; address range 0x13000..0x1FC0xx.
3. Player LED (0x09 sub 7): one LED on, then off. Visible confirmation that writes affect the controller.
4. Sample playback id 3 (0x0A sub 2): one soft click.
5. Re-run the feature select (set, then enable) **after** the flash reads, in the console order (set mask, reads, enable), then watch `f9` for motion. This tests the hypothesis that the order and the reads matter.

**Stage B: unknown purpose, documented in the console sequence (needs your explicit yes, command by command).**
- `07 91 01 01 ...`, `16 91 01 01 ...`, `11 91 01 03 ...` (CMD-13). The console sends them on every connection, so they are probably benign, but their effect is not documented. 0x07 and 0x16 might be related to pairing state; this is the main reason they are not in stage A.
- Write `01 00` to `...bd282` (step 1) and `85 00` to descriptor `679d5510-...` (step 22). Same reasoning; step 22 comes right before enabling input, so it is the most suspicious candidate for the IMU.

**Stage C: rumble data (0x0A sub 8).** Format "not fully understood". Only after stages A and B, and it is a separate decision.

## What I would do with an approval

Stage A only: add the read-only flash read, battery, LED and sample commands to the protocol layer (still no way to express a forbidden command), add a `poc` mode that runs the console order and captures `f9` plus all responses to a JSONL file, and run it once with you moving the controller. Stop after that and report. Stage B items are tried one at a time, each only after you say yes to that specific command.

## What can go wrong

- A command could be ignored or answered with an error: harmless, recorded as such.
- A read-only flash read with a wrong address returns an error status: harmless; the code limits reads to the documented ranges and length (at most 0x4F on BLE).
- Stage B is where an unexpected state change could happen (for example the controller dropping the connection or asking to pair). That is why it is gated separately.
- If nothing enables motion, the IMU may need a transport we cannot reach (for example USB), and Motion Lab stays disabled; the rest of the app is unaffected.
