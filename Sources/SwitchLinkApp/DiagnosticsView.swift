import SwiftUI
import AppKit
import SwitchLinkBluetooth
import SwitchLinkProtocol

/// UI-001 §5.8: subsystem health, filterable log, statistics, bounded trace capture and redacted export.
struct DiagnosticsView: View {
    @Environment(AppModel.self) private var model
    @State private var tab = 0
    @State private var subsystem = "All"
    @State private var errorsOnly = false
    @State private var search = ""
    @State private var confirmClear = false
    @State private var exportTrace = false
    @State private var exportMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Diagnostics").font(.largeTitle.bold())
                Spacer()
                Picker("", selection: $tab) {
                    Text("Health").tag(0); Text("Logs").tag(1); Text("Statistics").tag(2); Text("Traces").tag(3)
                }.pickerStyle(.segmented).frame(width: 320).labelsHidden()
                Button("Export…") { export() }.keyboardShortcut("e", modifiers: .command)
            }
            if let m = exportMessage { Text(m).font(.callout).foregroundStyle(.secondary) }
            switch tab {
            case 0: health
            case 1: logs
            case 2: statistics
            default: traces
            }
        }
        .padding(20)
        .confirmationDialog("Clear the log?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear", role: .destructive) { model.clearLog() }
        }
    }

    // MARK: Health

    private enum Level { case ok, warn, bad, off
        var symbol: String { switch self { case .ok: "checkmark.circle.fill"; case .warn: "exclamationmark.triangle.fill"; case .bad: "xmark.octagon.fill"; case .off: "minus.circle" } }
        var color: Color { switch self { case .ok: .green; case .warn: .orange; case .bad: .red; case .off: .secondary } }
        var word: String { switch self { case .ok: "OK"; case .warn: "degraded"; case .bad: "failed"; case .off: "not available" } }
    }

    private var vhLevel: Level {
        switch model.virtualState {
        case .active: .ok
        case .neutralized, .suspended, .preparing: .warn
        case .failed: .bad
        case .blocked: .off
        case .absent: .off
        }
    }

    private var healthRows: [(String, String, Level, String)] {
        let bt: Level = model.centralState == .poweredOn ? .ok : (model.centralState == .unknown ? .off : .bad)
        let pr: Level
        switch model.protocolState {
        case .ready: pr = .ok
        case .degraded: pr = .warn
        case .failed: pr = .bad
        case .idle, .initializing: pr = .off
        }
        let st = model.stats
        let inp: Level = !model.isConnected ? .off : (st.invalidReports + st.unsupportedReports > 0 || st.lostReports > 0) ? .warn : .ok
        return [
            ("BT", "Bluetooth", bt, "\(model.centralState), connection \(model.connection.description)"),
            ("PR", "Protocol", pr, "\(model.protocolState)"),
            ("IN", "Input", inp, model.isConnected ? String(format: "%.0f Hz, %d lost", model.reportRate, st.lostReports) : "no controller"),
            ("MO", "Motion", .off, "no motion data observed yet (PoC-MO-01)"),
            ("HA", "Haptics", .off, "not implemented (PoC-HA-01)"),
            ("VH", "Virtual controller", vhLevel, "\(model.virtualState)"),
        ]
    }

    private var health: some View {
        GroupBox {
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 8) {
                ForEach(healthRows, id: \.0) { r in
                    GridRow {
                        Image(systemName: r.2.symbol).foregroundStyle(r.2.color)
                        Text(r.0).font(.callout.monospaced()).foregroundStyle(.secondary)
                        Text(r.1)
                        Text(r.2.word).fontWeight(.semibold)
                        Text(r.3).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: { Label("Subsystems", systemImage: "heart.text.square") }
    }

    // MARK: Logs

    private var filtered: [LogLine] {
        model.log.filter { l in
            (subsystem == "All" || l.subsystem == subsystem)
            && (!errorsOnly || l.isError)
            && (search.isEmpty || l.text.localizedCaseInsensitiveContains(search) || l.subsystem.localizedCaseInsensitiveContains(search))
        }
    }

    private var logs: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Picker("Subsystem", selection: $subsystem) {
                    ForEach(["All", "BT", "PR", "IN", "SY", "UI"], id: \.self) { Text($0).tag($0) }
                }.frame(width: 190)
                Toggle("Errors only", isOn: $errorsOnly)
                TextField("Search or SL- code", text: $search).textFieldStyle(.roundedBorder).frame(maxWidth: 240)
                Spacer()
                Button("Copy All") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(filtered.map { "\($0.subsystem) \(AppModel.redact($0.text))" }.joined(separator: "\n"), forType: .string)
                }.disabled(filtered.isEmpty)
                Button("Clear…") { confirmClear = true }.disabled(model.log.isEmpty)
            }
            if filtered.isEmpty {
                ContentUnavailableView(model.log.isEmpty ? "No events yet" : "No matching events", systemImage: "list.bullet.rectangle")
            } else {
                List(filtered) { line in
                    HStack(alignment: .firstTextBaseline) {
                        Text(line.date, format: .dateTime.hour().minute().second()).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        Text(line.subsystem).font(.caption.monospaced()).frame(width: 24)
                        if line.isError { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).accessibilityLabel("Error") }
                        Text(line.text).textSelection(.enabled)
                    }
                }
                .listStyle(.plain)
            }
        }
    }

    // MARK: Statistics

    private var statistics: some View {
        let st = model.stats
        let total = st.reportsParsed + st.invalidReports + st.unsupportedReports
        return HStack(alignment: .top, spacing: 16) {
            GroupBox("Session") {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
                    row("Bluetooth", "\(model.centralState)")
                    row("Connection", model.connection.description)
                    row("Protocol", "\(model.protocolState)")
                    row("Input characteristic", model.inputChannelName)
                    row("Write capacity", model.writeCapacity.map { "\($0) bytes" } ?? "unavailable")
                    row("Signal", model.rssi.map { "\($0) dBm" } ?? "unavailable")
                    row("Input rate", String(format: "%.1f Hz", model.reportRate))
                    row("Reconnects", "\(model.reconnectCount)")
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            GroupBox("Protocol statistics") {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
                    row("Packet validity", total > 0 ? String(format: "%.2f %%", Double(st.reportsParsed) / Double(total) * 100) : "—")
                    row("Reports parsed", "\(st.reportsParsed)")
                    row("Lost (counter gaps)", "\(st.lostReports)")
                    row("Duplicates", "\(st.duplicateReports)")
                    row("Invalid length", "\(st.invalidReports)")
                    row("Unsupported reports", "\(st.unsupportedReports)")
                    row("Malformed responses", "\(st.malformedResponses)")
                    row("Command timeouts", "\(st.commandTimeouts)")
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func row(_ k: String, _ v: String) -> some View {
        GridRow { Text(k).foregroundStyle(.secondary); Text(v).monospacedDigit().textSelection(.enabled) }
    }

    // MARK: Traces

    private var traces: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                Text("A raw trace records every input report as hex. It can reveal what you press, so it is off by default, limited to \(AppModel.traceMaxRecords) reports (about three minutes) and only leaves this app if you export it.")
                    .foregroundStyle(.secondary)
                HStack {
                    if model.tracing {
                        Label("Recording", systemImage: "record.circle.fill").foregroundStyle(.red)
                        if let t = model.traceStart {
                            TimelineView(.periodic(from: .now, by: 1)) { c in
                                Text(Duration.seconds(Int(c.date.timeIntervalSince(t))).formatted(.time(pattern: .minuteSecond))).monospacedDigit()
                            }
                        }
                        Text("\(model.traceCount) reports").monospacedDigit()
                        Button("Stop") { model.stopTrace() }
                    } else {
                        Button("Start Trace") { model.startTrace() }.disabled(!model.isConnected)
                        if model.traceCount > 0 { Text("\(model.traceCount) reports captured").foregroundStyle(.secondary) }
                    }
                }
                Toggle("Include the raw trace when exporting", isOn: $exportTrace).disabled(model.traceCount == 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: { Label("Trace capture", systemImage: "waveform.path") }
    }

    // MARK: Export

    private func export() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "switchlink-diagnostics.txt"
        panel.message = exportTrace && model.traceCount > 0
            ? "This export includes \(model.traceCount) raw input reports. Controller identifiers are removed from the log."
            : "This export contains the log and statistics. Controller identifiers are removed. No raw input data is included."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try model.exportText(includeTrace: exportTrace && model.traceCount > 0).write(to: url, atomically: true, encoding: .utf8)
            exportMessage = "Exported to \(url.lastPathComponent)."
        } catch {
            exportMessage = "SL-SY-007 Diagnostics could not be exported: \(error.localizedDescription)"
        }
    }
}
