import Foundation

/// Advertisement as seen by the scanner (transport-independent).
public struct Advertisement: Sendable, Equatable {
    public var manufacturerData: Data?
    public var localName: String?
    public var rssi: Int
    public init(manufacturerData: Data? = nil, localName: String? = nil, rssi: Int) {
        self.manufacturerData = manufacturerData
        self.localName = localName
        self.rssi = rssi
    }
}

/// Outcome of the scan-time identity rules (BLE-001 §5.2 rule 1).
public enum AdvertisementClass: Sendable, Equatable {
    case switch2ProHigh
    case switch2ProMedium
    case otherNintendoSwitch2
    case unknownNintendo
    case nonCandidate

    /// Only the first two are offered for connection by default.
    public var isConnectable: Bool { self == .switch2ProHigh || self == .switch2ProMedium }
}

/// Classifies advertisements from the manufacturer data (never from the name, FR-BT-003).
/// Facts are PRO-001 §4 (class C3: community research, not hardware-verified). Byte offsets
/// count from the first byte of the manufacturer data, which includes the 2-byte company ID.
public struct AdvertisementClassifier: Sendable {
    public static let nintendoCompanyID: UInt16 = 0x0553
    public static let alternateCompanyID: UInt16 = 0x057E
    public static let proController2PID: UInt16 = 0x2069
    /// Joy-Con 2 R, Joy-Con 2 L, pair (SDL only), NSO GameCube controller. Unsupported in 1.0.
    public static let otherSwitch2PIDs: Set<UInt16> = [0x2066, 0x2067, 0x2068, 0x2073]
    static let pidOffset = 0x7

    public var acceptAlternateCompanyID: Bool

    public init(acceptAlternateCompanyID: Bool = true) {
        self.acceptAlternateCompanyID = acceptAlternateCompanyID
    }

    public func classify(_ ad: Advertisement) -> AdvertisementClass {
        guard let data = ad.manufacturerData.map({ [UInt8]($0) }), data.count >= 2 else {
            return .nonCandidate
        }
        let company = UInt16(data[0]) | UInt16(data[1]) << 8   // wire bytes `53 05` = 0x0553
        let proPIDBytes: [UInt8] = [UInt8(Self.proController2PID & 0xFF), UInt8(Self.proController2PID >> 8)]

        if company == Self.nintendoCompanyID {
            guard data.count >= Self.pidOffset + 2 else { return .unknownNintendo }
            let pid = UInt16(data[Self.pidOffset]) | UInt16(data[Self.pidOffset + 1]) << 8
            if pid == Self.proController2PID { return .switch2ProHigh }
            if Self.otherSwitch2PIDs.contains(pid) { return .otherNintendoSwitch2 }
            return .unknownNintendo
        }
        if acceptAlternateCompanyID, company == Self.alternateCompanyID,
           containsSubsequence(data, proPIDBytes) {
            return .switch2ProMedium   // firmware-variant flag is logged by the caller
        }
        return .nonCandidate
    }

    private func containsSubsequence(_ haystack: [UInt8], _ needle: [UInt8]) -> Bool {
        guard needle.count <= haystack.count else { return false }
        for i in 0...(haystack.count - needle.count) where Array(haystack[i..<i + needle.count]) == needle {
            return true
        }
        return false
    }
}
