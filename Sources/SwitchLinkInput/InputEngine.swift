import Foundation
import SwitchLinkProtocol

public enum StickSide: Sendable, Equatable { case left, right }

public enum InputEvent: Sendable, Equatable {
    case buttonPressed(LogicalButton)
    case buttonReleased(LogicalButton)
    case hatChanged(old: Hat, new: Hat)
    case stickMoved(StickSide, Vec2)
    case reportGap(missed: Int)
    case driftSuspected(StickSide, offset: Vec2)
    case calibrationChanged(StickSide, CalibrationSource)
    case fault(InputError)
}

public struct InputQuality: Sendable, Equatable {
    public var leftCalibration: CalibrationSource = .fallback
    public var rightCalibration: CalibrationSource = .fallback
    public var driftSuspected: Set<SideBox> = []
    public var reportGap = false
    /// Left/right in a Hashable wrapper to keep `StickSide` simple.
    public struct SideBox: Hashable, Sendable { public var isLeft: Bool }
}

/// The unit produced by the engine (INP-001 §3.5). Motion and battery are separate models.
public struct NormalizedInputState: Sendable, Equatable {
    public var generation: UInt64
    public var sourceCounter: UInt8?
    public var receivedAt: UInt64
    public var buttons: ButtonSet
    public var pressed: ButtonSet
    public var released: ButtonSet
    public var hat: Hat
    public var leftStick: Vec2
    public var rightStick: Vec2
    public var leftTaps: StickTaps?
    public var rightTaps: StickTaps?
    public var quality: InputQuality

    public static let neutral = NormalizedInputState(
        generation: 0, sourceCounter: nil, receivedAt: 0, buttons: [], pressed: [], released: [], hat: .neutral,
        leftStick: .zero, rightStick: .zero, leftTaps: nil, rightTaps: nil, quality: InputQuality())
}

public struct InputConfig: Sendable, Equatable {
    public var left = StickConfig()
    public var right = StickConfig()
    public var mapping = ButtonMapping.identity
    public var socd = SOCDPolicy.neutral
    public var leftCalibration = StickCalibration.fallback
    public var rightCalibration = StickCalibration.fallback
    public init() {}

    /// Validates every part; the first failure is reported with its SL-IN code and nothing is applied.
    public func validate() throws {
        try left.validate(); try right.validate(); try mapping.validate()
        for c in [leftCalibration, rightCalibration] where c.source != .fallback { try c.validate() }
    }
}

/// L5 Input Engine (INP-001): turns decoded snapshots into normalised state and events. A pure,
/// deterministic value type: the same snapshots and configuration always give the same output, so it
/// is fully unit-testable. Configuration changes apply atomically at a frame boundary (§13.4, §17.3).
public struct InputEngine: Sendable {
    public private(set) var config: InputConfig
    public private(set) var state = NormalizedInputState.neutral
    public private(set) var outOfRangeCount = 0

    private var left = StickPipeline()
    private var right = StickPipeline()
    private var leftDrift = DriftMonitor()
    private var rightDrift = DriftMonitor()
    private var lastCounter: UInt8?
    private var generation: UInt64 = 0
    private var previousRawButtons = ButtonSet()
    private var driftFlags: (left: Bool, right: Bool) = (false, false)

    public init(config: InputConfig = InputConfig()) { self.config = config }

    /// Atomically replaces the configuration. On failure the previous one stays active (SL-IN-005..012).
    public mutating func apply(_ new: InputConfig) throws {
        try new.validate()
        config = new
    }

    /// Emits the neutral state (§3.6) after connection loss, sleep or stop, and resets filters.
    public mutating func neutral() -> NormalizedInputState {
        left.reset(); right.reset(); lastCounter = nil; previousRawButtons = []
        generation += 1
        var q = InputQuality()
        q.leftCalibration = config.leftCalibration.source; q.rightCalibration = config.rightCalibration.source
        let released = state.buttons
        state = NormalizedInputState(generation: generation, sourceCounter: nil, receivedAt: state.receivedAt, buttons: [],
                                     pressed: [], released: released, hat: .neutral, leftStick: .zero, rightStick: .zero,
                                     leftTaps: nil, rightTaps: nil, quality: q)
        return state
    }

    /// Processes one decoded snapshot; returns the new state and the events derived from it, ordered
    /// buttons, hat, sticks (§14.3).
    public mutating func process(_ s: ControllerSnapshot) -> (state: NormalizedInputState, events: [InputEvent]) {
        var events: [InputEvent] = []
        generation += 1

        // Loss detection (§15.3): a gap is statistics, not a fault.
        var gap = 0
        if let last = lastCounter, s.counter != last { gap = Int(s.counter &- last &- 1) }
        lastCounter = s.counter
        if gap > 0 { events.append(.reportGap(missed: gap)) }

        // Buttons: logical set, SOCD, remap (§12)
        let physical = ButtonSet(protocolButtons: s.buttons)
        let (resolved, inconsistent) = config.socd.resolve(physical, previous: previousRawButtons)
        if inconsistent { events.append(.fault(.inconsistentButtonState)) }
        previousRawButtons = physical
        let buttons = config.mapping.apply(resolved)
        let pressed = buttons.subtracting(state.buttons)
        let released = state.buttons.subtracting(buttons)
        for b in pressed.buttons { events.append(.buttonPressed(b)) }
        for b in released.buttons { events.append(.buttonReleased(b)) }
        let hat = Hat(buttons)
        if hat != state.hat { events.append(.hatChanged(old: state.hat, new: hat)) }

        // Sticks (§4.1)
        let lt = left.process(rawX: s.leftStick.x, rawY: s.leftStick.y, hostTime: s.hostTime,
                              calibration: config.leftCalibration, config: config.left)
        let rt = right.process(rawX: s.rightStick.x, rawY: s.rightStick.y, hostTime: s.hostTime,
                               calibration: config.rightCalibration, config: config.right)
        if lt.saturated || rt.saturated { outOfRangeCount += 1 }
        var l = lt.output, r = rt.output
        if config.mapping.swapSticks { swap(&l, &r) }
        if l != state.leftStick { events.append(.stickMoved(.left, l)) }
        if r != state.rightStick { events.append(.stickMoved(.right, r)) }

        // Drift (§11.2): idle means no button edge and the other stick inside its deadzone
        let noEdges = pressed.isEmpty && released.isEmpty
        let leftIdle = noEdges && rt.afterDeadzone == .zero
        let rightIdle = noEdges && lt.afterDeadzone == .zero
        var q = InputQuality()
        q.leftCalibration = config.leftCalibration.source; q.rightCalibration = config.rightCalibration.source
        q.reportGap = gap > 0
        if let off = leftDrift.add(lt.calibrated, hostTime: s.hostTime, idle: leftIdle) {
            driftFlags.left = true; events.append(.driftSuspected(.left, offset: off)); events.append(.fault(.driftSuspected))
        }
        if let off = rightDrift.add(rt.calibrated, hostTime: s.hostTime, idle: rightIdle) {
            driftFlags.right = true; events.append(.driftSuspected(.right, offset: off)); events.append(.fault(.driftSuspected))
        }
        if driftFlags.left { q.driftSuspected.insert(.init(isLeft: true)) }
        if driftFlags.right { q.driftSuspected.insert(.init(isLeft: false)) }

        state = NormalizedInputState(generation: generation, sourceCounter: s.counter, receivedAt: s.hostTime,
                                     buttons: buttons, pressed: pressed, released: released, hat: hat,
                                     leftStick: l, rightStick: r, leftTaps: lt, rightTaps: rt, quality: q)
        return (state, events)
    }
}
