import Foundation

/// Connection state machine of the BLE Connection Manager (BLE-001 §6.1, §11.2).
public enum ConnectionState: Sendable, Equatable, CustomStringConvertible {
    case idle
    case scanning
    case connecting
    case discovering
    case validating
    case subscribing
    /// L3 work done; handoff to the protocol layer (L4) happens here (BLE-001 §6.3).
    case transportReady
    case reconnecting(attempt: Int)
    case failed(BTError)
    case rejected

    public var description: String {
        switch self {
        case .idle: "idle"
        case .scanning: "scanning"
        case .connecting: "connecting"
        case .discovering: "discovering"
        case .validating: "validating"
        case .subscribing: "subscribing"
        case .transportReady: "transportReady"
        case .reconnecting(let a): "reconnecting(\(a))"
        case .failed(let e): "failed(\(e.code))"
        case .rejected: "rejected"
        }
    }

    private var kind: String {
        switch self {
        case .reconnecting: "reconnecting"
        case .failed: "failed"
        default: description
        }
    }

    /// Allowed transitions. Anything not listed is a programming error and is logged.
    public func canTransition(to next: ConnectionState) -> Bool {
        let allowed: [String: Set<String>] = [
            "idle": ["scanning", "connecting", "reconnecting", "idle"],
            "scanning": ["idle", "connecting", "scanning", "failed"],
            "connecting": ["discovering", "failed", "idle"],
            "discovering": ["validating", "failed", "idle"],
            "validating": ["subscribing", "rejected", "failed", "idle"],
            "subscribing": ["transportReady", "failed", "idle"],
            "transportReady": ["idle", "reconnecting", "failed"],
            "reconnecting": ["connecting", "reconnecting", "failed", "idle"],
            "failed": ["idle", "scanning", "connecting", "reconnecting", "failed"],
            "rejected": ["idle", "scanning", "connecting"],
        ]
        return allowed[kind]?.contains(next.kind) ?? false
    }
}
