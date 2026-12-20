import Foundation
import SwitchLinkBluetooth
import SwitchLinkProtocol
import SwitchLinkInput
import SwitchLinkHID

// PoC-BT-01 harness (ROADMAP-001 P1, BLE-001 §15). Throwaway-quality evidence recorder.
// It performs only passive scanning/connection/notification plus the feature-select commands
// that PRO-001 §13 allows. It NEVER sends flash writes, 0x0D, 0x15 or pairing commands.

let usage = """
usage:
  switchlink-poc scan [--seconds N] [--all]
      Raw scan; prints every Nintendo-looking advertisement (manufacturer data as hex).
  switchlink-poc engine <peripheral-uuid> [--mask HEX] [--no-probe] [--seconds N]   (P3: ProtocolEngine over the real controller; prints init report, 1 snapshot/s and statistics)
  switchlink-poc stage-a <peripheral-uuid> [--seconds N] [--out FILE]   (PoC-MO-01 stage A, approved by the owner: read-only flash reads, battery, LED, click sample, feature select in console order; then watches f9 for motion)
  switchlink-poc virtual-device [--seconds N] [--force]   (PoC-VH-01 steps 1-4: creates a CoreHID virtual gamepad and drives it with a synthetic pattern; needs no controller. Without the restricted entitlement it stops at the availability check unless --force tries the creation anyway)
  switchlink-poc connect <peripheral-uuid> [--init none|joycon2|pro|mask] [--mask HEX] [--seconds N] [--out FILE] [--log-all] [--extra fd2,f8,fde,d3bd]
      Connect, record GATT table, subscribe, log input reports and cadence.
      --extra LIST    : also subscribe to these input characteristics (fd2 = common report 0x05, f8, fde, d3bd); their data is logged as 'response' records with the channel UUID
      --log-all       : write EVERY input report (hex + host time ns) to the file, not only the first 20
      --init none     : subscribe only (default; tests "no init" claim of Switch2Bridge)
      --init joycon2  : feature select 0x0C mask 0xFF, enable after 500 ms (Joycon2forMac, PRO-001 §8.2 B1)
      --init mask     : feature select 0x0C with the byte given by --mask (hex, e.g. 23 = SDL IMU enable mask); same two-step set+enable as pro
      --init pro      : feature select 0x0C mask 0x2F, enable (console trace, PRO-001 §8.1 steps 12 & 21)
"""

func hex(_ d: Data) -> String { d.map { String(format: "%02x", $0) }.joined(separator: " ") }
func arg(_ name: String, in a: [String]) -> String? {
    guard let i = a.firstIndex(of: name), i + 1 < a.count else { return nil }
    return a[i + 1]
}

/// Appends one JSON object per line: the PoC evidence file.
final class Evidence: @unchecked Sendable {
    private let handle: FileHandle?
    private let lock = NSLock()
    init(path: String?) {
        if let path {
            FileManager.default.createFile(atPath: path, contents: nil)
            handle = FileHandle(forWritingAtPath: path)
        } else { handle = nil }
    }
    func write(_ kind: String, _ fields: [String: Any] = [:], echo: Bool = true) {
        var o = fields
        o["t"] = ISO8601DateFormatter().string(from: Date())
        o["kind"] = kind
        guard let d = try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys]) else { return }
        lock.lock(); defer { lock.unlock() }
        handle?.write(d); handle?.write(Data("\n".utf8))
        guard echo else { return }
        print("[\(kind)] \(fields.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: " "))")
    }
}

/// Inter-arrival statistics for the input channel (PoC step 8).
final class Cadence: @unchecked Sendable {
    private let lock = NSLock()
    private var last: UInt64?
    private var gaps: [Double] = []
    private var lengths: [Int: Int] = [:]
    private(set) var count = 0
    func add(hostTime: UInt64, length: Int) {
        lock.lock(); defer { lock.unlock() }
        count += 1
        lengths[length, default: 0] += 1
        if let l = last { gaps.append(Double(hostTime &- l) / 1e6) }
        last = hostTime
    }
    func summary() -> [String: Any] {
        lock.lock(); defer { lock.unlock() }
        guard !gaps.isEmpty else { return ["reports": count] }
        let s = gaps.sorted()
        return ["reports": count, "gapMsMin": s.first!, "gapMsMedian": s[s.count / 2],
                "gapMsP95": s[Int(Double(s.count - 1) * 0.95)], "gapMsMax": s.last!,
                "lengths": lengths.map { "\($0.key)B x\($0.value)" }.sorted()]
    }
}

