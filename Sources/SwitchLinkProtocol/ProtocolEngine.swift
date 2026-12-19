import Foundation
import SwitchLinkBluetooth
import os

/// The only things L4 needs from L3 (API-001 §4.2 dependencies). `BluetoothManager` conforms; tests
/// use a fake link, so the engine never touches CoreBluetooth.
public protocol ProtocolLink: Sendable {
    var inputNotifications: AsyncStream<RawNotification> { get }
    var responseNotifications: AsyncStream<RawNotification> { get }
    func writeCommand(_ data: Data) async throws
}

extension BluetoothManager: ProtocolLink {}

public enum ProtocolState: Sendable, Equatable {
    case idle, initializing, ready
    /// Running with reduced knowledge (for example firmware info did not answer).
    case degraded
    case failed(ProtocolError)
}

public enum InitPlan: Sendable, Equatable {
    /// Subscribe only. Buttons and sticks work without any command (PoC-BT-01, HW-03).
    case inputOnly
    /// Feature select 0x0C: set the mask, wait, enable it (PRO-001 §8; mask 0x2F is the Pro console value).
    case featureMask(UInt8)
}

public struct InitReport: Sendable, Equatable {
    public init() {}
    public var steps: [String] = []
    public var firmware: FirmwareInfo?
    public var firmwareStatus: FirmwareStatus = .unknown
    /// Mask that was requested; the response carries no echo that could confirm it (HW-12).
    public var requestedMask: UInt8?
}

public struct ProtocolStats: Sendable, Equatable {
    public var reportsParsed = 0
    public var invalidReports = 0        // SL-PR-004
    public var unsupportedReports = 0    // SL-PR-005
    public var lostReports = 0           // SL-PR-006 (statistics only)
    public var duplicateReports = 0
    public var counterGapEvents = 0
    public var malformedResponses = 0    // SL-PR-003
    public var unsolicitedResponses = 0  // SL-PR-007 candidates
    public var commandTimeouts = 0       // SL-PR-002

    public init() {}
}

