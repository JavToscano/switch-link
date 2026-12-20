import Foundation

/// One stick's calibration as stored by the controller (PRO-001 §10.3): neutral position and the
/// travel magnitudes on each side of it, all raw 12-bit units.
public struct StickCalibrationBlock: Sendable, Equatable {
    public var neutralX: UInt16, neutralY: UInt16
    public var travelPosX: UInt16, travelPosY: UInt16
    public var travelNegX: UInt16, travelNegY: UInt16

    public init(neutralX: UInt16, neutralY: UInt16, travelPosX: UInt16, travelPosY: UInt16,
                travelNegX: UInt16, travelNegY: UInt16) {
        self.neutralX = neutralX; self.neutralY = neutralY
        self.travelPosX = travelPosX; self.travelPosY = travelPosY
        self.travelNegX = travelNegX; self.travelNegY = travelNegY
    }

    /// 9 bytes: neutral, positive travel, negative travel, each as the 12-bit pair packing of STK-01
    /// (x = b0 | (b1 & 0xF) << 8, y = b1 >> 4 | b2 << 4). Layout per [S2B] and [SDL] (C2); decoded
    /// against the real unit in HW-24, where the result matched the measured reach of the sticks.
    public init?(bytes: [UInt8]) {
        guard bytes.count == 9 else { return nil }
        func pair(_ o: Int) -> (UInt16, UInt16) {
            (UInt16(bytes[o]) | (UInt16(bytes[o + 1] & 0x0F) << 8),
             UInt16(bytes[o + 1] >> 4) | (UInt16(bytes[o + 2]) << 4))
        }
        let n = pair(0), p = pair(3), m = pair(6)
        self.init(neutralX: n.0, neutralY: n.1, travelPosX: p.0, travelPosY: p.1, travelNegX: m.0, travelNegY: m.1)
    }
}

/// Factory calibration of both sticks (PRO-001 FL-05 and FL-06).
public struct FactoryStickCalibration: Sendable, Equatable {
    public var left: StickCalibrationBlock
    public var right: StickCalibrationBlock

    /// The 9-byte block sits at 0x130A8 (left) and 0x130E8 (right), that is 0x28 bytes into the
    /// 0x40-byte blocks read from 0x13080 and 0x130C0.
    static let blockOffset = 0x28
    static let blockLength = 9

    /// `leftPayload` and `rightPayload` are the data bytes of the flash reads at 0x13080 and 0x130C0.
    /// An erased block (all 0xFF) or an all-zero block is rejected as SL-PR-010.
    public static func parse(leftPayload: Data, rightPayload: Data) throws -> FactoryStickCalibration {
        func block(_ d: Data) throws -> StickCalibrationBlock {
            let b = [UInt8](d)
            guard b.count >= blockOffset + blockLength else { throw ProtocolError.calibrationInvalid }
            let raw = Array(b[blockOffset..<(blockOffset + blockLength)])
            guard !raw.allSatisfy({ $0 == 0xFF }), !raw.allSatisfy({ $0 == 0x00 }),
                  let parsed = StickCalibrationBlock(bytes: raw) else { throw ProtocolError.calibrationInvalid }
            return parsed
        }
        return FactoryStickCalibration(left: try block(leftPayload), right: try block(rightPayload))
    }
}

/// Response data of a flash read (PRO-001 §10.1, confirmed in HW-23):
/// `<len> 00 00 00 <address u32 LE> <len bytes>`.
public struct FlashReadResponse: Sendable, Equatable {
    public var address: UInt32
    public var bytes: Data

    public init(frame: ProtocolFrame, expecting block: ProtocolCommand.FlashBlock) throws {
        guard frame.commandID == 0x02, frame.subcommandID == 0x04 else { throw ProtocolError.malformedResponse }
        let d = Data(frame.data)
        guard d.count >= 8 else { throw ProtocolError.malformedResponse }
        let length = Int(d[0])
        let address = UInt32(d[4]) | UInt32(d[5]) << 8 | UInt32(d[6]) << 16 | UInt32(d[7]) << 24
        guard address == block.address, length == Int(block.length) else { throw ProtocolError.deviceRejected }
        guard d.count >= 8 + length else { throw ProtocolError.malformedResponse }
        self.address = address
        self.bytes = Data(d[8..<(8 + length)])
    }
}

extension ProtocolEngine {
    /// Reads the factory stick calibration with two read-only flash reads (stage A approval,
    /// research/imu-enable-command-review.md). Throws SL-PR-010 when the data is erased.
    public func readFactoryCalibration() async throws -> FactoryStickCalibration {
        let a = try FlashReadResponse(frame: try await submit(.flashRead(.factoryCalibrationA)), expecting: .factoryCalibrationA)
        let b = try FlashReadResponse(frame: try await submit(.flashRead(.factoryCalibrationB)), expecting: .factoryCalibrationB)
        return try FactoryStickCalibration.parse(leftPayload: a.bytes, rightPayload: b.bytes)
    }
}
