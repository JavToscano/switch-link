import Foundation
import Testing
import SwitchLinkProtocol
@testable import SwitchLinkInput

func snap(_ buttons: Buttons = [], left: (UInt16, UInt16) = (2048, 2048), right: (UInt16, UInt16) = (2048, 2048),
          counter: UInt8 = 0, time: UInt64 = 0) -> ControllerSnapshot {
    ControllerSnapshot(counter: counter, buttons: buttons, leftStick: StickRaw(x: left.0, y: left.1),
                       rightStick: StickRaw(x: right.0, y: right.1), hostTime: time)
}

func near(_ a: Float, _ b: Float, _ eps: Float = 1e-4) -> Bool { abs(a - b) <= eps }

/// TC-IN-001: buttons and D-pad.
struct ButtonTests {
    @Test func everyProtocolButtonMapsToExactlyOneLogicalButton() {
        let all: [(Buttons, LogicalButton)] = [
            (.a, .a), (.b, .b), (.x, .x), (.y, .y), (.l, .l), (.r, .r), (.zl, .zl), (.zr, .zr), (.plus, .plus), (.minus, .minus),
            (.home, .home), (.capture, .capture), (.leftStickClick, .l3), (.rightStickClick, .r3), (.dpadUp, .dpadUp),
            (.dpadDown, .dpadDown), (.dpadLeft, .dpadLeft), (.dpadRight, .dpadRight), (.gl, .gl), (.gr, .gr), (.c, .c),
        ]
        for (raw, logical) in all { #expect(ButtonSet(protocolButtons: raw).buttons == [logical]) }
        #expect(ButtonSet(protocolButtons: []).buttons.isEmpty)
        #expect(LogicalButton.real.count == 21)
    }

    @Test func hatTableMatchesINP001() {
        func hat(_ u: Bool, _ d: Bool, _ l: Bool, _ r: Bool) -> Hat {
            var s = ButtonSet()
            if u { s.insert(.init(.dpadUp)) }; if d { s.insert(.init(.dpadDown)) }
            if l { s.insert(.init(.dpadLeft)) }; if r { s.insert(.init(.dpadRight)) }
            return Hat(s)
        }
        #expect(hat(false, false, false, false) == .neutral)
        #expect(hat(true, false, false, false) == .n && hat(true, false, false, true) == .ne)
        #expect(hat(false, false, false, true) == .e && hat(false, true, false, true) == .se)
        #expect(hat(false, true, false, false) == .s && hat(false, true, true, false) == .sw)
        #expect(hat(false, false, true, false) == .w && hat(true, false, true, false) == .nw)
        #expect(hat(true, true, false, false) == .neutral)   // impossible combination
    }

    @Test func opposingDirectionsFollowThePolicy() {
        let both = ButtonSet([.init(.dpadLeft), .init(.dpadRight)])
        let prevLeft = ButtonSet(.dpadLeft)
        #expect(SOCDPolicy.neutral.resolve(both, previous: []).0.isEmpty)
        #expect(SOCDPolicy.lastInputWins.resolve(both, previous: prevLeft).0 == ButtonSet(.dpadRight))
        #expect(SOCDPolicy.passthrough.resolve(both, previous: []).0 == both)
        #expect(SOCDPolicy.neutral.resolve(both, previous: []).inconsistent)
    }

    @Test func edgesAndHatEventsAreOrderedButtonsThenHatThenSticks() {
        var e = InputEngine()
        let (s1, ev1) = e.process(snap([.a, .dpadUp], left: (3000, 2048), counter: 1))
        #expect(s1.buttons == ButtonSet([.init(.a), .init(.dpadUp)]) && s1.hat == .n)
        let kinds = ev1.map { event -> String in
            switch event { case .buttonPressed: "b"; case .hatChanged: "h"; case .stickMoved: "s"; default: "?" } }
        #expect(kinds == ["b", "b", "h", "s"])
        let (s2, ev2) = e.process(snap([.dpadUp], counter: 2))
        #expect(s2.released == ButtonSet(.a) && ev2.contains(.buttonReleased(.a)))
    }

    @Test func generationIncreasesByOneAndSimultaneousButtonsWork() {
        var e = InputEngine()
        let all: Buttons = [.a, .b, .x, .y, .l, .r, .zl, .zr, .plus, .minus]
        let g1 = e.process(snap(all, counter: 1)).state
        let g2 = e.process(snap(all, counter: 2)).state
        #expect(g2.generation == g1.generation + 1 && g2.buttons.buttons.count == 10)
    }
}

/// TC-IN-002..004: sticks, normalisation, calibration.
struct CalibrationTests {
    let cal = StickCalibration(neutralX: 2000, neutralY: 2100, travelPosX: 1500, travelPosY: 1400,
                               travelNegX: 1300, travelNegY: 1600, source: .switchLink)

