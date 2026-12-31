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

/// Release Dual-Trigger (DKS) pair: the press key (`mainSlot`) fires its second action when the
/// release key (`triggerSlot`) is released. `x2Active`/`x2Reset` mirror the official web driver's
/// per-group offsets (defaults match the driver's fresh group; A75 does not expose their handles).
public struct RDTGroup: Codable, Equatable, Sendable {
    public var mainSlot: Int?
    public var triggerSlot: Int?
    public var x2Active: Double
    public var x2Reset: Double

    public init(mainSlot: Int? = nil, triggerSlot: Int? = nil, x2Active: Double = 1.5, x2Reset: Double = 0.05) {
        self.mainSlot = mainSlot
        self.triggerSlot = triggerSlot
        self.x2Active = x2Active
        self.x2Reset = x2Reset
    }

    public var isComplete: Bool {
        guard let mainSlot, let triggerSlot else { return false }
        return mainSlot != triggerSlot
    }
}

/// Last Win (SOCD) pair: when both keys of the pair are pressed, the last pressed one wins.
public struct LWGroup: Codable, Equatable, Sendable {
    public var firstSlot: Int?
    public var secondSlot: Int?

    public init(firstSlot: Int? = nil, secondSlot: Int? = nil) {
        self.firstSlot = firstSlot
        self.secondSlot = secondSlot
    }

    public var isComplete: Bool {
        guard let firstSlot, let secondSlot else { return false }
        return firstSlot != secondSlot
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

/// A named local configuration file («Профиль»): key points, all three remap layers, RDT/LW
/// pairs and lighting. Mirrors the official web driver's configuration files, stored locally.
public struct ConfigurationProfile: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var keySettings: [KeySetting]
    public var remapOverrides: [Int: RemapBinding]
    public var fn1Overrides: [Int: RemapBinding]
    public var fn2Overrides: [Int: RemapBinding]
    public var rdtGroups: [RDTGroup]
    public var lwGroups: [LWGroup]
    public var lwReplace: Bool
    public var lighting: LightingState
    public var customLightingColors: [Int: String]

    public init(
        id: UUID = UUID(),
        name: String,
        keySettings: [KeySetting],
        remapOverrides: [Int: RemapBinding] = [:],
        fn1Overrides: [Int: RemapBinding] = [:],
        fn2Overrides: [Int: RemapBinding] = [:],
        rdtGroups: [RDTGroup] = [],
        lwGroups: [LWGroup] = [],
        lwReplace: Bool = false,
        lighting: LightingState = LightingState(),
        customLightingColors: [Int: String] = [:]
    ) {
        self.id = id
        self.name = name
        self.keySettings = keySettings
        self.remapOverrides = remapOverrides
        self.fn1Overrides = fn1Overrides
        self.fn2Overrides = fn2Overrides
        self.rdtGroups = rdtGroups
        self.lwGroups = lwGroups
        self.lwReplace = lwReplace
        self.lighting = lighting
        self.customLightingColors = customLightingColors
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case keySettings
        case remapOverrides
        case fn1Overrides
        case fn2Overrides
        case rdtGroups
        case lwGroups
        case lwReplace
        case lighting
        case customLightingColors
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.name = try container.decodeIfPresent(String.self, forKey: .name) ?? "Профиль"
        self.keySettings = try container.decodeIfPresent([KeySetting].self, forKey: .keySettings) ?? []
        self.remapOverrides = try container.decodeIfPresent([Int: RemapBinding].self, forKey: .remapOverrides) ?? [:]
        self.fn1Overrides = try container.decodeIfPresent([Int: RemapBinding].self, forKey: .fn1Overrides) ?? [:]
        self.fn2Overrides = try container.decodeIfPresent([Int: RemapBinding].self, forKey: .fn2Overrides) ?? [:]
        self.rdtGroups = try container.decodeIfPresent([RDTGroup].self, forKey: .rdtGroups) ?? []
        self.lwGroups = try container.decodeIfPresent([LWGroup].self, forKey: .lwGroups) ?? []
        self.lwReplace = try container.decodeIfPresent(Bool.self, forKey: .lwReplace) ?? false
        self.lighting = try container.decodeIfPresent(LightingState.self, forKey: .lighting) ?? LightingState()
        self.customLightingColors = try container.decodeIfPresent([Int: String].self, forKey: .customLightingColors) ?? [:]
    }
}

public struct PersistedState: Codable, Equatable, Sendable {
    public static let keyCount = 126
    public static let maxColorIndex: UInt8 = 6
    public static let maxLevel: UInt8 = 9
    public static let maxScanThresholdPercent = 50
    public static let maxRtpGroups = 5
    /// Stable id for the auto-created first profile, so repeated `default()` values compare equal.
    public static let defaultProfileID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!

