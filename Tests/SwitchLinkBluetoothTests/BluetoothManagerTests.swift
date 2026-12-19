import Foundation
import Testing
@testable import SwitchLinkBluetooth

private let device = PeripheralID(UUID(uuidString: "11111111-2222-3333-4444-555555555555")!)

private func ready(_ mock: MockBLETransport, config: BTConfig = fastConfig()) async -> BluetoothManager {
    let m = BluetoothManager(transport: mock, config: config)
    mock.emit(.stateChanged(.poweredOn))
    return m
}

private func connected(_ mock: MockBLETransport, config: BTConfig = fastConfig()) async throws -> BluetoothManager {
    let m = await ready(mock, config: config)
    try await m.connect(to: device)
    return m
}

private func goodAd() -> Advertisement {
    var b = [UInt8](repeating: 0, count: 26)
    b[0] = 0x53; b[1] = 0x05; b[7] = 0x69; b[8] = 0x20
    return Advertisement(manufacturerData: Data(b), rssi: -48)
}

struct BluetoothManagerTests {
    // FR-BT-001, FR-BT-002, FR-BT-010, FR-BT-011
    @Test func scanListsOnlyControllerCandidatesWithRSSI() async throws {
        let mock = MockBLETransport()
        let m = await ready(mock)
        try await m.startScan()
        let other = PeripheralID(UUID())
        mock.emit(.discovered(device, goodAd()))
        mock.emit(.discovered(other, Advertisement(manufacturerData: Data([0x4C, 0x00, 1]), rssi: -30)))
        #expect(await eventually { await m.candidates.count == 1 })
        let c = await m.candidates[device]
        #expect(c?.classification == .switch2ProHigh)
        #expect(c?.rssi == -48)
        #expect(await m.state == .scanning)
    }

    @Test func emptyScanReportsNoControllerFound() async throws {
        let mock = MockBLETransport()
        let m = await ready(mock)
        let events = await m.events()
        try await m.startScan()
        let saw = await sawEvent(events) { if case .error(.noControllerFound, _) = $0 { true } else { false } }
        #expect(saw)
        #expect(await m.state == .idle)
    }

    // FR-BT-004..007: connect, discover, subscribe -> handoff
    @Test func connectReachesTransportReadyAndRoutesNotifications() async throws {
        let mock = MockBLETransport()
        let m = try await connected(mock)
        #expect(await m.state == .transportReady)
        #expect(await m.inputChannel == .f9)
        #expect(await m.writeCapacity == 512)

        mock.emit(.valueUpdated(device, characteristic: GATT.inputF9, value: Data([1, 2, 3]), hostTime: 42))
        mock.emit(.valueUpdated(device, characteristic: GATT.responseOne, value: Data([9]), hostTime: 43))
        var inputs = m.inputNotifications.makeAsyncIterator()
        var responses = m.responseNotifications.makeAsyncIterator()
        let i = await inputs.next()
        let r = await responses.next()
        #expect(i == RawNotification(channel: GATT.inputF9, bytes: Data([1, 2, 3]), hostTime: 42))
        #expect(r?.channel == GATT.responseOne)
    }

    @Test func f8FirmwareVariantSelectsF8() async throws {
        let mock = MockBLETransport()
        var b = mock.behaviour; b.profile = MockBLETransport.proProfile(input: GATT.inputF8); mock.behaviour = b
        let m = try await connected(mock)
        #expect(await m.inputChannel == .f8)
    }

    @Test func connectLogsEvents() async throws {
        let m = try await connected(MockBLETransport())
        let log = await m.connectionLog.map(\.message)
        #expect(log.contains { $0.hasPrefix("connecting") })
        #expect(log.contains { $0.hasPrefix("transport ready") })
    }

    // SL-BT-004
    @Test func connectTimeoutFailsWithSLBT004() async throws {
        let mock = MockBLETransport()
        var b = mock.behaviour; b.answerConnect = false; mock.behaviour = b
        let m = await ready(mock)
        await #expect(throws: BTError.connectionFailed) { try await m.connect(to: device) }
        #expect(await m.state == .failed(.connectionFailed))
    }

