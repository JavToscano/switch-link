import Foundation

/// SL-VH-001..015 (API-001 §14). Only the codes this layer can raise are cases.
public enum VirtualHIDError: Int, Error, Sendable, CustomStringConvertible, CaseIterable {
    case creationFailed = 1
    case entitlementMissing = 2
    case invalidDescriptor = 3
    case activationFailed = 4
    case dispatchFailed = 5
    case accessibilityRequired = 6
    case removedBySystem = 7
    case recoveryFailed = 10
    case osUnsupported = 13

    public var code: String { String(format: "SL-VH-%03d", rawValue) }
    public var summary: String {
        switch self {
        case .creationFailed: "SwitchLink could not create the virtual controller."
        case .entitlementMissing: "The virtual controller needs a macOS entitlement that this build does not have."
        case .invalidDescriptor: "The virtual controller definition was rejected by macOS."
        case .activationFailed: "Could not start the virtual controller."
        case .dispatchFailed: "Input report dispatch failed."
        case .accessibilityRequired: "macOS needs Accessibility permission for the virtual controller."
        case .removedBySystem: "The virtual controller was removed."
        case .recoveryFailed: "SwitchLink could not restore the virtual controller after sleep."
        case .osUnsupported: "The virtual controller requires macOS 15 or later."
        }
    }
    public var description: String { "\(code) \(summary)" }
}