final class ScanState: @unchecked Sendable {
    private let lock = NSLock()
    private var started = false
    private var stats: [PeripheralID: (count: Int, min: Int, max: Int, payloads: Set<String>)] = [:]
    func markStarted() -> Bool { lock.lock(); defer { lock.unlock() }; defer { started = true }; return !started }
    /// True the first time a peripheral is seen or when its payload changes (print only then).
    func record(_ id: PeripheralID, rssi: Int, payload: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        var e = stats[id] ?? (0, rssi, rssi, [])
        let isNew = !e.payloads.contains(payload)
        e.count += 1; e.min = min(e.min, rssi); e.max = max(e.max, rssi); e.payloads.insert(payload)
        stats[id] = e
        return isNew
    }
    var summary: [String] {
        lock.lock(); defer { lock.unlock() }
        return stats.map { "\($0.key): \($0.value.count) reports, rssi \($0.value.min)...\($0.value.max), \($0.value.payloads.count) distinct payload(s)" }
    }
}

func runScan(_ args: [String]) async {
    let seconds = Int(arg("--seconds", in: args) ?? "") ?? 20
    let all = args.contains("--all")
    let transport = CoreBluetoothTransport()
    let classifier = AdvertisementClassifier()
    let box = ScanState()
    let deadline = ContinuousClock.now + .seconds(seconds)
    let reader = Task {
        for await e in transport.events {
            switch e {
            case .stateChanged(let s):
                print("central state: \(s)")
                if s == .poweredOn, box.markStarted() { transport.startScan(allowDuplicates: false) }
            case .discovered(let id, let ad):
                let cls = classifier.classify(ad)
                guard all || cls != .nonCandidate else { continue }
                let first = box.record(id, rssi: ad.rssi, payload: ad.manufacturerData.map(hex) ?? "-")
                guard first else { continue }
                print("NEW \(id) rssi=\(ad.rssi) name=\(ad.localName ?? "-") class=\(cls) mfg=\(ad.manufacturerData.map(hex) ?? "-")")
            default: break
            }
        }
    }
    try? await Task.sleep(until: deadline, clock: .continuous)
    transport.stopScan(); reader.cancel()
    print("scan finished"); box.summary.forEach { print($0) }
}

