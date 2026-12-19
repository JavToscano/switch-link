import Foundation

/// Provisional design parameters (BLE-001 §10, PDP-BT-nn).
/// The documentation deliberately gives no numbers (no evidence exists); the values below are
/// engineering placeholders to be calibrated after PoC-BT-01 and then fixed in PERF-001.
public struct BTConfig: Sendable, Equatable {
    /// PDP-BT-01: wait for the central manager to reach poweredOn.
    public var powerOnTimeout: Duration = .seconds(5)
    /// PDP-BT-02: bounded scan duration.
    public var scanDuration: Duration = .seconds(30)
    /// PDP-BT-03: external connect timer (CoreBluetooth `connect` never times out).
    public var connectTimeout: Duration = .seconds(10)
    /// PDP-BT-04: per-phase GATT discovery timer.
    public var discoveryTimeout: Duration = .seconds(10)
    /// PDP-BT-05: each notification subscription must confirm within this time.
    public var subscriptionTimeout: Duration = .seconds(5)
    /// PDP-BT-07: first input report watchdog after subscribing.
    public var firstReportTimeout: Duration = .seconds(5)
    /// PDP-BT-08: no input for this long while connected is a stall.
    public var stallTimeout: Duration = .seconds(2)
    /// PDP-BT-09: reconnect policy.
    public var reconnect = ReconnectionPolicy()
    /// Auto-reconnect after an unexpected disconnect (FR-BT-009).
    public var autoReconnect = true
    /// Accept manufacturer data with company ID 0x057E plus the Pro PID (BLE-001 §5.2, contradiction C1).
    public var acceptAlternateCompanyID = true

    /// Additional notifiable characteristics to subscribe to (research captures, BLE-001 §8.2 'optional').
    /// Their notifications are delivered on `responseNotifications` tagged with the characteristic UUID.
    public var extraNotifications: [String] = []

    public init() {}
}
