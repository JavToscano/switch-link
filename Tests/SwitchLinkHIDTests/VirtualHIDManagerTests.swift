import Testing
import Foundation
import SwitchLinkInput
@testable import SwitchLinkHID

/// Scriptable backend that records every call.
actor FakeBackend: VirtualDeviceBackend {
    var osSupported = true
    var entitlement: Bool? = true
    var failCreate = false
    var failDispatches = 0          // the next N dispatches throw
    private(set) var calls: [String] = []
    private(set) var reports: [Data] = []

    func setEntitlement(_ v: Bool?) { entitlement = v }
    func setOSSupported(_ v: Bool) { osSupported = v }
    func setFailCreate(_ v: Bool) { failCreate = v }
    func setFailDispatches(_ n: Int) { failDispatches = n }

    func availability() async -> VirtualHIDAvailability {
        VirtualHIDAvailability(osSupported: osSupported, entitlementPresent: entitlement, backend: "fake")
    }
    func create(descriptor: Data, identity: VirtualDeviceIdentity) async throws {
        calls.append("create")
        if failCreate { throw VirtualHIDError.creationFailed }
    }
    func activate() async throws { calls.append("activate") }
    func dispatch(_ report: Data, timestamp: UInt64) async throws {
        if failDispatches > 0 { failDispatches -= 1; calls.append("dispatch-failed"); throw VirtualHIDError.dispatchFailed }
        calls.append("dispatch"); reports.append(report)
    }
    func invalidate() async { calls.append("invalidate") }
}

func pressed(_ b: LogicalButton) -> NormalizedInputState {
    var s = NormalizedInputState.neutral; s.buttons = ButtonSet(b); return s
}

struct VirtualHIDManagerTests {
    @Test func enableCreatesActivatesAndPublishesTheNeutralReportFirst() async {
        let b = FakeBackend(); let m = VirtualHIDManager(backend: b)
        await m.enable()
        #expect(await m.state == .active)
        #expect(await b.calls == ["invalidate", "create", "activate", "dispatch"])
        #expect(await b.reports == [GamepadLayout.neutralReport])
    }

    @Test func missingEntitlementBlocksWithoutTouchingTheBackend() async {
        let b = FakeBackend(); await b.setEntitlement(false)
        let m = VirtualHIDManager(backend: b)
        await m.enable()
        #expect(await m.state == .blocked(.entitlementMissing))
        #expect(await b.calls.isEmpty)
        // publishing while blocked is a harmless no-op
        await m.publish(pressed(.a))
        #expect(await b.calls.isEmpty)
    }

    @Test func unsupportedOSBlocks() async {
        let b = FakeBackend(); await b.setOSSupported(false)
        let m = VirtualHIDManager(backend: b)
        await m.enable()
        #expect(await m.state == .blocked(.osUnsupported))
    }

    @Test func blockedStateCanBeRetriedAfterThePrerequisiteIsFixed() async {
        let b = FakeBackend(); await b.setEntitlement(false)
        let m = VirtualHIDManager(backend: b)
        await m.enable()
        await b.setEntitlement(true)
        await m.enable()
        #expect(await m.state == .active)
    }

    @Test func creationFailureEndsInFailedNotACrash() async {
        let b = FakeBackend(); await b.setFailCreate(true)
        let m = VirtualHIDManager(backend: b)
        await m.enable()
        #expect(await m.state == .failed(.creationFailed))
    }

    @Test func unchangedStateIsCoalesced() async {
        let b = FakeBackend(); let m = VirtualHIDManager(backend: b)
        await m.enable()
        await m.publish(pressed(.a)); await m.publish(pressed(.a)); await m.publish(pressed(.a))
        let stats = await m.stats
        #expect(stats.published == 2)                 // neutral + one real change
        #expect(stats.coalescedUnchanged == 2)
        await m.publish(.neutral)                     // a release is a change and is never lost
        #expect(await b.reports.last == GamepadLayout.neutralReport)
    }

    @Test func publishDoesNothingBeforeEnableAndAfterDisable() async {
        let b = FakeBackend(); let m = VirtualHIDManager(backend: b)
        await m.publish(pressed(.a))
        #expect(await b.calls.isEmpty)
        await m.enable(); await m.disable()
        let before = await b.calls.count
        await m.publish(pressed(.b))
        #expect(await b.calls.count == before)
    }

