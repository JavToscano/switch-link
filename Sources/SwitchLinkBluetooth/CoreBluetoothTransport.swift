import Foundation
@preconcurrency import CoreBluetooth

/// The only file that touches CoreBluetooth (ADR-003). All CoreBluetooth objects live on `queue`
/// and never leave it; events leaving this class are plain value types (BLE-001 §18).
///
/// Limits that shape the API (BLE-001 §14): no ATT handles, no connection-interval control,
/// no HCI/L2CAP. `connect` never times out by itself, so timeouts are owned by the manager.
public final class CoreBluetoothTransport: NSObject, BLETransport, @unchecked Sendable {
    public let events: AsyncStream<BLETransportEvent>
    private let continuation: AsyncStream<BLETransportEvent>.Continuation
    private let queue = DispatchQueue(label: "local.switchlink.ble", qos: .userInteractive)

    // Confined to `queue`.
    private var central: CBCentralManager?
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var pendingServiceCount: [UUID: Int] = [:]

    public override init() {
        (events, continuation) = AsyncStream.makeStream(of: BLETransportEvent.self, bufferingPolicy: .unbounded)
        super.init()
        // Creating the manager triggers the Bluetooth permission prompt (SEC-001).
        central = CBCentralManager(delegate: self, queue: queue, options: [CBCentralManagerOptionShowPowerAlertKey: true])
    }

    // MARK: BLETransport

    public func startScan(allowDuplicates: Bool) {
        queue.async { [self] in
            // Unfiltered scan: the advertisement has no documented service UUID (BLE-001 §5.1).
            central?.scanForPeripherals(withServices: nil,
                options: [CBCentralManagerScanOptionAllowDuplicatesKey: allowDuplicates])
        }
    }

    public func stopScan() { queue.async { [self] in central?.stopScan() } }

    public func isKnown(_ id: PeripheralID) -> Bool {
        queue.sync {
            if peripherals[id.raw] != nil { return true }
            if let p = central?.retrievePeripherals(withIdentifiers: [id.raw]).first {
                peripherals[id.raw] = p
                return true
            }
            return false
        }
    }

    public func connect(_ id: PeripheralID) {
        queue.async { [self] in
            guard let p = resolve(id) else {
                continuation.yield(.connectFailed(id, message: "peripheral not retrievable"))
                return
            }
            p.delegate = self
            central?.connect(p, options: nil)
        }
    }

    public func cancelConnection(_ id: PeripheralID) {
        queue.async { [self] in
            if let p = resolve(id) { central?.cancelPeripheralConnection(p) }
        }
    }

    public func discover(_ id: PeripheralID, serviceUUIDs: [String]) {
        queue.async { [self] in
            guard let p = resolve(id) else { return }
            pendingServiceCount[id.raw] = nil
            p.discoverServices(serviceUUIDs.isEmpty ? nil : serviceUUIDs.map { CBUUID(string: $0) })
        }
    }

    public func setNotify(_ id: PeripheralID, characteristic: String, enabled: Bool) {
        queue.async { [self] in
            guard let p = resolve(id), let c = find(characteristic, in: p) else {
                continuation.yield(.notifyStateChanged(id, characteristic: characteristic, enabled: false,
                                                       message: "characteristic not found"))
                return
            }
            p.setNotifyValue(enabled, for: c)
        }
    }

    public func writeWithoutResponse(_ id: PeripheralID, characteristic: String, data: Data) {
        queue.async { [self] in
            guard let p = resolve(id), let c = find(characteristic, in: p) else { return }
            p.writeValue(data, for: c, type: .withoutResponse)
        }
    }

    public func readRSSI(_ id: PeripheralID) {
        queue.async { [self] in resolve(id)?.readRSSI() }
    }

    public func refreshWriteCapacity(_ id: PeripheralID) {
        queue.async { [self] in
            guard let p = resolve(id) else { return }
            continuation.yield(.writeCapacity(id, withoutResponse: p.maximumWriteValueLength(for: .withoutResponse)))
        }
    }

    // MARK: Helpers (queue-confined)

    private func resolve(_ id: PeripheralID) -> CBPeripheral? {
        if let p = peripherals[id.raw] { return p }
        let p = central?.retrievePeripherals(withIdentifiers: [id.raw]).first
        if let p { peripherals[id.raw] = p }
        return p
    }

