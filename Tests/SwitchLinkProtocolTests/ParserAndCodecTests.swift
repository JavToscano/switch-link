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