    @Test func normalisationIsAsymmetricAndContinuous() {
        let (centre, _) = cal.normalize(rawX: 2000, rawY: 2100)
        #expect(centre == .zero)
        let (max, _) = cal.normalize(rawX: 3500, rawY: 3500)
        #expect(near(max.x, 1) && near(max.y, 1))
        let (min, _) = cal.normalize(rawX: 700, rawY: 500)
        #expect(near(min.x, -1) && near(min.y, -1))
        let (half, _) = cal.normalize(rawX: 2750, rawY: 2100)
        #expect(near(half.x, 0.5))
    }

    @Test func valuesBeyondTheExtremesSaturateAndAreFlagged() {
        let (v, sat) = cal.normalize(rawX: 4095, rawY: 0)
        #expect(v == Vec2(1, -1) && sat)
    }

    @Test func fallbackUsesNominalCentre() {
        let (v, _) = StickCalibration.fallback.normalize(rawX: 2048, rawY: 2048)
        #expect(v == .zero)
        let (hi, _) = StickCalibration.fallback.normalize(rawX: 4095, rawY: 4095)
        #expect(near(hi.x, 1))
    }

    @Test func plausibilityRulesRejectBadBlocks() throws {
        try cal.validate()
        var bad = cal; bad.neutralX = 1000
        #expect(throws: InputError.calibrationImplausible) { try bad.validate() }
        bad = cal; bad.travelPosY = 3000
        #expect(throws: InputError.calibrationImplausible) { try bad.validate() }
        bad = cal; bad.travelNegX = 300
        #expect(throws: InputError.calibrationImplausible) { try bad.validate() }
        bad = cal; bad.neutralX = 2900; bad.travelPosX = 2000   // absolute extreme read as an offset
        #expect(throws: InputError.calibrationImplausible) { try bad.validate() }
        bad = cal; bad.neutralY = .nan
        #expect(throws: InputError.calibrationImplausible) { try bad.validate() }
    }

    /// Rest position measured on hardware (PRO-001 §18, HW-06): with the nominal fallback the left
    /// stick rests at about +0.10 in Y, so calibration matters.
    @Test func restPositionMeasuredOnHardwareIsOffCentreUnderFallback() {
        let (v, _) = StickCalibration.fallback.normalize(rawX: 2034, rawY: 2249)
        #expect(near(v.y, 0.0982, 0.001) && abs(v.x) < 0.01)
    }

    @Test func wizardComputesCalibrationFromCentreAndSweep() throws {
        var s = CalibrationSession()
        for i in 0..<64 { s.add(rawX: UInt16(2030 + i % 2), rawY: UInt16(2250 + i % 2)) }
        #expect(s.phase == .rangeSweep)
        for k in 0..<64 {
            let a = Double(k) / 64 * 2 * .pi
            s.add(rawX: UInt16(2030 + 1500 * cos(a)), rawY: UInt16(2250 + 1500 * sin(a)))
        }
        #expect(s.phase == .review)
        let r = try s.result()
        #expect(r.source == .switchLink && abs(r.neutralX - 2030) <= 1 && abs(r.neutralY - 2250) <= 1)
        #expect(r.travelPosX > 1400 && r.travelNegY > 1400)
        let (v, _) = r.normalize(rawX: 2030, rawY: 2250)
        #expect(abs(v.x) < 0.01 && abs(v.y) < 0.01)
    }

    @Test func wizardFailsWhenTheStickMovesDuringCentreCapture() {
        var s = CalibrationSession()
        for i in 0..<64 { s.add(rawX: UInt16(1800 + i * 8), rawY: 2048) }
        #expect(s.phase == .failed)
        #expect(throws: InputError.calibrationInterrupted) { try s.result() }
    }
}

/// TC-IN-005..008: deadzone, curves, sensitivity, inversion.
struct StickProcessingTests {
    func out(_ x: UInt16, _ y: UInt16, _ cfg: StickConfig) -> Vec2 {
        var c = InputConfig(); c.left = cfg
        var e = InputEngine(config: c)
        return e.process(snap(left: (x, y))).state.leftStick
    }

