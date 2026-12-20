import Foundation

/// Properties of the virtual device (HID-001 §9.1, §9.5). Neutral SwitchLink identity by default (P1):
/// no impersonation of another vendor's device.
public struct VirtualDeviceIdentity: Sendable, Equatable {
    public var vendorID: UInt32
    public var productID: UInt32
    public var product: String
    public var manufacturer: String
    /// Stable per physical controller; never a raw Bluetooth identifier (DP-VH-07).
    public var serialNumber: String
    public var versionNumber: UInt32

    /// 0x0000 / 0x0000 is a placeholder: SwitchLink owns no USB vendor ID (HID-001 §9.5, legal item in RISK-001).
    public init(vendorID: UInt32 = 0, productID: UInt32 = 0, product: String = "SwitchLink Virtual Gamepad",
                manufacturer: String = "SwitchLink", serialNumber: String = "SL-0001", versionNumber: UInt32 = 1) {
        self.vendorID = vendorID; self.productID = productID; self.product = product
        self.manufacturer = manufacturer; self.serialNumber = serialNumber; self.versionNumber = versionNumber
    }
}

public struct VirtualHIDAvailability: Sendable, Equatable {
    public var osSupported: Bool
    /// `nil` when it cannot be determined.
    public var entitlementPresent: Bool?
    public var backend: String

    public var summary: String {
        if !osSupported { return VirtualHIDError.osUnsupported.description }
        if entitlementPresent == false { return VirtualHIDError.entitlementMissing.description }
        return "available"
    }
}

/// The isolation point between the lifecycle above and the mechanism below (HID-001 §2.1 rule 1,
/// API-001 `VirtualHIDManager`). CoreHID is backend A; a DriverKit backend B would conform too.
public protocol VirtualDeviceBackend: Sendable {
    func availability() async -> VirtualHIDAvailability
    func create(descriptor: Data, identity: VirtualDeviceIdentity) async throws
    func activate() async throws
    func dispatch(_ report: Data, timestamp: UInt64) async throws
    /// Idempotent.
    func invalidate() async
}
