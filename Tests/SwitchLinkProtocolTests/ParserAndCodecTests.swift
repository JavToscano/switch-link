import Foundation
import Testing
import SwitchLinkBluetooth
@testable import SwitchLinkProtocol

/// TC-PR-004, TC-PR-005, TC-PR-006: input report parsing and validation.
struct InputReportParserTests {
    func parse(_ d: Data, channel: String = GATT.inputF9) -> Result<ControllerSnapshot, ReportParseError> {
        InputReportParser.parse(channel: channel, bytes: d, hostTime: 7)
    }

    @Test func capturedIdleReportDecodes() throws {
        let s = try parse(Fixture.f9Report(counter: 5)).get()
        #expect(s.counter == 5)
        #expect(s.buttons.isEmpty)
        #expect(s.leftStick == StickRaw(x: 2034, y: 2249))     // values reported in PRO-001 §18
        #expect(s.rightStick == StickRaw(x: 2211, y: 2066))
        #expect(s.power.level == 6 && s.power.externalPower && s.power.charging)
        #expect(s.featureIndicator == 0x30 && s.motionLength == 0)
        #expect(s.hostTime == 7 && s.raw.count == 112)
    }

    @Test(arguments: [
        (2, 0x02, Buttons.a), (2, 0x01, .b), (2, 0x08, .x), (2, 0x04, .y), (2, 0x10, .r), (2, 0x20, .zr),
        (2, 0x40, .plus), (2, 0x80, .rightStickClick),
        (3, 0x01, .dpadDown), (3, 0x02, .dpadRight), (3, 0x04, .dpadLeft), (3, 0x08, .dpadUp),
        (3, 0x10, .l), (3, 0x20, .zl), (3, 0x40, .minus), (3, 0x80, .leftStickClick),
        (4, 0x01, .home), (4, 0x02, .capture),
    ])
    func buttonMasksMatchPRO001(offset: Int, mask: Int, expected: Buttons) throws {
        let s = try parse(Fixture.f9Report(patch: [offset: UInt8(mask)])).get()
        #expect(s.buttons == expected)
    }

    @Test func stickPackingIsTwelveBit() throws {
        // x = 0xFFF, y = 0x000 then x = 0x000, y = 0xFFF
        let s = try parse(Fixture.f9Report(patch: [5: 0xFF, 6: 0x0F, 7: 0x00, 8: 0x00, 9: 0xF0, 10: 0xFF])).get()
        #expect(s.leftStick == StickRaw(x: 4095, y: 0))
        #expect(s.rightStick == StickRaw(x: 0, y: 4095))
    }

    @Test func shortReportIsRejectedNotTrapped() {
        for n in [0, 1, 11, 0x41] {
            #expect(parse(Fixture.f9Report(length: n)) == .failure(.tooShort(expected: 0x42, actual: n)))
        }
    }

    @Test func commonReportChannelIsUnsupported() {
        let r = parse(Fixture.f9Report(), channel: GATT.inputCommon)
        #expect(r == .failure(.unsupportedChannel(GATT.inputCommon)))
        #expect(ReportParseError.unsupportedChannel("x").protocolError == .unknownReport)
    }

    @Test func batteryLevelAboveNineIsOutOfRange() {
        // level nibble = bits 2-5 of byte 1: 0x3C -> 15
        #expect(parse(Fixture.f9Report(patch: [1: 0x3C])) == .failure(.fieldOutOfRange("battery level 15")))
    }

    @Test func f8LayoutUsesItsOwnMotionLengthOffset() throws {
        var d = Fixture.f9Report(length: 63); d[0x0E] = 30
        let s = try parse(d, channel: GATT.inputF8).get()
        #expect(s.motionLength == 30)
    }