    public var keySettings: [KeySetting]
    public var remapOverrides: [Int: RemapBinding]
    public var fn1Overrides: [Int: RemapBinding]
    public var fn2Overrides: [Int: RemapBinding]
    public var rdtGroups: [RDTGroup]
    public var lwGroups: [LWGroup]
    public var lwReplace: Bool
    public var lighting: LightingState
    /// Per-key colours of the «Своя подсветка» effect (slot → RRGGBB); empty means no colour.
    public var customLightingColors: [Int: String]
    /// Lighting presets hidden by the user in the «Скрытое» menu; effect 0 (Выкл.) is never hidden.
    public var hiddenLightingEffects: Set<UInt8>
    /// Fn + knob rotation changes monitor brightness instead of volume (handled on the Mac).
    public var fnKnobBrightnessEnabled: Bool
    /// While the knob changes volume/brightness, the keyboard briefly shows a level bar
    /// (host-driven «Своя подсветка» frames) and then returns to the selected effect.
    public var lightingOSDEnabled: Bool
    /// «Аналоговая подсветка нажатия»: add-on for the built-in «Подсветка нажатия» (code 5) —
    /// key brightness follows the analog travel depth (host-driven, app must be running).
    public var analogPressLightingEnabled: Bool
    /// «Звуковой эквалайзер»: host-driven equalizer on the keyboard (app captures the selected
    /// audio source). While enabled, the other lighting effects are hidden in the app.
    public var equalizerEnabled: Bool
    /// Where the equalizer gets its audio from: the system output or a microphone.
    public var equalizerSource: EqualizerAudioSource
    /// Core Audio UID of the selected microphone; nil uses the macOS default input device.
    public var equalizerMicrophoneUID: String?
    /// Equalizer colour theme: the green→red gradient or one selected colour.
    public var equalizerColorTheme: EqualizerColorTheme
    /// RRGGBB colour used when `equalizerColorTheme` is `.solid`.
    public var equalizerSolidColorHex: String
    /// Display-only filter for the Rapid Trigger live view: key depths below this percentage
    /// are shown as not pressed (filters sensor-noise flicker without touching the keyboard).
    public var scanThresholdPercent: Int
    /// Automatically check the official DrunkDeer site for firmware updates after connecting.
    public var autoCheckFirmware: Bool
    public var showDockIcon: Bool
    public var showStatusItem: Bool
    public var statusItemIcon: String
    public var needsReapply: Bool
    /// Interface language (Русский / English) and appearance (system / light / dark).
    public var language: AppLanguage
    public var theme: AppTheme
    /// Local configuration files and the active one. The live fields above mirror the active profile.
    public var profiles: [ConfigurationProfile]
    public var activeProfileID: UUID

