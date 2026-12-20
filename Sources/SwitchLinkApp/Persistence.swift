import Foundation
import Observation
import SwiftUI
import SwitchLinkInput

/// A named set of input feel settings (FR-PF). Calibration is device bound and stored separately
/// (INP-001 §6.1). Interim storage in `UserDefaults` until the persistence layer exists (DATA-001).
struct Profile: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var left = StickConfig()
    var right = StickConfig()
    var mapping = ButtonMapping.identity
    var socd = SOCDPolicy.neutral

    func apply(to config: inout InputConfig) {
        config.left = left; config.right = right; config.mapping = mapping; config.socd = socd
    }

    mutating func capture(from config: InputConfig) {
        left = config.left; right = config.right; mapping = config.mapping; socd = config.socd
    }
}

@MainActor @Observable
final class ProfileStore {
    private static let key = "profiles.v1"
    private static let activeKey = "profiles.active"
    private let defaults: UserDefaults

    var profiles: [Profile] { didSet { save() } }
    var activeID: UUID { didSet { defaults.set(activeID.uuidString, forKey: Self.activeKey) } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([Profile].self, from: $0) }
        let list = (stored?.isEmpty == false) ? stored! : [Profile(name: "Default")]
        profiles = list
        let saved = defaults.string(forKey: Self.activeKey).flatMap(UUID.init(uuidString:))
        activeID = list.contains { $0.id == saved } ? saved! : list[0].id
    }

    var active: Profile { profiles.first { $0.id == activeID } ?? profiles[0] }

    private func save() {
        if let data = try? JSONEncoder().encode(profiles) { defaults.set(data, forKey: Self.key) }
    }

    /// Stores the live engine settings into the active profile (UA-06: edits persist immediately).
    func updateActive(from config: InputConfig) {
        guard let i = profiles.firstIndex(where: { $0.id == activeID }) else { return }
        var p = profiles[i]
        p.capture(from: config)
        if p != profiles[i] { profiles[i] = p }
    }

    @discardableResult
    func create(named name: String, basedOn source: Profile? = nil) -> Profile {
        var p = source ?? Profile(name: name)
        p.id = UUID(); p.name = uniqueName(name)
        profiles.append(p)
        return p
    }

    func rename(_ id: UUID, to name: String) {
        guard let i = profiles.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty { profiles[i].name = trimmed }
    }

    /// The last profile cannot be deleted; deleting the active one activates the first remaining.
    func delete(_ id: UUID) {
        guard profiles.count > 1 else { return }
        profiles.removeAll { $0.id == id }
        if activeID == id { activeID = profiles[0].id }
    }

    private func uniqueName(_ base: String) -> String {
        var name = base, n = 2
        while profiles.contains(where: { $0.name == name }) { name = "\(base) \(n)"; n += 1 }
        return name
    }
}

enum Appearance: String, CaseIterable, Identifiable {
    case system = "System", light = "Light", dark = "Dark"
    var id: String { rawValue }
    var scheme: ColorScheme? { self == .light ? .light : self == .dark ? .dark : nil }
}

/// Application preferences (UI-001 §5.7). Only settings that do something are listed.
@MainActor @Observable
final class AppSettings {
    private let defaults: UserDefaults

    var appearance: Appearance { didSet { defaults.set(appearance.rawValue, forKey: "settings.appearance") } }
    var autoConnectLast: Bool { didSet { defaults.set(autoConnectLast, forKey: "settings.autoConnect") } }
    var showMenuBarItem: Bool { didSet { defaults.set(showMenuBarItem, forKey: "settings.menuBar") } }
    var onboardingDone: Bool { didSet { defaults.set(onboardingDone, forKey: "settings.onboardingDone") } }
    var lastControllerID: String? { didSet { defaults.set(lastControllerID, forKey: "settings.lastController") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        appearance = Appearance(rawValue: defaults.string(forKey: "settings.appearance") ?? "") ?? .system
        autoConnectLast = defaults.object(forKey: "settings.autoConnect") as? Bool ?? false
        showMenuBarItem = defaults.object(forKey: "settings.menuBar") as? Bool ?? true
        onboardingDone = defaults.bool(forKey: "settings.onboardingDone")
        lastControllerID = defaults.string(forKey: "settings.lastController")
    }
}