    @Test func refusedConnectionFails() async throws {
        let mock = MockBLETransport()
        var b = mock.behaviour; b.refuseConnect = true; mock.behaviour = b
        let m = await ready(mock)
        await #expect(throws: BTError.connectionFailed) { try await m.connect(to: device) }
    }

    // SL-BT-005
    @Test func discoveryTimeoutFailsWithSLBT005() async throws {
        let mock = MockBLETransport()
        var b = mock.behaviour; b.answerDiscovery = false; mock.behaviour = b
        let m = await ready(mock)
        await #expect(throws: BTError.discoveryFailed) { try await m.connect(to: device) }
    }

    // SL-BT-013: second identity stage
    @Test func foreignDeviceIsRejectedAfterDiscovery() async throws {
        let mock = MockBLETransport()
        var b = mock.behaviour; b.profile = MockBLETransport.proProfile(nintendoService: false); mock.behaviour = b
        let m = await ready(mock)
        await #expect(throws: BTError.identityValidationFailed) { try await m.connect(to: device) }
        #expect(await m.state == .rejected)
    }

    // SL-BT-006
    @Test func missingCommandCharacteristicFails() async throws {
        let mock = MockBLETransport()
        var b = mock.behaviour; b.profile = MockBLETransport.proProfile(includeCommand: false); mock.behaviour = b
        let m = await ready(mock)
        await #expect(throws: BTError.requiredCharacteristicMissing) { try await m.connect(to: device) }
    }

    // SL-BT-007
    @Test func unconfirmedSubscriptionTimesOut() async throws {
        let mock = MockBLETransport()
        var b = mock.behaviour; b.confirmNotify = false; mock.behaviour = b
        let m = await ready(mock)
        await #expect(throws: BTError.subscriptionFailed) { try await m.connect(to: device) }
    }

    @Test func subscriptionErrorFails() async throws {
        let mock = MockBLETransport()
        var b = mock.behaviour; b.notifyError = "not permitted"; mock.behaviour = b
        let m = await ready(mock)
        await #expect(throws: BTError.subscriptionFailed) { try await m.connect(to: device) }
    }

    // SL-BT-015
    @Test func unknownIdentifierIsNotRetrievable() async throws {
        let mock = MockBLETransport()
        var b = mock.behaviour; b.knownPeripherals = false; mock.behaviour = b
        let m = await ready(mock)
        await #expect(throws: BTError.peripheralNotRetrievable) { try await m.connect(to: device) }
    }

    // SL-BT-001 / SL-BT-002
    @Test func unauthorizedAndPoweredOffAreReported() async throws {
        let a = MockBLETransport(); let ma = BluetoothManager(transport: a, config: fastConfig())
        a.emit(.stateChanged(.unauthorized))
        await #expect(throws: BTError.notAuthorized) { try await ma.startScan() }
        let b = MockBLETransport(); let mb = BluetoothManager(transport: b, config: fastConfig())
        b.emit(.stateChanged(.poweredOff))
        await #expect(throws: BTError.bluetoothUnavailable) { try await mb.connect(to: device) }
    }

    // Writes: SL-BT-008 / SL-BT-010
    @Test func writesRequireReadyStateAndFitCapacity() async throws {
        let mock = MockBLETransport()
        let m = await ready(mock)
        await #expect(throws: BTError.writeFailed) { try await m.writeCommand(Data([1])) }
        var b = mock.behaviour; b.writeCapacity = 8; mock.behaviour = b
        try await m.connect(to: device)
        try await m.writeCommand(Data(repeating: 0, count: 8))
        #expect(mock.writes.count == 1)
        await #expect(throws: BTError.mtuInsufficient) { try await m.writeCommand(Data(repeating: 0, count: 9)) }
    }

    // FR-BT-008 / FR-BT-009
    @Test func unexpectedDisconnectTriggersReconnectToReady() async throws {
        let mock = MockBLETransport()
        let m = try await connected(mock)
        mock.emit(.disconnected(device, message: "link lost"))
        #expect(await eventually { mock.connectCount == 2 })
        #expect(await eventually { await m.state == .transportReady })
        #expect(await m.connectionLog.contains { $0.message.hasPrefix("reconnected") })
    }

