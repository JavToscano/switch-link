import Foundation

/// Stable identifier of a peripheral (CoreBluetooth identifier; not a hardware address).
public struct PeripheralID: Hashable, Sendable, CustomStringConvertible {
    public let raw: UUID
    public init(_ raw: UUID) { self.raw = raw }
    public var description: String { raw.uuidString }
}

public enum CentralState: Sendable, Equatable {
    case unknown, resetting, unsupported, unauthorized, poweredOff, poweredOn
}

/// Events the transport (CoreBluetooth or a test double) reports to the Bluetooth Manager.
public enum BLETransportEvent: Sendable, Equatable {
    case stateChanged(CentralState)
    case discovered(PeripheralID, Advertisement)
    case connected(PeripheralID)
    case connectFailed(PeripheralID, message: String)
    case disconnected(PeripheralID, message: String?)
    case servicesDiscovered(PeripheralID, CapabilityProfile)
    case discoveryFailed(PeripheralID, message: String)
    case notifyStateChanged(PeripheralID, characteristic: String, enabled: Bool, message: String?)
    /// `hostTime` is a monotonic timestamp (ns) taken at the earliest point (NFR-004).
    case valueUpdated(PeripheralID, characteristic: String, value: Data, hostTime: UInt64)
    case rssiRead(PeripheralID, rssi: Int)
    case writeCapacity(PeripheralID, withoutResponse: Int)
}

/// Thin seam over CoreBluetooth (DBL-BLE in TST-001). All methods are non-blocking; results
/// arrive on `events`. Implementations confine CoreBluetooth objects to their own queue.
public protocol BLETransport: Sendable {
    var events: AsyncStream<BLETransportEvent> { get }
    func startScan(allowDuplicates: Bool)
    func stopScan()
    /// Resolves a previously seen identifier (CoreBluetooth `retrievePeripherals`).
    func isKnown(_ id: PeripheralID) -> Bool
    func connect(_ id: PeripheralID)
    func cancelConnection(_ id: PeripheralID)
    func discover(_ id: PeripheralID, serviceUUIDs: [String])
    func setNotify(_ id: PeripheralID, characteristic: String, enabled: Bool)
    func writeWithoutResponse(_ id: PeripheralID, characteristic: String, data: Data)
    func readRSSI(_ id: PeripheralID)
    /// Re-reads the write-without-response capacity; the value read at connect time can predate the MTU exchange.
    func refreshWriteCapacity(_ id: PeripheralID)
}

@inline(__always)
func hostTimeNanoseconds() -> UInt64 { DispatchTime.now().uptimeNanoseconds }
