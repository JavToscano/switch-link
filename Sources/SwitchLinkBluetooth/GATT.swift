import Foundation

/// GATT UUIDs for the Pro Controller 2 (PRO-001 §5, class C3: community reverse engineering,
/// NOT yet verified on hardware). ATT handles are intentionally absent: CoreBluetooth does not
/// expose them and they differ by firmware (BLE-001 §3).
public enum GATT {
    public static let nintendoService = "AB7DE9BE-89FE-49AD-828F-118F09DF7FD0"
    public static let unknownService = "00C5AF5D-1964-4E30-8F51-1956F96BD280"
    public static let genericAccess = "1800"

    /// Input report characteristics (BLE-001 §6.4).
    public static let inputF9 = "7492866C-EC3E-4619-8258-32755FFCC0F9"
    public static let inputF8 = "7492866C-EC3E-4619-8258-32755FFCC0F8"
    public static let inputCommon = "AB7DE9BE-89FE-49AD-828F-118F09DF7FD2"

    /// Command channel (write without response) and its two response channels.
    public static let command = "649D4AC9-8EB7-4E6C-AF44-1EA54FE5F005"
    public static let responseOne = "C765A961-D9D8-4D36-A20A-5315B111836A"
    public static let responseTwo = "506D9F7D-4278-4E95-A549-326BA77657E0"

    public static func normalize(_ uuid: String) -> String { uuid.uppercased() }
}

public struct GATTCharacteristic: Sendable, Equatable, Hashable {
    public var uuid: String
    public var canNotify: Bool
    public var canRead: Bool
    public var canWriteWithoutResponse: Bool
    public var canWrite: Bool

    public init(uuid: String, canNotify: Bool = false, canRead: Bool = false,
                canWriteWithoutResponse: Bool = false, canWrite: Bool = false) {
        self.uuid = GATT.normalize(uuid)
        self.canNotify = canNotify
        self.canRead = canRead
        self.canWriteWithoutResponse = canWriteWithoutResponse
        self.canWrite = canWrite
    }
}

public struct GATTService: Sendable, Equatable {
    public var uuid: String
    public var characteristics: [GATTCharacteristic]
    public init(uuid: String, characteristics: [GATTCharacteristic]) {
        self.uuid = GATT.normalize(uuid)
        self.characteristics = characteristics
    }
}

/// What discovery found on a given connection ("Capability Profile", BLE-001 §7 item 2).
public struct CapabilityProfile: Sendable, Equatable {
    public var services: [GATTService]
    public init(services: [GATTService]) { self.services = services }

    public var allCharacteristics: [GATTCharacteristic] { services.flatMap(\.characteristics) }

    public func characteristic(_ uuid: String) -> GATTCharacteristic? {
        let key = GATT.normalize(uuid)
        return allCharacteristics.first { $0.uuid == key }
    }

    public func hasService(_ uuid: String) -> Bool {
        services.contains { $0.uuid == GATT.normalize(uuid) }
    }
}

/// Which characteristic carries input, and which layout it implies (BLE-001 §6.4, provisional
/// rule inherited from Switch2Bridge; to be revisited after PoC-BT-01 step 7).
public enum InputChannel: Sendable, Equatable {
    case f9, f8, common

    public var uuid: String {
        switch self {
        case .f9: GATT.inputF9
        case .f8: GATT.inputF8
        case .common: GATT.inputCommon
        }
    }
}

public enum InputChannelSelector {
    public static func select(from profile: CapabilityProfile) -> InputChannel? {
        for channel in [InputChannel.f9, .f8, .common] {
            if let c = profile.characteristic(channel.uuid), c.canNotify { return channel }
        }
        return nil
    }
}

/// Second identity stage (BLE-001 §5.2 rule 3): Nintendo service present with at least one
/// command and one input characteristic.
public enum IdentityValidator {
    public static func validate(_ profile: CapabilityProfile) -> Bool {
        profile.hasService(GATT.nintendoService)
            && profile.characteristic(GATT.command) != nil
            && InputChannelSelector.select(from: profile) != nil
    }
}