    @Test func disableSendsNeutralThenInvalidatesAndIsIdempotent() async {
        let b = FakeBackend(); let m = VirtualHIDManager(backend: b)
        await m.enable(); await m.publish(pressed(.a))
        await m.disable()
        let calls = await b.calls
        #expect(Array(calls.suffix(2)) == ["dispatch", "invalidate"])
        #expect(await b.reports.last == GamepadLayout.neutralReport)
        #expect(await m.state == .absent)
        await m.disable()                              // second call: no crash, still absent
        #expect(await m.state == .absent)
    }

    @Test func linkLossPublishesNeutralAndKeepsTheDeviceDuringTheGrace() async {
        let b = FakeBackend(); let m = VirtualHIDManager(backend: b, gracePeriod: .seconds(30))
        await m.enable(); await m.publish(pressed(.a))
        await m.linkLost()
        #expect(await m.state == .neutralized)
        #expect(await b.reports.last == GamepadLayout.neutralReport)
        #expect(await b.calls.last != "invalidate")     // still present during the grace
        await m.linkRestored()
        #expect(await m.state == .active)
        await m.publish(pressed(.a))                   // same real state as before the loss is published again
        #expect(await b.reports.last == GamepadLayout.report(for: pressed(.a)))
    }

    @Test func graceExpiryRemovesTheDevice() async throws {
        let b = FakeBackend(); let m = VirtualHIDManager(backend: b, gracePeriod: .milliseconds(30))
        await m.enable(); await m.linkLost()
        try await Task.sleep(for: .milliseconds(300))
        #expect(await m.state == .absent)
        #expect(await b.calls.last == "invalidate")
    }

    @Test func repeatedDispatchFailuresRecreateTheDevice() async {
        let b = FakeBackend(); let m = VirtualHIDManager(backend: b, failuresBeforeRecreate: 3)
        await m.enable()
        await b.setFailDispatches(3)
        await m.publish(pressed(.a)); await m.publish(pressed(.b)); await m.publish(pressed(.x))
        #expect(await m.stats.failures == 3)
        #expect(await m.stats.recreations == 1)
        #expect(await m.state == .active)
        #expect(await b.calls.filter { $0 == "create" }.count == 2)
    }

    @Test func aSingleFailureIsCountedNotFatal() async {
        let b = FakeBackend(); let m = VirtualHIDManager(backend: b)
        await m.enable()
        await b.setFailDispatches(1)
        await m.publish(pressed(.a))
        let stats = await m.stats
        #expect(stats.failures == 1)
        #expect(stats.recreations == 0)
        await m.publish(pressed(.b))                    // newest state goes out, the lost one is not queued
        #expect(await b.reports.last == GamepadLayout.report(for: pressed(.b)))
    }

    @Test func sleepNeutralisesAndSuspendsThenWakeVerifies() async {
        let b = FakeBackend(); let m = VirtualHIDManager(backend: b)
        await m.enable(); await m.publish(pressed(.a))
        await m.systemWillSleep()
        #expect(await m.state == .suspended)
        #expect(await b.reports.last == GamepadLayout.neutralReport)
        let n = await b.reports.count
        await m.publish(pressed(.b))                    // nothing is published while suspended
        #expect(await b.reports.count == n)
        await m.systemDidWake(controllerReady: true)
        #expect(await m.state == .active)
        #expect(await b.calls.filter { $0 == "create" }.count == 1)   // healthy device is reused
    }

    @Test func wakeWithAnInvalidDeviceRecreatesIt() async {
        let b = FakeBackend(); let m = VirtualHIDManager(backend: b)
        await m.enable()
        await m.systemWillSleep()
        await b.setFailDispatches(1)                    // the verification dispatch fails
        await m.systemDidWake(controllerReady: true)
        #expect(await m.state == .active)
        #expect(await b.calls.filter { $0 == "create" }.count == 2)
    }

    @Test func wakeWithoutAControllerRemovesTheDevice() async {
        let b = FakeBackend(); let m = VirtualHIDManager(backend: b)
        await m.enable(); await m.systemWillSleep()
        await m.systemDidWake(controllerReady: false)
        #expect(await m.state == .absent)
    }

    @Test func errorCodesFollowTheCatalogue() {
        #expect(VirtualHIDError.entitlementMissing.code == "SL-VH-002")
        #expect(VirtualHIDError.osUnsupported.code == "SL-VH-013")
        #expect(VirtualHIDError.dispatchFailed.description.hasPrefix("SL-VH-005"))
    }
}
