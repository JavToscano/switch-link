import SwiftUI
import SwitchLinkBluetooth
import SwitchLinkProtocol

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            VStack(spacing: 0) {
                HStack { Spacer(); StatusPill() }
                    .padding(.horizontal, 16).padding(.vertical, 8)
                Divider()
                if let message = model.errorMessage {
                    ErrorBanner(message: message, action: nil) { model.errorMessage = nil }
                }
                if let banner = setupBanner { banner }
                switch model.section {
                case .dashboard: DashboardView()
                case .deviceManager: DeviceManagerView()
                case .inputTester: InputTesterView()
                case .motionLab: UnavailableFeatureView(
                    title: "Motion Lab", symbol: "gyroscope",
                    summary: "Motion data is not available from the controller yet.",
                    details: ["No IMU data has been observed: with feature mask 0x2F the motion bytes of the input report stayed at zero while the controller was moved (PoC-BT-01, PRO-001 §18, HW-14).",
                              "Other input characteristics and masks are still to be tested (PoC-MO-01).",
                              "This screen will show orientation and raw sensor values once motion data is found."])
                case .haptics: UnavailableFeatureView(
                    title: "Haptics Studio", symbol: "waveform",
                    summary: "Rumble is not implemented yet.",
                    details: ["The HD rumble format over Bluetooth is not documented well enough to send it safely (PoC-HA-01 has not run).",
                              "Only the documented sample-playback command is a candidate, and it has not been tested on the controller."])
                case .profiles: ProfilesView()
                case .diagnostics: DiagnosticsView()
                case .settings: SettingsView()
                }
            }
        }
        .preferredColorScheme(model.settings.appearance.scheme)
        .task { model.launch() }
        .sheet(isPresented: Binding(get: { !model.settings.onboardingDone }, set: { if !$0 { model.settings.onboardingDone = true } })) {
            OnboardingSheet()
        }
    }

    /// Setup banner (UI-001 §5.1, PO-03): Bluetooth denial or an off radio is the only blocking state.
    private var setupBanner: AnyView? {
        switch model.centralState {
        case .unauthorized:
            return AnyView(ErrorBanner(message: "SL-BT-003 Bluetooth permission is needed. Allow SwitchLink in System Settings > Privacy & Security > Bluetooth.", action: ("Open System Settings", SystemSettings.openBluetoothPrivacy)) { })
        case .poweredOff:
            return AnyView(ErrorBanner(message: "SL-BT-002 Bluetooth is turned off. Turn it on to connect a controller.", action: nil) { })
        default: return nil
        }
    }

    /// Plain buttons instead of a native sidebar `List`: the list did not react to clicks when the app
    /// runs as a bare executable (not an .app bundle). Selected row uses fill and bold text, not colour alone.
    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(AppSection.allCases.enumerated()), id: \.element) { index, s in
                let selected = model.section == s
                Button {
                    model.section = s
                } label: {
                    HStack {
                        Label(s.rawValue, systemImage: s.symbol).fontWeight(selected ? .semibold : .regular)
                        Spacer()
                        if badge(for: s) > 0 { Text("\(badge(for: s))").font(.caption).padding(.horizontal, 6)
                            .background(.quaternary, in: Capsule()) }
                    }
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(selected ? Color.accentColor.opacity(0.25) : .clear, in: RoundedRectangle(cornerRadius: 8))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Spacer()
        }
        .padding(10)
        .frame(width: 200)
        .background(.quaternary.opacity(0.3))
    }

    private func badge(for s: AppSection) -> Int {
        switch s {
        case .deviceManager: model.candidates.count
        case .diagnostics: model.log.filter(\.isError).count
        case .dashboard, .inputTester, .motionLab, .haptics, .profiles, .settings: 0
        }
    }
}

struct ErrorBanner: View {
    let message: String
    var action: (String, () -> Void)?
    let dismiss: () -> Void
    var body: some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(message).textSelection(.enabled)
            Spacer()
            if let action { Button(action.0, action: action.1) }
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
