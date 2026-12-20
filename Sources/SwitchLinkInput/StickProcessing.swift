import Foundation

public enum DeadzoneMode: String, Sendable, Equatable, Codable { case none, radial, axial }

/// Response curves applied to the magnitude after the deadzone (INP-001 §8).
public enum ResponseCurve: Sendable, Equatable, Codable {
    case linear
    case power(Float)          // p in [0.5, 3.0]
    case sCurve(Float)         // s in [0, 1]
    case piecewise([Vec2])     // 2...8 points (m, f), m strictly increasing from 0 to 1

    public func validate() throws {
        switch self {
        case .linear: break
        case .power(let p): guard (0.5...3.0).contains(p) else { throw InputError.invalidCurve }
        case .sCurve(let s): guard (0...1).contains(s) else { throw InputError.invalidCurve }
        case .piecewise(let pts):
            guard (2...8).contains(pts.count), pts.first?.x == 0, pts.first?.y == 0, pts.last?.x == 1 else { throw InputError.invalidCurve }
            for (a, b) in zip(pts, pts.dropFirst()) where !(b.x > a.x && b.y >= a.y) { throw InputError.invalidCurve }
            guard pts.allSatisfy({ (0...1).contains($0.y) }) else { throw InputError.invalidCurve }
        }
    }

    public func evaluate(_ m: Float) -> Float {
        let m = min(1, max(0, m))
        switch self {
        case .linear: return m
        case .power(let p): return Float(pow(Double(m), Double(p)))
        case .sCurve(let s): return (1 - s) * m + s * (3 * m * m - 2 * m * m * m)
        case .piecewise(let pts):
            for (a, b) in zip(pts, pts.dropFirst()) where m <= b.x {
                let t = (m - a.x) / (b.x - a.x)
                return a.y + t * (b.y - a.y)
            }
            return pts.last?.y ?? m
        }
    }
}

/// Per-stick processing settings (INP-001 §7 to §10). Defaults are provisional design values.
public struct StickConfig: Sendable, Equatable, Codable {
    /// SwitchLink treats +Y as up. Which raw Y direction is up has not been verified on hardware
    /// (INP-001 OI-IN-01): `flipWireY` is the single correction point.
    public var flipWireY = false
    public var invertX = false
    public var invertY = false
    public var swapXY = false
    public var deadzone: DeadzoneMode = .radial
    public var innerDeadzone: Float = 0.10
    public var outerDeadzone: Float = 0.98
    public var curve: ResponseCurve = .linear
    public var sensitivity: Float = 1.0
    /// Jitter hysteresis eps in [0, 0.02]; 0 disables (§10.1).
    public var hysteresis: Float = 0
    /// EMA time constant in milliseconds, [0, 50]; 0 disables (§10.2).
    public var emaTauMs: Float = 0
    /// Scale to the unit disc when the radial magnitude exceeds 1 (§5.3, off by default).
    public var gateCorrection = false

    public init() {}

    public func validate() throws {
        if deadzone != .none {
            guard (0...0.5).contains(innerDeadzone), outerDeadzone <= 1, outerDeadzone - innerDeadzone >= 0.05 - 1e-6
            else { throw InputError.invalidDeadzone }
        }
        try curve.validate()
        guard (0.25...2.0).contains(sensitivity) else { throw InputError.invalidSensitivity }
        guard (0...0.02).contains(hysteresis), (0...50).contains(emaTauMs) else { throw InputError.invalidAxisConfiguration }
    }
}

/// Values of one stick at every pipeline tap (INP-001 §4.3).
public struct StickTaps: Sendable, Equatable {
    public var raw: (x: UInt16, y: UInt16)
    public var calibrated: Vec2       // T1
    public var afterDeadzone: Vec2    // T2
    public var afterCurve: Vec2       // T3 (curve and sensitivity)
    public var output: Vec2           // T4 (filter applied; remap happens later)
    public var saturated: Bool

    public static func == (a: StickTaps, b: StickTaps) -> Bool {
        a.raw == b.raw && a.calibrated == b.calibrated && a.afterDeadzone == b.afterDeadzone
            && a.afterCurve == b.afterCurve && a.output == b.output && a.saturated == b.saturated
    }
}

/// One stick's pipeline with its filter state.
struct StickPipeline: Sendable {
    private var previous: Vec2?
    private var previousTime: UInt64?

    mutating func reset() { previous = nil; previousTime = nil }

    mutating func process(rawX: UInt16, rawY: UInt16, hostTime: UInt64, calibration: StickCalibration, config: StickConfig) -> StickTaps {
        // S2 calibrate and normalise
        var (c, saturated) = calibration.normalize(rawX: rawX, rawY: rawY)
        if config.flipWireY { c.y = -c.y }
        if config.gateCorrection, c.magnitude > 1 { let m = c.magnitude; c = Vec2(c.x / m, c.y / m) }
        let calibrated = c

        // S3 invert and swap
        var v = c
        if config.invertX { v.x = -v.x }
        if config.invertY { v.y = -v.y }
        if config.swapXY { v = Vec2(v.y, v.x) }

        // S4 deadzone
        let dz = Deadzone.apply(config.deadzone, inner: config.innerDeadzone, outer: config.outerDeadzone, v)

        // S5 curve and S6 sensitivity (on magnitude for radial, per axis otherwise)
        let curved = Self.curve(dz, config)

        // S7 filter
        var out = curved
        if config.emaTauMs > 0, let p = previous, let t = previousTime, hostTime > t {
            let dt = Float(Double(hostTime - t) / 1e9)
            let tau = config.emaTauMs / 1000
            if dt <= 4 * tau {
                let alpha = 1 - Float(exp(Double(-dt / tau)))
                out = Vec2(p.x + alpha * (out.x - p.x), p.y + alpha * (out.y - p.y))
            }
        }
        if config.hysteresis > 0, let p = previous {
            if abs(out.x - p.x) < config.hysteresis { out.x = p.x }
            if abs(out.y - p.y) < config.hysteresis { out.y = p.y }
        }
        previous = out; previousTime = hostTime

        return StickTaps(raw: (rawX, rawY), calibrated: calibrated, afterDeadzone: dz, afterCurve: curved, output: out, saturated: saturated)
    }

    private static func curve(_ v: Vec2, _ cfg: StickConfig) -> Vec2 {
        func shape(_ m: Float) -> Float { min(1, max(0, cfg.sensitivity * cfg.curve.evaluate(m))) }
        switch cfg.deadzone {
        case .axial:
            func axis(_ a: Float) -> Float { a < 0 ? -shape(-a) : shape(a) }
            return Vec2(axis(v.x), axis(v.y))
        case .radial, .none:
            let m = v.magnitude
            guard m > 0 else { return .zero }
            let s = shape(min(1, m)) / m
            return Vec2(v.x * s, v.y * s)
        }
    }
}

enum Deadzone {
    static func apply(_ mode: DeadzoneMode, inner: Float, outer: Float, _ v: Vec2) -> Vec2 {
        switch mode {
        case .none: return v
        case .radial:   // §7.2
            let m = v.magnitude
            if m <= inner { return .zero }
            let s = min(1, (m - inner) / (outer - inner))
            return Vec2(v.x / m * s, v.y / m * s)
        case .axial:    // §7.3
            func axis(_ a: Float) -> Float {
                let m = abs(a)
                if m <= inner { return 0 }
                let s = min(1, (m - inner) / (outer - inner))
                return a < 0 ? -s : s
            }
            return Vec2(axis(v.x), axis(v.y))
        }
    }
}