    @Test func radialDeadzonePreservesDirection() {
        var c = StickConfig(); c.innerDeadzone = 0.2; c.outerDeadzone = 1.0
        let v = out(2048 + 600, 2048 + 600, c)     // diagonal, m = 0.4146
        #expect(abs(v.x - v.y) < 1e-4 && v.x > 0)
        #expect(near(v.magnitude, (0.4146 - 0.2) / 0.8, 0.003))
        #expect(out(2048 + 200, 2048, c) == .zero)  // inside
    }

    @Test func axialDeadzoneActsPerAxis() {
        var c = StickConfig(); c.deadzone = .axial; c.innerDeadzone = 0.2; c.outerDeadzone = 1.0
        let v = out(2048 + 1200, 2048 + 100, c)
        #expect(v.y == 0 && v.x > 0.2)
    }

    @Test func outerDeadzoneSaturates() {
        var c = StickConfig(); c.innerDeadzone = 0.05; c.outerDeadzone = 0.9
        #expect(near(out(2048 + 1900, 2048, c).x, 1))
    }

    @Test func invalidDeadzonesAreRejected() {
        var c = StickConfig(); c.innerDeadzone = 0.5; c.outerDeadzone = 0.52
        #expect(throws: InputError.invalidDeadzone) { try c.validate() }
        c = StickConfig(); c.innerDeadzone = 0.6
        #expect(throws: InputError.invalidDeadzone) { try c.validate() }
        c = StickConfig(); c.outerDeadzone = 1.2
        #expect(throws: InputError.invalidDeadzone) { try c.validate() }
    }

    @Test func curvesMapEndpointsAndStayMonotonic() throws {
        let curves: [ResponseCurve] = [.linear, .power(2), .power(0.5), .sCurve(1), .sCurve(0.5),
                                       .piecewise([Vec2(0, 0), Vec2(0.5, 0.2), Vec2(1, 1)])]
        for c in curves {
            try c.validate()
            #expect(c.evaluate(0) == 0 && near(c.evaluate(1), 1))
            var last: Float = -1
            for i in 0...100 { let v = c.evaluate(Float(i) / 100); #expect(v >= last - 1e-6); last = v }
        }
        #expect(near(ResponseCurve.power(2).evaluate(0.5), 0.25))
        #expect(near(ResponseCurve.piecewise([Vec2(0, 0), Vec2(0.5, 0.2), Vec2(1, 1)]).evaluate(0.25), 0.1))
    }

    @Test func invalidCurvesAreRejected() {
        for c: ResponseCurve in [.power(0.1), .power(5), .sCurve(2), .piecewise([Vec2(0, 0)]),
                                 .piecewise([Vec2(0, 0), Vec2(0.5, 0.8), Vec2(0.4, 0.9), Vec2(1, 1)]),
                                 .piecewise([Vec2(0, 0), Vec2(0.5, 0.8), Vec2(1, 0.5)]),
                                 .piecewise([Vec2(0, 0.1), Vec2(1, 1)])] {
            #expect(throws: InputError.invalidCurve) { try c.validate() }
        }
    }

    @Test func sensitivityScalesAndClamps() {
        var c = StickConfig(); c.deadzone = .none; c.sensitivity = 2
        #expect(near(out(2048 + 512, 2048, c).x, 2 * 512 / 2047, 0.001))
        #expect(out(2048 + 1500, 2048, c).x == 1)
        c.sensitivity = 0.5
        #expect(near(out(2048 + 2047, 2048, c).x, 0.5))
        c.sensitivity = 3
        #expect(throws: InputError.invalidSensitivity) { try c.validate() }
    }

    @Test func inversionSwapAndWireFlip() {
        var c = StickConfig(); c.deadzone = .none
        let base = out(2048 + 1000, 2048 - 500, c)
        c.invertX = true; #expect(out(2048 + 1000, 2048 - 500, c) == Vec2(-base.x, base.y)); c.invertX = false
        c.invertY = true; #expect(out(2048 + 1000, 2048 - 500, c) == Vec2(base.x, -base.y)); c.invertY = false
        c.swapXY = true;  #expect(out(2048 + 1000, 2048 - 500, c) == Vec2(base.y, base.x)); c.swapXY = false
        c.flipWireY = true; #expect(out(2048 + 1000, 2048 - 500, c) == Vec2(base.x, -base.y))
    }

    @Test func hysteresisHoldsSmallChangesAndEmaSmooths() {
        var c = InputConfig(); c.left.deadzone = .none; c.left.hysteresis = 0.01
        var e = InputEngine(config: c)
        let a = e.process(snap(left: (2048 + 1000, 2048), counter: 1, time: 1)).state.leftStick
        let b = e.process(snap(left: (2048 + 1005, 2048), counter: 2, time: 2)).state.leftStick   // 0.0024 change
        #expect(a == b)

        var c2 = InputConfig(); c2.left.deadzone = .none; c2.left.emaTauMs = 20
        var e2 = InputEngine(config: c2)
        _ = e2.process(snap(left: (2048, 2048), counter: 1, time: 0))
        let step = e2.process(snap(left: (2048 + 2047, 2048), counter: 2, time: 10_000_000)).state.leftStick   // dt = 10 ms
        let expected = 1 - Float(exp(-0.5))
        #expect(near(step.x, expected, 0.001))
    }

    @Test func emaResetsAfterALongGap() {
        var c = InputConfig(); c.left.deadzone = .none; c.left.emaTauMs = 20
        var e = InputEngine(config: c)
        _ = e.process(snap(left: (2048, 2048), counter: 1, time: 0))
        let v = e.process(snap(left: (4095, 2048), counter: 2, time: 500_000_000)).state.leftStick   // 500 ms >> 4 tau
        #expect(near(v.x, 1))
    }

    @Test func gateCorrectionKeepsTheUnitDisc() {
        var c = InputConfig(); c.left.deadzone = .none; c.left.gateCorrection = true
        var e = InputEngine(config: c)
        let v = e.process(snap(left: (4095, 4095))).state.leftStick
        #expect(v.magnitude <= 1.0001)
    }
}

/// TC-IN-009..012: drift, events, remap, configuration.
struct EngineBehaviourTests {
    @Test func remapMovesSwapsAndDisables() throws {
        var c = InputConfig()
        c.mapping = ButtonMapping(rules: [.a: .b, .b: .a, .x: .none, .zl: .l, .l: .l])
        var e = InputEngine(); try e.apply(c)
        let s = e.process(snap([.a, .x, .zl])).state
        #expect(s.buttons == ButtonSet([.init(.b), .init(.l)]))   // A->B, X disabled, ZL->L
        let t = e.process(snap([.b])).state
        #expect(t.buttons == ButtonSet(.a))                       // swap does not chain
    }