    public init(
        keySettings: [KeySetting],
        remapOverrides: [Int: RemapBinding] = [:],
        fn1Overrides: [Int: RemapBinding] = [:],
        fn2Overrides: [Int: RemapBinding] = [:],
        rdtGroups: [RDTGroup] = [],
        lwGroups: [LWGroup] = [],
        lwReplace: Bool = false,
        lighting: LightingState = LightingState(),
        customLightingColors: [Int: String] = [:],
        hiddenLightingEffects: Set<UInt8> = [],
        fnKnobBrightnessEnabled: Bool = true,
        lightingOSDEnabled: Bool = true,
        analogPressLightingEnabled: Bool = false,
        equalizerEnabled: Bool = false,
        equalizerSource: EqualizerAudioSource = .systemAudio,
        equalizerMicrophoneUID: String? = nil,
        equalizerColorTheme: EqualizerColorTheme = .gradient,
        equalizerSolidColorHex: String = EqualizerLayout.defaultSolidColorHex,
        scanThresholdPercent: Int = 10,
        autoCheckFirmware: Bool = true,
        showDockIcon: Bool = true,
        showStatusItem: Bool = true,
        statusItemIcon: String = StatusBarIconCatalog.defaultSymbol,
        needsReapply: Bool = false,
        language: AppLanguage = .ru,
        theme: AppTheme = .system,
        profiles: [ConfigurationProfile] = [],
        activeProfileID: UUID? = nil
    ) {
        self.keySettings = keySettings
        self.remapOverrides = remapOverrides
        self.fn1Overrides = fn1Overrides
        self.fn2Overrides = fn2Overrides
        self.rdtGroups = rdtGroups
        self.lwGroups = lwGroups
        self.lwReplace = lwReplace
        self.lighting = lighting
        self.customLightingColors = customLightingColors
        self.hiddenLightingEffects = hiddenLightingEffects
        self.fnKnobBrightnessEnabled = fnKnobBrightnessEnabled
        self.lightingOSDEnabled = lightingOSDEnabled
        self.analogPressLightingEnabled = analogPressLightingEnabled
        self.equalizerEnabled = equalizerEnabled
        self.equalizerSource = equalizerSource
        self.equalizerMicrophoneUID = equalizerMicrophoneUID
        self.equalizerColorTheme = equalizerColorTheme
        self.equalizerSolidColorHex = equalizerSolidColorHex
        self.scanThresholdPercent = scanThresholdPercent
        self.autoCheckFirmware = autoCheckFirmware
        self.showDockIcon = showDockIcon
        self.showStatusItem = showStatusItem
        self.statusItemIcon = statusItemIcon
        self.needsReapply = needsReapply
        self.language = language
        self.theme = theme
        if profiles.isEmpty {
            let profile = ConfigurationProfile(
                id: Self.defaultProfileID,
                name: "Профиль 1",
                keySettings: keySettings,
                remapOverrides: remapOverrides,
                fn1Overrides: fn1Overrides,
                fn2Overrides: fn2Overrides,
                rdtGroups: rdtGroups,
                lwGroups: lwGroups,
                lwReplace: lwReplace,
                lighting: lighting,
                customLightingColors: customLightingColors
            )
            self.profiles = [profile]
            self.activeProfileID = profile.id
        } else {
            self.profiles = profiles
            self.activeProfileID = activeProfileID ?? profiles[0].id
        }
    }

    private enum CodingKeys: String, CodingKey {
        case keySettings
        case remapOverrides
        case fn1Overrides
        case fn2Overrides
        case rdtGroups
        case lwGroups
        case lwReplace
        case lighting
        case customLightingColors
        case hiddenLightingEffects
        case fnKnobBrightnessEnabled
        case lightingOSDEnabled
        case analogPressLightingEnabled
        case equalizerEnabled
        case equalizerSource
        case equalizerMicrophoneUID
        case equalizerColorTheme
        case equalizerSolidColorHex
        case scanThresholdPercent
        case autoCheckFirmware
        case showDockIcon
        case showStatusItem
        case statusItemIcon
        case needsReapply
        case language
        case theme
        case profiles
        case activeProfileID
    }

