import SwiftUI
import SwitchLinkBluetooth

/// UI-001 §5.2 (subset): scan, list candidates, connect and disconnect.
struct DeviceManagerView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Device Manager").font(.largeTitle.bold())
                Spacer()
                if model.connectedID != nil {
                    Button("Disconnect") { model.disconnect() }
                } else if model.scanning {
                    ProgressView().controlSize(.small)
                    Button("Stop Scan") { model.stopScan() }
                } else {
                    Button("Scan for Controllers") { model.startScan() }.buttonStyle(.borderedProminent)
                }
            }

            if let id = model.connectedID {
                connectedCard(id)
            }

            if model.candidates.isEmpty {
                ContentUnavailableView(
                    model.scanning ? "Looking for controllers…" : "No controllers found",
                    systemImage: "gamecontroller",
                    description: Text(model.scanning
                        ? "Hold the SYNC button on the top of the Pro Controller until the player lights blink."
                        : "Press Scan, then hold the SYNC button on the Pro Controller."))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(model.candidates, id: \.id) { c in
                    HStack {
                        Image(systemName: "gamecontroller.fill").font(.title2)
                        VStack(alignment: .leading) {
                            Text(title(c)).font(.headline)
                            Text(c.id.description).font(.caption.monospaced()).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Label("\(c.rssi) dBm", systemImage: "wave.3.right").foregroundStyle(.secondary)
                        Button("Connect") { model.connect(c) }
                            .disabled(!c.classification.isConnectable || model.connectedID != nil)
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(20)
    }

    private func title(_ c: Candidate) -> String {
        switch c.classification {
        case .switch2ProHigh: "Switch 2 Pro Controller"
        case .switch2ProMedium: "Switch 2 Pro Controller (probable)"
        case .otherNintendoSwitch2: "Other Switch 2 controller (not supported)"
        default: c.localName ?? "Unknown Nintendo device"
        }
    }

    private func connectedCard(_ id: PeripheralID) -> some View {
        GroupBox {
            Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 6) {
                GridRow { Text("Controller").foregroundStyle(.secondary); Text(id.description).font(.callout.monospaced()) }
                GridRow { Text("Connection").foregroundStyle(.secondary); Text(model.connection.description) }
                GridRow { Text("Protocol").foregroundStyle(.secondary); Text("\(model.protocolState)") }
                GridRow { Text("Signal").foregroundStyle(.secondary); Text(model.rssi.map { "\($0) dBm" } ?? "unavailable") }
            }
        } label: { Label("Connected controller", systemImage: "link") }
    }
}
