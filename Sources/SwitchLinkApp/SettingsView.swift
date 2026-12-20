import SwiftUI
import SwitchLinkBluetooth

/// UI-001 §5.7 (subset): only settings that do something are listed.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmReset = false

    var body: some View {
        @Bindable var settings = model.settings
        Form {
            Section("General") {
                Picker("Appearance", selection: $settings.appearance) {
                    ForEach(Appearance.allCases) { Text($0.rawValue).tag($0) }
                }
                Toggle("Connect to the last controller automatically", isOn: $settings.autoConnectLast)
                Toggle("Show menu bar item", isOn: $settings.showMenuBarItem)
            }
            Section("Permissions") {
                LabeledContent("Bluetooth") {
                    HStack {
                        Text(bluetoothStatus)
                        switch model.centralState {
                        case .unauthorized: Button("Open System Settings", action: SystemSettings.openBluetoothPrivacy)
                        case .unknown: Button("Allow Bluetooth") { model.prepareBluetooth() }
                        default: EmptyView()
                        }
                    }
                }
                LabeledContent("Virtual controller") { Text(virtualStatus) }
                Button("Show Setup Guide…") { model.settings.onboardingDone = false }
            }
            Section("Privacy & Data") {
                Text("Everything stays on this Mac. SwitchLink has no telemetry and makes no network connections.")
                    .foregroundStyle(.secondary)
                Button("Reset All Data…", role: .destructive) { confirmReset = true }
            }
            Section("About") {
                LabeledContent("Version") { Text("0.1 (development build)") }
                Text("Protocol details come from community research and are verified against one controller as the work proceeds; see the project documentation.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("Reset all SwitchLink data?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Reset Everything", role: .destructive) { model.resetAllData() }
        } message: { Text("Profiles, calibration and settings are deleted. This cannot be undone.") }
    }

    private var virtualStatus: String {
        switch model.virtualState {
        case .blocked(.entitlementMissing): "Not granted: this build lacks the virtual HID entitlement (SL-VH-002)"
        case .blocked(let e), .failed(let e): e.description
        case .active: "Active"
        default: "Not started"
        }
    }

    private var bluetoothStatus: String {
        switch model.centralState {
        case .poweredOn: "Granted, on"
        case .poweredOff: "Granted, turned off"
        case .unauthorized: "Not granted"
        case .unsupported: "Not supported on this Mac"
        case .resetting: "Resetting"
        case .unknown: "Not determined"
        }
    }
}

/// First-run guide (UI-001 §13): explains before asking (PO-01) and never blocks the app (PO-02).
struct OnboardingSheet: View {
    @Environment(AppModel.self) private var model
    @State private var step = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch step {
            case 0:
                Text("Welcome to SwitchLink").font(.title.bold())
                Text("SwitchLink connects a Nintendo Switch 2 Pro Controller to your Mac over Bluetooth and shows what it sends. Everything stays on this Mac; there is no telemetry.")
            case 1:
                Text("Bluetooth access").font(.title.bold())
                Text("SwitchLink needs Bluetooth to find and talk to your controller. macOS will ask for your permission once.")
                HStack {
                    Button("Allow Bluetooth") { model.prepareBluetooth() }.disabled(model.centralState != .unknown)
                    Text(status).foregroundStyle(.secondary)
                }
                if model.centralState == .unauthorized {
                    Button("Open System Settings", action: SystemSettings.openBluetoothPrivacy)
                }
            case 2:
                Text("Connect your controller").font(.title.bold())
                Text("Hold the SYNC button on the top of the Pro Controller until the player lights flash, then press “Scan for Controllers” in the Device Manager. If the scan finds nothing, wake the controller again: it only advertises for a few seconds.")
            default:
                Text("You’re set").font(.title.bold())
                Text("You can reopen this guide from Settings > Permissions.")
            }
            Spacer(minLength: 0)
            HStack {
                Button("Not Now") { model.settings.onboardingDone = true }
                Spacer()
                if step > 0 { Button("Back") { step -= 1 } }
                if step < 3 { Button("Continue") { step += 1 }.keyboardShortcut(.defaultAction) }
                else { Button("Start Using SwitchLink") { model.settings.onboardingDone = true; model.section = .deviceManager }.keyboardShortcut(.defaultAction) }
            }
        }
        .padding(24)
        .frame(width: 520, height: 320)
    }

    private var status: String {
        switch model.centralState {
        case .poweredOn: "Bluetooth is available."
        case .poweredOff: "Bluetooth is turned off (SL-BT-002)."
        case .unauthorized: "Permission denied (SL-BT-003)."
        case .unsupported: "Bluetooth is not supported."
        default: "Not asked yet."
        }
    }
}
