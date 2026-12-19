import Foundation
import os

/// A scanned peripheral (FR-BT-011).
public struct Candidate: Sendable, Equatable {
    public var id: PeripheralID
    public var classification: AdvertisementClass
    public var rssi: Int
    public var localName: String?
    public var lastSeen: Date
}

/// Raw notification handed to the protocol layer (L4): bytes plus the earliest host timestamp.
public struct RawNotification: Sendable, Equatable {
    public var channel: String
    public var bytes: Data
    public var hostTime: UInt64

    public init(channel: String, bytes: Data, hostTime: UInt64) {
        self.channel = channel; self.bytes = bytes; self.hostTime = hostTime
    }
}

public enum BluetoothEvent: Sendable, Equatable {
    case stateChanged(ConnectionState)
    case candidate(Candidate)
    /// Handoff to L4: GATT is discovered, identity validated, notifications confirmed (BLE-001 §6.3).
    case transportReady(PeripheralID, CapabilityProfile, InputChannel)
    case disconnected(PeripheralID, expected: Bool)
    case rssi(PeripheralID, Int)
    case error(BTError, detail: String)
}

/// FR-BT-012: connection event log entry (also written to the unified log).
public struct ConnectionLogEntry: Sendable, Equatable {
    public var date: Date
    public var message: String
}

