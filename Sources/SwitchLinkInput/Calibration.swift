import Foundation

public struct Vec2: Sendable, Equatable, Codable {
    public var x: Float
    public var y: Float
    public init(_ x: Float, _ y: Float) { self.x = x; self.y = y }
    public static let zero = Vec2(0, 0)
    public var magnitude: Float { (x * x + y * y).squareRoot() }
}

public enum CalibrationSource: String, Sendable, Codable, Equatable {
    case switchLink, controllerUser, factory, fallback
}

/// Stick calibration in canonical form (INP-001 §5.2): neutral plus travel from neutral to each extreme.
public struct StickCalibration: Sendable, Equatable, Codable {
    public var neutralX: Float, neutralY: Float
    public var travelPosX: Float, travelPosY: Float
    public var travelNegX: Float, travelNegY: Float
    public var source: CalibrationSource

    public init(neutralX: Float, neutralY: Float, travelPosX: Float, travelPosY: Float,
                travelNegX: Float, travelNegY: Float, source: CalibrationSource) {
        self.neutralX = neutralX; self.neutralY = neutralY
        self.travelPosX = travelPosX; self.travelPosY = travelPosY
        self.travelNegX = travelNegX; self.travelNegY = travelNegY
        self.source = source
    }

    /// Nominal 12-bit values when nothing better exists (§5.4): neutral 2048, travel 2047.
    public static let fallback = StickCalibration(neutralX: 2048, neutralY: 2048, travelPosX: 2047, travelPosY: 2047,
                                                  travelNegX: 2047, travelNegY: 2047, source: .fallback)

    /// Plausibility checks of §6.4. Failing yields SL-IN-002.
    public func validate() throws {
        let values = [neutralX, neutralY, travelPosX, travelPosY, travelNegX, travelNegY]
        guard values.allSatisfy(\.isFinite) else { throw InputError.calibrationImplausible }
        for n in [neutralX, neutralY] where !(1200...2900).contains(n) { throw InputError.calibrationImplausible }
        for t in values.dropFirst(2) where !(600...2048).contains(t) { throw InputError.calibrationImplausible }
        let margin: Float = 64
        guard neutralX + travelPosX <= 4095 + margin, neutralX - travelNegX >= -margin,
              neutralY + travelPosY <= 4095 + margin, neutralY - travelNegY >= -margin
        else { throw InputError.calibrationImplausible }
    }

    /// §5.3, per axis: continuous at zero, each side scaled to ±1, clamped. Returns whether either axis saturated.
    public func normalize(rawX: UInt16, rawY: UInt16) -> (value: Vec2, saturated: Bool) {
        func axis(_ r: Float, _ n: Float, _ tp: Float, _ tn: Float) -> (Float, Bool) {
            let d = r - n
            let c = d >= 0 ? d / tp : d / tn
            return (min(1, max(-1, c)), abs(c) > 1)
        }
        let (x, sx) = axis(Float(rawX), neutralX, travelPosX, travelNegX)
        let (y, sy) = axis(Float(rawY), neutralY, travelPosY, travelNegY)
        return (Vec2(x, y), sx || sy)
    }
}

/// Calibration wizard logic (INP-001 §6.2): centre capture, then a range sweep with angular coverage.
/// Pure state machine fed with raw samples; the UI drives it. Parameters are provisional (PDP-IN-nn)
/// and live in `Parameters`, not in the logic.
public struct CalibrationSession: Sendable {
    public struct Parameters: Sendable {
        public var centerSamples = 64
        public var sigmaCenter: Float = 6          // raw counts
        public var sectors = 16
        /// A sector counts as covered when its farthest sample reaches this fraction of the largest radius
        /// seen in any sector. Relative on purpose: the sticks measured on hardware reach only about 0.84 of
        /// the nominal 2047 counts (PRO-001 §18), so a fixed 0.85 threshold would never be met.
        public var coverageThreshold: Float = 0.85
        /// Minimum largest radius (fraction of nominal travel) before the sweep can complete.
        public var minimumSweepRadius: Float = 0.4
        public init() {}
    }

    public enum Phase: Sendable, Equatable { case centerCapture, rangeSweep, review, failed }

    public private(set) var phase: Phase = .centerCapture
    public private(set) var parameters: Parameters
    private var center: [(Float, Float)] = []
    private var neutral = (x: Float(2048), y: Float(2048))
    private var minX: Float = 4095, maxX: Float = 0, minY: Float = 4095, maxY: Float = 0
    private var sectorMax: [Float]

    public init(parameters: Parameters = Parameters()) {
        self.parameters = parameters
        sectorMax = Array(repeating: 0, count: parameters.sectors)
    }

    public var centerProgress: Double { min(1, Double(center.count) / Double(parameters.centerSamples)) }
    private var overallMax: Float { sectorMax.max() ?? 0 }
    private var sectorsCovered: Int { sectorMax.filter { overallMax > 0 && $0 >= parameters.coverageThreshold * overallMax }.count }
    public var coverage: Double { Double(sectorsCovered) / Double(parameters.sectors) }

    public mutating func add(rawX: UInt16, rawY: UInt16) {
        let x = Float(rawX), y = Float(rawY)
        switch phase {
        case .centerCapture:
            center.append((x, y))
            guard center.count >= parameters.centerSamples else { return }
            let mx = center.map(\.0).reduce(0, +) / Float(center.count)
            let my = center.map(\.1).reduce(0, +) / Float(center.count)
            let sx = (center.map { ($0.0 - mx) * ($0.0 - mx) }.reduce(0, +) / Float(center.count)).squareRoot()
            let sy = (center.map { ($0.1 - my) * ($0.1 - my) }.reduce(0, +) / Float(center.count)).squareRoot()
            if sx <= parameters.sigmaCenter && sy <= parameters.sigmaCenter {
                neutral = (mx.rounded(), my.rounded()); phase = .rangeSweep
            } else {
                phase = .failed   // stick was moving during centre capture
            }
        case .rangeSweep:
            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            let dx = x - neutral.x, dy = y - neutral.y
            let r = (dx * dx + dy * dy).squareRoot() / 2047
            var angle = atan2(dy, dx); if angle < 0 { angle += 2 * .pi }
            let i = min(parameters.sectors - 1, Int(angle / (2 * .pi) * Float(parameters.sectors)))
            sectorMax[i] = max(sectorMax[i], r)
            if overallMax >= parameters.minimumSweepRadius, sectorsCovered == parameters.sectors { phase = .review }
        case .review, .failed: break
        }
    }

    /// Calibration computed from the sweep; valid only in `review`. Throws SL-IN-002 when implausible.
    public func result() throws -> StickCalibration {
        guard phase == .review else { throw InputError.calibrationInterrupted }
        let cal = StickCalibration(neutralX: neutral.x, neutralY: neutral.y,
                                   travelPosX: maxX - neutral.x, travelPosY: maxY - neutral.y,
                                   travelNegX: neutral.x - minX, travelNegY: neutral.y - minY, source: .switchLink)
        try cal.validate()
        return cal
    }

    /// Retry the sweep from the review screen (§6.2 `Review -> RangeSweep`).
    public mutating func retrySweep() {
        guard phase == .review else { return }
        minX = 4095; maxX = 0; minY = 4095; maxY = 0
        sectorMax = Array(repeating: 0, count: parameters.sectors)
        phase = .rangeSweep
    }
}
