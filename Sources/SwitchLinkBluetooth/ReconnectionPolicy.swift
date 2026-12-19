import Foundation

/// Bounded exponential back-off with jitter (BLE-001 §11.2 rule 2, PDP-BT-09).
/// Pure value type so it can be tested without time or randomness.
public struct ReconnectionPolicy: Sendable, Equatable {
    public var maxAttempts: Int = 5
    public var baseDelay: Duration = .milliseconds(500)
    public var maxDelay: Duration = .seconds(8)
    /// Fraction of the delay added as jitter, 0...1.
    public var jitter: Double = 0.2

    public init() {}

    /// Delay before attempt `attempt` (0-based). `randomUnit` in 0...1 drives the jitter.
    public func delay(forAttempt attempt: Int, randomUnit: Double) -> Duration {
        let base = Double(baseDelay.components.seconds) + Double(baseDelay.components.attoseconds) / 1e18
        let cap = Double(maxDelay.components.seconds) + Double(maxDelay.components.attoseconds) / 1e18
        let exp = min(base * pow(2, Double(max(attempt, 0))), cap)
        let j = exp * jitter * min(max(randomUnit, 0), 1)
        return .seconds(min(exp + j, cap + cap * jitter))
    }

    public func shouldRetry(afterFailedAttempts n: Int) -> Bool { n < maxAttempts }
}
