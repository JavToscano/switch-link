import Foundation
import Observation
import SwiftUI
import SwitchLinkBluetooth
import SwitchLinkProtocol

enum AppSection: String, CaseIterable, Identifiable {
    case deviceManager = "Device Manager"
    case inputTester = "Input Tester"
    case diagnostics = "Diagnostics"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .deviceManager: "gamecontroller"
        case .inputTester: "slider.horizontal.3"
        case .diagnostics: "stethoscope"
        }
    }
}

struct LogLine: Identifiable {
    let id = UUID()
    let date = Date()
    let text: String
    var isError = false
}

/// Application coordinator facade for the first UI (UI-001 UA-01, UA-03). Owns the L3 and L4 stack
/// and publishes view state; views never touch `BluetoothManager` or `ProtocolEngine` directly.
@MainActor @Observable
final class AppModel {
    var section: AppSection = .deviceManager

    // Device Manager
    var candidates: [Candidate] = []
    var scanning = false
    var connection: ConnectionState = .idle
    var centralState: CentralState = .unknown
    var connectedID: PeripheralID?
    var rssi: Int?

    // Session
    var protocolState: ProtocolState = .idle
    var snapshot: ControllerSnapshot?
    var stats = ProtocolStats()
    var reportRate: Double = 0
    var inputChannelName = "—"
    var writeCapacity: Int?
    var errorMessage: String?

    // Input Tester
    var paused = false
    var frozen: ControllerSnapshot?
    var buttonEvents: [LogLine] = []

    // Diagnostics
    var log: [LogLine] = []

    var shown: ControllerSnapshot? { paused ? frozen : snapshot }
    var isConnected: Bool { connectedID != nil && protocolState != .idle && protocolState != .initializing }

    private var manager: BluetoothManager?
    private var engine: ProtocolEngine?
    private var tasks: [Task<Void, Never>] = []
    private var previousButtons: Buttons = []

    // MARK: Stack

    private func ensureStack() async -> (BluetoothManager, ProtocolEngine) {
        if let manager, let engine { return (manager, engine) }
        let m = BluetoothManager(transport: CoreBluetoothTransport())
        var cfg = ProtocolConfig()
        cfg.probeFirmware = false   // command 0x10 has not been exercised on hardware yet (see poc engine)
        let e = ProtocolEngine(link: m, config: cfg)
        await e.start()
        manager = m; engine = e
        let events = await m.events()
        tasks.append(Task { [weak self] in
            for await ev in events { self?.handle(ev) }
        })
        tasks.append(Task { [weak self] in
            for await s in e.reportStream { self?.receive(s) }
        })
        tasks.append(Task { [weak self] in
            var last = (count: 0, time: Date())
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                let st = await e.stats
                let now = Date()
                let dt = now.timeIntervalSince(last.time)
                self?.stats = st
                self?.reportRate = dt > 0 ? Double(st.reportsParsed - last.count) / dt : 0
                last = (st.reportsParsed, now)
                self?.protocolState = await e.state
                if let cs = await self?.manager?.centralState { self?.centralState = cs }
            }
        })
        return (m, e)
    }

    // MARK: Actions

    func startScan() {
        Task {
            let (m, _) = await ensureStack()
            errorMessage = nil
            do { try await m.startScan(); scanning = true; note("scan started") }
            catch { fail(error) }
        }
    }

    func stopScan() {
        Task { await manager?.stopScan(); scanning = false; note("scan stopped") }
    }

    func connect(_ c: Candidate) {
        Task {
            let (m, _) = await ensureStack()
            errorMessage = nil
            scanning = false
            connectedID = c.id
            note("connecting to \(c.id)")
            do { try await m.connect(to: c.id) } catch { connectedID = nil; fail(error) }
        }
    }

    func disconnect() {
        Task { await manager?.disconnect(); note("disconnect requested") }
    }

    func togglePause() {
        paused.toggle()
        frozen = paused ? snapshot : nil
    }

    // MARK: Event handling

    private func handle(_ ev: BluetoothEvent) {
        switch ev {
        case .stateChanged(let s):
            connection = s
            if case .failed(let e) = s { errorMessage = e.description; note(e.description, error: true) }
        case .candidate(let c):
            if let i = candidates.firstIndex(where: { $0.id == c.id }) { candidates[i] = c } else { candidates.append(c) }
            candidates.sort { $0.rssi > $1.rssi }
        case .transportReady(let id, _, let channel):
            connectedID = id
            inputChannelName = "\(channel)"
            note("transport ready, input channel \(channel)")
            Task {
                writeCapacity = await manager?.writeCapacity
                guard let engine else { return }
                do {
                    let r = try await engine.initialize(plan: .inputOnly)
                    protocolState = await engine.state
                    note("protocol ready: \(r.steps.joined(separator: ", "))")
                } catch {
                    protocolState = await engine.state
                    fail(error)
                }
            }
        case .disconnected(_, let expected):
            note(expected ? "disconnected" : "unexpected disconnect", error: !expected)
            connectedID = nil; snapshot = nil; frozen = nil; paused = false; rssi = nil
            protocolState = .idle
            if !expected { errorMessage = "The controller disconnected." }
        case .rssi(_, let v):
            rssi = v
        case .error(let e, let detail):
            errorMessage = e.description
            note("\(e.description) \(detail)", error: true)
        }
    }

    private func receive(_ s: ControllerSnapshot) {
        snapshot = s
        if s.buttons != previousButtons {
            let changed = s.buttons.symmetricDifference(previousButtons)
            for b in ButtonCatalog.all where changed.contains(b.flag) {
                let down = s.buttons.contains(b.flag)
                buttonEvents.insert(LogLine(text: "\(b.name) \(down ? "pressed" : "released")"), at: 0)
            }
            if buttonEvents.count > 60 { buttonEvents.removeLast(buttonEvents.count - 60) }
            previousButtons = s.buttons
        }
    }

    private func note(_ text: String, error: Bool = false) {
        log.insert(LogLine(text: text, isError: error), at: 0)
        if log.count > 300 { log.removeLast(log.count - 300) }
    }

    private func fail(_ error: Error) {
        let text = (error as? CustomStringConvertible)?.description ?? "\(error)"
        errorMessage = text
        note(text, error: true)
    }
}

/// Names for every documented button (PRO-001 §9.2). C, GL and GR are documented but unconfirmed on
/// the Pro hardware, so they are only listed when pressed (UI-001 §5.3).
enum ButtonCatalog {
    struct Item { let name: String; let flag: Buttons }
    static let all: [Item] = [
        .init(name: "A", flag: .a), .init(name: "B", flag: .b), .init(name: "X", flag: .x), .init(name: "Y", flag: .y),
        .init(name: "L", flag: .l), .init(name: "R", flag: .r), .init(name: "ZL", flag: .zl), .init(name: "ZR", flag: .zr),
        .init(name: "Plus", flag: .plus), .init(name: "Minus", flag: .minus), .init(name: "Home", flag: .home),
        .init(name: "Capture", flag: .capture), .init(name: "L3", flag: .leftStickClick), .init(name: "R3", flag: .rightStickClick),
        .init(name: "D-pad Up", flag: .dpadUp), .init(name: "D-pad Down", flag: .dpadDown),
        .init(name: "D-pad Left", flag: .dpadLeft), .init(name: "D-pad Right", flag: .dpadRight),
        .init(name: "C", flag: .c), .init(name: "GL", flag: .gl), .init(name: "GR", flag: .gr),
    ]
}
