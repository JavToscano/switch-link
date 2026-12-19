import Foundation

/// Provisional protocol parameters. Every value is a design decision (PDP-PR-nn), not a source fact
/// (PRO-001 §6.2, FR-PR-007); they must be validated on hardware before being relied on.
public struct ProtocolConfig: Sendable {
    /// PDP-PR-01: time to wait for a command response.
    public var commandTimeout: Duration = .seconds(2)
    /// PDP-PR-02: retries after a command timeout before the step fails.
    public var commandRetries: Int = 1
    /// PDP-PR-03: pause between the feature-select "set mask" and "enable" commands
    /// (500 ms in the console trace and in the PoC runs, PRO-001 §8).
    public var featureStepGap: Duration = .milliseconds(500)
    /// PDP-PR-04: time to wait for the first valid input report after init.
    public var firstReportTimeout: Duration = .seconds(3)
    /// PDP-PR-05: whether init reads firmware info (read-only command 0x10 sub 0x01). Not yet
    /// exercised on hardware: on timeout init continues in degraded mode.
    public var probeFirmware: Bool = true
    /// PDP-PR-06: bounded queue of commands waiting for the single in-flight slot.
    public var maxQueuedCommands: Int = 16
    /// PDP-PR-07: re-initialisation attempts in `recover`.
    public var recoveryAttempts: Int = 2

    public init() {}
}
