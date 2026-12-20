import Foundation

/// Logical commands SwitchLink may send (PRO-001 §6.3). The byte layout is hidden behind this
/// type, and **commands that are unsafe or unneeded in 1.0 have no case at all**: flash writes and
/// erases (0x02 sub 2/3/5), firmware update (0x0D), pairing (0x15), shutdown (0x06) and the
/// unknown commands (RISK-017, PRO-001 §13). They cannot be built by any caller.
public enum ProtocolCommand: Sendable, Equatable {
    /// The only flash regions SwitchLink may read: the blocks the official console reads at connect
    /// (PRO-001 §8.1 steps 4, 13-17, 19; IMU bias per §9.6 IMU-08). Arbitrary addresses and lengths
    /// are not expressible, and there is no write or erase case.
    public enum FlashBlock: CaseIterable, Sendable {
        case deviceInfo, factoryCalibrationA, factoryCalibrationB, userCalibration, gyroBias, accelBias, unknown13060

        public var address: UInt32 {
            switch self {
            case .deviceInfo: 0x13000
            case .factoryCalibrationA: 0x13080
            case .factoryCalibrationB: 0x130C0
            case .userCalibration: 0x1FC040
            case .gyroBias: 0x13040
            case .accelBias: 0x13100
            case .unknown13060: 0x13060
            }
        }

        public var length: UInt8 {
            switch self {
            case .deviceInfo, .factoryCalibrationA, .factoryCalibrationB, .userCalibration: 0x40
            case .gyroBias: 0x10
            case .accelBias: 0x18
            case .unknown13060: 0x20
            }
        }
    }

    /// Vibration sample ids (PRO-001 §11.3). Only the soft click the console plays at connect.
    public enum Sample: UInt8, Sendable { case softClick = 3 }

    public enum FeatureStep: UInt8, Sendable { case info = 0x01, setMask = 0x02, clearMask = 0x03, enable = 0x04, disable = 0x05 }

    /// CMD-09 feature select (PRO-001 §6.4).
    case featureSelect(FeatureStep, mask: UInt8)
    /// CMD-11 firmware info, sub 0x01 (read only).
    case firmwareInfo
    /// CMD-08 battery voltage (sub 0x03) or charge status (sub 0x04), read only.
    case batteryVoltage
    case batteryChargeStatus
    /// CMD-06 player LED pattern, sub 0x07 (byte 0 bits 0-3 = LED 1-4).
    case playerLED(pattern: UInt8)
    /// CMD-02 sub 0x04: read memory (read only, PRO-001 §6.3). Documented blocks only.
    case flashRead(FlashBlock)
    /// CMD-07 sub 0x02: play a stored vibration sample (PRO-001 §11.3).
    case playSample(Sample)

    public var commandID: UInt8 {
        switch self {
        case .featureSelect: 0x0C
        case .firmwareInfo: 0x10
        case .batteryVoltage, .batteryChargeStatus: 0x0B
        case .playerLED: 0x09
        case .flashRead: 0x02
        case .playSample: 0x0A
        }
    }

    public var subcommandID: UInt8 {
        switch self {
        case .featureSelect(let step, _): step.rawValue
        case .firmwareInfo: 0x01
        case .batteryVoltage: 0x03
        case .batteryChargeStatus: 0x04
        case .playerLED: 0x07
        case .flashRead: 0x04
        case .playSample: 0x02
        }
    }

    var payload: [UInt8] {
        switch self {
        case .featureSelect(_, let mask): [mask, 0, 0, 0]
        case .firmwareInfo, .batteryVoltage, .batteryChargeStatus: []
        case .playerLED(let pattern): [pattern & 0x0F, 0, 0, 0, 0, 0, 0, 0]
        case .flashRead(let b):
            // <length> 7e 00 00 <address, little endian> (PRO-001 §8.1 step 4)
            [b.length, 0x7e, 0, 0, UInt8(b.address & 0xFF), UInt8((b.address >> 8) & 0xFF),
             UInt8((b.address >> 16) & 0xFF), UInt8((b.address >> 24) & 0xFF)]
        case .playSample(let s): [s.rawValue, 0, 0, 0]
        }
    }
}

public enum CommandCodec {
    public static let headerLength = 8
    public static let hostToDevice: UInt8 = 0x91
    public static let deviceToHost: UInt8 = 0x01
    /// Transport byte for Bluetooth (FRM-03; the PoC runs confirmed the device answers to 0x01).
    public static let bluetoothTransport: UInt8 = 0x01

    /// Request bytes: command, 0x91, transport, sub, 0x00, data length, 0, 0, then data (PRO-001 §6.1).
    public static func encode(_ command: ProtocolCommand) -> Data {
        let data = command.payload
        var out: [UInt8] = [command.commandID, hostToDevice, bluetoothTransport, command.subcommandID,
                            0x00, UInt8(data.count), 0x00, 0x00]
        out.append(contentsOf: data)
        return Data(out)
    }

    /// Responses on `...c765a961` start at the header; responses on `...506d9f7d` carry 0xE leading
    /// zero bytes (PRO-001 §6.2 item 2) that are removed before matching.
    public static let channelTwoPadding = 0xE

    public static func normalize(_ bytes: Data) -> Data {
        let b = Data(bytes) // rebase indices
        if b.count >= channelTwoPadding + headerLength, b.prefix(channelTwoPadding).allSatisfy({ $0 == 0 }) {
            return b.dropFirst(channelTwoPadding).withUnsafeBytes { Data($0) }
        }
        return b
    }

    /// Parses a normalized response. Tolerant of the ACK byte value (PRO-001 §6.1: 0x78 on BLE,
    /// 0xF8 USB-style); strict on direction, because that identifies a response.
    public static func decode(_ bytes: Data) -> Result<ProtocolFrame, ProtocolError> {
        let b = normalize(bytes)
        guard b.count >= headerLength else { return .failure(.malformedResponse) }
        guard b[b.startIndex + 1] == deviceToHost else { return .failure(.malformedResponse) }
        let base = b.startIndex
        return .success(ProtocolFrame(
            commandID: b[base], subcommandID: b[base + 3], transport: b[base + 2],
            unknownByte4: b[base + 4], ack: b[base + 5], data: Data(b.dropFirst(headerLength))))
    }
}

/// Parsed command response (API-001 `ProtocolFrame`).
public struct ProtocolFrame: Sendable, Equatable {
    public var commandID: UInt8
    public var subcommandID: UInt8
    public var transport: UInt8
    public var unknownByte4: UInt8
    /// Byte 5 of the response header: 0x78 observed over BLE on the Pro (PoC-BT-01, HW-12).
    public var ack: UInt8
    public var data: Data
}

/// Firmware info response data (PRO-001 §6.5; layout C3, the only third-party sample is inconsistent, C9).
public struct FirmwareInfo: Sendable, Equatable {
    public var major: UInt8, minor: UInt8, micro: UInt8
    public var controllerType: UInt8
    public var raw: Data

    public var versionString: String { "\(major).\(minor).\(micro)" }

    public init?(frame: ProtocolFrame) {
        guard frame.commandID == 0x10, frame.subcommandID == 0x01, frame.data.count >= 4 else { return nil }
        let d = Data(frame.data)
        major = d[0]; minor = d[1]; micro = d[2]; controllerType = d[3]; raw = d
    }
}
