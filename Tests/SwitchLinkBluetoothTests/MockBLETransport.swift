import Foundation
@testable import SwitchLinkBluetooth

/// DBL-BLE: scripted transport double (TST-001). Reacts to commands like a cooperative controller
/// unless a behaviour flag says otherwise.
final class MockBLETransport: BLETransport, @unchecked Sendable {
    let events: AsyncStream<BLETransportEvent>
    private let continuation: AsyncStream<BLETransportEvent>.Continuation
    private let lock = NSLock()

    struct Behaviour {
        var knownPeripherals = true
        var answerConnect = true
        var refuseConnect = false
        var answerDiscovery = true
        var profile = MockBLETransport.proProfile()
        var confirmNotify = true
        var notifyError: String?
        var writeCapacity = 512
    }
    private var _behaviour = Behaviour()
    var behaviour: Behaviour {
        get { lock.lock(); defer { lock.unlock() }; return _behaviour }
        set { lock.lock(); _behaviour = newValue; lock.unlock() }
    }
    private var _connectCount = 0
    private var _writes: [Data] = []
    var connectCount: Int { lock.lock(); defer { lock.unlock() }; return _connectCount }
    var writes: [Data] { lock.lock(); defer { lock.unlock() }; return _writes }

    init() { (events, continuation) = AsyncStream.makeStream(of: BLETransportEvent.self, bufferingPolicy: .unbounded) }

    func emit(_ e: BLETransportEvent) { continuation.yield(e) }

    static func proProfile(input: String = GATT.inputF9, includeCommand: Bool = true,
                           nintendoService: Bool = true) -> CapabilityProfile {
        var chars = [GATTCharacteristic(uuid: input, canNotify: true, canRead: true),
                     GATTCharacteristic(uuid: GATT.responseOne, canNotify: true),
                     GATTCharacteristic(uuid: GATT.responseTwo, canNotify: true)]
        if includeCommand { chars.append(GATTCharacteristic(uuid: GATT.command, canWriteWithoutResponse: true)) }
        return CapabilityProfile(services: [GATTService(uuid: nintendoService ? GATT.nintendoService : "1234", characteristics: chars)])
    }

    // BLETransport
    func startScan(allowDuplicates: Bool) {}
    func stopScan() {}
    func isKnown(_ id: PeripheralID) -> Bool { behaviour.knownPeripherals }
    func connect(_ id: PeripheralID) {
        let b = behaviour
        lock.lock(); _connectCount += 1; lock.unlock()
        if b.refuseConnect { emit(.connectFailed(id, message: "refused")) }
        else if b.answerConnect { emit(.connected(id)); emit(.writeCapacity(id, withoutResponse: b.writeCapacity)) }
    }
    func cancelConnection(_ id: PeripheralID) {}
    func discover(_ id: PeripheralID, serviceUUIDs: [String]) {
        let b = behaviour
        if b.answerDiscovery { emit(.servicesDiscovered(id, b.profile)) }
    }
    func setNotify(_ id: PeripheralID, characteristic: String, enabled: Bool) {
        let b = behaviour
        if let err = b.notifyError { emit(.notifyStateChanged(id, characteristic: characteristic, enabled: false, message: err)) }
        else if b.confirmNotify { emit(.notifyStateChanged(id, characteristic: GATT.normalize(characteristic), enabled: enabled, message: nil)) }
    }
    func writeWithoutResponse(_ id: PeripheralID, characteristic: String, data: Data) {
        lock.lock(); _writes.append(data); lock.unlock()
    }
    func readRSSI(_ id: PeripheralID) { emit(.rssiRead(id, rssi: -55)) }
    func refreshWriteCapacity(_ id: PeripheralID) { emit(.writeCapacity(id, withoutResponse: behaviour.writeCapacity)) }
}

/// Polls until `condition` holds; fails the test on timeout.
func eventually(timeout: Duration = .seconds(2), _ condition: @Sendable () async -> Bool) async -> Bool {
    let end = ContinuousClock.now + timeout
    while ContinuousClock.now < end {
        if await condition() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return await condition()
}

func fastConfig() -> BTConfig {
    var c = BTConfig()
    c.powerOnTimeout = .milliseconds(300)
    c.scanDuration = .milliseconds(150)
    c.connectTimeout = .milliseconds(150)
    c.discoveryTimeout = .milliseconds(150)
    c.subscriptionTimeout = .milliseconds(150)
    c.firstReportTimeout = .milliseconds(100)
    c.stallTimeout = .milliseconds(80)
    c.reconnect.maxAttempts = 3
    c.reconnect.baseDelay = .milliseconds(10)
    c.reconnect.maxDelay = .milliseconds(40)
    return c
}

/// Waits (bounded) until `events` yields one satisfying `match`; never hangs a test.
func sawEvent(_ events: AsyncStream<BluetoothEvent>, timeout: Duration = .seconds(2),
              _ match: @escaping @Sendable (BluetoothEvent) -> Bool) async -> Bool {
    await withTaskGroup(of: Bool.self) { group in
        group.addTask { for await e in events where match(e) { return true }; return false }
        group.addTask { try? await Task.sleep(for: timeout); return false }
        let first = await group.next() ?? false
        group.cancelAll()
        return first
    }
}