    @Test func remapChangeWhileHeldReleasesTheOldTargetWithEdges() throws {
        var e = InputEngine()
        _ = e.process(snap([.a], counter: 1))
        var c = InputConfig(); c.mapping = ButtonMapping(rules: [.a: .b])
        try e.apply(c)
        let (s, ev) = e.process(snap([.a], counter: 2))
        #expect(s.buttons == ButtonSet(.b) && ev.contains(.buttonReleased(.a)) && ev.contains(.buttonPressed(.b)))
    }

    @Test func invalidConfigurationKeepsThePreviousOne() throws {
        var e = InputEngine()
        var bad = InputConfig(); bad.left.sensitivity = 9
        #expect(throws: InputError.invalidSensitivity) { try e.apply(bad) }
        #expect(e.config.left.sensitivity == 1)
        var conflict = InputConfig(); conflict.mapping = ButtonMapping(rules: [.none: .a])
        #expect(throws: InputError.remapConflict) { try e.apply(conflict) }
        var cal = InputConfig(); cal.leftCalibration = StickCalibration(neutralX: 100, neutralY: 2048, travelPosX: 2000, travelPosY: 2000, travelNegX: 2000, travelNegY: 2000, source: .factory)
        #expect(throws: InputError.calibrationImplausible) { try e.apply(cal) }
    }

    @Test func stickSwapExchangesOutputs() throws {
        var c = InputConfig(); c.left.deadzone = .none; c.right.deadzone = .none; c.mapping.swapSticks = true
        var e = InputEngine(config: c)
        let s = e.process(snap(left: (4095, 2048), right: (2048, 4095))).state
        #expect(s.rightStick.x > 0.9 && s.leftStick.y > 0.9)
    }