/// Bluetooth Manager (L3, BLE-001 §2, API-001 BluetoothManager contract): owns every piece of
/// connectivity state behind one actor (ADR-004). Pure orchestration; the transport does I/O.
public actor BluetoothManager {
    private let transport: any BLETransport
    private let config: BTConfig
    private let classifier: AdvertisementClassifier
    private let log = Logger(subsystem: "local.switchlink", category: "bluetooth")

    public private(set) var state: ConnectionState = .idle
    public private(set) var centralState: CentralState = .unknown
    public private(set) var candidates: [PeripheralID: Candidate] = [:]
    public private(set) var connectionLog: [ConnectionLogEntry] = []
    public private(set) var profile: CapabilityProfile?
    public private(set) var inputChannel: InputChannel?
    /// Largest write-without-response payload reported by the system (BLE-001 §9.2).
    public private(set) var writeCapacity: Int?
    public private(set) var target: PeripheralID?

    /// Latest-wins stream for input reports (drops oldest under overload; BLE-001 §8.1).
    public nonisolated let inputNotifications: AsyncStream<RawNotification>
    /// Never-drop stream for command responses.
    public nonisolated let responseNotifications: AsyncStream<RawNotification>
    private let inputContinuation: AsyncStream<RawNotification>.Continuation
    private let responseContinuation: AsyncStream<RawNotification>.Continuation

    private var subscribers: [UUID: AsyncStream<BluetoothEvent>.Continuation] = [:]
    private var loop: Task<Void, Never>?
    private var phaseTimer: Task<Void, Never>?
    private var scanTimer: Task<Void, Never>?
    private var watchdog: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var connectWaiter: CheckedContinuation<Void, Error>?
    private var pendingSubscriptions: Set<String> = []
    private var userInitiatedDisconnect = false
    private var inputCount = 0

    public init(transport: any BLETransport, config: BTConfig = BTConfig()) {
        self.transport = transport
        self.config = config
        self.classifier = AdvertisementClassifier(acceptAlternateCompanyID: config.acceptAlternateCompanyID)
        (inputNotifications, inputContinuation) = AsyncStream.makeStream(of: RawNotification.self, bufferingPolicy: .bufferingNewest(64))
        (responseNotifications, responseContinuation) = AsyncStream.makeStream(of: RawNotification.self, bufferingPolicy: .unbounded)
    }

    // MARK: Public API

    /// Event stream for UI/coordinator consumers (many subscribers allowed).
    public func events() -> AsyncStream<BluetoothEvent> {
        let id = UUID()
        let (stream, cont) = AsyncStream.makeStream(of: BluetoothEvent.self, bufferingPolicy: .unbounded)
        subscribers[id] = cont
        cont.onTermination = { [weak self] _ in
            Task { await self?.removeSubscriber(id) }
        }
        return stream
    }

    /// FR-BT-001. Bounded unfiltered scan; classification happens in software (BLE-001 §5.1).
    public func startScan() async throws {
        startLoopIfNeeded()
        try await waitForPowerOn()
        candidates.removeAll()
        transition(.scanning)
        record("scan started")
        transport.startScan(allowDuplicates: false)
        scanTimer?.cancel()
        let d = config.scanDuration
        scanTimer = Task { [weak self] in
            try? await Task.sleep(for: d)
            guard !Task.isCancelled else { return }
            await self?.scanExpired()
        }
    }

    public func stopScan() {
        scanTimer?.cancel()
        transport.stopScan()
        if state == .scanning { transition(.idle) }
        record("scan stopped")
    }

    /// FR-BT-004..007. Returns when the transport is ready for protocol initialization.
    public func connect(to id: PeripheralID) async throws {
        startLoopIfNeeded()
        try await waitForPowerOn()
        userInitiatedDisconnect = false
        reconnectTask?.cancel()
        try await runConnect(id)
    }

    /// User-initiated disconnect; disables auto-reconnect until the next `connect` (BLE-001 §11.2 rule 4).
    public func disconnect() {
        userInitiatedDisconnect = true
        reconnectTask?.cancel()
        cancelTimers()
        if let t = target { transport.cancelConnection(t) }
        failWaiter(BTError.connectionFailed)
        if state != .idle { transition(.idle) }
        record("disconnect requested by user")
    }

    /// Write a command to the command characteristic (write without response). Subject to the
    /// system-reported write capacity (SL-BT-010).
    public func writeCommand(_ data: Data) throws {
        guard let t = target, state == .transportReady else { throw BTError.writeFailed }
        if let cap = writeCapacity, data.count > cap { throw BTError.mtuInsufficient }
        transport.writeWithoutResponse(t, characteristic: GATT.command, data: data)
    }

    /// FR-BT-010: ask the system for the connected peripheral's RSSI.
    public func requestRSSI() {
        if let t = target, state == .transportReady { transport.readRSSI(t) }
    }

    /// Re-read the system-reported write capacity (BLE-001 §9.2); the first value can predate the MTU exchange.
    public func refreshWriteCapacity() {
        if let t = target, state == .transportReady { transport.refreshWriteCapacity(t) }
    }

    /// Starts the first-report and stall watchdogs (PDP-BT-07/08). Called by L4 once its
    /// initialization finishes: the controller may legitimately stay silent before that.
    public func armInputWatchdog() {
        watchdog?.cancel()
        let first = config.firstReportTimeout
        let stall = config.stallTimeout
        let baseline = inputCount
        watchdog = Task { [weak self] in
            try? await Task.sleep(for: first)
            guard !Task.isCancelled else { return }
            guard await self?.sawInput(since: baseline) == true else {
                await self?.reportNoFirstReport()
                return
            }
            var last = await self?.inputCount ?? 0
            while !Task.isCancelled {
                try? await Task.sleep(for: stall)
                guard !Task.isCancelled, let now = await self?.inputCount else { return }
                if now == last { await self?.reportStall() }
                last = now
            }
        }
    }

    // MARK: Connection flow

    private func runConnect(_ id: PeripheralID) async throws {
        guard transport.isKnown(id) else {
            transition(.failed(.peripheralNotRetrievable))
            emit(.error(.peripheralNotRetrievable, detail: id.description))
            throw BTError.peripheralNotRetrievable
        }
        scanTimer?.cancel()
        transport.stopScan()
        target = id
        profile = nil
        inputChannel = nil
        inputCount = 0
        transition(.connecting)
        record("connecting to \(id)")
        armPhaseTimer(config.connectTimeout)
        transport.connect(id)
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            connectWaiter = c
        }
    }

    private func armPhaseTimer(_ d: Duration) {
        phaseTimer?.cancel()
        phaseTimer = Task { [weak self] in
            try? await Task.sleep(for: d)
            guard !Task.isCancelled else { return }
            await self?.phaseExpired()
        }
    }

    private func phaseExpired() {
        switch state {
        case .connecting: fail(.connectionFailed, "connect timeout")
        case .discovering, .validating: fail(.discoveryFailed, "discovery timeout")
        case .subscribing: fail(.subscriptionFailed, "subscription not confirmed: \(pendingSubscriptions.sorted())")
        default: break
        }
    }

    private func scanExpired() {
        guard state == .scanning else { return }
        transport.stopScan()
        let found = candidates.values.contains { $0.classification.isConnectable }
        transition(.idle)
        record("scan finished, candidates: \(candidates.count)")
        if !found { emit(.error(.noControllerFound, detail: "scan window elapsed")) }
    }

    private func waitForPowerOn() async throws {
        let deadline = ContinuousClock.now + config.powerOnTimeout
        while true {
            switch centralState {
            case .poweredOn: return
            case .unauthorized: throw BTError.notAuthorized
            case .poweredOff, .unsupported: throw BTError.bluetoothUnavailable
            case .unknown, .resetting: break
            }
            if ContinuousClock.now >= deadline { throw BTError.bluetoothUnavailable }
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    // MARK: Transport events

    private func startLoopIfNeeded() {
        guard loop == nil else { return }
        let stream = transport.events
        loop = Task { [weak self] in
            for await e in stream { await self?.handle(e) }
        }
    }

    private func handle(_ event: BLETransportEvent) {
        switch event {
        case .stateChanged(let s):
            centralState = s
            if s != .poweredOn, state != .idle, state != .scanning {
                fail(s == .unauthorized ? .notAuthorized : .bluetoothUnavailable, "central state \(s)")
            }

        case .discovered(let id, let ad):
            let cls = classifier.classify(ad)
            guard cls != .nonCandidate else { return }
            let c = Candidate(id: id, classification: cls, rssi: ad.rssi, localName: ad.localName, lastSeen: Date())
            let isNew = candidates[id] == nil
            candidates[id] = c
            if isNew { record("candidate \(id) \(cls)") }
            emit(.candidate(c))

        case .connected(let id):
            guard id == target, state == .connecting else { return }
            transition(.discovering)
            armPhaseTimer(config.discoveryTimeout)
            transport.discover(id, serviceUUIDs: [GATT.nintendoService, GATT.unknownService, GATT.genericAccess])

        case .connectFailed(let id, let message):
            guard id == target else { return }
            fail(.connectionFailed, message)

        case .discoveryFailed(let id, let message):
            guard id == target else { return }
            fail(.discoveryFailed, message)

        case .servicesDiscovered(let id, let p):
            guard id == target, state == .discovering else { return }
            transition(.validating)
            profile = p
            record("capability profile: \(p.allCharacteristics.count) characteristics")
            guard IdentityValidator.validate(p) else {
                if p.hasService(GATT.nintendoService) {
                    fail(.requiredCharacteristicMissing, "command or input characteristic absent")
                } else {
                    reject("Nintendo service absent")
                }
                return
            }
            guard let ch = InputChannelSelector.select(from: p) else {
                fail(.requiredCharacteristicMissing, "no notifiable input characteristic"); return
            }
            inputChannel = ch
            subscribe(id, p, ch)

        case .notifyStateChanged(let id, let uuid, let enabled, let message):
            guard id == target, state == .subscribing else { return }
            if let message { fail(.subscriptionFailed, "\(uuid): \(message)"); return }
            guard enabled else { return }
            pendingSubscriptions.remove(GATT.normalize(uuid))
            if pendingSubscriptions.isEmpty { becomeReady(id) }

        case .valueUpdated(let id, let uuid, let value, let t):
            guard id == target else { return }
            let n = RawNotification(channel: uuid, bytes: value, hostTime: t)
            if uuid == inputChannel?.uuid { inputCount += 1; inputContinuation.yield(n) }
            else { responseContinuation.yield(n) }

        case .rssiRead(let id, let rssi):
            if id == target { emit(.rssi(id, rssi)) }

        case .writeCapacity(let id, let n):
            if id == target { writeCapacity = n; record("write capacity (without response): \(n)") }

        case .disconnected(let id, let message):
            guard id == target else { return }
            handleDisconnect(id, message)
        }
    }

    private func subscribe(_ id: PeripheralID, _ p: CapabilityProfile, _ ch: InputChannel) {
        transition(.subscribing)
        armPhaseTimer(config.subscriptionTimeout)
        // Responses before input, as in the documented order (BLE-001 §8.2).
        let responses = [GATT.responseOne, GATT.responseTwo].filter { p.characteristic($0)?.canNotify == true }
        let extras = config.extraNotifications.map(GATT.normalize)
            .filter { $0 != GATT.normalize(ch.uuid) && p.characteristic($0)?.canNotify == true && !responses.contains($0) }
        let all = responses + [ch.uuid] + extras
        pendingSubscriptions = Set(all.map(GATT.normalize))
        for u in all { transport.setNotify(id, characteristic: u, enabled: true) }
    }

    private func becomeReady(_ id: PeripheralID) {
        phaseTimer?.cancel()
        transition(.transportReady)
        record("transport ready, input channel \(String(describing: inputChannel))")
        if let p = profile, let ch = inputChannel { emit(.transportReady(id, p, ch)) }
        let w = connectWaiter
        connectWaiter = nil
        w?.resume()
    }

    private func handleDisconnect(_ id: PeripheralID, _ message: String?) {
        cancelTimers()
        record("disconnected \(id) \(message ?? "")")
        if connectWaiter != nil {
            fail(.connectionFailed, message ?? "disconnected during connect", cancel: false)
            return
        }
        guard state == .transportReady || state == .subscribing || state == .discovering else {
            if state != .idle, state != .scanning { transition(.idle) }
            return
        }
        let expected = userInitiatedDisconnect
        emit(.disconnected(id, expected: expected))
        if !expected, config.autoReconnect {
            emit(.error(.unexpectedDisconnect, detail: message ?? ""))
            startReconnect()
        } else {
            transition(.idle)
        }
    }

    // MARK: Reconnection (FR-BT-008, FR-BT-009)

    private func startReconnect() {
        reconnectTask?.cancel()
        reconnectTask = Task { [weak self] in await self?.reconnectLoop() }
    }

    private func reconnectLoop() async {
        guard let id = target else { return }
        var failures = 0
        while !Task.isCancelled, config.reconnect.shouldRetry(afterFailedAttempts: failures) {
            transition(.reconnecting(attempt: failures))
            let d = config.reconnect.delay(forAttempt: failures, randomUnit: Double.random(in: 0...1))
            try? await Task.sleep(for: d)
            if Task.isCancelled || userInitiatedDisconnect { return }
            do { try await runConnect(id); record("reconnected after \(failures) failed attempts"); return }
            catch { failures += 1 }
        }
        guard !Task.isCancelled else { return }
        transition(.failed(.reconnectionFailed))
        emit(.error(.reconnectionFailed, detail: "\(failures) attempts"))
    }

    // MARK: Failure handling

    private func fail(_ error: BTError, _ detail: String, cancel: Bool = true) {
        cancelTimers()
        if cancel, let t = target { transport.cancelConnection(t) }
        record("\(error.code) \(detail)")
        transition(.failed(error))
        emit(.error(error, detail: detail))
        failWaiter(error)
    }

    private func reject(_ detail: String) {
        cancelTimers()
        if let t = target { transport.cancelConnection(t) }
        record("\(BTError.identityValidationFailed.code) \(detail)")
        transition(.rejected)
        emit(.error(.identityValidationFailed, detail: detail))
        failWaiter(BTError.identityValidationFailed)
    }

    private func failWaiter(_ e: Error) {
        let w = connectWaiter
        connectWaiter = nil
        w?.resume(throwing: e)
    }

    private func cancelTimers() {
        phaseTimer?.cancel()
        scanTimer?.cancel()
        watchdog?.cancel()
    }

    // MARK: Watchdog helpers

    private func sawInput(since baseline: Int) -> Bool { inputCount > baseline }
    private func reportNoFirstReport() { emit(.error(.subscriptionFailed, detail: "no first input report")) }
    private func reportStall() { emit(.error(.inputStalled, detail: "no input within stall window")) }

    // MARK: Bookkeeping

    private func transition(_ next: ConnectionState) {
        if !state.canTransition(to: next) {
            log.error("illegal transition \(self.state.description, privacy: .public) -> \(next.description, privacy: .public)")
        }
        state = next
        emit(.stateChanged(next))
    }

    private func record(_ message: String) {
        log.info("\(message, privacy: .public)")
        connectionLog.append(ConnectionLogEntry(date: Date(), message: message))
        if connectionLog.count > 500 { connectionLog.removeFirst(connectionLog.count - 500) }
    }

    private func emit(_ event: BluetoothEvent) {
        for c in subscribers.values { c.yield(event) }
    }

    private func removeSubscriber(_ id: UUID) { subscribers[id] = nil }
}