func runConnect(_ args: [String]) async {
    guard args.count >= 2, let uuid = UUID(uuidString: args[1]) else { print(usage); exit(2) }
    let seconds = Int(arg("--seconds", in: args) ?? "") ?? 60
    let plan = arg("--init", in: args) ?? "none"
    let logAll = args.contains("--log-all")
    let out = arg("--out", in: args) ?? "poc-evidence-\(Int(Date().timeIntervalSince1970)).jsonl"
    let ev = Evidence(path: out)
    let cadence = Cadence()
    let id = PeripheralID(uuid)
    var cfg = BTConfig()
    let names = ["fd2": GATT.inputCommon, "f8": GATT.inputF8, "fde": "AB7DE9BE-89FE-49AD-828F-118F09DF7FDE",
                 "d3bd": "D3BD69D2-841C-4241-AB15-F86F406D2A80"]
    cfg.extraNotifications = (arg("--extra", in: args) ?? "").split(separator: ",").compactMap { names[String($0)] }
    let manager = BluetoothManager(transport: CoreBluetoothTransport(), config: cfg)
    ev.write("start", ["peripheral": id.description, "init": plan, "seconds": seconds, "evidenceFile": out])

    let events = await manager.events()
    let eventTask = Task { for await e in events { ev.write("event", ["e": "\(e)"]) } }
    let inputTask = Task {
        var shown = 0
        for await n in manager.inputNotifications {
            cadence.add(hostTime: n.hostTime, length: n.bytes.count)
            if shown < 20 { shown += 1; ev.write("input", ["channel": n.channel, "len": n.bytes.count, "hex": hex(n.bytes), "ns": n.hostTime]) }
            else if logAll { ev.write("input", ["len": n.bytes.count, "hex": hex(n.bytes), "ns": n.hostTime], echo: false) }
        }
    }
    let responseTask = Task {
        var count = 0
        for await n in manager.responseNotifications {
            count += 1
            ev.write("response", ["channel": n.channel, "len": n.bytes.count, "hex": hex(n.bytes), "ns": n.hostTime], echo: count <= 10)
        }
    }

    do {
        try await manager.connect(to: id)
    } catch {
        ev.write("connect-failed", ["error": "\(error)"])
        ev.write("log", ["connectionLog": await manager.connectionLog.map(\.message)])
        exit(1)
    }
    if let p = await manager.profile {
        for s in p.services {
            for c in s.characteristics {
                ev.write("gatt", ["service": s.uuid, "characteristic": c.uuid, "notify": c.canNotify,
                                  "read": c.canRead, "writeNoResp": c.canWriteWithoutResponse, "write": c.canWrite])
            }
        }
    }
    ev.write("selected", ["input": "\(String(describing: await manager.inputChannel))",
                          "writeCapacity": await manager.writeCapacity ?? -1])

    func send(_ bytes: [UInt8]) async {
        do { try await manager.writeCommand(Data(bytes)); ev.write("write", ["hex": hex(Data(bytes))]) }
        catch { ev.write("write-failed", ["error": "\(error)"]) }
    }
    switch plan {
    case "joycon2":
        await send([0x0c, 0x91, 0x01, 0x02, 0x00, 0x04, 0x00, 0x00, 0xff, 0x00, 0x00, 0x00])
        try? await Task.sleep(for: .milliseconds(500))
        await send([0x0c, 0x91, 0x01, 0x04, 0x00, 0x04, 0x00, 0x00, 0xff, 0x00, 0x00, 0x00])
    case "mask":
        guard let m = arg("--mask", in: args).flatMap({ UInt8($0, radix: 16) }) else { print("--init mask needs --mask HEX"); exit(2) }
        await send([0x0c, 0x91, 0x01, 0x02, 0x00, 0x04, 0x00, 0x00, m, 0x00, 0x00, 0x00])
        try? await Task.sleep(for: .milliseconds(500))
        await send([0x0c, 0x91, 0x01, 0x04, 0x00, 0x04, 0x00, 0x00, m, 0x00, 0x00, 0x00])
    case "pro":
        await send([0x0c, 0x91, 0x01, 0x02, 0x00, 0x04, 0x00, 0x00, 0x2f, 0x00, 0x00, 0x00])
        try? await Task.sleep(for: .milliseconds(500))
        await send([0x0c, 0x91, 0x01, 0x04, 0x00, 0x04, 0x00, 0x00, 0x2f, 0x00, 0x00, 0x00])
    default: break
    }
    await manager.armInputWatchdog()
    await manager.requestRSSI()
    try? await Task.sleep(for: .seconds(2))
    await manager.refreshWriteCapacity()
    try? await Task.sleep(for: .milliseconds(300))   // the event arrives asynchronously
    ev.write("selected-later", ["writeCapacity": await manager.writeCapacity ?? -1])
    try? await Task.sleep(for: .seconds(seconds))
    ev.write("cadence", cadence.summary())
    await manager.disconnect()
    ev.write("log", ["connectionLog": await manager.connectionLog.map(\.message)])
    eventTask.cancel(); inputTask.cancel(); responseTask.cancel()
}

