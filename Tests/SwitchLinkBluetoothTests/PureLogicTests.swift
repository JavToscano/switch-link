import Foundation
import Testing
@testable import SwitchLinkBluetooth

/// TC-BT-002 / TC-BT-003 (identity), TC-BT-009 (policy), error catalogue naming.
struct AdvertisementClassifierTests {
    let classifier = AdvertisementClassifier()

    /// 26-byte manufacturer data shaped per PRO-001 §4.3 (company ID, VID at 5, PID at 7). Values
    /// are test fixtures built from the documented offsets, not captures from a real device.
    func mfg(company: UInt16, pid: UInt16, length: Int = 26) -> Data {
        var b = [UInt8](repeating: 0, count: length)
        b[0] = UInt8(company & 0xFF); b[1] = UInt8(company >> 8)
        if length > 6 { b[5] = 0x7E; b[6] = 0x05 }
        if length > 8 { b[7] = UInt8(pid & 0xFF); b[8] = UInt8(pid >> 8) }
        return Data(b)
    }

    @Test func proControllerWithNintendoCompanyIDIsHigh() {
        let ad = Advertisement(manufacturerData: mfg(company: 0x0553, pid: 0x2069), rssi: -50)
        #expect(classifier.classify(ad) == .switch2ProHigh)
    }
    @Test func alternateCompanyIDWithProPIDIsMedium() {
        let ad = Advertisement(manufacturerData: mfg(company: 0x057E, pid: 0x2069), rssi: -50)
        #expect(classifier.classify(ad) == .switch2ProMedium)
    }
    @Test func alternateCompanyIDCanBeDisabled() {
        let c = AdvertisementClassifier(acceptAlternateCompanyID: false)
        let ad = Advertisement(manufacturerData: mfg(company: 0x057E, pid: 0x2069), rssi: -50)
        #expect(c.classify(ad) == .nonCandidate)
    }
    @Test(arguments: [UInt16(0x2066), 0x2067, 0x2068, 0x2073])
    func otherSwitch2ProductsAreNotOffered(pid: UInt16) {
        let ad = Advertisement(manufacturerData: mfg(company: 0x0553, pid: pid), rssi: -50)
        let cls = classifier.classify(ad)
        #expect(cls == .otherNintendoSwitch2)
        #expect(!cls.isConnectable)
    }
    @Test func unknownPIDIsUnknownNintendo() {
        let ad = Advertisement(manufacturerData: mfg(company: 0x0553, pid: 0x1234), rssi: -50)
        #expect(classifier.classify(ad) == .unknownNintendo)
    }
    @Test func shortNintendoPayloadIsUnknown() {
        let ad = Advertisement(manufacturerData: mfg(company: 0x0553, pid: 0x2069, length: 5), rssi: -50)
        #expect(classifier.classify(ad) == .unknownNintendo)
    }
    @Test func otherVendorsAndMissingDataAreNonCandidates() {
        #expect(classifier.classify(Advertisement(manufacturerData: mfg(company: 0x004C, pid: 0x2069), rssi: -40)) == .nonCandidate)
        #expect(classifier.classify(Advertisement(manufacturerData: nil, rssi: -40)) == .nonCandidate)
        #expect(classifier.classify(Advertisement(manufacturerData: Data([0x53]), rssi: -40)) == .nonCandidate)
    }
    @Test func nameAloneNeverIdentifiesTheController() {
        let ad = Advertisement(manufacturerData: nil, localName: "Pro Controller", rssi: -40)
        #expect(classifier.classify(ad) == .nonCandidate)
    }
}