    @Test func parserIsTotalOverArbitraryBytes() {
        var g = SystemRandomNumberGenerator()
        for _ in 0..<2000 {
            let n = Int.random(in: 0...130, using: &g)
            let d = Data((0..<n).map { _ in UInt8.random(in: 0...255, using: &g) })
            _ = parse(d); _ = parse(d, channel: GATT.inputF8); _ = CommandCodec.decode(d)
        }
    }
}

struct CounterTrackerTests {
    @Test func continuousSequenceHasNoLoss() {
        var t = CounterTracker()
        for c in UInt8(250)...255 { #expect(t.observe(c) == 0) }
        #expect(t.observe(0) == 0)          // wraparound
        #expect(t.lostReports == 0 && t.duplicates == 0)
    }

    @Test func gapsAndDuplicatesAreStatisticsOnly() {
        var t = CounterTracker()
        t.observe(10)
        #expect(t.observe(14) == 3)
        #expect(t.observe(14) == 0)
        #expect(t.lostReports == 3 && t.gapEvents == 1 && t.duplicates == 1)
        t.observe(2)                          // 14 -> 2 skips 243 reports
        #expect(t.lostReports == 3 + 243)
    }
}

/// TC-PR-002 / TC-PR-003: framing.
struct CommandCodecTests {
    func hex(_ d: Data) -> String { d.map { String(format: "%02x", $0) }.joined(separator: " ") }

    @Test func featureSelectMatchesBytesSentOnHardware() {
        #expect(hex(CommandCodec.encode(.featureSelect(.setMask, mask: 0x2F))) == "0c 91 01 02 00 04 00 00 2f 00 00 00")
        #expect(hex(CommandCodec.encode(.featureSelect(.enable, mask: 0x2F))) == "0c 91 01 04 00 04 00 00 2f 00 00 00")
    }

    @Test func readOnlyCommandsHaveEmptyPayload() {
        #expect(hex(CommandCodec.encode(.firmwareInfo)) == "10 91 01 01 00 00 00 00")
        #expect(hex(CommandCodec.encode(.batteryVoltage)) == "0b 91 01 03 00 00 00 00")
        #expect(hex(CommandCodec.encode(.batteryChargeStatus)) == "0b 91 01 04 00 00 00 00")
    }

    /// Bytes as documented for the console init (PRO-001 §8.1 steps 4, 10, 13-19).
    @Test func flashReadAndSampleMatchTheDocumentedBytes() {
        #expect(hex(CommandCodec.encode(.flashRead(.deviceInfo))) == "02 91 01 04 00 08 00 00 40 7e 00 00 00 30 01 00")
        #expect(hex(CommandCodec.encode(.flashRead(.factoryCalibrationA))) == "02 91 01 04 00 08 00 00 40 7e 00 00 80 30 01 00")
        #expect(hex(CommandCodec.encode(.flashRead(.userCalibration))) == "02 91 01 04 00 08 00 00 40 7e 00 00 40 c0 1f 00")
        #expect(hex(CommandCodec.encode(.flashRead(.gyroBias))) == "02 91 01 04 00 08 00 00 10 7e 00 00 40 30 01 00")
        #expect(hex(CommandCodec.encode(.flashRead(.accelBias))) == "02 91 01 04 00 08 00 00 18 7e 00 00 00 31 01 00")
        #expect(hex(CommandCodec.encode(.flashRead(.unknown13060))) == "02 91 01 04 00 08 00 00 20 7e 00 00 60 30 01 00")
        #expect(hex(CommandCodec.encode(.playSample(.softClick))) == "0a 91 01 02 00 04 00 00 03 00 00 00")
    }

    /// Reads stay inside the flash region the console reads and never exceed the BLE read limit (0x4F).
    @Test func everyFlashBlockIsInsideTheDocumentedRange() {
        for b in ProtocolCommand.FlashBlock.allCases {
            #expect(b.length >= 1 && b.length <= 0x4F)
            #expect(b.address >= 0x13000 && b.address + UInt32(b.length) <= 0x1FC080)
        }
    }