func runEngine(_ args: [String]) async {
    guard args.count >= 2, let uuid = UUID(uuidString: args[1]) else { print(usage); exit(2) }
    let seconds = Int(arg("--seconds", in: args) ?? "") ?? 20
    let mask = arg("--mask", in: args).flatMap { UInt8($0, radix: 16) }
    let manager = BluetoothManager(transport: CoreBluetoothTransport())
    var cfg = ProtocolConfig()
    cfg.probeFirmware = !args.contains("--no-probe")
    let engine = ProtocolEngine(link: manager, config: cfg)
    await engine.start()
    do { try await manager.connect(to: PeripheralID(uuid)) } catch { print("[connect-failed] \(error)"); exit(1) }
    do {
        let report = try await engine.initialize(plan: mask.map { .featureMask($0) } ?? .inputOnly)
        print("[init] state=\(await engine.state) steps=\(report.steps) firmware=\(report.firmware.map { "\($0.versionString) type=\($0.controllerType) raw=\(hex($0.raw))" } ?? "-")")
    } catch { print("[init-failed] \(error) state=\(await engine.state) stats=\(await engine.stats)") }
    let printer = Task {
        var last = Date.distantPast
        for await s in engine.reportStream where Date().timeIntervalSince(last) >= 1 {
            last = Date()
            print("[snapshot] n=\(s.counter) buttons=0x\(String(s.buttons.rawValue, radix: 16)) L=(\(s.leftStick.x),\(s.leftStick.y)) R=(\(s.rightStick.x),\(s.rightStick.y)) battery=\(s.power.level) ext=\(s.power.externalPower) chg=\(s.power.charging) ind=0x\(String(s.featureIndicator, radix: 16)) motionLen=\(s.motionLength)")
        }
    }
    try? await Task.sleep(for: .seconds(seconds))
    print("[stats] \(await engine.stats)")
    printer.cancel()
    await engine.stop()
    await manager.disconnect()
}

/// PoC-MO-01 stage A (research/imu-enable-command-review.md). Only commands that exist in
/// `ProtocolCommand` can be sent: no flash writes, no firmware update, no pairing, no unknown commands.
func runStageA(_ args: [String]) async {
    guard args.count >= 2, let uuid = UUID(uuidString: args[1]) else { print(usage); exit(2) }
    let seconds = Int(arg("--seconds", in: args) ?? "") ?? 30
    let out = arg("--out", in: args) ?? "poc-stage-a-\(Int(Date().timeIntervalSince1970)).jsonl"
    let ev = Evidence(path: out)
    ev.write("start", ["stage": "A", "peripheral": uuid.uuidString, "seconds": seconds, "file": out])
    let manager = BluetoothManager(transport: CoreBluetoothTransport())
    let engine = ProtocolEngine(link: manager)
    await engine.start()
    do { try await manager.connect(to: PeripheralID(uuid)) } catch { ev.write("connect-failed", ["error": "\(error)"]); exit(1) }
    do {
        let r = try await engine.initialize(plan: .inputOnly)
        ev.write("init", ["steps": r.steps.joined(separator: ", "), "firmware": r.firmware.map { "\($0.versionString) raw=\(hex($0.raw))" } ?? "-"])
    } catch { ev.write("init-failed", ["error": "\(error)"]); exit(1) }

    // Collect every report from now on (counter, raw bytes) for the motion analysis.
    actor Collected { var raws: [Data] = []; func add(_ d: Data) { raws.append(d) }; func all() -> [Data] { raws } }
    let got = Collected()
    let collector = Task {
        for await s in engine.reportStream { await got.add(s.raw) }
    }

    func run(_ label: String, _ command: ProtocolCommand) async {
        let request = CommandCodec.encode(command)
        do {
            let f = try await engine.submit(command)
            ev.write("cmd", ["label": label, "request": hex(request), "ack": f.ack, "unknown4": f.unknownByte4, "data": hex(f.data), "dataLength": f.data.count])
        } catch {
            ev.write("cmd-failed", ["label": label, "request": hex(request), "error": "\(error)"])
        }
        try? await Task.sleep(for: .milliseconds(150))
    }

    // Console order (PRO-001 §8.1): connection sample and LED (10, 11), set mask (12), reads (13-19), enable (21).
    await run("battery voltage", .batteryVoltage)
    await run("battery charge status", .batteryChargeStatus)
    await run("sample soft click", .playSample(.softClick))
    await run("player LED 1", .playerLED(pattern: 0x01))
    await run("feature select: set mask 0x2f", .featureSelect(.setMask, mask: 0x2F))
    for b in ProtocolCommand.FlashBlock.allCases {
        await run("flash read \(b) @0x\(String(b.address, radix: 16))", .flashRead(b))
    }
    try? await Task.sleep(for: .milliseconds(500))
    await run("feature select: enable mask 0x2f", .featureSelect(.enable, mask: 0x2F))

    print("\n>>> NOW: keep the controller still for 5 seconds, then rotate and shake it for the rest of the \(seconds) s <<<\n")
    try? await Task.sleep(for: .seconds(seconds))

    let raws = await got.all()
    collector.cancel()
    let full = raws.filter { $0.count >= 0x42 }
    var summary: [String: Any] = ["reports": raws.count]
    if let first = full.first {
        let changing = (0xC..<first.count).filter { i in full.contains { $0[$0.startIndex + i] != first[first.startIndex + i] } }
        let motionLens = Set(full.map { $0[$0.startIndex + 0x41] })
        summary["bytesChangingFrom0xC"] = changing.map { String(format: "0x%02x", $0) }.joined(separator: " ")
        summary["motionLengthValues"] = motionLens.sorted().map(String.init).joined(separator: ",")
        summary["verdict"] = (changing.isEmpty && motionLens == [0]) ? "no motion data" : "MOTION DATA CANDIDATE"
    }
    ev.write("summary", summary)
    for r in raws { ev.write("input", ["hex": hex(r)], echo: false)
    }
    await engine.stop()
    await manager.disconnect()
    print("evidence written to \(out)")
}

