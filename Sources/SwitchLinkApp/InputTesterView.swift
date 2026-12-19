import SwiftUI
import SwitchLinkProtocol

/// UI-001 §5.3 (subset): live buttons and raw sticks. Calibration, dead zones, curves and remapping
/// arrive with the Input Engine (P4); until then every value is shown as raw and uncalibrated (UG-05).
struct InputTesterView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Input Tester").font(.largeTitle.bold())
                Spacer()
                Button(model.paused ? "Resume" : "Pause") { model.togglePause() }
                    .keyboardShortcut(.space, modifiers: [])
                    .disabled(model.snapshot == nil)
            }

            if let s = model.shown {
                HStack(alignment: .top, spacing: 24) {
                    ControllerDiagram(snapshot: s)
                    EventLog(events: model.buttonEvents)
                        .frame(width: 220)
                }
                StatusRow(snapshot: s)
            } else {
                ContentUnavailableView(
                    "Connect a controller to test inputs",
                    systemImage: "gamecontroller",
                    description: Text("Use the Device Manager to scan and connect."))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Button("Open Device Manager") { model.section = .deviceManager }
                    .frame(maxWidth: .infinity)
            }
            Spacer(minLength: 0)
        }
        .padding(20)
    }
}

struct ControllerDiagram: View {
    let snapshot: ControllerSnapshot
    private var b: Buttons { snapshot.buttons }

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                pill("ZL", .zl); pill("L", .l)
                Spacer()
                pill("R", .r); pill("ZR", .zr)
            }
            HStack(alignment: .center, spacing: 28) {
                VStack(spacing: 12) {
                    StickPlot(title: "Left stick", raw: snapshot.leftStick, clicked: b.contains(.leftStickClick))
                    dpad
                }
                VStack(spacing: 10) {
                    pill("Minus", .minus); pill("Capture", .capture); pill("Home", .home); pill("Plus", .plus)
                    HStack(spacing: 6) {
                        if b.contains(.gl) { pill("GL", .gl) }
                        if b.contains(.gr) { pill("GR", .gr) }
                        if b.contains(.c) { pill("C", .c) }
                    }
                }
                VStack(spacing: 12) {
                    face
                    StickPlot(title: "Right stick", raw: snapshot.rightStick, clicked: b.contains(.rightStickClick))
                }
            }
        }
        .padding(16)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 16))
    }

    private func pill(_ name: String, _ flag: Buttons) -> some View {
        ButtonPill(name: name, pressed: b.contains(flag))
    }

    private var dpad: some View {
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            GridRow { Color.clear.frame(width: 1, height: 1); pill("↑", .dpadUp); Color.clear.frame(width: 1, height: 1) }
            GridRow { pill("←", .dpadLeft); Color.clear.frame(width: 1, height: 1); pill("→", .dpadRight) }
            GridRow { Color.clear.frame(width: 1, height: 1); pill("↓", .dpadDown); Color.clear.frame(width: 1, height: 1) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("D-pad")
    }

    private var face: some View {
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            GridRow { Color.clear.frame(width: 1, height: 1); pill("X", .x); Color.clear.frame(width: 1, height: 1) }
            GridRow { pill("Y", .y); Color.clear.frame(width: 1, height: 1); pill("A", .a) }
            GridRow { Color.clear.frame(width: 1, height: 1); pill("B", .b); Color.clear.frame(width: 1, height: 1) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Face buttons")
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

/// Raw 12-bit stick plot. Axis orientation (which raw direction is "up") has not been verified on
/// hardware yet, so the plot shows raw coordinates only and says so.
struct StickPlot: View {
    let title: String
    let raw: StickRaw
    let clicked: Bool

    private var nx: Double { clamp((Double(raw.x) - 2048) / 2048) }
    private var ny: Double { clamp((Double(raw.y) - 2048) / 2048) }
    private func clamp(_ v: Double) -> Double { min(1, max(-1, v)) }

    var body: some View {
        VStack(spacing: 4) {
            Canvas { ctx, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                let r = min(size.width, size.height) / 2 - 4
                let ring = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
                ctx.stroke(ring, with: .color(.secondary), style: StrokeStyle(lineWidth: clicked ? 4 : 1.5, dash: clicked ? [] : [4, 3]))
                var cross = Path()
                cross.move(to: CGPoint(x: c.x - r, y: c.y)); cross.addLine(to: CGPoint(x: c.x + r, y: c.y))
                cross.move(to: CGPoint(x: c.x, y: c.y - r)); cross.addLine(to: CGPoint(x: c.x, y: c.y + r))
                ctx.stroke(cross, with: .color(.secondary.opacity(0.5)), lineWidth: 0.5)
                let p = CGPoint(x: c.x + nx * r, y: c.y - ny * r)
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 6, y: p.y - 6, width: 12, height: 12)), with: .color(.accentColor))
            }
            .frame(width: 130, height: 130)
            Text("raw \(raw.x), \(raw.y)").font(.caption.monospacedDigit())
            Text(String(format: "x %+.2f  y %+.2f", nx, ny)).font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("raw x \(raw.x), y \(raw.y)\(clicked ? ", clicked" : "")")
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

struct StatusRow: View {
    @Environment(AppModel.self) private var model
    let snapshot: ControllerSnapshot
    var body: some View {
        let p = snapshot.power
        HStack(spacing: 24) {
            Label(String(format: "Input rate: %.0f Hz", model.reportRate), systemImage: "waveform.path.ecg")
            Label("Battery level: \(p.level)/9 (unvalidated)", systemImage: "battery.50percent")
            Label("External power bit: \(p.externalPower ? "set" : "clear"), charging bit: \(p.charging ? "set" : "clear") (unvalidated)", systemImage: "bolt")
            Label("Lost reports: \(model.stats.lostReports)", systemImage: "exclamationmark.arrow.triangle.2.circlepath")
            if model.paused { Label("Paused", systemImage: "pause.fill") }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        Text("Values are raw and uncalibrated; axis direction is not verified. Calibration and dead zones arrive with the Input Engine.")
            .font(.caption).foregroundStyle(.secondary)
    }
}
