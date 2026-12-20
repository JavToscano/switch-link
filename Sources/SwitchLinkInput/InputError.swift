import Foundation

/// Input subset of the unified error catalogue (API-001 §9.1, SL-IN-001..014). API-001 is
/// authoritative on numbering (INP-001's prose uses older numbers).
public enum InputError: Int, Error, Sendable, CustomStringConvertible, CaseIterable {
    case calibrationMissing = 1
    case calibrationImplausible = 2
    case axisOutOfRange = 3
    case driftSuspected = 4
    case invalidDeadzone = 5
    case invalidCurve = 6
    case remapConflict = 7
    case inconsistentButtonState = 8
    case pipelineOverflow = 9
    case invalidSensitivity = 10
    case unknownButtonBit = 11
    case invalidAxisConfiguration = 12
    case calibrationInterrupted = 13
    case inputStale = 14

    public var code: String { String(format: "SL-IN-%03d", rawValue) }
    public var description: String { "\(code) \(summary)" }

    public var summary: String {
        switch self {
        case .calibrationMissing: "Stick calibration missing"
        case .calibrationImplausible: "Calibration values implausible"
        case .axisOutOfRange: "Axis value out of expected range"
        case .driftSuspected: "Stick drift suspected"
        case .invalidDeadzone: "Invalid deadzone configuration"
        case .invalidCurve: "Invalid response curve"
        case .remapConflict: "Button remap conflict"
        case .inconsistentButtonState: "Inconsistent button state"
        case .pipelineOverflow: "Input pipeline overflow"
        case .invalidSensitivity: "Invalid sensitivity value"
        case .unknownButtonBit: "Unknown button bit set"
        case .invalidAxisConfiguration: "Invalid axis inversion/mapping configuration"
        case .calibrationInterrupted: "Calibration procedure interrupted"
        case .inputStale: "Input stale, forced neutral"
        }
    }
}
