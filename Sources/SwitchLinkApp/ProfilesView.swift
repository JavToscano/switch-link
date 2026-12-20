import SwiftUI
import SwitchLinkInput

/// UI-001 §5.6 (subset): named profiles of input feel settings. Edits made in the Input Tester are
/// saved into the active profile immediately (UA-06). Calibration is device bound, not part of a profile.
struct ProfilesView: View {
    @Environment(AppModel.self) private var model
    @State private var renaming: Profile?
    @State private var newName = ""
    @State private var deleting: Profile?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Profiles").font(.largeTitle.bold())
                Spacer()
                Button("New Profile") {
                    let p = model.profiles.create(named: "New Profile")
                    model.activateProfile(p.id)
                }
            }
            Text("Dead zones, curves, sensitivity, inversion and button mapping. Changes in the Input Tester are saved to the active profile.")
                .foregroundStyle(.secondary)
            List(model.profiles.profiles) { p in
                HStack {
                    Image(systemName: p.id == model.profiles.activeID ? "checkmark.circle.fill" : "circle")
                    VStack(alignment: .leading) {
                        Text(p.name).font(.headline)
                        Text(summary(p)).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if p.id == model.profiles.activeID { Text("Active").font(.caption.bold()) }
                    else { Button("Activate") { model.activateProfile(p.id) } }
                    Button("Duplicate") { model.profiles.create(named: p.name + " copy", basedOn: p) }
                    Button("Rename…") { renaming = p; newName = p.name }
                    Button("Delete…") { deleting = p }.disabled(model.profiles.profiles.count < 2)
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(20)
        .alert("Rename Profile", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Rename") { if let r = renaming { model.profiles.rename(r.id, to: newName) }; renaming = nil }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .confirmationDialog("Delete “\(deleting?.name ?? "")”?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let d = deleting {
                    let wasActive = d.id == model.profiles.activeID
                    model.profiles.delete(d.id)
                    if wasActive { model.applyActiveProfile() }
                }
                deleting = nil
            }
        } message: { Text("This cannot be undone.") }
    }

    private func summary(_ p: Profile) -> String {
        func dz(_ c: StickConfig) -> String { c.deadzone == .none ? "no dead zone" : String(format: "%@ dead zone %.2f–%.2f", c.deadzone == .radial ? "radial" : "axial", c.innerDeadzone, c.outerDeadzone) }
        let remaps = p.mapping.rules.count
        return "Left: \(dz(p.left)) · Right: \(dz(p.right)) · \(remaps) remapped button\(remaps == 1 ? "" : "s")"
    }
}
