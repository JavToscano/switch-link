import Foundation

/// How a firmware version is treated (FR-PR-009). The registry starts empty: entries are added only
/// from hardware evidence (PRO-001 §8.3), so every version is `unknown` today.
public enum FirmwareStatus: Sendable, Equatable {
    case knownGood
    case knownDifferent(note: String)
    case unknown
}

public struct FirmwareRegistry: Sendable {
    public struct Entry: Sendable, Equatable {
        public var version: String
        public var status: FirmwareStatus
        public init(version: String, status: FirmwareStatus) { self.version = version; self.status = status }
    }

    private var entries: [String: Entry]

    public init(entries: [Entry] = []) {
        self.entries = Dictionary(uniqueKeysWithValues: entries.map { ($0.version, $0) })
    }

    public func status(for info: FirmwareInfo?) -> FirmwareStatus {
        guard let info else { return .unknown }
        return entries[info.versionString]?.status ?? .unknown
    }
}
