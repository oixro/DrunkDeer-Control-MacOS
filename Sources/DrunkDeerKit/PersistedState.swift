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
    /// Effect restored by the popover's on/off switch; nil until the first non-zero effect is set.
    public var lastActiveEffect: UInt8?

    public init(
        effect: UInt8 = 0,
        colorIndex: UInt8 = 0,
        brightness: UInt8 = 5,
        speed: UInt8 = 5,
        lastActiveEffect: UInt8? = nil
    ) {
        self.effect = effect
        self.colorIndex = colorIndex
        self.brightness = brightness
        self.speed = speed
        self.lastActiveEffect = lastActiveEffect
    }
}

public struct PersistedState: Codable, Equatable, Sendable {
    public static let keyCount = 126
    public static let maxColorIndex: UInt8 = 6
    public static let maxLevel: UInt8 = 9
    public static let maxScanThresholdPercent = 50

    public var keySettings: [KeySetting]
    public var remapOverrides: [Int: RemapBinding]
    public var fn1Overrides: [Int: RemapBinding]
    public var fn2Overrides: [Int: RemapBinding]
    public var lighting: LightingState
    /// Lighting presets hidden by the user in the «Скрытое» menu; effect 0 (Выкл.) is never hidden.
    public var hiddenLightingEffects: Set<UInt8>
    /// Fn + knob rotation changes monitor brightness instead of volume (handled on the Mac).
    public var fnKnobBrightnessEnabled: Bool
    /// Display-only filter for the Rapid Trigger live view: key depths below this percentage
    /// are shown as not pressed (filters sensor-noise flicker without touching the keyboard).
    public var scanThresholdPercent: Int
    /// Automatically check the official DrunkDeer site for firmware updates after connecting.
    public var autoCheckFirmware: Bool
    public var showDockIcon: Bool
    public var showStatusItem: Bool
    public var statusItemIcon: String
    public var needsReapply: Bool

    public init(
        keySettings: [KeySetting],
        remapOverrides: [Int: RemapBinding] = [:],
        fn1Overrides: [Int: RemapBinding] = [:],
        fn2Overrides: [Int: RemapBinding] = [:],
        lighting: LightingState = LightingState(),
        hiddenLightingEffects: Set<UInt8> = [],
        fnKnobBrightnessEnabled: Bool = true,
        scanThresholdPercent: Int = 10,
        autoCheckFirmware: Bool = true,
        showDockIcon: Bool = true,
        showStatusItem: Bool = true,
        statusItemIcon: String = StatusBarIconCatalog.defaultSymbol,
        needsReapply: Bool = false
    ) {
        self.keySettings = keySettings
        self.remapOverrides = remapOverrides
        self.fn1Overrides = fn1Overrides
        self.fn2Overrides = fn2Overrides
        self.lighting = lighting
        self.hiddenLightingEffects = hiddenLightingEffects
        self.fnKnobBrightnessEnabled = fnKnobBrightnessEnabled
        self.scanThresholdPercent = scanThresholdPercent
        self.autoCheckFirmware = autoCheckFirmware
        self.showDockIcon = showDockIcon
        self.showStatusItem = showStatusItem
        self.statusItemIcon = statusItemIcon
        self.needsReapply = needsReapply
    }

    private enum CodingKeys: String, CodingKey {
        case keySettings
        case remapOverrides
        case fn1Overrides
        case fn2Overrides
        case lighting
        case hiddenLightingEffects
        case fnKnobBrightnessEnabled
        case scanThresholdPercent
        case autoCheckFirmware
        case showDockIcon
        case showStatusItem
        case statusItemIcon
        case needsReapply
    }

    /// Tolerant decoder: pre-Fn state files only have `remapOverrides` (plain HID usages) and
    /// lighting without `lastActiveEffect`; those still load cleanly without triggering the
    /// corruption fallback.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.keySettings = try container.decode([KeySetting].self, forKey: .keySettings)
        self.remapOverrides = try container.decodeIfPresent([Int: RemapBinding].self, forKey: .remapOverrides) ?? [:]
        self.fn1Overrides = try container.decodeIfPresent([Int: RemapBinding].self, forKey: .fn1Overrides) ?? [:]
        self.fn2Overrides = try container.decodeIfPresent([Int: RemapBinding].self, forKey: .fn2Overrides) ?? [:]
        self.lighting = try container.decode(LightingState.self, forKey: .lighting)
        self.hiddenLightingEffects = try container.decodeIfPresent(Set<UInt8>.self, forKey: .hiddenLightingEffects) ?? []
        self.fnKnobBrightnessEnabled = try container.decodeIfPresent(Bool.self, forKey: .fnKnobBrightnessEnabled) ?? true
        self.scanThresholdPercent = try container.decodeIfPresent(Int.self, forKey: .scanThresholdPercent) ?? 10
        self.autoCheckFirmware = try container.decodeIfPresent(Bool.self, forKey: .autoCheckFirmware) ?? true
        self.showDockIcon = try container.decodeIfPresent(Bool.self, forKey: .showDockIcon) ?? true
        self.showStatusItem = try container.decodeIfPresent(Bool.self, forKey: .showStatusItem) ?? true
        self.statusItemIcon = try container.decodeIfPresent(String.self, forKey: .statusItemIcon) ?? StatusBarIconCatalog.defaultSymbol
        self.needsReapply = try container.decodeIfPresent(Bool.self, forKey: .needsReapply) ?? false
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
        copy.remapOverrides = Self.cleaned(remapOverrides, layer: .base)
        copy.fn1Overrides = Self.cleaned(fn1Overrides, layer: .fn1)
        copy.fn2Overrides = Self.cleaned(fn2Overrides, layer: .fn2)
        var light = lighting
        light.colorIndex = min(light.colorIndex, Self.maxColorIndex)
        light.brightness = min(light.brightness, Self.maxLevel)
        light.speed = min(light.speed, Self.maxLevel)
        if let last = light.lastActiveEffect, last == 0 || !LightingCatalog.isValid(code: last) {
            light.lastActiveEffect = nil
        }
        copy.lighting = light
        copy.hiddenLightingEffects = hiddenLightingEffects.filter { $0 != 0 && LightingCatalog.isValid(code: $0) }
        copy.scanThresholdPercent = min(max(scanThresholdPercent, 0), Self.maxScanThresholdPercent)
        copy.statusItemIcon = StatusBarIconCatalog.normalized(statusItemIcon)
        if !copy.showDockIcon && !copy.showStatusItem {
            // Never leave the app with no way to reach it: keep the menu-bar icon.
            copy.showStatusItem = true
        }
        return copy
    }

    private static func cleaned(_ overrides: [Int: RemapBinding], layer: RemapLayer) -> [Int: RemapBinding] {
        let defaults = RemapDefaults.bindings(for: layer)
        var result: [Int: RemapBinding] = [:]
        for (slot, binding) in overrides where slot >= 0 && slot < keyCount && defaults.indices.contains(slot) {
            guard RemapDefaults.isEditable(layer: layer, slot: slot), !binding.isEmpty else { continue }
            guard defaults[slot] != binding else { continue }
            result[slot] = binding
        }
        return result
    }
}
