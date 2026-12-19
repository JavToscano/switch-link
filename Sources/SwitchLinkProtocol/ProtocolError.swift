import Foundation

/// Protocol subset of the unified error catalogue (API-001 §9.1, SL-PR-001..014).
/// API-001 is authoritative on any numbering conflict.
public enum ProtocolError: Int, Error, Sendable, CustomStringConvertible, CaseIterable {
    case initFailed = 1
    case commandTimeout = 2
    case malformedResponse = 3
    case invalidPacketLength = 4
    case unknownReport = 5
    case counterDiscontinuity = 6
    case stateViolation = 7
    case unsupportedFirmware = 8
    case deviceRejected = 9
    case calibrationInvalid = 10
    case recoveryFailed = 11
    case queueOverflow = 12
    case pairingFailed = 13
    case featureMaskNotApplied = 14

    public var code: String { String(format: "SL-PR-%03d", rawValue) }
    public var description: String { "\(code) \(summary)" }

    public var summary: String {
        switch self {
        case .initFailed: "Protocol initialisation failed"
        case .commandTimeout: "Command timed out"
        case .malformedResponse: "Malformed or unexpected response"
        case .invalidPacketLength: "Invalid packet length"
        case .unknownReport: "Unknown report type / identifier"
        case .counterDiscontinuity: "Report counter discontinuity"
        case .stateViolation: "Protocol state violation"
        case .unsupportedFirmware: "Unsupported firmware / no compatible protocol profile"
        case .deviceRejected: "Device rejected a read/write request"
        case .calibrationInvalid: "Calibration data invalid or implausible"
        case .recoveryFailed: "Protocol recovery failed"
        case .queueOverflow: "Command queue overflow"
        case .pairingFailed: "Pairing/key-exchange procedure failed"
        case .featureMaskNotApplied: "Feature mask not applied"
        }
    }
}
