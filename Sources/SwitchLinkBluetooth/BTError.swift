import Foundation

/// Connectivity subset of the unified error catalogue (API-001 §9.1, BLE-001 §16).
/// API-001 is authoritative on any numbering conflict.
public enum BTError: Int, Error, Sendable, CustomStringConvertible, CaseIterable {
    case bluetoothUnavailable = 1
    case notAuthorized = 2
    case noControllerFound = 3
    case connectionFailed = 4
    case discoveryFailed = 5
    case requiredCharacteristicMissing = 6
    case subscriptionFailed = 7
    case writeFailed = 8
    case writeQueueTimeout = 9
    case mtuInsufficient = 10
    case inputStalled = 11
    case reconnectionFailed = 12
    case identityValidationFailed = 13
    case unexpectedDisconnect = 14
    case peripheralNotRetrievable = 15

    /// Catalogue code, e.g. `SL-BT-004`.
    public var code: String { String(format: "SL-BT-%03d", rawValue) }

    public var description: String { "\(code) \(summary)" }

    public var summary: String {
        switch self {
        case .bluetoothUnavailable: "Bluetooth unavailable / powered off"
        case .notAuthorized: "Bluetooth not authorized"
        case .noControllerFound: "No controller found"
        case .connectionFailed: "Connection failed / timeout"
        case .discoveryFailed: "GATT discovery failed"
        case .requiredCharacteristicMissing: "Required characteristic missing"
        case .subscriptionFailed: "Notification subscription failed"
        case .writeFailed: "Write failed / not ready"
        case .writeQueueTimeout: "Write queue overflow/timeout"
        case .mtuInsufficient: "MTU insufficient"
        case .inputStalled: "Input stream stalled"
        case .reconnectionFailed: "Reconnection failed"
        case .identityValidationFailed: "Identity validation failed"
        case .unexpectedDisconnect: "Unexpected disconnect"
        case .peripheralNotRetrievable: "Peripheral not retrievable"
        }
    }
}