    private func find(_ uuid: String, in p: CBPeripheral) -> CBCharacteristic? {
        let key = GATT.normalize(uuid)
        for s in p.services ?? [] {
            for c in s.characteristics ?? [] where c.uuid.uuidString.uppercased() == key { return c }
        }
        return nil
    }

    private func profile(of p: CBPeripheral) -> CapabilityProfile {
        CapabilityProfile(services: (p.services ?? []).map { s in
            GATTService(uuid: s.uuid.uuidString, characteristics: (s.characteristics ?? []).map { c in
                GATTCharacteristic(
                    uuid: c.uuid.uuidString,
                    canNotify: c.properties.contains(.notify) || c.properties.contains(.indicate),
                    canRead: c.properties.contains(.read),
                    canWriteWithoutResponse: c.properties.contains(.writeWithoutResponse),
                    canWrite: c.properties.contains(.write))
            })
        })
    }

    private static func map(_ s: CBManagerState) -> CentralState {
        switch s {
        case .unknown: .unknown
        case .resetting: .resetting
        case .unsupported: .unsupported
        case .unauthorized: .unauthorized
        case .poweredOff: .poweredOff
        case .poweredOn: .poweredOn
        @unknown default: .unknown
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension CoreBluetoothTransport: CBCentralManagerDelegate {
    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        continuation.yield(.stateChanged(Self.map(central.state)))
    }

    public func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                               advertisementData: [String: Any], rssi RSSI: NSNumber) {
        peripherals[peripheral.identifier] = peripheral
        let ad = Advertisement(
            manufacturerData: advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data,
            localName: advertisementData[CBAdvertisementDataLocalNameKey] as? String,
            rssi: RSSI.intValue)
        continuation.yield(.discovered(PeripheralID(peripheral.identifier), ad))
    }

    public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.delegate = self
        let id = PeripheralID(peripheral.identifier)
        continuation.yield(.connected(id))
        continuation.yield(.writeCapacity(id, withoutResponse: peripheral.maximumWriteValueLength(for: .withoutResponse)))
    }

    public func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        continuation.yield(.connectFailed(PeripheralID(peripheral.identifier),
                                          message: error.map { "\(($0 as NSError).domain) \(($0 as NSError).code)" } ?? "unknown"))
    }

    public func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        pendingServiceCount[peripheral.identifier] = nil
        continuation.yield(.disconnected(PeripheralID(peripheral.identifier),
                                         message: error.map { "\(($0 as NSError).domain) \(($0 as NSError).code)" }))
    }
}

// MARK: - CBPeripheralDelegate

extension CoreBluetoothTransport: CBPeripheralDelegate {
    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        let id = PeripheralID(peripheral.identifier)
        if let error { continuation.yield(.discoveryFailed(id, message: error.localizedDescription)); return }
        let services = peripheral.services ?? []
        if services.isEmpty { continuation.yield(.servicesDiscovered(id, CapabilityProfile(services: []))); return }
        pendingServiceCount[peripheral.identifier] = services.count
        for s in services { peripheral.discoverCharacteristics(nil, for: s) }
    }

    public func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        let id = PeripheralID(peripheral.identifier)
        if let error { continuation.yield(.discoveryFailed(id, message: error.localizedDescription)); return }
        let left = (pendingServiceCount[peripheral.identifier] ?? 1) - 1
        pendingServiceCount[peripheral.identifier] = left
        if left <= 0 {
            pendingServiceCount[peripheral.identifier] = nil
            continuation.yield(.servicesDiscovered(id, profile(of: peripheral)))
        }
    }

    public func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        continuation.yield(.notifyStateChanged(PeripheralID(peripheral.identifier),
                                               characteristic: characteristic.uuid.uuidString.uppercased(),
                                               enabled: characteristic.isNotifying,
                                               message: error?.localizedDescription))
    }

    public func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        let t = hostTimeNanoseconds()          // earliest point (BLE-001 §8.1)
        guard error == nil, let value = characteristic.value else { return }
        continuation.yield(.valueUpdated(PeripheralID(peripheral.identifier),
                                         characteristic: characteristic.uuid.uuidString.uppercased(),
                                         value: value, hostTime: t))
    }

    public func peripheral(_ peripheral: CBPeripheral, didReadRSSI RSSI: NSNumber, error: Error?) {
        guard error == nil else { return }
        continuation.yield(.rssiRead(PeripheralID(peripheral.identifier), rssi: RSSI.intValue))
    }
}
