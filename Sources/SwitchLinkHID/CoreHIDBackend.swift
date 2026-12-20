import Foundation
import Security
#if canImport(CoreHID)
import CoreHID

/// Backend A (HID-001 §4): a CoreHID `HIDVirtualDevice`. Needs the restricted entitlement
/// `com.apple.developer.hid.virtual.device` (PF-06, PF-07); without it creation fails, which this
/// type reports as SL-VH-002 when the entitlement is absent from the running process.
public actor CoreHIDBackend: VirtualDeviceBackend {
    public static let entitlementName = "com.apple.developer.hid.virtual.device"
    private var device: HIDVirtualDevice?

    public init() {}

    public func availability() async -> VirtualHIDAvailability {
        VirtualHIDAvailability(osSupported: true, entitlementPresent: Self.processHasEntitlement(), backend: "CoreHID")
    }

    /// Reads the entitlement from the running process's own signature. `nil` if it cannot be read.
    static func processHasEntitlement() -> Bool? {
        guard let task = SecTaskCreateFromSelf(nil) else { return nil }
        var error: Unmanaged<CFError>?
        let value = SecTaskCopyValueForEntitlement(task, entitlementName as CFString, &error)
        if error != nil { return nil }
        return (value as? Bool) ?? false
    }

    public func create(descriptor: Data, identity: VirtualDeviceIdentity) async throws {
        guard !descriptor.isEmpty else { throw VirtualHIDError.invalidDescriptor }
        let properties = HIDVirtualDevice.Properties(
            descriptor: descriptor, vendorID: identity.vendorID, productID: identity.productID,
            product: identity.product, manufacturer: identity.manufacturer,
            versionNumber: UInt64(identity.versionNumber), serialNumber: identity.serialNumber,
            uniqueID: identity.serialNumber)
        guard let d = HIDVirtualDevice(properties: properties) else {
            throw Self.processHasEntitlement() == false ? VirtualHIDError.entitlementMissing : VirtualHIDError.creationFailed
        }
        device = d
    }

    public func activate() async throws {
        guard let device else { throw VirtualHIDError.activationFailed }
        await device.activate(delegate: UnhandledReportDelegate())
    }

    public func dispatch(_ report: Data, timestamp: UInt64) async throws {
        guard let device else { throw VirtualHIDError.dispatchFailed }
        do { try await device.dispatchInputReport(data: report, timestamp: SuspendingClock.now) }
        catch { throw VirtualHIDError.dispatchFailed }
    }

    public func invalidate() async { device = nil }   // dropping the last reference removes the device
}

/// SL-VH-014: requests the gamepad does not implement get a defined default (HID-001 §9.4).
private struct UnhandledReportDelegate: HIDVirtualDeviceDelegate {
    func hidVirtualDevice(_ device: HIDVirtualDevice, receivedSetReportRequestOfType type: HIDReportType, id: HIDReportID?, data: Data) async throws {}
    func hidVirtualDevice(_ device: HIDVirtualDevice, receivedGetReportRequestOfType type: HIDReportType, id: HIDReportID?, maxSize: Int) async throws -> Data { Data() }
}
#endif
