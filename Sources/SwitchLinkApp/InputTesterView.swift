import SwiftUI
import SwitchLinkProtocol
import SwitchLinkInput

enum TapView: String, CaseIterable, Identifiable {
    case raw = "Raw", calibrated = "Calibrated", deadzone = "After dead zone", output = "Output"
    var id: String { rawValue }
}

/// UI-001 §5.3: live buttons and sticks from the Input Engine, with calibration, dead zone, curve,
/// sensitivity and inversion controls. Remapping and profiles arrive later.
struct InputTesterView: View {
    @Environment(AppModel.self) private var model
    @State private var tap: TapView = .output

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                if let notice = model.driftNotice {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        Text(notice)
                        Spacer()
                        Button("Calibrate…") { model.startWizard() }
                        Button("Dismiss") { model.driftNotice = nil }
                    }
                    .padding(10).background(.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
                }
                if let s = model.shown {
                    let input = model.shownInput
                    HStack(alignment: .top, spacing: 24) {
                        ControllerDiagram(input: input, taps: tap, config: model.inputConfig)
                        EventLog(events: model.buttonEvents).frame(width: 220)
                    }
                    Picker("Show", selection: $tap) {
                        ForEach(TapView.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented).frame(maxWidth: 520)
                    StickControls()
                    RemapEditor()
                    StatusRow(snapshot: s, input: input)
                } else {
                    ContentUnavailableView(
                        "Connect a controller to test inputs",
                        systemImage: "gamecontroller",
                        description: Text("Use the Device Manager to scan and connect."))
                        .frame(maxWidth: .infinity, minHeight: 300)
                    Button("Open Device Manager") { model.section = .deviceManager }.frame(maxWidth: .infinity)
                }
            }
            .padding(20)
        }
        .sheet(isPresented: Binding(get: { model.wizard != nil }, set: { if !$0 { model.cancelWizard() } })) {
            CalibrationSheet()
        }
    }

    private var header: some View {
        HStack {
            Text("Input Tester").font(.largeTitle.bold())
            Spacer()
            Button("Calibrate…") { model.startWizard() }.disabled(model.snapshot == nil)
            Button("Reset Calibration") { model.resetCalibration() }.disabled(model.snapshot == nil)
            Button(model.paused ? "Resume" : "Pause") { model.togglePause() }
                .keyboardShortcut(.space, modifiers: [])
                .disabled(model.snapshot == nil)
        }
    }
}

struct ControllerDiagram: View {
    let input: NormalizedInputState
    let taps: TapView
    let config: InputConfig
    private func down(_ b: LogicalButton) -> Bool { input.buttons.contains(b) }

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                pill("ZL", .zl); pill("L", .l)
                Spacer()
                pill("R", .r); pill("ZR", .zr)
            }
            HStack(alignment: .center, spacing: 28) {
                VStack(spacing: 12) {
                    StickPlot(title: "Left stick", taps: input.leftTaps, view: taps, clicked: down(.l3), config: config.left)
                    dpad
                }
                VStack(spacing: 10) {
                    pill("Minus", .minus); pill("Capture", .capture); pill("Home", .home); pill("Plus", .plus)
                    HStack(spacing: 6) {
                        if down(.gl) { pill("GL", .gl) }
                        if down(.gr) { pill("GR", .gr) }
                        if down(.c) { pill("C", .c) }
                    }
                }
                VStack(spacing: 12) {
                    face
                    StickPlot(title: "Right stick", taps: input.rightTaps, view: taps, clicked: down(.r3), config: config.right)
                }
            }
        }
        .padding(16)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 16))
    }

    private func pill(_ name: String, _ b: LogicalButton) -> some View { ButtonPill(name: name, pressed: down(b)) }

    private var dpad: some View {
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            GridRow { Color.clear.frame(width: 1, height: 1); pill("↑", .dpadUp); Color.clear.frame(width: 1, height: 1) }
            GridRow { pill("←", .dpadLeft); Color.clear.frame(width: 1, height: 1); pill("→", .dpadRight) }
            GridRow { Color.clear.frame(width: 1, height: 1); pill("↓", .dpadDown); Color.clear.frame(width: 1, height: 1) }
        }
        .accessibilityElement(children: .contain).accessibilityLabel("D-pad")
    }

    private var face: some View {
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            GridRow { Color.clear.frame(width: 1, height: 1); pill("X", .x); Color.clear.frame(width: 1, height: 1) }
            GridRow { pill("Y", .y); Color.clear.frame(width: 1, height: 1); pill("A", .a) }
            GridRow { Color.clear.frame(width: 1, height: 1); pill("B", .b); Color.clear.frame(width: 1, height: 1) }
        }
        .accessibilityElement(children: .contain).accessibilityLabel("Face buttons")
    }
}

