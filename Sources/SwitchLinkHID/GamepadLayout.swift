import Foundation
import SwitchLinkInput

/// Single source of truth for the virtual gamepad (HID-001 §2.1, §9): the descriptor bytes and the
/// report packing are both produced from the constants below, and a test parses the descriptor to
/// prove the two agree. PROVISIONAL until PoC-VH-01 has compared consumers.
///
/// Report layout, no report ID (DP-VH-03: how CoreHID treats report IDs is unconfirmed, so none is used):
///   bytes 0..2  17 buttons (bit n = `buttonOrder[n]`), 7 padding bits
///   byte 3      hat switch in the low nibble (0 = N ... 7 = NW, 8 = released), 4 padding bits
///   bytes 4..11 four signed 16-bit little-endian axes: left X, left Y, right X, right Y
public enum GamepadLayout {
    /// The "SwitchLink button order" (HID-001 §9.2). Button n+1 on the HID Button page.
    /// D-pad directions are not buttons: they are the hat. C, GL and GR are confirmed present (PRO-001 HW-16).
    public static let buttonOrder: [LogicalButton] = [
        .a, .b, .x, .y, .l, .r, .zl, .zr, .minus, .plus, .home, .capture, .l3, .r3, .c, .gl, .gr,
    ]
    public static var buttonCount: Int { buttonOrder.count }
    static var buttonBytes: Int { (buttonCount + 7) / 8 }
    static let hatOffset = buttonBytes
    static let axesOffset = hatOffset + 1
    public static let axisCount = 4
    public static var reportLength: Int { axesOffset + axisCount * 2 }

    /// Logical range of every axis (DP-VH-09: larger than the 12-bit source). Centre is 0.
    public static let axisMax: Int16 = 32767
    public static let hatReleased: UInt8 = 8

    /// HID convention for Generic Desktop Y axes: positive is down. INP-001 uses +Y up, so Y is negated
    /// when packing (consumer behaviour to be confirmed in PoC-VH-01).
    public static let yIsPositiveDown = true

    // MARK: Descriptor

    /// Axis usages: X, Y for the left stick, Z, Rz for the right stick (the assignment SDL maps by default).
    static let axisUsages: [UInt8] = [0x30, 0x31, 0x32, 0x35]

    public static let descriptor: Data = {
        var d: [UInt8] = []
        d += [0x05, 0x01, 0x09, 0x05, 0xA1, 0x01]                         // Generic Desktop, Game Pad, Application collection
        d += [0x05, 0x09, 0x19, 0x01, 0x29, UInt8(buttonCount)]           // Button page, usages 1...n
        d += [0x15, 0x00, 0x25, 0x01, 0x75, 0x01, 0x95, UInt8(buttonCount), 0x81, 0x02]
        let pad = buttonBytes * 8 - buttonCount
        if pad > 0 { d += [0x75, 0x01, 0x95, UInt8(pad), 0x81, 0x03] }    // constant padding
        d += [0x05, 0x01, 0x09, 0x39]                                      // Hat switch
        d += [0x15, 0x00, 0x25, 0x07, 0x35, 0x00, 0x46, 0x3B, 0x01, 0x65, 0x14]  // 0..7, 0..315 degrees
        d += [0x75, 0x04, 0x95, 0x01, 0x81, 0x42]                          // data, variable, null state
        d += [0x75, 0x04, 0x95, 0x01, 0x81, 0x03]                          // padding nibble
        d += [0x65, 0x00, 0x05, 0x01]                                      // unit none, Generic Desktop
        for u in axisUsages { d += [0x09, u] }
        d += [0x16, 0x01, 0x80, 0x26, 0xFF, 0x7F]                          // -32767 ... 32767
        d += [0x75, 0x10, 0x95, UInt8(axisCount), 0x81, 0x02]
        d += [0xC0]
        return Data(d)
    }()

    // MARK: Packing

    /// Builds one report from a normalised state (HID-001 §10.3 item 2: one immutable snapshot).
    public static func report(for s: NormalizedInputState) -> Data {
        var out = [UInt8](repeating: 0, count: reportLength)
        for (i, b) in buttonOrder.enumerated() where s.buttons.contains(b) {
            out[i / 8] |= 1 << UInt8(i % 8)
        }
        out[hatOffset] = hatValue(s.hat)
        let axes: [Float] = [s.leftStick.x, yIsPositiveDown ? -s.leftStick.y : s.leftStick.y,
                             s.rightStick.x, yIsPositiveDown ? -s.rightStick.y : s.rightStick.y]
        for (i, v) in axes.enumerated() {
            let n = Int16(max(-1, min(1, v.isFinite ? v : 0)) * Float(axisMax)).littleEndian
            out[axesOffset + 2 * i] = UInt8(truncatingIfNeeded: n)
            out[axesOffset + 2 * i + 1] = UInt8(truncatingIfNeeded: n >> 8)
        }
        return Data(out)
    }

    /// All buttons released, hat released, sticks centred (HID-001 §10.2). The hat nibble is not zero:
    /// zero would mean "up".
    public static let neutralReport: Data = report(for: .neutral)

    static func hatValue(_ h: Hat) -> UInt8 {
        switch h {
        case .n: 0; case .ne: 1; case .e: 2; case .se: 3; case .s: 4; case .sw: 5; case .w: 6; case .nw: 7
        case .neutral: hatReleased
        }
    }
}