    @Test func playerLEDMasksToFourBits() {
        let d = CommandCodec.encode(.playerLED(pattern: 0xFF))
        #expect(d[5] == 8 && d[8] == 0x0F)
    }

    @Test func capturedResponseDecodes() throws {
        let f = try CommandCodec.decode(Fixture.capturedFeatureResponse).get()
        #expect(f.commandID == 0x0C && f.subcommandID == 0x02 && f.ack == 0x78 && f.transport == 0x01)
    }

    @Test func channelTwoPaddingIsRemoved() throws {
        let padded = Data([UInt8](repeating: 0, count: 14)) + Fixture.capturedFeatureResponse
        let f = try CommandCodec.decode(padded).get()
        #expect(f.commandID == 0x0C && f.subcommandID == 0x02)
    }

    @Test func ackValueDoesNotRejectAResponse() throws {
        var r = [UInt8](Fixture.capturedFeatureResponse); r[5] = 0xF8
        #expect(try CommandCodec.decode(Data(r)).get().ack == 0xF8)
    }

    @Test func requestsAndTruncatedDataAreNotResponses() {
        #expect(CommandCodec.decode(CommandCodec.encode(.firmwareInfo)) == .failure(.malformedResponse))
        #expect(CommandCodec.decode(Data([1, 2, 3])) == .failure(.malformedResponse))
    }