/// PoC-VH-01 (HID-001 §14.1) V0 to V3 with a synthetic input generator: no controller needed.
func runVirtualDevice(_ args: [String]) async {
    let seconds = Int(arg("--seconds", in: args) ?? "") ?? 20
    let force = args.contains("--force")
    let backend = CoreHIDBackend()
    let a = await backend.availability()
    print("[V0] os supported=\(a.osSupported) entitlement present=\(a.entitlementPresent.map(String.init(describing:)) ?? "unknown") backend=\(a.backend)")
    print("[V0] descriptor \(GamepadLayout.descriptor.count) bytes, report \(GamepadLayout.reportLength) bytes, \(GamepadLayout.buttonCount) buttons + hat + 4 axes")
    if a.entitlementPresent == false && !force {
        print("[V0] blocked: \(VirtualHIDError.entitlementMissing). Use --force to attempt the creation anyway (expected to fail without the entitlement).")
        exit(3)
    }
    do { try await backend.create(descriptor: GamepadLayout.descriptor, identity: VirtualDeviceIdentity()); print("[V0] created") }
    catch { print("[V0] FAILED: \(error)"); exit(4) }
    do { try await backend.activate(); print("[V1] activated") } catch { print("[V1] FAILED: \(error)"); exit(5) }
    do { try await backend.dispatch(GamepadLayout.neutralReport, timestamp: 0); print("[V3] neutral report dispatched") }
    catch { print("[V3] FAILED: \(error)"); exit(6) }
    print("[run] driving a synthetic pattern for \(seconds) s: buttons cycle, sticks circle, hat rotates. Look for 'SwitchLink Virtual Gamepad' in a HID tester or the Game Controllers pane.")
    let hats: [Hat] = [.n, .ne, .e, .se, .s, .sw, .w, .nw]
    let start = Date()
    var tick = 0
    var failures = 0
    while Date().timeIntervalSince(start) < Double(seconds) {
        let t = Date().timeIntervalSince(start)
        var s = NormalizedInputState.neutral
        s.buttons = ButtonSet(GamepadLayout.buttonOrder[Int(t * 2) % GamepadLayout.buttonCount])
        s.hat = hats[Int(t) % hats.count]
        s.leftStick = Vec2(Float(cos(t * 2)), Float(sin(t * 2)))
        s.rightStick = Vec2(Float(sin(t)), Float(cos(t)) * 0.5)
        do { try await backend.dispatch(GamepadLayout.report(for: s), timestamp: 0) } catch { failures += 1 }
        tick += 1
        try? await Task.sleep(for: .milliseconds(16))
    }
    try? await backend.dispatch(GamepadLayout.neutralReport, timestamp: 0)
    await backend.invalidate()
    print("[done] \(tick) reports, \(failures) dispatch failures; device released")
}

let args = Array(CommandLine.arguments.dropFirst())
switch args.first {
case "scan": await runScan(args)
case "connect": await runConnect(args)
case "engine": await runEngine(args)
case "stage-a": await runStageA(args)
case "virtual-device": await runVirtualDevice(args)
default: print(usage); exit(2)
}
