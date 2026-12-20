import Foundation
import Observation
import SwiftUI
import SwitchLinkBluetooth
import SwitchLinkProtocol
import SwitchLinkInput
import SwitchLinkHID

enum AppSection: String, CaseIterable, Identifiable {
    case dashboard = "Dashboard"
    case deviceManager = "Device Manager"
    case inputTester = "Input Tester"
    case motionLab = "Motion Lab"
    case haptics = "Haptics Studio"
    case profiles = "Profiles"
    case diagnostics = "Diagnostics"
    case settings = "Settings"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .dashboard: "gauge"
        case .deviceManager: "gamecontroller"
        case .inputTester: "slider.horizontal.3"
        case .motionLab: "gyroscope"
        case .haptics: "waveform"
        case .profiles: "person.crop.rectangle.stack"
        case .diagnostics: "stethoscope"
        case .settings: "gearshape"
        }
    }
}

struct LogLine: Identifiable {
    let id = UUID()
    let date = Date()
    let text: String
    var isError = false
    var subsystem = "UI"

    /// SL-XX-nnn codes name their subsystem (API-001); other lines carry the one that logged them.
    var code: String? {
        guard let r = text.range(of: #"SL-[A-Z]{2}-\d{3}"#, options: .regularExpression) else { return nil }
        return String(text[r])
    }
}

/// Bounded raw-report trace (UI-001 §5.8, SEC-001): off by default, limited in time and size.
struct TraceRecord { let hostTime: UInt64; let counter: UInt8; let hex: String }

/// Application coordinator facade for the first UI (UI-001 UA-01, UA-03). Owns the L3 and L4 stack
/// and publishes view state; views never touch `BluetoothManager` or `ProtocolEngine` directly.
@MainActor @Observable
final class AppModel {
    var section: AppSection = .dashboard

    let profiles = ProfileStore()
    let settings = AppSettings()
    var connectedAt: Date?
    var reconnectCount = 0
    private var launched = false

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
    var input = NormalizedInputState.neutral
    var frozenInput: NormalizedInputState?
    var inputConfig = InputConfig()
    var selectedStick: StickSide = .left
    var driftNotice: String?

    /// Calibration wizard for both sticks at once (INP-001 §6.2). Nil when idle.
    struct Wizard { var left = CalibrationSession(); var right = CalibrationSession() }
    var wizard: Wizard?
    var wizardMessage: String?
    private var inputEngine = InputEngine()

    // Diagnostics
    var log: [LogLine] = []

    // Virtual controller (HID-001). Created only while a controller is ready; blocked, not fatal, when
    // the restricted entitlement is missing (PO-02).
    let virtualManager = VirtualHIDManager(backend: CoreHIDBackend())
    private(set) var virtualState: VirtualDeviceState = .absent
    var virtualWanted = false
    private var virtualFeed: AsyncStream<NormalizedInputState>.Continuation?
    /// Calibration stored in the controller, read at connect (left, right); nil until read.
    private(set) var factoryCalibration: [StickCalibration]?

    // Trace capture
    static let traceMaxRecords = 6000      // about 3 minutes at 33 Hz
    var tracing = false
    var traceStart: Date?
    private(set) var trace: [TraceRecord] = []
    var traceCount: Int { trace.count }

    func startTrace() {
        trace = []; traceStart = Date(); tracing = true
        note("raw trace started (limit \(Self.traceMaxRecords) reports)", subsystem: "SY")
    }

    func stopTrace() {
        guard tracing else { return }
        tracing = false
        note("raw trace stopped, \(trace.count) reports", subsystem: "SY")
    }

    func clearLog() { log = [] }