/// Pressed state is shown by fill, weight and a check mark, not by colour alone (AX-05).
struct ButtonPill: View {
    let name: String
    let pressed: Bool
    var body: some View {
        HStack(spacing: 3) {
            if pressed { Image(systemName: "checkmark").font(.caption2.bold()) }
            Text(name).font(.callout.weight(pressed ? .bold : .regular))
        }
        .frame(minWidth: 44, minHeight: 28)
        .padding(.horizontal, 6)
        .foregroundStyle(pressed ? Color.white : Color.primary)
        .background(pressed ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(pressed ? Color.accentColor : Color.secondary, lineWidth: pressed ? 2 : 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(pressed ? "pressed" : "released")
    }
}

/// Stick plot for one pipeline tap (INP-001 §4.3), +Y up, with the dead zone rings drawn.
struct StickPlot: View {
    let title: String
    let taps: StickTaps?
    let view: TapView
    let clicked: Bool
    let config: StickConfig

    private var point: Vec2 {
        guard let t = taps else { return .zero }
        switch view {
        case .raw: return Vec2((Float(t.raw.x) - 2048) / 2048, (Float(t.raw.y) - 2048) / 2048)
        case .calibrated: return t.calibrated
        case .deadzone: return t.afterDeadzone
        case .output: return t.output
        }
    }

    var body: some View {
        let p = point
        VStack(spacing: 4) {
            Canvas { ctx, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                let r = min(size.width, size.height) / 2 - 4
                func ring(_ f: CGFloat, dash: [CGFloat], width: CGFloat, opacity: Double) {
                    let rr = r * f
                    ctx.stroke(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: 2 * rr, height: 2 * rr)),
                               with: .color(.secondary.opacity(opacity)), style: StrokeStyle(lineWidth: width, dash: dash))
                }
                ring(1, dash: clicked ? [] : [4, 3], width: clicked ? 4 : 1.5, opacity: 1)
                if view != .raw, config.deadzone != .none {
                    ring(CGFloat(config.innerDeadzone), dash: [2, 2], width: 1, opacity: 0.7)
                    ring(CGFloat(config.outerDeadzone), dash: [2, 2], width: 1, opacity: 0.4)
                }
                var cross = Path()
                cross.move(to: CGPoint(x: c.x - r, y: c.y)); cross.addLine(to: CGPoint(x: c.x + r, y: c.y))
                cross.move(to: CGPoint(x: c.x, y: c.y - r)); cross.addLine(to: CGPoint(x: c.x, y: c.y + r))
                ctx.stroke(cross, with: .color(.secondary.opacity(0.5)), lineWidth: 0.5)
                let dot = CGPoint(x: c.x + CGFloat(max(-1, min(1, p.x))) * r, y: c.y - CGFloat(max(-1, min(1, p.y))) * r)
                ctx.fill(Path(ellipseIn: CGRect(x: dot.x - 6, y: dot.y - 6, width: 12, height: 12)), with: .color(.accentColor))
            }
            .frame(width: 130, height: 130)
            if let t = taps { Text("raw \(t.raw.x), \(t.raw.y)").font(.caption.monospacedDigit()) }
            Text(String(format: "x %+.2f  y %+.2f", p.x, p.y)).font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(String(format: "%@ x %+.2f, y %+.2f%@", view.rawValue, p.x, p.y, clicked ? ", clicked" : ""))
    }
}

struct EventLog: View {
    let events: [LogLine]
    var body: some View {
        GroupBox("Button events") {
            if events.isEmpty {
                Text("Press a button on the controller.").foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                List(events) { e in Text(e.text) }.listStyle(.plain)
            }
        }
        .frame(minHeight: 260)
    }
}

/// Dead zone, curve, sensitivity and inversion for one stick (FR-IN-005..008). Edits go through
/// `AppModel.updateStick`, which validates them (SL-IN-005, 006, 010, 012) and keeps the old value on error.
struct StickControls: View {
    @Environment(AppModel.self) private var model
    @State private var curveKind = 0   // 0 linear, 1 power, 2 s-curve

