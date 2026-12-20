import Foundation

public struct TypeTriple: Hashable, Codable, Sendable {
    public let b4: UInt8
    public let b5: UInt8
    public let b6: UInt8

    public init(_ b4: UInt8, _ b5: UInt8, _ b6: UInt8) {
        self.b4 = b4
        self.b5 = b5
        self.b6 = b6
    }
}

public struct FirmwareVersion: Equatable, Comparable, Codable, Sendable {
    public let raw: UInt16

    public init(raw: UInt16) {
        self.raw = raw
    }

    /// Official Antler format: `"0." + String(high) + String(low)` (low in decimal, no padding).
    public var display: String {
        "0.\(raw >> 8)\(raw & 0xFF)"
    }

    public static func < (lhs: FirmwareVersion, rhs: FirmwareVersion) -> Bool {
        lhs.raw < rhs.raw
    }
}

public enum WirePrecision: String, Sendable {
    case legacy
    case oldHighPrec
}

public struct SwitchState: Equatable, Sendable {
    public var rapidTrigger: Bool
    public var turbo: Bool
    public var lastWin: Bool
    public var rdt: Bool
    public var rtMatch: Bool

    public init(rapidTrigger: Bool = false, turbo: Bool = false, lastWin: Bool = false, rdt: Bool = false, rtMatch: Bool = false) {
        self.rapidTrigger = rapidTrigger
        self.turbo = turbo
        self.lastWin = lastWin
        self.rdt = rdt
        self.rtMatch = rtMatch
    }
}

public struct DeviceSpecs: Equatable, Sendable {
    public let typeBytes: TypeTriple
    public let typeCode: Int?
    public let modelName: String
    public let firmware: FirmwareVersion
    public let turbo: Bool
    public let rapidTrigger: Bool
    public let rdt: Bool
    public let lastWin: Bool
    public let rtMatch: Bool
    public let lwReplace: Bool
    public let autoMatch: UInt8

    private static let models: [TypeTriple: (Int, String)] = [
        TypeTriple(0x0B, 0x04, 0x01): (75, "A75 ANSI"),
        TypeTriple(0x0B, 0x01, 0x01): (75, "A75 ANSI"),
        TypeTriple(0x0B, 0x04, 0x02): (751, "A75 ISO"),
        TypeTriple(0x0B, 0x04, 0x03): (750, "A75 Pro"),
        TypeTriple(0x0B, 0x04, 0x04): (756, "A75 Ultra"),
        TypeTriple(0x0B, 0x04, 0x05): (754, "G75"),
        TypeTriple(0x0B, 0x04, 0x07): (755, "G75 JP"),
        TypeTriple(0x0B, 0x05, 0x04): (757, "A75 Master"),
        TypeTriple(0x0B, 0x03, 0x01): (60, "G60"),
        TypeTriple(0x0B, 0x02, 0x01): (65, "G65"),
        TypeTriple(0x0F, 0x01, 0x01): (65, "G65"),
    ]

    public init?(report: [UInt8]) {
        var bytes = report
        if bytes.first == 0x04 {
            bytes.removeFirst()
        }
        guard bytes.count >= 33, bytes[0] == 0xA0, bytes[1] == 0x02, bytes[2] == 0x00 else {
            return nil
        }
        let triple = TypeTriple(bytes[4], bytes[5], bytes[6])
        let model = Self.models[triple]
        self.typeBytes = triple
        self.typeCode = model?.0
        self.modelName = model?.1 ?? "DrunkDeer"
        self.firmware = FirmwareVersion(raw: (UInt16(bytes[8]) << 8) | UInt16(bytes[7]))
        self.turbo = bytes[15] != 0
        self.rapidTrigger = bytes[16] != 0
        self.rdt = bytes[18] != 0
        self.lastWin = bytes[19] != 0
        self.rtMatch = bytes[30] != 0
        self.autoMatch = bytes[31]
        self.lwReplace = bytes[32] != 0
    }

    public var isSupported: Bool { typeCode == 75 }

    public var precision: WirePrecision {
        guard typeCode == 75 else { return .oldHighPrec }
        return firmware.raw < 0x23 ? .legacy : .oldHighPrec
    }

    public func switchState(rapidTrigger: Bool, lastWin: Bool? = nil, rdt: Bool? = nil) -> SwitchState {
        SwitchState(
            rapidTrigger: rapidTrigger,
            turbo: turbo,
            lastWin: lastWin ?? self.lastWin,
            rdt: rdt ?? self.rdt,
            rtMatch: rtMatch
        )
    }
}