/// L4 Protocol Engine (PRO-001, API-001 §4.2): command encoding and dispatch with one command in
/// flight, response matching, input report parsing and validation, init and recovery.
///
/// Not implemented yet, because the facts are missing: calibration reads (flash read format and
/// calibration layout, PRO-001 C6), motion decoding (PoC-MO-01), rumble (PoC-HA-01), pairing (never
/// by default, SEC-001 KM-01).
public actor ProtocolEngine {
    private struct Pending {
        var token: Int
        var command: UInt8
        var sub: UInt8
        var continuation: CheckedContinuation<ProtocolFrame, Error>
    }

    private let link: any ProtocolLink
    private let config: ProtocolConfig
    private let registry: FirmwareRegistry
    private let log = Logger(subsystem: "com.switchlink", category: "protocol")

    public private(set) var state: ProtocolState = .idle
    public private(set) var stats = ProtocolStats()
    public private(set) var firmware: FirmwareInfo?
    public private(set) var lastSnapshot: ControllerSnapshot?

    /// Snapshots in order; bounded, oldest dropped on overflow (API-001 §8 back-pressure).
    public nonisolated let reportStream: AsyncStream<ControllerSnapshot>
    private let reportContinuation: AsyncStream<ControllerSnapshot>.Continuation

    private var counter = CounterTracker()
    private var tasks: [Task<Void, Never>] = []
    private var pending: Pending?
    private var nextToken = 0
    private var gateBusy = false
    private var gateWaiters: [CheckedContinuation<Void, Never>] = []
    private var reportWaiters: [Int: CheckedContinuation<Bool, Never>] = [:]
    private var lastPlan: InitPlan = .inputOnly

    public init(link: any ProtocolLink, config: ProtocolConfig = ProtocolConfig(), registry: FirmwareRegistry = FirmwareRegistry()) {
        self.link = link
        self.config = config
        self.registry = registry
        (reportStream, reportContinuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(64))
    }

    /// Starts consuming L3 notifications. Idempotent.
    public func start() {
        guard tasks.isEmpty else { return }
        let link = self.link
        tasks.append(Task { [weak self] in
            for await n in link.inputNotifications { await self?.handleInput(n) }
        })
        tasks.append(Task { [weak self] in
            for await n in link.responseNotifications { await self?.handleResponse(n) }
        })
    }

    public func stop() {
        tasks.forEach { $0.cancel() }
        tasks = []
        reportContinuation.finish()
        if let p = pending { pending = nil; p.continuation.resume(throwing: CancellationError()) }
        let waiters = reportWaiters; reportWaiters = [:]
        waiters.values.forEach { $0.resume(returning: false) }
        state = .idle
    }

    // MARK: Commands (FR-PR-002, FR-PR-003, FR-PR-007)

    /// Sends one command and waits for its response. One command is in flight at a time (PRO-001 §6.2);
    /// others wait in a bounded queue. A timeout is retried `commandRetries` times.
    public func submit(_ command: ProtocolCommand, timeout: Duration? = nil) async throws -> ProtocolFrame {
        guard gateWaiters.count < config.maxQueuedCommands else { throw ProtocolError.queueOverflow }
        await acquire()
        defer { release() }
        var attempt = 0
        while true {
            do {
                return try await exchange(command, timeout: timeout ?? config.commandTimeout)
            } catch let e as ProtocolError where e == .commandTimeout && attempt < config.commandRetries {
                attempt += 1
            }
        }
    }

    private func acquire() async {
        if !gateBusy { gateBusy = true; return }
        await withCheckedContinuation { gateWaiters.append($0) }
    }

    private func release() {
        if gateWaiters.isEmpty { gateBusy = false } else { gateWaiters.removeFirst().resume() }
    }

    private func exchange(_ command: ProtocolCommand, timeout: Duration) async throws -> ProtocolFrame {
        nextToken += 1
        let token = nextToken
        let bytes = CommandCodec.encode(command)
        let link = self.link
        // The pending slot is registered before the write so a fast response cannot be missed.
        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<ProtocolFrame, Error>) in
            pending = Pending(token: token, command: command.commandID, sub: command.subcommandID, continuation: cont)
            Task { [weak self] in
                do { try await link.writeCommand(bytes) } catch { await self?.resolve(token, .failure(error)) }
            }
            Task { [weak self] in
                try? await Task.sleep(for: timeout)
                await self?.expire(token)
            }
        }
    }

    private func resolve(_ token: Int, _ result: Result<ProtocolFrame, Error>) {
        guard let p = pending, p.token == token else { return }
        pending = nil
        p.continuation.resume(with: result)
    }

    private func expire(_ token: Int) {
        guard let p = pending, p.token == token else { return }
        stats.commandTimeouts += 1
        resolve(token, .failure(ProtocolError.commandTimeout))
    }

    private func handleResponse(_ n: RawNotification) {
        switch CommandCodec.decode(n.bytes) {
        case .failure:
            stats.malformedResponses += 1
        case .success(let frame):
            if let p = pending, p.command == frame.commandID, p.sub == frame.subcommandID {
                resolve(p.token, .success(frame))
            } else {
                stats.unsolicitedResponses += 1
            }
        }
    }

    // MARK: Input (FR-PR-004, FR-PR-005, FR-PR-006)

    private func handleInput(_ n: RawNotification) {
        switch InputReportParser.parse(channel: n.channel, bytes: n.bytes, hostTime: n.hostTime) {
        case .failure(let e):
            if case .unsupportedChannel = e { stats.unsupportedReports += 1 } else { stats.invalidReports += 1 }
        case .success(let snap):
            let gap = counter.observe(snap.counter)
            stats.reportsParsed += 1
            stats.lostReports = counter.lostReports
            stats.duplicateReports = counter.duplicates
            stats.counterGapEvents = counter.gapEvents
            if gap > 0 { log.info("report counter gap of \(gap)") }
            lastSnapshot = snap
            reportContinuation.yield(snap)
            let waiters = reportWaiters; reportWaiters = [:]
            waiters.values.forEach { $0.resume(returning: true) }
        }
    }

    private func waitForNextReport(timeout: Duration) async -> Bool {
        nextToken += 1
        let id = nextToken
        return await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            reportWaiters[id] = cont
            Task { [weak self] in
                try? await Task.sleep(for: timeout)
                await self?.expireReportWaiter(id)
            }
        }
    }

    private func expireReportWaiter(_ id: Int) {
        reportWaiters.removeValue(forKey: id)?.resume(returning: false)
    }

    // MARK: Initialisation and recovery (FR-PR-001, FR-PR-008..010; PRO-001 §8.3)

    public func initialize(plan: InitPlan = .inputOnly) async throws -> InitReport {
        if state == .initializing { throw ProtocolError.stateViolation }
        start()
        state = .initializing
        lastPlan = plan
        counter.reset()
        var report = InitReport()
        var degraded = false
        do {
            if config.probeFirmware {
                do {
                    let frame = try await submit(.firmwareInfo)
                    if let info = FirmwareInfo(frame: frame) {
                        firmware = info; report.firmware = info
                        report.steps.append("firmware \(info.versionString)")
                    } else { degraded = true; report.steps.append("firmware info unreadable") }
                } catch let e as ProtocolError where e == .commandTimeout {
                    degraded = true; report.steps.append("firmware info timed out")
                }
                report.firmwareStatus = registry.status(for: report.firmware)
            }
            if case .featureMask(let mask) = plan {
                _ = try await submit(.featureSelect(.setMask, mask: mask)); report.steps.append("set mask")
                try? await Task.sleep(for: config.featureStepGap)
                _ = try await submit(.featureSelect(.enable, mask: mask)); report.steps.append("enable mask")
                report.requestedMask = mask
            }
            guard await waitForNextReport(timeout: config.firstReportTimeout) else { throw ProtocolError.initFailed }
            report.steps.append("input flowing")
        } catch {
            state = .failed(.initFailed)
            throw ProtocolError.initFailed
        }
        state = degraded ? .degraded : .ready
        return report
    }

    /// Re-initialises with the last plan, up to `recoveryAttempts` times. A reconnect (the third level
    /// in API-001) is the caller's job at the session layer.
    public func recover() async throws -> InitReport {
        for _ in 0..<max(1, config.recoveryAttempts) {
            if let r = try? await initialize(plan: lastPlan) { return r }
        }
        state = .failed(.recoveryFailed)
        throw ProtocolError.recoveryFailed
    }
}
