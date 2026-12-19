import Foundation
import Synchronization
import SwitchLinkBluetooth
@testable import SwitchLinkProtocol

enum Fixture {
    /// First 12 bytes of a report captured on hardware (PoC-BT-01, controller idle, 112 bytes total on
    /// `...f9`); the remainder was all zeros in every capture (PRO-001 §18, HW-14).
    static let capturedHead: [UInt8] = [0x00, 0x1b, 0x00, 0x00, 0x00, 0xf2, 0x97, 0x8c, 0xa3, 0x28, 0x81, 0x30]

    static func f9Report(counter: UInt8 = 0, patch: [Int: UInt8] = [:], length: Int = 112) -> Data {
        var b = capturedHead + [UInt8](repeating: 0, count: max(0, length - capturedHead.count))
        b = Array(b.prefix(length))
        if !b.isEmpty { b[0] = counter }
        for (o, v) in patch where o < b.count { b[o] = v }
        return Data(b)
    }

    /// Response captured on `...c765a961` for feature select "set mask" (PRO-001 §18, HW-12).
    static let capturedFeatureResponse = Data([0x0c, 0x01, 0x01, 0x02, 0x10, 0x78, 0x00, 0x00, 0, 0, 0, 0])

    static func response(for request: Data) -> Data {
        var r = [UInt8](request.prefix(8))
        r[1] = 0x01; r[4] = 0x10; r[5] = 0x78
        return Data(r + [UInt8](repeating: 0, count: 4))
    }
}

/// Fake L3 link. Responses are produced by `respond`, input by `feed`.
final class FakeLink: ProtocolLink, @unchecked Sendable {
    let inputNotifications: AsyncStream<RawNotification>
    let responseNotifications: AsyncStream<RawNotification>
    private let inputCont: AsyncStream<RawNotification>.Continuation
    private let responseCont: AsyncStream<RawNotification>.Continuation
    private let store = Mutex<[Data]>([])
    /// Called for each write; return the response notifications to deliver.
    var respond: @Sendable (Data) -> [Data] = { [Fixture.response(for: $0)] }
    var failWrites = false

    init() {
        (inputNotifications, inputCont) = AsyncStream.makeStream()
        (responseNotifications, responseCont) = AsyncStream.makeStream()
    }

    var writes: [Data] { store.withLock { $0 } }

    func writeCommand(_ data: Data) async throws {
        if failWrites { throw BTError.writeFailed }
        store.withLock { $0.append(data) }
        for r in respond(data) { responseCont.yield(RawNotification(channel: GATT.responseOne, bytes: r, hostTime: 0)) }
    }

    func feed(_ data: Data, channel: String = GATT.inputF9) {
        inputCont.yield(RawNotification(channel: channel, bytes: data, hostTime: 1))
    }

    func sendResponse(_ data: Data) {
        responseCont.yield(RawNotification(channel: GATT.responseOne, bytes: data, hostTime: 0))
    }

    /// Feeds one report every few ms until cancelled, with a continuous counter.
    func startFeeding() -> Task<Void, Never> {
        Task {
            var c: UInt8 = 0
            while !Task.isCancelled {
                feed(Fixture.f9Report(counter: c)); c &+= 1
                try? await Task.sleep(for: .milliseconds(5))
            }
        }
    }
}

func fastConfig() -> ProtocolConfig {
    var c = ProtocolConfig()
    c.commandTimeout = .milliseconds(100)
    c.commandRetries = 1
    c.featureStepGap = .milliseconds(5)
    c.firstReportTimeout = .milliseconds(500)
    c.recoveryAttempts = 2
    return c
}
