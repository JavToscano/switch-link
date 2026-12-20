import Foundation
import Testing
import SwitchLinkBluetooth
@testable import SwitchLinkProtocol

/// Polls until `condition` holds or the timeout expires (no fixed sleeps).
func eventually(_ timeout: Duration = .seconds(2), _ condition: @Sendable () async -> Bool) async -> Bool {
    let end = ContinuousClock.now + timeout
    while ContinuousClock.now < end {
        if await condition() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return await condition()
}

/// TC-PR-001, TC-PR-002, TC-PR-003, TC-PR-007, TC-PR-010 and the engine side of TC-PR-004..006.
struct ProtocolEngineTests {
    @Test func inputOnlyInitReachesReadyWithoutWritingCommands() async throws {
        var cfg = fastConfig(); cfg.probeFirmware = false
        let link = FakeLink(); let feeder = link.startFeeding(); defer { feeder.cancel() }
        let e = ProtocolEngine(link: link, config: cfg)
        let report = try await e.initialize(plan: .inputOnly)
        #expect(await e.state == .ready)
        #expect(link.writes.isEmpty)
        #expect(report.steps.last == "input flowing")
    }

    @Test func featureMaskPlanSendsSetThenEnable() async throws {
        var cfg = fastConfig(); cfg.probeFirmware = false
        let link = FakeLink(); let feeder = link.startFeeding(); defer { feeder.cancel() }
        let e = ProtocolEngine(link: link, config: cfg)
        let report = try await e.initialize(plan: .featureMask(0x2F))
        let hex = link.writes.map { $0.map { String(format: "%02x", $0) }.joined(separator: " ") }
        #expect(hex == ["0c 91 01 02 00 04 00 00 2f 00 00 00", "0c 91 01 04 00 04 00 00 2f 00 00 00"])
        #expect(report.requestedMask == 0x2F)
        #expect(await e.state == .ready)
    }

    @Test func firmwareProbeFillsReportAndRegistryStatus() async throws {
        let link = FakeLink(); let feeder = link.startFeeding(); defer { feeder.cancel() }
        link.respond = { req in
            var r = [UInt8](Fixture.response(for: req).prefix(8))
            r += req[0] == 0x10 ? [2, 1, 0, 2, 0, 0, 0, 0] : [0, 0, 0, 0]
            return [Data(r)]
        }
        let reg = FirmwareRegistry(entries: [.init(version: "2.1.0", status: .knownGood)])
        let e = ProtocolEngine(link: link, config: fastConfig(), registry: reg)
        let report = try await e.initialize()
        #expect(report.firmware?.versionString == "2.1.0")
        #expect(report.firmwareStatus == .knownGood)
        #expect(await e.firmware?.controllerType == 2)
    }

    @Test func factoryCalibrationIsReadWithTwoReadOnlyFlashReads() async throws {
        var cfg = fastConfig(); cfg.probeFirmware = false
        let link = FakeLink(); let feeder = link.startFeeding(); defer { feeder.cancel() }
        link.respond = { req in
            let header = Array(Fixture.response(for: req).prefix(8))
            // block A at 0x13080, block B at 0x130C0 (real captures)
            let body = req[12] == 0x80 ? FactoryCalibrationTests.blockA : FactoryCalibrationTests.blockB
            return [Data(header) + body]
        }
        let e = ProtocolEngine(link: link, config: cfg)
        _ = try await e.initialize(plan: .inputOnly)
        let cal = try await e.readFactoryCalibration()
        #expect(cal.left.neutralX == 2011 && cal.right.neutralX == 2179)
        let hex = link.writes.map { $0.map { String(format: "%02x", $0) }.joined(separator: " ") }
        #expect(hex == ["02 91 01 04 00 08 00 00 40 7e 00 00 80 30 01 00", "02 91 01 04 00 08 00 00 40 7e 00 00 c0 30 01 00"])
    }

    @Test func silentFirmwareProbeDegradesInsteadOfFailing() async throws {
        let link = FakeLink(); let feeder = link.startFeeding(); defer { feeder.cancel() }
        link.respond = { _ in [] }
        let e = ProtocolEngine(link: link, config: fastConfig())
        _ = try await e.initialize()
        #expect(await e.state == .degraded)
        #expect(link.writes.count == 2)                       // one try + one retry
        #expect(await e.stats.commandTimeouts == 2)
    }

    @Test func unansweredMandatoryStepFailsInit() async throws {
        var cfg = fastConfig(); cfg.probeFirmware = false
        let link = FakeLink(); let feeder = link.startFeeding(); defer { feeder.cancel() }
        link.respond = { _ in [] }
        let e = ProtocolEngine(link: link, config: cfg)
        await #expect(throws: ProtocolError.initFailed) { try await e.initialize(plan: .featureMask(0x2F)) }
        #expect(await e.state == .failed(.initFailed))
    }

    @Test func noInputAfterInitFailsInit() async throws {
        var cfg = fastConfig(); cfg.probeFirmware = false; cfg.firstReportTimeout = .milliseconds(60)
        let e = ProtocolEngine(link: FakeLink(), config: cfg)
        await #expect(throws: ProtocolError.initFailed) { try await e.initialize() }
    }

    @Test func writeErrorsFailTheStep() async throws {
        var cfg = fastConfig(); cfg.probeFirmware = false
        let link = FakeLink(); link.failWrites = true
        let e = ProtocolEngine(link: link, config: cfg)
        await #expect(throws: ProtocolError.initFailed) { try await e.initialize(plan: .featureMask(1)) }
    }

    @Test func responseIsMatchedByCommandAndSubcommand() async throws {
        let link = FakeLink()
        // a response for a different command arrives first, then the right one
        link.respond = { req in [Data([0x0b, 1, 1, 3, 0x10, 0x78, 0, 0]), Fixture.response(for: req)] }
        let e = ProtocolEngine(link: link, config: fastConfig()); await e.start()
        let f = try await e.submit(.firmwareInfo)
        #expect(f.commandID == 0x10)
        #expect(await e.stats.unsolicitedResponses == 1)
    }

    @Test func commandsAreSerialisedOneInFlight() async throws {
        let link = FakeLink()
        link.respond = { req in [Fixture.response(for: req)] }
        let e = ProtocolEngine(link: link, config: fastConfig()); await e.start()
        async let a = e.submit(.firmwareInfo)
        async let b = e.submit(.batteryVoltage)
        async let c = e.submit(.batteryChargeStatus)
        let frames = try await [a, b, c]
        #expect(frames.count == 3 && link.writes.count == 3)
        #expect(await e.stats.unsolicitedResponses == 0)
    }

    @Test func queueOverflowRejectsExtraCommands() async throws {
        var cfg = fastConfig(); cfg.maxQueuedCommands = 1; cfg.commandTimeout = .milliseconds(300); cfg.commandRetries = 0
        let link = FakeLink(); link.respond = { _ in [] }
        let e = ProtocolEngine(link: link, config: cfg); await e.start()
        let first = Task { try await e.submit(.firmwareInfo) }          // in flight
        _ = await eventually { link.writes.count == 1 }
        let second = Task { try await e.submit(.batteryVoltage) }       // queued
        try await Task.sleep(for: .milliseconds(30))
        await #expect(throws: ProtocolError.queueOverflow) { try await e.submit(.batteryChargeStatus) }
        _ = try? await first.value; _ = try? await second.value
    }

    @Test func snapshotsAreDeliveredInOrderWithStatistics() async throws {
        let link = FakeLink(); let e = ProtocolEngine(link: link, config: fastConfig()); await e.start()
        for c: UInt8 in [1, 2, 3, 7, 7, 8] { link.feed(Fixture.f9Report(counter: c)) }
        link.feed(Fixture.f9Report(length: 5))                           // invalid
        link.feed(Fixture.f9Report(), channel: GATT.inputCommon)         // unsupported
        var it = e.reportStream.makeAsyncIterator()
        var got: [UInt8] = []
        for _ in 0..<6 { if let s = await it.next() { got.append(s.counter) } }
        #expect(got == [1, 2, 3, 7, 7, 8])
        let st = await e.stats
        #expect(st.reportsParsed == 6 && st.lostReports == 3 && st.duplicateReports == 1)
        #expect(st.invalidReports == 1 && st.unsupportedReports == 1)
    }

    @Test func malformedResponsesAreCountedAndIgnored() async throws {
        let link = FakeLink(); let e = ProtocolEngine(link: link, config: fastConfig()); await e.start()
        link.sendResponse(Data([1, 2, 3]))
        #expect(await eventually { await e.stats.malformedResponses == 1 })
        #expect(await e.state == .idle)
    }

    @Test func recoverReinitialisesWithTheLastPlan() async throws {
        var cfg = fastConfig(); cfg.probeFirmware = false
        let link = FakeLink(); let feeder = link.startFeeding(); defer { feeder.cancel() }
        let e = ProtocolEngine(link: link, config: cfg)
        _ = try await e.initialize(plan: .featureMask(0x2F))
        let before = link.writes.count
        let r = try await e.recover()
        #expect(r.requestedMask == 0x2F && link.writes.count == before + 2)
        #expect(await e.state == .ready)
    }

    @Test func recoverFailsAfterTheAttemptBudget() async throws {
        var cfg = fastConfig(); cfg.probeFirmware = false; cfg.firstReportTimeout = .milliseconds(40)
        let e = ProtocolEngine(link: FakeLink(), config: cfg)
        await #expect(throws: ProtocolError.recoveryFailed) { try await e.recover() }
        #expect(await e.state == .failed(.recoveryFailed))
    }
}