    /// Tolerant decoder: pre-Fn state files only have `remapOverrides` (plain HID usages) and
    /// lighting without `lastActiveEffect`; older files also lack RDT/LW, custom lighting and
    /// profiles. Those still load cleanly without triggering the corruption fallback.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.keySettings = try container.decode([KeySetting].self, forKey: .keySettings)
        self.remapOverrides = try container.decodeIfPresent([Int: RemapBinding].self, forKey: .remapOverrides) ?? [:]
        self.fn1Overrides = try container.decodeIfPresent([Int: RemapBinding].self, forKey: .fn1Overrides) ?? [:]
        self.fn2Overrides = try container.decodeIfPresent([Int: RemapBinding].self, forKey: .fn2Overrides) ?? [:]
        self.rdtGroups = try container.decodeIfPresent([RDTGroup].self, forKey: .rdtGroups) ?? []
        self.lwGroups = try container.decodeIfPresent([LWGroup].self, forKey: .lwGroups) ?? []
        self.lwReplace = try container.decodeIfPresent(Bool.self, forKey: .lwReplace) ?? false
        self.lighting = try container.decode(LightingState.self, forKey: .lighting)
        self.customLightingColors = try container.decodeIfPresent([Int: String].self, forKey: .customLightingColors) ?? [:]
        self.hiddenLightingEffects = try container.decodeIfPresent(Set<UInt8>.self, forKey: .hiddenLightingEffects) ?? []
        self.fnKnobBrightnessEnabled = try container.decodeIfPresent(Bool.self, forKey: .fnKnobBrightnessEnabled) ?? true
        self.lightingOSDEnabled = try container.decodeIfPresent(Bool.self, forKey: .lightingOSDEnabled) ?? true
        self.analogPressLightingEnabled = try container.decodeIfPresent(Bool.self, forKey: .analogPressLightingEnabled) ?? false
        self.equalizerEnabled = try container.decodeIfPresent(Bool.self, forKey: .equalizerEnabled) ?? false
        self.equalizerSource = (try? container.decodeIfPresent(EqualizerAudioSource.self, forKey: .equalizerSource)) ?? .systemAudio
        self.equalizerMicrophoneUID = try container.decodeIfPresent(String.self, forKey: .equalizerMicrophoneUID)
        self.equalizerColorTheme = (try? container.decodeIfPresent(EqualizerColorTheme.self, forKey: .equalizerColorTheme)) ?? .gradient
        self.equalizerSolidColorHex = (try? container.decodeIfPresent(String.self, forKey: .equalizerSolidColorHex))
            ?? EqualizerLayout.defaultSolidColorHex
        self.scanThresholdPercent = try container.decodeIfPresent(Int.self, forKey: .scanThresholdPercent) ?? 10
        self.autoCheckFirmware = try container.decodeIfPresent(Bool.self, forKey: .autoCheckFirmware) ?? true
        self.showDockIcon = try container.decodeIfPresent(Bool.self, forKey: .showDockIcon) ?? true
        self.showStatusItem = try container.decodeIfPresent(Bool.self, forKey: .showStatusItem) ?? true
        self.statusItemIcon = try container.decodeIfPresent(String.self, forKey: .statusItemIcon) ?? StatusBarIconCatalog.defaultSymbol
        self.needsReapply = try container.decodeIfPresent(Bool.self, forKey: .needsReapply) ?? false
        self.language = (try? container.decodeIfPresent(AppLanguage.self, forKey: .language)) ?? .ru
        self.theme = (try? container.decodeIfPresent(AppTheme.self, forKey: .theme)) ?? .system
        let decodedProfiles = try container.decodeIfPresent([ConfigurationProfile].self, forKey: .profiles) ?? []
        if decodedProfiles.isEmpty {
            let profile = ConfigurationProfile(
                id: Self.defaultProfileID,
                name: "Профиль 1",
                keySettings: keySettings,
                remapOverrides: remapOverrides,
                fn1Overrides: fn1Overrides,
                fn2Overrides: fn2Overrides,
                rdtGroups: rdtGroups,
                lwGroups: lwGroups,
                lwReplace: lwReplace,
                lighting: lighting,
                customLightingColors: customLightingColors
            )
            self.profiles = [profile]
            self.activeProfileID = profile.id
        } else {
            self.profiles = decodedProfiles
            let storedID = try container.decodeIfPresent(UUID.self, forKey: .activeProfileID)
            self.activeProfileID = storedID.flatMap { id in decodedProfiles.contains { $0.id == id } ? id : nil } ?? decodedProfiles[0].id
        }
    }

    public static func `default`() -> PersistedState {
        PersistedState(keySettings: Array(repeating: KeySetting(), count: keyCount))
    }

