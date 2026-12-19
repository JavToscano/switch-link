import SwiftUI
import AppKit

@main
struct SwitchLinkApp: App {
    @State private var model = AppModel()

    init() {
        // Running as a plain executable (not an .app bundle): make it a regular foreground app.
        NSApplication.shared.setActivationPolicy(.regular)
        DispatchQueue.main.async { NSApplication.shared.activate(ignoringOtherApps: true) }
    }

    var body: some Scene {
        WindowGroup("SwitchLink") {
            RootView()
                .environment(model)
                .frame(minWidth: 900, minHeight: 600)
        }
        .commands {
            CommandMenu("Controller") {
                Button("Scan for Controllers") { model.startScan() }.keyboardShortcut("r", modifiers: .command)
                Button("Disconnect") { model.disconnect() }.keyboardShortcut("d", modifiers: .command)
                    .disabled(model.connectedID == nil)
            }
        }
    }
}
