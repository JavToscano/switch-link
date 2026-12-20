import SwiftUI
import SwitchLinkBluetooth
import SwitchLinkProtocol
import SwitchLinkInput

/// UI-001 §5.1: one-glance status, with the shortest path to connect and to test.
struct DashboardView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("Dashboard").font(.largeTitle.bold())
                    Spacer()
                    profileChip
                }
                if model.protocolState == .degraded {
                    Label("Running with limited information: the controller did not answer a protocol request (SL-PR-002).", systemImage: "exclamationmark.triangle.fill")
                        .padding(10).background(.yellow.opacity(0.18), in: RoundedRectangle(cornerRadius: 8))
                }
                if case .reconnecting(let n) = model.connection {
                    HStack {
                        Label("Reconnecting, attempt \(n)…", systemImage: "arrow.triangle.2.circlepath")
                        Spacer()
                        Button("Cancel") { model.disconnect() }
                    }
                    .padding(10).background(.orange.opacity(0.18), in: RoundedRectangle(cornerRadius: 8))
                }
                if model.connectedID == nil && !model.scanning && model.candidates.isEmpty {
                    emptyState
                } else if !model.isConnected {
                    Stepper(model: model)
                } else {
                    HStack(alignment: .top, spacing: 16) {
                        ControllerCard()
                        VirtualControllerCard()
                    }
                    quickActions
                    HealthStrip()
                }
                RecentEvents()
            }
            .padding(20)
        }
    }

    private var profileChip: some View {
        Menu {
            ForEach(model.profiles.profiles) { p in
                Button { model.activateProfile(p.id) } label: {
                    if p.id == model.profiles.activeID { Label(p.name, systemImage: "checkmark") } else { Text(p.name) }
                }
            }
            Divider()
            Button("Manage Profiles…") { model.section = .profiles }
        } label: { Label("Profile: \(model.profiles.active.name)", systemImage: "person.crop.rectangle.stack") }
        .fixedSize()
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "gamecontroller").font(.system(size: 56)).foregroundStyle(.secondary)
            Text("Connect your controller").font(.title2.bold())
            Text("Hold the SYNC button on the top of the Pro Controller until the player lights flash, then scan.")
                .foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("Scan for Controllers") { model.startScan(); model.section = .deviceManager }.buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, minHeight: 280)
    }

    private var quickActions: some View {
        GroupBox("Quick actions") {
            HStack {
                Button("Open Input Tester") { model.section = .inputTester }
                Button("Calibrate Sticks…") { model.section = .inputTester; model.startWizard() }
                Button("Test Rumble") { }.disabled(true).help("Rumble is not implemented yet (PoC-HA-01).")
                Spacer()
                Button("Disconnect") { model.disconnect() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Connection stepper while loading: Scanning → Connecting → Discovering → Subscribing → Initialising → Ready.
private struct Stepper: View {
    let model: AppModel
    private let steps = ["Scanning", "Connecting", "Discovering", "Subscribing", "Initialising protocol", "Ready"]

    private var current: Int {
        switch model.connection {
        case .scanning: 0
        case .connecting: 1
        case .discovering, .validating: 2
        case .subscribing: 3
        case .transportReady: model.protocolState == .initializing ? 4 : 5
        case .idle: model.scanning ? 0 : (model.connectedID != nil ? 1 : 0)
        default: 0
        }
    }

    var body: some View {
        GroupBox("Connecting") {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(steps.enumerated()), id: \.offset) { i, name in
                    HStack {
                        Image(systemName: i < current ? "checkmark.circle.fill" : i == current ? "circle.dotted" : "circle")
                        Text(name).fontWeight(i == current ? .semibold : .regular)
                        if i == current { ProgressView().controlSize(.small) }
                    }
                    .foregroundStyle(i > current ? .secondary : .primary)
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(i < current ? "done" : i == current ? "in progress" : "waiting")
                }
                Button("Cancel") { model.disconnect(); model.stopScan() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct ControllerCard: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        GroupBox {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                GridRow { Text("State").foregroundStyle(.secondary); Text(model.protocolState == .degraded ? "Connected (limited)" : "Connected") }
                GridRow { Text("Battery").foregroundStyle(.secondary); Text(battery) }
                GridRow { Text("Signal").foregroundStyle(.secondary); signal }
                GridRow { Text("Firmware").foregroundStyle(.secondary); Text(model.firmwareText) }
                GridRow {
                    Text("Session").foregroundStyle(.secondary)
                    if let t = model.connectedAt {
                        TimelineView(.periodic(from: .now, by: 1)) { ctx in
                            Text(Duration.seconds(Int(ctx.date.timeIntervalSince(t))).formatted(.time(pattern: .hourMinuteSecond)))
                                .monospacedDigit()
                        }
                    } else { Text("—") }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: { Label("Switch 2 Pro Controller", systemImage: "gamecontroller.fill") }
        .onTapGesture { model.section = .deviceManager }
    }

    private var battery: String {
        guard let p = model.snapshot?.power else { return "unavailable" }
        return "level \(p.level)/9\(p.charging ? ", charging bit set" : "") (unvalidated)"
    }

    private var signal: some View {
        HStack {
            if let r = model.rssi {
                let v: Double = r > -55 ? 1 : r > -65 ? 0.75 : r > -75 ? 0.5 : 0.25
                Image(systemName: "cellularbars", variableValue: v)
                Text("\(r) dBm")
            } else { Text("unavailable") }
        }
    }
}

private struct VirtualControllerCard: View {
    @Environment(AppModel.self) private var model
    @State private var confirmOff = false

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                Label(status.0, systemImage: status.1).fontWeight(.semibold)
                Text(status.2).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Toggle("Enable virtual controller", isOn: Binding(
                    get: { model.virtualWanted },
                    set: { on in if !on, model.virtualState == .active { confirmOff = true } else { model.setVirtualController(on) } }))
                if case .blocked(.entitlementMissing) = model.virtualState {
                    Text("Compatibility: apps that read the controller through the GameController framework only may not see it even once it works (SL-VH-008).")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: { Label("Virtual controller", systemImage: "rectangle.on.rectangle") }
        .confirmationDialog("Turn the virtual controller off?", isPresented: $confirmOff, titleVisibility: .visible) {
            Button("Turn Off", role: .destructive) { model.setVirtualController(false) }
        } message: { Text("A game that is using it will lose the controller.") }
    }

    private var status: (String, String, String) {
        switch model.virtualState {
        case .absent:
            return model.virtualWanted
                ? ("Waiting", "clock", "It starts as soon as the controller is ready.")
                : ("Off", "minus.circle", "Turn it on to present your controller to games as a standard gamepad.")
        case .blocked(let e) where e == .entitlementMissing:
            return ("Setup required (SL-VH-002)", "lock.trianglebadge.exclamationmark",
                    "macOS only lets apps create a virtual controller when the build carries Apple's virtual HID entitlement, which this development build does not have. Everything else works. See HID-001 §12 for how to obtain it.")
        case .blocked(let e): return ("Unavailable (\(e.code))", "exclamationmark.triangle", e.summary)
        case .preparing: return ("Starting…", "hourglass", "Creating the virtual controller.")
        case .active: return ("Active", "checkmark.circle.fill", "Games see “SwitchLink Virtual Gamepad”. Visible to: not yet verified with any game (PoC-VH-01).")
        case .neutralized: return ("Controller lost", "antenna.radiowaves.left.and.right.slash", "Held neutral for a few seconds in case the controller reconnects.")
        case .suspended: return ("Sleeping", "moon.zzz", "Paused while the Mac sleeps.")
        case .failed(let e): return ("Error (\(e.code))", "xmark.octagon", e.summary)
        }
    }
}

private struct HealthStrip: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let st = model.stats
        let total = st.reportsParsed + st.invalidReports + st.unsupportedReports
        GroupBox("Health") {
            HStack(spacing: 28) {
                Label(total > 0 ? String(format: "Packet validity: %.1f %%", Double(st.reportsParsed) / Double(total) * 100) : "Packet validity: —", systemImage: "checkmark.seal")
                Label(String(format: "Input rate: %.0f Hz", model.reportRate), systemImage: "waveform.path.ecg")
                Label("Lost reports: \(st.lostReports)", systemImage: "exclamationmark.arrow.triangle.2.circlepath")
                Label("Reconnects: \(model.reconnectCount)", systemImage: "arrow.triangle.2.circlepath")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct RecentEvents: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        GroupBox("Recent events") {
            if model.log.isEmpty {
                Text("Nothing yet.").foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(model.log.prefix(8)) { l in
                        HStack(alignment: .firstTextBaseline) {
                            Text(l.date, format: .dateTime.hour().minute().second()).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            if l.isError { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                            Text(l.text)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

/// Honest placeholder for a screen whose data does not exist yet (UG-05): says what is missing and why.
struct UnavailableFeatureView: View {
    let title: String
    let symbol: String
    let summary: String
    let details: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.largeTitle.bold())
            ContentUnavailableView {
                Label(summary, systemImage: symbol)
            } description: {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(details, id: \.self) { Text("• \($0)") }
                }
                .frame(maxWidth: 560, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(20)
    }
}