    var body: some View {
        let side = model.selectedStick
        let cfg = model.stickConfig(side)
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                Picker("Stick", selection: Binding(get: { model.selectedStick }, set: { model.selectedStick = $0 })) {
                    Text("Left").tag(StickSide.left); Text("Right").tag(StickSide.right)
                }
                .pickerStyle(.segmented).frame(maxWidth: 220)

                Picker("Dead zone", selection: Binding(
                    get: { cfg.deadzone }, set: { v in model.updateStick(side) { $0.deadzone = v } })) {
                    Text("None").tag(DeadzoneMode.none); Text("Radial").tag(DeadzoneMode.radial); Text("Axial").tag(DeadzoneMode.axial)
                }.pickerStyle(.segmented).frame(maxWidth: 360)

                slider("Inner dead zone", value: cfg.innerDeadzone, range: 0...0.5) { v in model.updateStick(side) { $0.innerDeadzone = v } }
                slider("Outer dead zone", value: cfg.outerDeadzone, range: 0.1...1) { v in model.updateStick(side) { $0.outerDeadzone = v } }
                slider("Sensitivity", value: cfg.sensitivity, range: 0.25...2) { v in model.updateStick(side) { $0.sensitivity = v } }

                HStack {
                    Picker("Curve", selection: Binding(get: { kind(cfg.curve) }, set: { k in
                        model.updateStick(side) { $0.curve = k == 1 ? .power(1.5) : k == 2 ? .sCurve(0.5) : .linear }
                    })) { Text("Linear").tag(0); Text("Power").tag(1); Text("S-curve").tag(2) }
                        .frame(maxWidth: 220)
                    CurvePreview(curve: cfg.curve).frame(width: 90, height: 60)
                }
                if case .power(let p) = cfg.curve {
                    slider("Power exponent", value: p, range: 0.5...3) { v in model.updateStick(side) { $0.curve = .power(v) } }
                }
                if case .sCurve(let s) = cfg.curve {
                    slider("S-curve blend", value: s, range: 0...1) { v in model.updateStick(side) { $0.curve = .sCurve(v) } }
                }
                HStack(spacing: 20) {
                    Toggle("Invert X", isOn: Binding(get: { cfg.invertX }, set: { v in model.updateStick(side) { $0.invertX = v } }))
                    Toggle("Invert Y", isOn: Binding(get: { cfg.invertY }, set: { v in model.updateStick(side) { $0.invertY = v } }))
                    Toggle("Flip raw Y direction (unverified)", isOn: Binding(get: { cfg.flipWireY }, set: { v in model.updateStick(side) { $0.flipWireY = v } }))
                }
                Button("Reset These Settings") { model.updateStick(side) { $0 = StickConfig() } }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: { Label("Stick settings (not saved yet)", systemImage: "slider.horizontal.3") }
    }

    private func kind(_ c: ResponseCurve) -> Int {
        switch c { case .linear, .piecewise: 0; case .power: 1; case .sCurve: 2 }
    }

