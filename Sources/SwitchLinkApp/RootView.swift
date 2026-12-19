import SwiftUI
import SwitchLinkBluetooth
import SwitchLinkProtocol

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var m = model
        NavigationSplitView {
            List(AppSection.allCases, selection: $m.section) { s in
                Label(s.rawValue, systemImage: s.symbol).tag(s)
                    .badge(badge(for: s))
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190)
        } detail: {
            VStack(spacing: 0) {
                if let message = model.errorMessage {
                    ErrorBanner(message: message) { model.errorMessage = nil }
                }
                switch model.section {
                case .deviceManager: DeviceManagerView()
                case .inputTester: InputTesterView()
                case .diagnostics: DiagnosticsView()
                }
            }
        }
        .toolbar { ToolbarItem(placement: .status) { StatusPill() } }
    }

    private func badge(for s: AppSection) -> Int {
        switch s {
        case .deviceManager: model.candidates.count
        case .diagnostics: model.log.filter(\.isError).count
        case .inputTester: 0
        }
    }
}

struct ErrorBanner: View {
    let message: String
    let dismiss: () -> Void
    var body: some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(message).textSelection(.enabled)
            Spacer()
            Button("Dismiss", action: dismiss)
        }
        .padding(10)
        .background(.orange.opacity(0.15))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Error: \(message)")
    }
}

/// Global status shown in the toolbar (UI-001 §3.4): always icon plus text, never colour alone (AX-05).
struct StatusPill: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let (symbol, text, color) = status
        Label(text, systemImage: symbol).foregroundStyle(color)
            .accessibilityLabel("Status: \(text)")
    }

    private var status: (String, String, Color) {
        switch model.centralState {
        case .poweredOff: return ("bolt.slash", "Bluetooth is off", .orange)
        case .unauthorized: return ("lock", "Bluetooth permission needed", .orange)
        case .unsupported: return ("xmark.octagon", "Bluetooth unsupported", .red)
        default: break
        }
        switch model.protocolState {
        case .ready: return ("checkmark.circle.fill", "Connected", .green)
        case .degraded: return ("exclamationmark.circle", "Connected (limited)", .yellow)
        case .initializing: return ("hourglass", "Setting up…", .secondary)
        case .failed: return ("xmark.circle", "Setup failed", .red)
        case .idle:
            if model.scanning { return ("dot.radiowaves.left.and.right", "Scanning…", .secondary) }
            if model.connectedID != nil { return ("hourglass", "Connecting…", .secondary) }
            return ("circle.dashed", "No controller", .secondary)
        }
    }
}