    /// Snapshot of the current live fields under the given profile identity.
    public func makeProfile(id: UUID, name: String) -> ConfigurationProfile {
        ConfigurationProfile(
            id: id,
            name: name,
            keySettings: keySettings,
            remapOverrides: remapOverrides,
            fn1Overrides: fn1Overrides,
            fn2Overrides: fn2Overrides,
            rdtGroups: rdtGroups,
            lwGroups: lwGroups,
            lwReplace: lwReplace,
            lighting: lighting,
            customLightingColors: customLightingColors
        )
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
        copy.rdtGroups = Self.cleanedRDT(rdtGroups)
        copy.lwGroups = Self.cleanedLW(lwGroups)
        var light = lighting
        light.colorIndex = min(light.colorIndex, Self.maxColorIndex)
        light.brightness = min(light.brightness, Self.maxLevel)
        light.speed = min(light.speed, Self.maxLevel)
        if let last = light.lastActiveEffect, last == 0 || !LightingCatalog.isValid(code: last) {
            light.lastActiveEffect = nil
        }
        copy.lighting = light
        copy.customLightingColors = Self.cleanedColors(customLightingColors)
        if copy.equalizerMicrophoneUID?.isEmpty == true {
            copy.equalizerMicrophoneUID = nil
        }
        copy.equalizerSolidColorHex = EqualizerLayout.normalizedSolidColorHex(equalizerSolidColorHex)
        copy.hiddenLightingEffects = hiddenLightingEffects.filter { $0 != 0 && LightingCatalog.isValid(code: $0) }
        copy.scanThresholdPercent = min(max(scanThresholdPercent, 0), Self.maxScanThresholdPercent)
        copy.statusItemIcon = StatusBarIconCatalog.normalized(statusItemIcon)
        if !copy.showDockIcon && !copy.showStatusItem {
            // Never leave the app with no way to reach it: keep the menu-bar icon.
            copy.showStatusItem = true
        }
        var seenProfileIDs = Set<UUID>()
        var profiles: [ConfigurationProfile] = []
        for (index, raw) in self.profiles.enumerated() {
            var profile = raw
            if profile.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                profile.name = "Профиль \(index + 1)"
            }
            if !seenProfileIDs.insert(profile.id).inserted {
                profile.id = UUID()
                seenProfileIDs.insert(profile.id)
            }
            var profileKeys = Array(profile.keySettings.prefix(Self.keyCount))
            if profileKeys.count < Self.keyCount {
                profileKeys.append(contentsOf: Array(repeating: KeySetting(), count: Self.keyCount - profileKeys.count))
            }
            profile.keySettings = profileKeys
            profile.remapOverrides = Self.cleaned(profile.remapOverrides, layer: .base)
            profile.fn1Overrides = Self.cleaned(profile.fn1Overrides, layer: .fn1)
            profile.fn2Overrides = Self.cleaned(profile.fn2Overrides, layer: .fn2)
            profile.rdtGroups = Self.cleanedRDT(profile.rdtGroups)
            profile.lwGroups = Self.cleanedLW(profile.lwGroups)
            profile.customLightingColors = Self.cleanedColors(profile.customLightingColors)
            var profileLight = profile.lighting
            profileLight.colorIndex = min(profileLight.colorIndex, Self.maxColorIndex)
            profileLight.brightness = min(profileLight.brightness, Self.maxLevel)
            profileLight.speed = min(profileLight.speed, Self.maxLevel)
            if let last = profileLight.lastActiveEffect, last == 0 || !LightingCatalog.isValid(code: last) {
                profileLight.lastActiveEffect = nil
            }
            profile.lighting = profileLight
            profiles.append(profile)
        }
        if profiles.isEmpty {
            let profile = copy.makeProfile(id: Self.defaultProfileID, name: "Профиль 1")
            profiles = [profile]
            copy.activeProfileID = profile.id
        } else {
            copy.profiles = profiles
            if !profiles.contains(where: { $0.id == copy.activeProfileID }) {
                copy.activeProfileID = profiles[0].id
            }
        }
        copy.profiles = profiles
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

    private static func validPairSlot(_ slot: Int?) -> Int? {
        guard let slot, slot >= 0, slot < keyCount, KeyboardLayout.key(slot: slot) != nil else { return nil }
        guard !RemapDefaults.protectedPhysicalSlots.contains(slot) else { return nil }
        return slot
    }

    private static func cleanedRDT(_ groups: [RDTGroup]) -> [RDTGroup] {
        var result: [RDTGroup] = []
        for raw in groups.prefix(maxRtpGroups) {
            var group = raw
            group.mainSlot = validPairSlot(group.mainSlot)
            group.triggerSlot = validPairSlot(group.triggerSlot)
            if group.mainSlot == group.triggerSlot { group.triggerSlot = nil }
            if !group.x2Active.isFinite { group.x2Active = 1.5 }
            if !group.x2Reset.isFinite { group.x2Reset = 0.05 }
            result.append(group)
        }
        return result
    }

    private static func cleanedLW(_ groups: [LWGroup]) -> [LWGroup] {
        var result: [LWGroup] = []
        var used = Set<Int>()
        for raw in groups.prefix(maxRtpGroups) {
            var group = raw
            var first = validPairSlot(group.firstSlot)
            var second = validPairSlot(group.secondSlot)
            if let slot = first, used.contains(slot) { first = nil }
            if let slot = second, used.contains(slot) || slot == first { second = nil }
            if let slot = first { used.insert(slot) }
            if let slot = second { used.insert(slot) }
            group.firstSlot = first
            group.secondSlot = second
            result.append(group)
        }
        return result
    }

    private static func cleanedColors(_ colors: [Int: String]) -> [Int: String] {
        var result: [Int: String] = [:]
        for (slot, raw) in colors where slot >= 0 && slot < keyCount {
            let hex = raw.trimmingCharacters(in: CharacterSet(charactersIn: "#")).uppercased()
            guard hex.count == 6, hex.allSatisfy({ $0.isHexDigit }) else { continue }
            result[slot] = hex
        }
        return result
    }
}