    /// RISK-017: no flash write/erase, firmware update, pairing, shutdown or unknown command is expressible.
    @Test func forbiddenCommandIDsCannotBeBuilt() {
        let all: [ProtocolCommand] = [.firmwareInfo, .batteryVoltage, .batteryChargeStatus, .playerLED(pattern: 1), .playSample(.softClick)]
            + [.info, .setMask, .clearMask, .enable, .disable].map { .featureSelect($0, mask: 0xFF) }
            + ProtocolCommand.FlashBlock.allCases.map { .flashRead($0) }
        let forbidden: Set<UInt8> = [0x03, 0x06, 0x0D, 0x15, 0x07, 0x11, 0x16, 0x01, 0x08]
        for c in all { #expect(!forbidden.contains(c.commandID)) }
        // Flash (0x02) is allowed only as sub 0x04, read memory; sub 1, 2, 3 and 5 must never appear.
        for c in all where c.commandID == 0x02 { #expect(c.subcommandID == 0x04) }
    }

    @Test func firmwareInfoDecodesVersionBytes() throws {
        let frame = ProtocolFrame(commandID: 0x10, subcommandID: 0x01, transport: 1, unknownByte4: 0x10, ack: 0x78,
                                  data: Data([2, 1, 0, 2, 0x0c, 0, 0, 0]))
        let info = try #require(FirmwareInfo(frame: frame))
        #expect(info.versionString == "2.1.0" && info.controllerType == 2)
        #expect(FirmwareRegistry().status(for: info) == .unknown)
        #expect(FirmwareRegistry(entries: [.init(version: "2.1.0", status: .knownGood)]).status(for: info) == .knownGood)
    }
}

struct ProtocolErrorTests {
    @Test func codesFollowTheCatalogue() {
        #expect(ProtocolError.initFailed.code == "SL-PR-001")
        #expect(ProtocolError.featureMaskNotApplied.code == "SL-PR-014")
        #expect(ProtocolError.allCases.count == 14)
    }
}

/// Real response data captured from the controller in PoC-MO-01 stage A (PRO-001 HW-23, HW-24).
struct FactoryCalibrationTests {
    static func bytes(_ s: String) -> Data { Data(s.split(separator: " ").map { UInt8($0, radix: 16)! }) }

    static let blockA = bytes("40 00 00 00 80 30 01 00 01 ad d9 9a 55 56 65 a0 00 0a a0 00 0a e2 20 0e e2 20 0e 9a ad d9 9a ad d9 0a a5 50 0a a5 50 2f f6 62 2f f6 62 0a ff ff db 17 8a 8e 56 5e 3a 56 65 ff ff ff ff ff ff ff ff ff ff ff ff ff ff ff")
    static let blockB = bytes("40 00 00 00 c0 30 01 00 01 ad d9 9a 55 56 65 a0 00 0a a0 00 0a e2 20 0e e2 20 0e 9a ad d9 9a ad d9 0a a5 50 0a a5 50 2f f6 62 2f f6 62 0a ff ff 83 c8 82 0e b6 62 13 66 63 ff ff ff ff ff ff ff ff ff ff ff ff ff ff ff")

    func frame(_ data: Data) -> ProtocolFrame {
        ProtocolFrame(commandID: 0x02, subcommandID: 0x04, transport: 1, unknownByte4: 0x10, ack: 0x78, data: data)
    }

    @Test func capturedBlocksDecodeToTheValuesRecordedInHW24() throws {
        let a = try FlashReadResponse(frame: frame(Self.blockA), expecting: .factoryCalibrationA)
        let b = try FlashReadResponse(frame: frame(Self.blockB), expecting: .factoryCalibrationB)
        #expect(a.bytes.count == 0x40 && b.bytes.count == 0x40)
        let cal = try FactoryStickCalibration.parse(leftPayload: a.bytes, rightPayload: b.bytes)
        #expect(cal.left == StickCalibrationBlock(neutralX: 2011, neutralY: 2209, travelPosX: 1678, travelPosY: 1509, travelNegX: 1594, travelNegY: 1621))
        #expect(cal.right == StickCalibrationBlock(neutralX: 2179, neutralY: 2092, travelPosX: 1550, travelPosY: 1579, travelNegX: 1555, travelNegY: 1590))
    }

    @Test func twelveBitPairPacking() {
        // x = 0x7DB, y = 0x8A1 from `db 17 8a`
        let b = StickCalibrationBlock(bytes: [0xdb, 0x17, 0x8a, 0, 0, 0, 0, 0, 0])
        #expect(b?.neutralX == 0x7DB && b?.neutralY == 0x8A1)
        #expect(StickCalibrationBlock(bytes: [1, 2, 3]) == nil)
    }

    @Test func erasedOrZeroBlocksAreRejected() throws {
        let erased = Data(repeating: 0xFF, count: 0x40)
        let zero = Data(repeating: 0x00, count: 0x40)
        let good = try FlashReadResponse(frame: frame(Self.blockA), expecting: .factoryCalibrationA).bytes
        #expect(throws: ProtocolError.calibrationInvalid) { try FactoryStickCalibration.parse(leftPayload: erased, rightPayload: good) }
        #expect(throws: ProtocolError.calibrationInvalid) { try FactoryStickCalibration.parse(leftPayload: good, rightPayload: zero) }
        #expect(throws: ProtocolError.calibrationInvalid) { try FactoryStickCalibration.parse(leftPayload: Data(count: 10), rightPayload: good) }
    }

    @Test func wrongAddressLengthOrTruncationIsNotTrusted() {
        #expect(throws: ProtocolError.deviceRejected) { try FlashReadResponse(frame: frame(Self.blockB), expecting: .factoryCalibrationA) }
        #expect(throws: ProtocolError.malformedResponse) { try FlashReadResponse(frame: frame(Data(Self.blockA.prefix(20))), expecting: .factoryCalibrationA) }
        #expect(throws: ProtocolError.malformedResponse) { try FlashReadResponse(frame: frame(Data([0x40, 0, 0])), expecting: .factoryCalibrationA) }
        let other = ProtocolFrame(commandID: 0x0B, subcommandID: 0x03, transport: 1, unknownByte4: 0x10, ack: 0x78, data: Self.blockA)
        #expect(throws: ProtocolError.malformedResponse) { try FlashReadResponse(frame: other, expecting: .factoryCalibrationA) }
    }
}
