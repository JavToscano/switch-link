import Foundation
import SwitchLinkProtocol

/// Closed set of logical buttons (INP-001 §3.1). Raw value order is part of the internal API.
public enum LogicalButton: Int, CaseIterable, Sendable, Codable, Hashable {
    case a, b, x, y, l, r, zl, zr, plus, minus, home, capture, l3, r3
    case dpadUp, dpadDown, dpadLeft, dpadRight
    case gl, gr, c
    /// Remap target meaning "disabled"; never a source and never part of a `ButtonSet`.
    case none = 255

    public static var real: [LogicalButton] { allCases.filter { $0 != .none } }

    public var name: String {
        switch self {
        case .a: "A"; case .b: "B"; case .x: "X"; case .y: "Y"; case .l: "L"; case .r: "R"; case .zl: "ZL"; case .zr: "ZR"
        case .plus: "Plus"; case .minus: "Minus"; case .home: "Home"; case .capture: "Capture"; case .l3: "L3"; case .r3: "R3"
        case .dpadUp: "D-pad Up"; case .dpadDown: "D-pad Down"; case .dpadLeft: "D-pad Left"; case .dpadRight: "D-pad Right"
        case .gl: "GL"; case .gr: "GR"; case .c: "C"; case .none: "None"
        }
    }
}

/// One bit per logical button, bit index = `LogicalButton.rawValue`.
public struct ButtonSet: OptionSet, Sendable, Hashable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    public init(_ b: LogicalButton) { self.init(rawValue: b == .none ? 0 : 1 << UInt32(b.rawValue)) }
    public func contains(_ b: LogicalButton) -> Bool { b != .none && rawValue & (1 << UInt32(b.rawValue)) != 0 }
    public var buttons: [LogicalButton] { LogicalButton.real.filter { contains($0) } }

    /// Wire-neutral conversion from the Protocol layer's raw button set (PRO-001 §9.2).
    public init(protocolButtons raw: Buttons) {
        let table: [(Buttons, LogicalButton)] = [
            (.a, .a), (.b, .b), (.x, .x), (.y, .y), (.l, .l), (.r, .r), (.zl, .zl), (.zr, .zr),
            (.plus, .plus), (.minus, .minus), (.home, .home), (.capture, .capture),
            (.leftStickClick, .l3), (.rightStickClick, .r3),
            (.dpadUp, .dpadUp), (.dpadDown, .dpadDown), (.dpadLeft, .dpadLeft), (.dpadRight, .dpadRight),
            (.gl, .gl), (.gr, .gr), (.c, .c),
        ]
        var set = ButtonSet()
        for (flag, logical) in table where raw.contains(flag) { set.insert(ButtonSet(logical)) }
        self = set
    }
}

public enum Hat: Sendable, Equatable {
    case neutral, n, ne, e, se, s, sw, w, nw

    /// Derivation table of INP-001 §3.2 from already SOCD-resolved D-pad bits.
    public init(_ s: ButtonSet) {
        switch (s.contains(.dpadUp), s.contains(.dpadDown), s.contains(.dpadLeft), s.contains(.dpadRight)) {
        case (true, false, false, false): self = .n
        case (true, false, false, true): self = .ne
        case (false, false, false, true): self = .e
        case (false, true, false, true): self = .se
        case (false, true, false, false): self = .s
        case (false, true, true, false): self = .sw
        case (false, false, true, false): self = .w
        case (true, false, true, false): self = .nw
        default: self = .neutral   // includes impossible combinations (opposing directions)
        }
    }
}

/// Policy for opposing D-pad directions (INP-001 §3.2). Default `neutral` (Provisional).
public enum SOCDPolicy: String, Sendable, Equatable, Codable {
    case neutral, lastInputWins, passthrough

    /// Returns the resolved set and whether an inconsistent state (SL-IN-008) was seen.
    func resolve(_ set: ButtonSet, previous: ButtonSet) -> (ButtonSet, inconsistent: Bool) {
        var out = set
        var bad = false
        for (a, b) in [(LogicalButton.dpadUp, LogicalButton.dpadDown), (.dpadLeft, .dpadRight)]
        where set.contains(a) && set.contains(b) {
            bad = true
            switch self {
            case .neutral: out.remove(ButtonSet(a)); out.remove(ButtonSet(b))
            case .lastInputWins:
                let aNew = !previous.contains(a), bNew = !previous.contains(b)
                if aNew && !bNew { out.remove(ButtonSet(b)) }
                else if bNew && !aNew { out.remove(ButtonSet(a)) }
                else { out.remove(ButtonSet(a)); out.remove(ButtonSet(b)) }
            case .passthrough: break
            }
        }
        return (out, bad)
    }
}

/// Button remapping (INP-001 §13): rules map a source to a target or to `.none` (disabled); they are
/// evaluated on the physical set and never chain. Many-to-one is allowed, one-to-many cannot be
/// expressed. Unmapped buttons pass through.
public struct ButtonMapping: Sendable, Equatable, Codable {
    public var rules: [LogicalButton: LogicalButton]
    public var swapSticks: Bool

    public init(rules: [LogicalButton: LogicalButton] = [:], swapSticks: Bool = false) {
        self.rules = rules; self.swapSticks = swapSticks
    }

    public static let identity = ButtonMapping()

    public func validate() throws {
        if rules.keys.contains(.none) { throw InputError.remapConflict }   // `None` cannot be a source
    }

    func apply(_ set: ButtonSet) -> ButtonSet {
        if rules.isEmpty { return set }
        var out = ButtonSet()
        for b in set.buttons {
            let target = rules[b] ?? b
            if target != .none { out.insert(ButtonSet(target)) }
        }
        return out
    }
}