    @Test func counterGapsAreReportedAsStatistics() {
        var e = InputEngine()
        _ = e.process(snap(counter: 10))
        let (s, ev) = e.process(snap(counter: 14))
        #expect(ev.contains(.reportGap(missed: 3)) && s.quality.reportGap)
        let (_, ev2) = e.process(snap(counter: 15))
        #expect(!ev2.contains(where: { if case .reportGap = $0 { true } else { false } }))
    }

    @Test func counterWraparoundIsNotAGap() {
        var e = InputEngine()
        _ = e.process(snap(counter: 255))
        #expect(!e.process(snap(counter: 0)).events.contains(where: { if case .reportGap = $0 { true } else { false } }))
    }

    @Test func neutralStateReleasesEverythingAndResetsFilters() {
        var e = InputEngine()
        _ = e.process(snap([.a], left: (4095, 2048), counter: 1))
        let n = e.neutral()
        #expect(n.buttons.isEmpty && n.released == ButtonSet(.a) && n.leftStick == .zero && n.hat == .neutral)
    }

    @Test func driftIsFlaggedOnceForAStableOffset() {
        var m = DriftMonitor()
        var flagged = 0
        for i in 0..<400 {   // 12 s at 30 ms
            if m.add(Vec2(0.1, 0.0), hostTime: UInt64(i) * 30_000_000, idle: true) != nil { flagged += 1 }
        }
        #expect(flagged == 1)
    }

    @Test func driftIsNotFlaggedForMotionCentredSticksOrActivity() {
        var m = DriftMonitor()
        for i in 0..<400 { #expect(m.add(Vec2(Float(i % 10) * 0.05, 0), hostTime: UInt64(i) * 30_000_000, idle: true) == nil) }
        var c = DriftMonitor()
        for i in 0..<400 { #expect(c.add(Vec2(0.01, 0), hostTime: UInt64(i) * 30_000_000, idle: true) == nil) }     // below delta_lo
        var a = DriftMonitor()
        for i in 0..<400 { #expect(a.add(Vec2(0.1, 0), hostTime: UInt64(i) * 30_000_000, idle: i % 100 != 0) == nil) } // activity restarts
    }

    @Test func engineFlagsDriftFromAnOffCentreRestingStickUnderFallback() {
        var e = InputEngine()
        var hit = false
        for i in 0..<400 {
            let ev = e.process(snap(left: (2034, 2249), counter: UInt8(i % 256), time: UInt64(i) * 30_000_000)).events
            if ev.contains(where: { if case .driftSuspected(.left, _) = $0 { true } else { false } }) { hit = true }
        }
        #expect(hit)
        #expect(e.state.quality.driftSuspected.contains(.init(isLeft: true)))
    }

    @Test func errorCodesFollowTheCatalogue() {
        #expect(InputError.calibrationMissing.code == "SL-IN-001" && InputError.inputStale.code == "SL-IN-014")
        #expect(InputError.allCases.count == 14)
    }
}

/// Profiles are stored as JSON, so every configuration type must survive a round trip.
struct ConfigurationCodingTests {
    @Test func stickConfigRoundTripsIncludingCurves() throws {
        var c = StickConfig()
        c.deadzone = .axial; c.innerDeadzone = 0.2; c.curve = .piecewise([Vec2(0, 0), Vec2(0.5, 0.2), Vec2(1, 1)])
        c.invertY = true; c.emaTauMs = 12
        let back = try JSONDecoder().decode(StickConfig.self, from: JSONEncoder().encode(c))
        #expect(back == c)
        for curve in [ResponseCurve.linear, .power(1.5), .sCurve(0.3)] {
            let d = try JSONDecoder().decode(ResponseCurve.self, from: JSONEncoder().encode(curve))
            #expect(d == curve)
        }
    }

    @Test func mappingAndPolicyRoundTrip() throws {
        let m = ButtonMapping(rules: [.a: .b, .x: .none, .zl: .l], swapSticks: true)
        #expect(try JSONDecoder().decode(ButtonMapping.self, from: JSONEncoder().encode(m)) == m)
        for p in [SOCDPolicy.neutral, .lastInputWins, .passthrough] {
            #expect(try JSONDecoder().decode(SOCDPolicy.self, from: JSONEncoder().encode(p)) == p)
        }
        let cal = StickCalibration(neutralX: 2030, neutralY: 2250, travelPosX: 1700, travelPosY: 1500, travelNegX: 1650, travelNegY: 1800, source: .switchLink)
        #expect(try JSONDecoder().decode(StickCalibration.self, from: JSONEncoder().encode(cal)) == cal)
    }
}