struct GATTRulesTests {
    @Test func inputChannelPrefersF9ThenF8ThenCommon() {
        let both = MockBLETransport.proProfile(input: GATT.inputF9)
        #expect(InputChannelSelector.select(from: both) == .f9)
        let f8 = MockBLETransport.proProfile(input: GATT.inputF8)
        #expect(InputChannelSelector.select(from: f8) == .f8)
        let common = MockBLETransport.proProfile(input: GATT.inputCommon)
        #expect(InputChannelSelector.select(from: common) == .common)
    }
    @Test func f9WinsWhenBothArePresent() {
        var p = MockBLETransport.proProfile(input: GATT.inputF8)
        p.services[0].characteristics.append(GATTCharacteristic(uuid: GATT.inputF9, canNotify: true))
        #expect(InputChannelSelector.select(from: p) == .f9)
    }
    @Test func nonNotifiableInputIsSkipped() {
        var p = MockBLETransport.proProfile(input: GATT.inputF8)
        p.services[0].characteristics.append(GATTCharacteristic(uuid: GATT.inputF9, canNotify: false))
        #expect(InputChannelSelector.select(from: p) == .f8)
    }
    @Test func noInputCharacteristicMeansNoSelection() {
        let p = CapabilityProfile(services: [GATTService(uuid: GATT.nintendoService,
            characteristics: [GATTCharacteristic(uuid: GATT.command, canWriteWithoutResponse: true)])])
        #expect(InputChannelSelector.select(from: p) == nil)
    }
    @Test func identityNeedsServiceCommandAndInput() {
        #expect(IdentityValidator.validate(MockBLETransport.proProfile()))
        #expect(!IdentityValidator.validate(MockBLETransport.proProfile(nintendoService: false)))
        #expect(!IdentityValidator.validate(MockBLETransport.proProfile(includeCommand: false)))
    }
    @Test func uuidMatchingIsCaseInsensitive() {
        let p = CapabilityProfile(services: [GATTService(uuid: GATT.nintendoService.lowercased(), characteristics: [])])
        #expect(p.hasService(GATT.nintendoService))
    }
}

struct ReconnectionPolicyTests {
    @Test func delayDoublesAndIsCapped() {
        var p = ReconnectionPolicy()
        p.baseDelay = .seconds(1); p.maxDelay = .seconds(5); p.jitter = 0
        #expect(p.delay(forAttempt: 0, randomUnit: 0) == .seconds(1))
        #expect(p.delay(forAttempt: 1, randomUnit: 0) == .seconds(2))
        #expect(p.delay(forAttempt: 2, randomUnit: 0) == .seconds(4))
        #expect(p.delay(forAttempt: 3, randomUnit: 0) == .seconds(5))
        #expect(p.delay(forAttempt: 30, randomUnit: 0) == .seconds(5))
    }
    @Test func jitterStaysWithinBounds() {
        var p = ReconnectionPolicy()
        p.baseDelay = .seconds(1); p.maxDelay = .seconds(8); p.jitter = 0.2
        #expect(p.delay(forAttempt: 0, randomUnit: 1) == .seconds(1.2))
        #expect(p.delay(forAttempt: 0, randomUnit: 5) == .seconds(1.2))   // clamped
        #expect(p.delay(forAttempt: 0, randomUnit: -1) == .seconds(1))
    }
    @Test func retriesAreBounded() {
        var p = ReconnectionPolicy(); p.maxAttempts = 3
        #expect(p.shouldRetry(afterFailedAttempts: 2))
        #expect(!p.shouldRetry(afterFailedAttempts: 3))
    }
}

struct StateAndErrorTests {
    @Test func happyPathTransitionsAreLegal() {
        let path: [ConnectionState] = [.idle, .scanning, .connecting, .discovering, .validating, .subscribing, .transportReady]
        for (a, b) in zip(path, path.dropFirst()) { #expect(a.canTransition(to: b), "\(a) -> \(b)") }
    }
    @Test func illegalTransitionsAreRejected() {
        #expect(!ConnectionState.idle.canTransition(to: .transportReady))
        #expect(!ConnectionState.connecting.canTransition(to: .subscribing))
        #expect(!ConnectionState.scanning.canTransition(to: .discovering))
    }
    @Test func reconnectCycleIsLegal() {
        #expect(ConnectionState.transportReady.canTransition(to: .reconnecting(attempt: 0)))
        #expect(ConnectionState.reconnecting(attempt: 0).canTransition(to: .connecting))
        #expect(ConnectionState.failed(.connectionFailed).canTransition(to: .reconnecting(attempt: 1)))
        #expect(ConnectionState.failed(.connectionFailed).canTransition(to: .failed(.reconnectionFailed)))
    }
    @Test func errorCodesFollowTheCatalogueFormat() {
        #expect(BTError.connectionFailed.code == "SL-BT-004")
        #expect(BTError.peripheralNotRetrievable.code == "SL-BT-015")
        #expect(Set(BTError.allCases.map(\.code)).count == BTError.allCases.count)
        #expect(BTError.allCases.count == 15)
    }
}