    @Test func userDisconnectDoesNotReconnect() async throws {
        let mock = MockBLETransport()
        let m = try await connected(mock)
        await m.disconnect()
        mock.emit(.disconnected(device, message: nil))
        try await Task.sleep(for: .milliseconds(150))
        #expect(mock.connectCount == 1)
        #expect(await m.state == .idle)
    }

    @Test func autoReconnectCanBeDisabled() async throws {
        var cfg = fastConfig(); cfg.autoReconnect = false
        let mock = MockBLETransport()
        let m = try await connected(mock, config: cfg)
        mock.emit(.disconnected(device, message: "lost"))
        #expect(await eventually { await m.state == .idle })
        #expect(mock.connectCount == 1)
    }

    // SL-BT-012
    @Test func exhaustedReconnectBudgetFailsWithSLBT012() async throws {
        let mock = MockBLETransport()
        let m = try await connected(mock)
        var b = mock.behaviour; b.refuseConnect = true; mock.behaviour = b
        mock.emit(.disconnected(device, message: "lost"))
        #expect(await eventually(timeout: .seconds(3)) { await m.state == .failed(.reconnectionFailed) })
        #expect(mock.connectCount == 1 + fastConfig().reconnect.maxAttempts)
    }

    // PDP-BT-07 / PDP-BT-08
    @Test func silentControllerRaisesNoFirstReportError() async throws {
        let m = try await connected(MockBLETransport())
        let events = await m.events()
        await m.armInputWatchdog()
        let saw = await sawEvent(events) {
            if case .error(.subscriptionFailed, let d) = $0 { d.contains("first input") } else { false }
        }
        #expect(saw)
    }

    @Test func stalledInputIsDetectedAfterReportsStop() async throws {
        let mock = MockBLETransport()
        let m = try await connected(mock)
        let events = await m.events()
        await m.armInputWatchdog()
        try await Task.sleep(for: .milliseconds(20))
        mock.emit(.valueUpdated(device, characteristic: GATT.inputF9, value: Data([0]), hostTime: 1))
        let saw = await sawEvent(events) { if case .error(.inputStalled, _) = $0 { true } else { false } }
        #expect(saw)
    }

    @Test func steadyInputDoesNotRaiseStall() async throws {
        let mock = MockBLETransport()
        let m = try await connected(mock)
        let events = await m.events()
        await m.armInputWatchdog()
        let feeder = Task {
            for i in 0..<40 {
                mock.emit(.valueUpdated(device, characteristic: GATT.inputF9, value: Data([UInt8(i)]), hostTime: UInt64(i)))
                try? await Task.sleep(for: .milliseconds(10))
            }
        }
        let saw = await sawEvent(events, timeout: .milliseconds(350)) {
            if case .error(.inputStalled, _) = $0 { true } else { false }
        }
        feeder.cancel()
        #expect(!saw)
    }

    @Test func rssiIsPublishedForTheConnectedDevice() async throws {
        let mock = MockBLETransport()
        let m = try await connected(mock)
        let events = await m.events()
        await m.requestRSSI()
        let saw = await sawEvent(events) { if case .rssi(_, -55) = $0 { true } else { false } }
        #expect(saw)
    }
}

struct ExtraNotificationTests {
    @Test func extraCharacteristicsAreSubscribedAndRoutedAsResponses() async throws {
        var cfg = fastConfig(); cfg.extraNotifications = [GATT.inputCommon]
        let mock = MockBLETransport()
        var b = mock.behaviour
        b.profile.services[0].characteristics.append(GATTCharacteristic(uuid: GATT.inputCommon, canNotify: true))
        mock.behaviour = b
        let m = BluetoothManager(transport: mock, config: cfg)
        mock.emit(.stateChanged(.poweredOn))
        try await m.connect(to: device)
        mock.emit(.valueUpdated(device, characteristic: GATT.inputCommon, value: Data([7]), hostTime: 5))
        var it = m.responseNotifications.makeAsyncIterator()
        let n = await it.next()
        #expect(n?.channel == GATT.inputCommon)
    }
}
