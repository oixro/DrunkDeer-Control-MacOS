import Foundation

public struct KeySetting: Codable, Equatable, Sendable {
    public var actuationPoint: Double
    public var downstroke: Double
    public var upstroke: Double

    public init(actuationPoint: Double = 2.0, downstroke: Double = 0.2, upstroke: Double = 0.2) {
        self.actuationPoint = actuationPoint
        self.downstroke = downstroke
        self.upstroke = upstroke
    }
}

public struct LightingState: Codable, Equatable, Sendable {
    public var effect: UInt8
    public var colorIndex: UInt8
    public var brightness: UInt8
    public var speed: UInt8

    public init(effect: UInt8 = 0, colorIndex: UInt8 = 0, brightness: UInt8 = 5, speed: UInt8 = 5) {
        self.effect = effect
        self.colorIndex = colorIndex
        self.brightness = brightness
        self.speed = speed
    }
}

public struct PersistedState: Codable, Equatable, Sendable {
    public static let keyCount = 126
    public static let maxColorIndex: UInt8 = 6
    public static let maxLevel: UInt8 = 9

    public var keySettings: [KeySetting]
    public var remapOverrides: [Int: UInt8]
    public var lighting: LightingState
    public var selectedArchive: String?
    public var needsReapply: Bool

    public init(
        keySettings: [KeySetting],
        remapOverrides: [Int: UInt8] = [:],
        lighting: LightingState = LightingState(),
        selectedArchive: String? = nil,
        needsReapply: Bool = false
    ) {
        self.keySettings = keySettings
        self.remapOverrides = remapOverrides
        self.lighting = lighting
        self.selectedArchive = selectedArchive
        self.needsReapply = needsReapply
    }

    public static func `default`() -> PersistedState {
        PersistedState(keySettings: Array(repeating: KeySetting(), count: keyCount))
    }

    public func normalized() -> PersistedState {
        var keys = Array(keySettings.prefix(Self.keyCount))
        if keys.count < Self.keyCount {
            keys.append(contentsOf: Array(repeating: KeySetting(), count: Self.keyCount - keys.count))
        }
        var copy = self
        copy.keySettings = keys
        copy.remapOverrides = remapOverrides.filter { $0.key >= 0 && $0.key < Self.keyCount && $0.value != 0 }
        copy.lighting = LightingState(
            effect: lighting.effect,
            colorIndex: min(lighting.colorIndex, Self.maxColorIndex),
            brightness: min(lighting.brightness, Self.maxLevel),
            speed: min(lighting.speed, Self.maxLevel)
        )
        return copy
    }
}
