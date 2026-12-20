import Foundation
import SwitchLinkBluetooth

/// Raw button state composed from report bytes 2..4 (PRO-001 §9.2, class C2; all 18 documented
/// primary masks reproduced on one unit in PoC-BT-01, HW-04). `rawValue` = byte2 | byte3<<8 | byte4<<16.
/// C, GL and GR are documented but unconfirmed on the Pro hardware.
public struct Buttons: OptionSet, Sendable, Hashable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    // byte 2 (offset 0x2)
    public static let b = Buttons(rawValue: 0x01), a = Buttons(rawValue: 0x02)
    public static let y = Buttons(rawValue: 0x04), x = Buttons(rawValue: 0x08)
    public static let r = Buttons(rawValue: 0x10), zr = Buttons(rawValue: 0x20)
    public static let plus = Buttons(rawValue: 0x40), rightStickClick = Buttons(rawValue: 0x80)
    // byte 3 (offset 0x3)
    public static let dpadDown = Buttons(rawValue: 0x0100), dpadRight = Buttons(rawValue: 0x0200)
    public static let dpadLeft = Buttons(rawValue: 0x0400), dpadUp = Buttons(rawValue: 0x0800)
    public static let l = Buttons(rawValue: 0x1000), zl = Buttons(rawValue: 0x2000)
    public static let minus = Buttons(rawValue: 0x4000), leftStickClick = Buttons(rawValue: 0x8000)
    // byte 4 (offset 0x4)
    public static let home = Buttons(rawValue: 0x01_0000), capture = Buttons(rawValue: 0x02_0000)
    public static let gr = Buttons(rawValue: 0x04_0000), gl = Buttons(rawValue: 0x08_0000)
    public static let c = Buttons(rawValue: 0x10_0000)
}

/// Uncalibrated 12-bit stick position, 0...4095 (PRO-001 §9.3). Calibration is the Input layer's job.
public struct StickRaw: Sendable, Equatable {
    public var x: UInt16
    public var y: UInt16
    public init(x: UInt16, y: UInt16) { self.x = x; self.y = y }
}

/// Power info byte (IR-02, class C3; semantics of the flags are unverified, PRO-001 §9.4).
public struct PowerInfo: Sendable, Equatable {
    public var externalPower: Bool
    public var charging: Bool
    /// Level nibble 0...9; no percentage mapping is known (N-007).
    public var level: UInt8
    public var raw: UInt8
    public init(externalPower: Bool, charging: Bool, level: UInt8, raw: UInt8) {
        self.externalPower = externalPower; self.charging = charging; self.level = level; self.raw = raw
    }
}

/// Decoded raw-normalised controller state (API-001 `ControllerSnapshot`). Motion is not decoded:
/// no IMU data has been observed yet (PRO-001 §18, HW-14), only the length byte is exposed.
public struct ControllerSnapshot: Sendable, Equatable {
    public var counter: UInt8
    public var power: PowerInfo
    public var buttons: Buttons
    public var leftStick: StickRaw
    public var rightStick: StickRaw
    /// IR-06: 0x30, or 0x38 once feature bit 5 is enabled (HW-13).
    public var featureIndicator: UInt8
    /// Motion data length byte (IR-09 / 0x41 on `f9`); 0 when no motion data is present.
    public var motionLength: UInt8
    public var hostTime: UInt64
    /// Whole payload, kept as the diagnostics side channel (PRO-001 §17 rule 4).
    public var raw: Data

    public init(counter: UInt8 = 0, power: PowerInfo = PowerInfo(externalPower: false, charging: false, level: 0, raw: 0),
                buttons: Buttons = [], leftStick: StickRaw, rightStick: StickRaw, featureIndicator: UInt8 = 0x30,
                motionLength: UInt8 = 0, hostTime: UInt64 = 0, raw: Data = Data()) {
        self.counter = counter; self.power = power; self.buttons = buttons
        self.leftStick = leftStick; self.rightStick = rightStick; self.featureIndicator = featureIndicator
        self.motionLength = motionLength; self.hostTime = hostTime; self.raw = raw
    }
}

public enum ReportParseError: Error, Sendable, Equatable {
    case tooShort(expected: Int, actual: Int)
    case unsupportedChannel(String)
    case fieldOutOfRange(String)

    public var protocolError: ProtocolError {
        switch self {
        case .tooShort, .fieldOutOfRange: .invalidPacketLength
        case .unsupportedChannel: .unknownReport
        }
    }
}

/// Total parser for input reports (PRO-001 §17): any byte sequence yields a snapshot or a typed error.
public enum InputReportParser {
    /// Minimum lengths: `f8` is 0x3F by offsets (§9.1); `f9` carries the motion length byte at 0x41,
    /// and 112-byte notifications were observed (HW-03).
    public static let minimumLengthF8 = 0x3F
    public static let minimumLengthF9 = 0x42

    public static func parse(channel: String, bytes: Data, hostTime: UInt64) -> Result<ControllerSnapshot, ReportParseError> {
        let ch = GATT.normalize(channel)
        let motionLengthOffset: Int
        let minimum: Int
        switch ch {
        case GATT.normalize(GATT.inputF9): minimum = minimumLengthF9; motionLengthOffset = 0x41
        case GATT.normalize(GATT.inputF8): minimum = minimumLengthF8; motionLengthOffset = 0x0E
        default: return .failure(.unsupportedChannel(channel))
        }
        let b = Data(bytes) // rebase indices
        guard b.count >= minimum else { return .failure(.tooShort(expected: minimum, actual: b.count)) }

        let powerByte = b[1]
        let level = (powerByte >> 2) & 0x0F
        guard level <= 9 else { return .failure(.fieldOutOfRange("battery level \(level)")) }

        let buttons = Buttons(rawValue: UInt32(b[2]) | UInt32(b[3]) << 8 | UInt32(b[4]) << 16)
        return .success(ControllerSnapshot(
            counter: b[0],
            power: PowerInfo(externalPower: powerByte & 0x01 != 0, charging: powerByte & 0x02 != 0, level: level, raw: powerByte),
            buttons: buttons,
            leftStick: unpackStick(b, at: 5),
            rightStick: unpackStick(b, at: 8),
            featureIndicator: b[0x0B],
            motionLength: b[motionLengthOffset],
            hostTime: hostTime,
            raw: b))
    }

    /// STK-01: x = b0 | (b1 & 0x0F) << 8; y = b1 >> 4 | b2 << 4.
    static func unpackStick(_ b: Data, at o: Int) -> StickRaw {
        StickRaw(x: UInt16(b[o]) | (UInt16(b[o + 1] & 0x0F) << 8),
                 y: UInt16(b[o + 1] >> 4) | (UInt16(b[o + 2]) << 4))
    }
}

/// Counter continuity tracking (FR-PR-005, SL-PR-006): gaps are statistics, never errors (§17 rule 3).
public struct CounterTracker: Sendable {
    public private(set) var last: UInt8?
    public private(set) var lostReports = 0
    public private(set) var duplicates = 0
    public private(set) var gapEvents = 0

    public init() {}

    /// Returns the number of reports missed before this one (0 = continuous).
    @discardableResult
    public mutating func observe(_ counter: UInt8) -> Int {
        defer { last = counter }
        guard let last else { return 0 }
        if counter == last { duplicates += 1; return 0 }
        let gap = Int(counter &- last &- 1)
        if gap > 0 { lostReports += gap; gapEvents += 1 }
        return gap
    }

    public mutating func reset() { self = CounterTracker() }
}
