import Foundation

/// Passive drift monitor (INP-001 §11.2). Advisory and low confidence: it taps the calibrated,
/// pre-deadzone value and never changes any setting. Parameters are provisional design values.
public struct DriftMonitor: Sendable {
    public struct Parameters: Sendable {
        public var minDurationSeconds: Double = 5
        public var minSamples = 30
        public var sigmaMax: Float = 0.01
        public var deltaLow: Float = 0.04
        public var deltaHigh: Float = 0.5
        public init() {}
    }

    private let p: Parameters
    private var window: [(t: UInt64, v: Vec2)] = []
    private var notified = false

    public init(parameters: Parameters = Parameters()) { p = parameters }

    /// Feeds one sample. `idle` must be false when any other input activity happened (button edge,
    /// other stick outside its deadzone), which restarts the window. Returns the mean offset the
    /// first time drift is suspected in this session (rate limited to once per session, §11.2).
    public mutating func add(_ v: Vec2, hostTime: UInt64, idle: Bool) -> Vec2? {
        guard idle else { window.removeAll(); return nil }
        window.append((hostTime, v))
        let n = Float(window.count)
        let mean = Vec2(window.map(\.v.x).reduce(0, +) / n, window.map(\.v.y).reduce(0, +) / n)
        let dev = window.map { max(abs($0.v.x - mean.x), abs($0.v.y - mean.y)) }.max() ?? 0
        if dev > p.sigmaMax { window = [(hostTime, v)]; return nil }   // moved: restart on the new position
        guard !notified, window.count >= p.minSamples,
              Double(hostTime - window[0].t) / 1e9 >= p.minDurationSeconds,
              (p.deltaLow...p.deltaHigh).contains(mean.magnitude) else { return nil }
        notified = true
        return mean
    }

    public mutating func reset() { window.removeAll(); notified = false }
}
