import Foundation
import SwitchLinkInput

public enum VirtualDeviceState: Sendable, Equatable {
    case absent
    /// A prerequisite is missing (entitlement, OS); the rest of the app keeps working (HID-001 PO-02).
    case blocked(VirtualHIDError)
    case preparing
    case active
    /// Link lost: neutral report published, device kept for the grace period (HID-001 §10.4).
    case neutralized
    case suspended
    case failed(VirtualHIDError)
}

public struct VirtualHIDStats: Sendable, Equatable {
    public var published = 0
    public var coalescedUnchanged = 0
    public var failures = 0
    public var recreations = 0
    public init() {}
}

/// Lifecycle owner of the virtual device (HID-001 §10). One producer: every call is serialised by the
/// actor, so reports are never dispatched concurrently (§10.3 item 1).
public actor VirtualHIDManager {
    private let backend: any VirtualDeviceBackend
    private let identity: VirtualDeviceIdentity
    private let gracePeriod: Duration
    private let failuresBeforeRecreate: Int

    public private(set) var state: VirtualDeviceState = .absent { didSet { if state != oldValue { continuation?.yield(state) } } }
    public private(set) var stats = VirtualHIDStats()
    private var lastReport: Data?
    private var consecutiveFailures = 0
    private var graceTask: Task<Void, Never>?
    private var continuation: AsyncStream<VirtualDeviceState>.Continuation?

    public init(backend: any VirtualDeviceBackend, identity: VirtualDeviceIdentity = VirtualDeviceIdentity(),
                gracePeriod: Duration = .seconds(3), failuresBeforeRecreate: Int = 3) {
        self.backend = backend; self.identity = identity
        self.gracePeriod = gracePeriod; self.failuresBeforeRecreate = max(1, failuresBeforeRecreate)
    }

    /// Lifecycle changes, starting with the current state.
    public func stateStream() -> AsyncStream<VirtualDeviceState> {
        let (stream, c) = AsyncStream<VirtualDeviceState>.makeStream(bufferingPolicy: .bufferingNewest(8))
        c.yield(state); continuation = c
        return stream
    }

    public func availability() async -> VirtualHIDAvailability { await backend.availability() }

    // MARK: Create and remove

    /// Absent → Preparing → Active, with the neutral report published first (HID-001 §10.2).
    /// A missing prerequisite ends in `.blocked`, never in an exception: the rest of SwitchLink goes on.
    public func enable() async {
        guard state == .absent || isBlockedOrFailed else { return }
        let a = await backend.availability()
        guard a.osSupported else { state = .blocked(.osUnsupported); return }
        if a.entitlementPresent == false { state = .blocked(.entitlementMissing); return }
        state = .preparing
        do { try await createAndActivate() } catch { state = .failed(error as? VirtualHIDError ?? .creationFailed) }
    }

    private var isBlockedOrFailed: Bool {
        switch state { case .blocked, .failed: true; default: false }
    }

    private func createAndActivate() async throws {
        await backend.invalidate()
        try await backend.create(descriptor: GamepadLayout.descriptor, identity: identity)
        try await backend.activate()
        lastReport = nil
        consecutiveFailures = 0
        state = .active
        try await dispatch(GamepadLayout.neutralReport, force: true)
    }

    /// Neutral report, then removal; idempotent (HID-001 §10.5).
    public func disable() async {
        graceTask?.cancel(); graceTask = nil
        if state == .active || state == .neutralized || state == .suspended {
            try? await backend.dispatch(GamepadLayout.neutralReport, timestamp: Self.now())
        }
        await backend.invalidate()
        lastReport = nil
        state = .absent
    }

    // MARK: Publishing

    /// Publishes a normalised state when the device is active. Unchanged reports are coalesced (DUP-06);
    /// a failing dispatch is counted, never queued, and repeated failures re-create the device (§10.3 item 7).
    public func publish(_ input: NormalizedInputState) async {
        guard state == .active else { return }
        let report = GamepadLayout.report(for: input)
        if report == lastReport { stats.coalescedUnchanged += 1; return }
        do { try await dispatch(report, force: false) }
        catch {
            stats.failures += 1; consecutiveFailures += 1
            if consecutiveFailures >= failuresBeforeRecreate { await recreate() }
        }
    }

    private func dispatch(_ report: Data, force: Bool) async throws {
        try await backend.dispatch(report, timestamp: Self.now())
        lastReport = report
        consecutiveFailures = 0
        stats.published += 1
    }

    private func recreate() async {
        stats.recreations += 1
        state = .preparing
        do { try await createAndActivate() } catch { state = .failed(error as? VirtualHIDError ?? .recoveryFailed) }
    }

    // MARK: Link and system events

    /// T0 of HID-001 §10.4: neutral immediately, device kept for the grace period, then removed.
    public func linkLost() async {
        guard state == .active else { return }
        try? await dispatch(GamepadLayout.neutralReport, force: true)
        state = .neutralized
        graceTask?.cancel()
        let grace = gracePeriod
        graceTask = Task { [weak self] in
            try? await Task.sleep(for: grace)
            guard !Task.isCancelled else { return }
            await self?.graceExpired()
        }
    }

    private func graceExpired() async {
        guard state == .neutralized else { return }
        await disable()
    }

    /// Reconnected within the grace period: no re-creation; real input resumes with the next `publish`.
    public func linkRestored() {
        guard state == .neutralized else { return }
        graceTask?.cancel(); graceTask = nil
        state = .active
    }

    /// HID-001 §10.6: neutral, suspended, nothing published until `systemDidWake`.
    public func systemWillSleep() async {
        guard state == .active || state == .neutralized else { return }
        graceTask?.cancel(); graceTask = nil
        try? await backend.dispatch(GamepadLayout.neutralReport, timestamp: Self.now())
        state = .suspended
    }

    /// Verifies the device with a harmless neutral dispatch and re-creates it if that fails.
    /// `controllerReady` is the real link state; without it the device is removed rather than kept idle.
    public func systemDidWake(controllerReady: Bool) async {
        guard state == .suspended else { return }
        guard controllerReady else { await disable(); return }
        state = .preparing
        do { try await backend.dispatch(GamepadLayout.neutralReport, timestamp: Self.now()); lastReport = GamepadLayout.neutralReport; state = .active }
        catch { await recreate(); if state != .active { state = .failed(.recoveryFailed) } }
    }

    private static func now() -> UInt64 { DispatchTime.now().uptimeNanoseconds }
}