    private func slider(_ label: String, value: Float, range: ClosedRange<Float>, set: @escaping (Float) -> Void) -> some View {
        HStack {
            Text(label).frame(width: 130, alignment: .leading)
            Slider(value: Binding(get: { Double(value) }, set: { set(Float($0)) }), in: Double(range.lowerBound)...Double(range.upperBound))
                .frame(maxWidth: 260)
                .accessibilityLabel(label)
            Text(String(format: "%.2f", value)).monospacedDigit().frame(width: 44)
        }
    }
}

struct CurvePreview: View {
    let curve: ResponseCurve
    var body: some View {
        Canvas { ctx, size in
            var p = Path()
            for i in 0...40 {
                let m = Float(i) / 40
                let pt = CGPoint(x: CGFloat(m) * size.width, y: size.height - CGFloat(curve.evaluate(m)) * size.height)
                i == 0 ? p.move(to: pt) : p.addLine(to: pt)
            }
            ctx.stroke(Path(CGRect(origin: .zero, size: size)), with: .color(.secondary.opacity(0.5)), lineWidth: 0.5)
            ctx.stroke(p, with: .color(.accentColor), lineWidth: 2)
        }
        .accessibilityLabel("Response curve preview")
    }
}

struct StatusRow: View {
    @Environment(AppModel.self) private var model
    let snapshot: ControllerSnapshot
    let input: NormalizedInputState
    var body: some View {
        let p = snapshot.power
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 24) {
                Label(String(format: "Input rate: %.0f Hz", model.reportRate), systemImage: "waveform.path.ecg")
                Label("Calibration: left \(name(input.quality.leftCalibration)), right \(name(input.quality.rightCalibration))", systemImage: "scope")
                Label("Lost reports: \(model.stats.lostReports)", systemImage: "exclamationmark.arrow.triangle.2.circlepath")
                if model.paused { Label("Paused", systemImage: "pause.fill") }
            }
            HStack(spacing: 24) {
                Label("Battery level: \(p.level)/9 (unvalidated)", systemImage: "battery.50percent")
                Label("External power bit: \(p.externalPower ? "set" : "clear"), charging bit: \(p.charging ? "set" : "clear") (unvalidated)", systemImage: "bolt")
            }
            if input.quality.leftCalibration == .fallback {
                Text("Using nominal calibration (centre 2048). Run Calibrate… for accurate centre and range.")
            }
            Text("The vertical direction of the raw stick values is not verified yet; use “Flip raw Y direction” if up reads as down.")
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }

    private func name(_ s: CalibrationSource) -> String {
        switch s { case .switchLink: "SwitchLink"; case .controllerUser: "controller (user)"; case .factory: "factory"; case .fallback: "nominal" }
    }
}

/// Calibration wizard (INP-001 §6.2): centre capture, range sweep, review.
struct CalibrationSheet: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Calibrate Sticks").font(.title.bold())
            if let w = model.wizard {
                switch phase(w) {
                case .centerCapture:
                    Text("1 of 2: Release both sticks and keep your hands off the controller.")
                    ProgressView(value: min(w.left.centerProgress, w.right.centerProgress))
                case .rangeSweep:
                    Text("2 of 2: Rotate both sticks slowly around their full edge, a few times.")
                    HStack(spacing: 24) {
                        VStack(alignment: .leading) { Text("Left"); ProgressView(value: w.left.coverage).frame(width: 160) }
                        VStack(alignment: .leading) { Text("Right"); ProgressView(value: w.right.coverage).frame(width: 160) }
                    }
                case .review:
                    Text("Done. Review the result and accept it to use it.")
                    if let l = try? w.left.result(), let r = try? w.right.result() {
                        summary("Left", l); summary("Right", r)
                    } else {
                        Text("The measured values look implausible (SL-IN-002). Try the sweep again.").foregroundStyle(.orange)
                    }
                case .failed:
                    Label("A stick moved while capturing the centre.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
            }
            if let m = model.wizardMessage { Text(m).foregroundStyle(.orange) }
            HStack {
                Button("Cancel") { model.cancelWizard() }.keyboardShortcut(.cancelAction)
                Spacer()
                if let w = model.wizard {
                    switch phase(w) {
                    case .review:
                        Button("Sweep Again") { model.wizard?.left.retrySweep(); model.wizard?.right.retrySweep() }
                        Button("Accept") { model.acceptWizard() }.keyboardShortcut(.defaultAction)
                    case .failed: Button("Try Again") { model.startWizard() }.keyboardShortcut(.defaultAction)
                    default: EmptyView()
                    }
                }
            }
        }
        .padding(24)
        .frame(width: 520)
    }

    private func phase(_ w: AppModel.Wizard) -> CalibrationSession.Phase {
        if w.left.phase == .failed || w.right.phase == .failed { return .failed }
        if w.left.phase == .review && w.right.phase == .review { return .review }
        if w.left.phase == .centerCapture || w.right.phase == .centerCapture { return .centerCapture }
        return .rangeSweep
    }

    private func summary(_ name: String, _ c: StickCalibration) -> some View {
        Text(String(format: "%@: centre %.0f, %.0f   travel +%.0f/−%.0f (x), +%.0f/−%.0f (y)", name, c.neutralX, c.neutralY,
                    c.travelPosX, c.travelNegX, c.travelPosY, c.travelNegY)).font(.callout.monospacedDigit())
    }
}