    /// Redacted export (SL-SY-012): identifiers are removed from text; raw traces only when asked.
    func exportText(includeTrace: Bool) -> String {
        var out = ["SwitchLink diagnostics export", "generated \(ISO8601DateFormatter().string(from: Date()))",
                   "bluetooth \(centralState)  connection \(connection.description)  protocol \(protocolState)",
                   "reports parsed \(stats.reportsParsed), lost \(stats.lostReports), duplicates \(stats.duplicateReports), invalid \(stats.invalidReports), unsupported \(stats.unsupportedReports), timeouts \(stats.commandTimeouts)",
                   "reconnects \(reconnectCount)", "", "LOG (oldest first)"]
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"
        for l in log.reversed() { out.append("\(f.string(from: l.date)) \(l.subsystem) \(l.isError ? "ERR " : "info") \(Self.redact(l.text))") }
        if includeTrace {
            out += ["", "RAW TRACE (hostTime counter hex); may contain input data, review before sharing"]
            out += trace.map { "\($0.hostTime) \($0.counter) \($0.hex)" }
        }
        return out.joined(separator: "\n")
    }

    /// Removes UUIDs (peripheral identifiers) and anything that looks like a MAC address.
    nonisolated static func redact(_ text: String) -> String {
        var t = text
        t = t.replacingOccurrences(of: #"[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}"#, with: "<id>", options: .regularExpression)
        t = t.replacingOccurrences(of: #"(?:[0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}"#, with: "<addr>", options: .regularExpression)
        return t
    }

    /// Firmware is not queried by the app yet (command 0x10 untested on hardware).
    var firmwareText: String { "not queried" }
    var shown: ControllerSnapshot? { paused ? frozen : snapshot }
    var shownInput: NormalizedInputState { paused ? (frozenInput ?? input) : input }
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

    // MARK: Launch, profiles, Bluetooth permission

    /// Called once when the window appears: applies the active profile and honours auto-connect.
    func launch() {
        guard !launched else { return }
        launched = true
        applyActiveProfile()
        startVirtualPipeline()
        if settings.autoConnectLast, settings.lastControllerID != nil, settings.onboardingDone { startScan() }
    }

    /// One task feeds the manager in order with the newest state only (HID-001 §10.3 items 1 and 3), and one
    /// mirrors the lifecycle state for the UI.
    private func startVirtualPipeline() {
        let (stream, feed) = AsyncStream<NormalizedInputState>.makeStream(bufferingPolicy: .bufferingNewest(1))
        virtualFeed = feed
        let manager = virtualManager
        Task { for await s in stream { await manager.publish(s) } }
        Task { [weak self] in
            for await st in await manager.stateStream() {
                guard let self else { return }
                self.virtualState = st
                if case .blocked(let e) = st { self.note(e.description, error: true, subsystem: "VH") }
                else if case .failed(let e) = st { self.note(e.description, error: true, subsystem: "VH") }
                else if st != .absent { self.note("virtual controller: \(st)", subsystem: "VH") }
            }
        }
    }

    /// User toggle. The device exists only while a controller is ready (HID-001 §2.1 rule 3).
    func setVirtualController(_ on: Bool) {
        virtualWanted = on
        Task {
            if on { if isConnected { await virtualManager.enable() } else { note("virtual controller will start when a controller is ready", subsystem: "VH") } }
            else { await virtualManager.disable() }
        }
    }

    private func controllerBecameReady() {
        guard virtualWanted else { return }
        Task {
            if await virtualManager.state == .neutralized { await virtualManager.linkRestored() }
            else { await virtualManager.enable() }
        }
    }

    func applyActiveProfile() {
        updateConfig { profiles.active.apply(to: &$0) }
    }

    func activateProfile(_ id: UUID) {
        guard wizard == nil else { errorMessage = "Finish or cancel the calibration before switching profiles."; return }
        profiles.activeID = id
        applyActiveProfile()
        note("profile \"\(profiles.active.name)\" activated")
    }

    /// Creates the Bluetooth stack, which triggers the system permission prompt (UI-001 PO-01).
    func prepareBluetooth() {
        Task { _ = await ensureStack(); note("Bluetooth initialised") }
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
        frozenInput = paused ? input : nil
    }

    // MARK: Event handling

    private func handle(_ ev: BluetoothEvent) {
        switch ev {
        case .stateChanged(let s):
            connection = s
            if case .reconnecting = s { reconnectCount += 1 }
            if case .failed(let e) = s { errorMessage = e.description; note(e.description, error: true) }
        case .candidate(let c):
            if let i = candidates.firstIndex(where: { $0.id == c.id }) { candidates[i] = c } else { candidates.append(c) }
            candidates.sort { $0.rssi > $1.rssi }
            if settings.autoConnectLast, connectedID == nil, c.classification.isConnectable,
               c.id.description == settings.lastControllerID {
                note("auto-connecting to the last controller")
                connect(c)
            }
        case .transportReady(let id, _, let channel):
            connectedID = id
            settings.lastControllerID = id.description
            updateConfig { $0.leftCalibration = .fallback; $0.rightCalibration = .fallback }   // never carry another controller's calibration over
            loadCalibration(for: id)
            inputChannelName = "\(channel)"
            note("transport ready, input channel \(channel)")
            Task {
                writeCapacity = await manager?.writeCapacity
                guard let engine else { return }
                do {
                    let r = try await engine.initialize(plan: .inputOnly)
                    protocolState = await engine.state
                    connectedAt = Date()
                    await readFactoryCalibration(using: engine)
                    controllerBecameReady()
                    note("protocol ready: \(r.steps.joined(separator: ", "))")
                } catch {
                    protocolState = await engine.state
                    fail(error)
                }
            }
        case .disconnected(_, let expected):
            note(expected ? "disconnected" : "unexpected disconnect", error: !expected)
            connectedID = nil; factoryCalibration = nil; connectedAt = nil; snapshot = nil; frozen = nil; frozenInput = nil; paused = false; rssi = nil
            input = inputEngine.neutral(); wizard = nil
            protocolState = .idle
            if virtualWanted { Task { if expected { await virtualManager.disable() } else { await virtualManager.linkLost() } } }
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
        if tracing {
            if trace.count >= Self.traceMaxRecords { stopTrace() }
            else { trace.append(TraceRecord(hostTime: s.hostTime, counter: s.counter, hex: s.raw.map { String(format: "%02x", $0) }.joined())) }
        }
        if wizard != nil { feedWizard(s) }
        let (state, events) = inputEngine.process(s)
        input = state
        virtualFeed?.yield(state)
        for e in events {
            switch e {
            case .buttonPressed(let b): logButton("\(b.name) pressed")
            case .buttonReleased(let b): logButton("\(b.name) released")
            case .driftSuspected(let side, let off):
                let text = "Stick drift suspected on the \(side == .left ? "left" : "right") stick (offset \(String(format: "%+.2f, %+.2f", off.x, off.y))). Increase the dead zone or recalibrate."
                driftNotice = text; note(text, error: true)
            default: break
            }
        }
    }

    private func logButton(_ text: String) {
        buttonEvents.insert(LogLine(text: text), at: 0)
        if buttonEvents.count > 60 { buttonEvents.removeLast(buttonEvents.count - 60) }
    }

    // MARK: Input configuration (INP-001 §7 to §9, §13)

    /// Applies a configuration change atomically; an invalid one is rejected and the old one stays.
    func updateConfig(_ change: (inout InputConfig) -> Void) {
        var c = inputConfig
        change(&c)
        do { try inputEngine.apply(c); inputConfig = c; profiles.updateActive(from: c) } catch { fail(error) }
    }

    func updateStick(_ side: StickSide, _ change: (inout StickConfig) -> Void) {
        updateConfig { c in
            if side == .left { change(&c.left) } else { change(&c.right) }
        }
    }

    func stickConfig(_ side: StickSide) -> StickConfig { side == .left ? inputConfig.left : inputConfig.right }

    /// Deletes profiles, calibration and settings (UI-001 §5.7); the controller connection stays.
    func resetAllData() {
        let d = UserDefaults.standard
        for k in d.dictionaryRepresentation().keys where k.hasPrefix("profiles.") || k.hasPrefix("settings.") || k.hasPrefix("calibration.") {
            d.removeObject(forKey: k)
        }
        let fresh = Profile(name: "Default")
        profiles.profiles = [fresh]; profiles.activeID = fresh.id
        settings.appearance = .system; settings.autoConnectLast = false; settings.showMenuBarItem = true
        settings.lastControllerID = nil; settings.onboardingDone = true
        updateConfig { $0 = InputConfig() }
        driftNotice = nil
        note("all data reset")
    }

    // MARK: Calibration wizard (FR-IN-004)

    func startWizard() { wizard = Wizard(); wizardMessage = nil }

    func cancelWizard() {
        wizard = nil
        wizardMessage = InputError.calibrationInterrupted.description
        note(InputError.calibrationInterrupted.description)
    }

    private func feedWizard(_ s: ControllerSnapshot) {
        guard var w = wizard else { return }
        w.left.add(rawX: s.leftStick.x, rawY: s.leftStick.y)
        w.right.add(rawX: s.rightStick.x, rawY: s.rightStick.y)
        wizard = w
        if w.left.phase == .failed || w.right.phase == .failed {
            wizardMessage = "A stick moved while capturing the centre. Release both sticks and try again."
        }
    }

    func acceptWizard() {
        guard let w = wizard else { return }
        do {
            let l = try w.left.result(), r = try w.right.result()
            updateConfig { $0.leftCalibration = l; $0.rightCalibration = r }
            saveCalibration()
            wizard = nil
            note("calibration saved")
        } catch { wizardMessage = (error as? InputError)?.description ?? "\(error)"; fail(error) }
    }

    /// Reset goes back to the controller's own factory calibration when it was read, else to nominal values.
    func resetCalibration() {
        let (l, r) = factoryCalibration.map { ($0[0], $0[1]) } ?? (.fallback, .fallback)
        updateConfig { $0.leftCalibration = l; $0.rightCalibration = r }
        if let id = connectedID { UserDefaults.standard.removeObject(forKey: Self.calibrationKey(id)) }
        driftNotice = nil
        note(factoryCalibration == nil ? "calibration reset to nominal values" : "calibration reset to the factory values")
    }

    /// Reads the factory stick calibration (two read-only flash reads, PRO-001 FL-05/06) and uses it
    /// unless the user has already calibrated this controller with the wizard (INP-001 §6.1 priority).
    private func readFactoryCalibration(using engine: ProtocolEngine) async {
        do {
            let f = try await engine.readFactoryCalibration()
            func convert(_ b: StickCalibrationBlock) throws -> StickCalibration {
                let c = StickCalibration(neutralX: Float(b.neutralX), neutralY: Float(b.neutralY),
                                         travelPosX: Float(b.travelPosX), travelPosY: Float(b.travelPosY),
                                         travelNegX: Float(b.travelNegX), travelNegY: Float(b.travelNegY), source: .factory)
                try c.validate()
                return c
            }
            let pair = [try convert(f.left), try convert(f.right)]
            factoryCalibration = pair
            if inputConfig.leftCalibration.source == .fallback && inputConfig.rightCalibration.source == .fallback {
                updateConfig { $0.leftCalibration = pair[0]; $0.rightCalibration = pair[1] }
                note("using the factory stick calibration")
            } else {
                note("factory stick calibration read; keeping your saved calibration")
            }
        } catch {
            note("factory calibration not available (\(error)); using nominal values")
        }
    }

    // Interim storage until the persistence layer exists (DATA-001): one JSON blob per controller.
    private static func calibrationKey(_ id: PeripheralID) -> String { "calibration.\(id)" }

    private func saveCalibration() {
        guard let id = connectedID else { return }
        let pair = [inputConfig.leftCalibration, inputConfig.rightCalibration]
        if let data = try? JSONEncoder().encode(pair) { UserDefaults.standard.set(data, forKey: Self.calibrationKey(id)) }
    }

    private func loadCalibration(for id: PeripheralID) {
        guard let data = UserDefaults.standard.data(forKey: Self.calibrationKey(id)),
              let pair = try? JSONDecoder().decode([StickCalibration].self, from: data), pair.count == 2 else { return }
        updateConfig { $0.leftCalibration = pair[0]; $0.rightCalibration = pair[1] }
        note("loaded saved calibration")
    }

    private func note(_ text: String, error: Bool = false, subsystem: String? = nil) {
        var line = LogLine(text: text, isError: error)
        line.subsystem = subsystem ?? line.code.map { String($0.dropFirst(3).prefix(2)) } ?? "UI"
        log.insert(line, at: 0)
        if log.count > 300 { log.removeLast(log.count - 300) }
    }

    private func fail(_ error: Error) {
        let text = "\(error)"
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
