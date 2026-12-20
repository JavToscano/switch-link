import SwiftUI
import SwitchLinkInput

/// Button remapping (FR-IN-012, INP-001 §13). Rules do not chain; unmapped buttons pass through;
/// `None` disables a button. Changes go through `AppModel.updateConfig`, which validates them.
struct RemapEditor: View {
    @Environment(AppModel.self) private var model

    private var rules: [(source: LogicalButton, target: LogicalButton)] {
        model.inputConfig.mapping.rules.sorted { $0.key.rawValue < $1.key.rawValue }.map { ($0.key, $0.value) }
    }

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                if rules.isEmpty { Text("No remapped buttons. Every button works as labelled.").foregroundStyle(.secondary) }
                ForEach(rules, id: \.source) { rule in
                    HStack {
                        Picker("Button", selection: Binding(get: { rule.source }, set: { new in change(old: rule.source, new: new, target: rule.target) })) {
                            ForEach(LogicalButton.real, id: \.self) { b in
                                Text(b.name).tag(b).disabled(b != rule.source && model.inputConfig.mapping.rules[b] != nil)
                            }
                        }
                        .labelsHidden().frame(width: 140)
                        Image(systemName: "arrow.right").accessibilityHidden(true)
                        Picker("Acts as", selection: Binding(get: { rule.target }, set: { t in
                            model.updateConfig { $0.mapping.rules[rule.source] = t }
                        })) {
                            Text("Disabled").tag(LogicalButton.none)
                            ForEach(LogicalButton.real, id: \.self) { Text($0.name).tag($0) }
                        }
                        .labelsHidden().frame(width: 140)
                        Button { model.updateConfig { $0.mapping.rules[rule.source] = nil } } label: { Image(systemName: "minus.circle") }
                            .accessibilityLabel("Remove mapping for \(rule.source.name)")
                    }
                }
                HStack(spacing: 16) {
                    Button("Add Mapping") {
                        if let free = LogicalButton.real.first(where: { model.inputConfig.mapping.rules[$0] == nil }) {
                            model.updateConfig { $0.mapping.rules[free] = free }
                        }
                    }
                    Button("Clear All") { model.updateConfig { $0.mapping.rules = [:] } }.disabled(rules.isEmpty)
                    Toggle("Swap left and right sticks", isOn: Binding(get: { model.inputConfig.mapping.swapSticks }, set: { v in model.updateConfig { $0.mapping.swapSticks = v } }))
                    Picker("Opposing D-pad directions", selection: Binding(get: { model.inputConfig.socd }, set: { v in model.updateConfig { $0.socd = v } })) {
                        Text("Cancel out").tag(SOCDPolicy.neutral)
                        Text("Last pressed wins").tag(SOCDPolicy.lastInputWins)
                        Text("Pass through").tag(SOCDPolicy.passthrough)
                    }.frame(maxWidth: 320)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: { Label("Button mapping", systemImage: "arrow.left.arrow.right") }
    }

    private func change(old: LogicalButton, new: LogicalButton, target: LogicalButton) {
        guard old != new else { return }
        model.updateConfig { $0.mapping.rules[old] = nil; $0.mapping.rules[new] = target }
    }
}
