import SwiftUI
import SwitchLinkBluetooth

/// UI-001 §5.8 (subset): live state, protocol statistics and a rolling log.
struct DiagnosticsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Diagnostics").font(.largeTitle.bold())
            HStack(alignment: .top, spacing: 16) {
                GroupBox("Session") {
                    Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
                        row("Bluetooth", "\(model.centralState)")
                        row("Connection", model.connection.description)
                        row("Protocol", "\(model.protocolState)")
                        row("Input characteristic", model.inputChannelName)
                        row("Write capacity", model.writeCapacity.map { "\($0) bytes" } ?? "unavailable")
                        row("Signal", model.rssi.map { "\($0) dBm" } ?? "unavailable")
                        row("Input rate", String(format: "%.1f Hz", model.reportRate))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                GroupBox("Protocol statistics") {
                    Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
                        row("Reports parsed", "\(model.stats.reportsParsed)")
                        row("Lost (counter gaps)", "\(model.stats.lostReports)")
                        row("Duplicates", "\(model.stats.duplicateReports)")
                        row("Invalid length", "\(model.stats.invalidReports)")
                        row("Unsupported reports", "\(model.stats.unsupportedReports)")
                        row("Malformed responses", "\(model.stats.malformedResponses)")
                        row("Command timeouts", "\(model.stats.commandTimeouts)")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            GroupBox("Log") {
                List(model.log) { line in
                    HStack(alignment: .firstTextBaseline) {
                        Text(line.date, format: .dateTime.hour().minute().second()).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        if line.isError { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                        Text(line.text).textSelection(.enabled)
                    }
                }
                .listStyle(.plain)
            }
        }
        .padding(20)
    }

    private func row(_ k: String, _ v: String) -> some View {
        GridRow { Text(k).foregroundStyle(.secondary); Text(v).monospacedDigit().textSelection(.enabled) }
    }
}
