import Foundation

public struct RemapSequence: Equatable, Sendable {
    public let preQuiesce: [UInt8]
    public let remap: [[UInt8]]
    public let clearRtpUpper: [UInt8]?
    public let authority: [[UInt8]]
    public let commonSwitch: [UInt8]
    public let fireAndForget: [[UInt8]]
}

/// One 126-slot remap-table entry as sent on the wire. `keyType == 4` is the RTP (RDT/LW) pair
/// association entry: `[slot, 0xF8, rtpNumber, groupNumber, posInGroup, rtFlag]`.
public struct RemapTableEntry: Equatable, Sendable {
    public var keyCmd: UInt8
    public var keyType: UInt8
    public var keyCode: UInt8
    public var rtpNumber: UInt8
    public var groupNumber: UInt8
    public var posInGroup: UInt8
    public var rtFlag: UInt8

    public init(
        keyCmd: UInt8 = 0,
        keyType: UInt8 = 0,
        keyCode: UInt8 = 0,
        rtpNumber: UInt8 = 0,
        groupNumber: UInt8 = 0,
        posInGroup: UInt8 = 0,
        rtFlag: UInt8 = 1
    ) {
        self.keyCmd = keyCmd
        self.keyType = keyType
        self.keyCode = keyCode
        self.rtpNumber = rtpNumber
        self.groupNumber = groupNumber
        self.posInGroup = posInGroup
        self.rtFlag = rtFlag
    }
}

/// An RTP authority pair entry (`0xA7`/`0xA8`): maps `rtpNumber` to the HID usage `keyCode`.
public struct RtpAuthorityEntry: Equatable, Sendable {
    public let number: UInt8
    public let keyCode: UInt8

    public init(number: UInt8, keyCode: UInt8) {
        self.number = number
        self.keyCode = keyCode
    }
}

/// Result of applying RDT / Last Win pairs to the Default remap layer, mirroring the official
/// web driver's `qA()` + `rtpSaveToKeyboard()` legacy (non-high-precision) flow used by A75.
public struct RtpPairPlan: Equatable, Sendable {
    public let baseEntries: [RemapTableEntry]
    public let authorities: [RtpAuthorityEntry]

    public init(baseEntries: [RemapTableEntry], authorities: [RtpAuthorityEntry]) {
        self.baseEntries = baseEntries
        self.authorities = authorities
    }
}

public enum Packets {
    public static let reportID: UInt8 = 0x04
    public static let packetSize = 63

    public static func identityRequest() -> [UInt8] {
        var packet = [UInt8](repeating: 0, count: packetSize)
        packet[0] = 0xA0
        packet[1] = 0x02
        return packet
    }

    public static func commonSwitch(_ state: SwitchState) -> [UInt8] {
        var packet = [UInt8](repeating: 0, count: packetSize)
        packet[0] = 0xB5
        packet[2] = 0x1E
        packet[3] = 0x01
        packet[6] = 0x01
        packet[7] = state.turbo ? 1 : 0
        packet[8] = state.rapidTrigger ? 1 : 0
        packet[10] = (state.lastWin ? 1 : 0) | (state.rdt ? 2 : 0)
        packet[11] = state.rtMatch ? 1 : 0
        return packet
    }

    private static func quantized(_ setting: KeySetting, type: KeyPointType, precision: WirePrecision) -> UInt8 {
        let scale = precision == .legacy ? 10.0 : 100.0
        let raw = Int((settingValue(setting, type) * scale).rounded())
        switch type {
        case .actuationPoint:
            let maxRaw = precision == .legacy ? 33 : 200
            let minRaw = precision == .legacy ? 2 : 20
            return UInt8(min(max(raw, minRaw), maxRaw))
        case .downstroke, .upstroke:
            let maxRaw = precision == .legacy ? 31 : 200
            return UInt8(min(max(raw, 0), maxRaw))
        }
    }

    private enum KeyPointType: UInt8 {
        case actuationPoint = 0x01
        case downstroke = 0x04
        case upstroke = 0x05
    }

    private static func settingValue(_ setting: KeySetting, _ type: KeyPointType) -> Double {
        switch type {
        case .actuationPoint: return setting.actuationPoint
        case .downstroke: return setting.downstroke
        case .upstroke: return setting.upstroke
        }
    }

    private static func keyPointPacket(type: KeyPointType, packetNumber: Int, values: ArraySlice<UInt8>) -> [UInt8] {
        var packet = [UInt8](repeating: 0, count: packetSize)
        packet[0] = 0xB6
        packet[1] = type.rawValue
        packet[2] = 0x00
        packet[3] = UInt8(packetNumber)
        for (offset, value) in values.enumerated() where 4 + offset < packetSize {
            packet[4 + offset] = value
        }
        return packet
    }

    /// Nine packets: AP, DS, US × three packets each (59 + 59 + 8 slots).
    public static func keyPointPackets(settings: [KeySetting], precision: WirePrecision) -> [[UInt8]] {
        var normalized = Array(settings.prefix(PersistedState.keyCount))
        if normalized.count < PersistedState.keyCount {
            normalized.append(contentsOf: Array(repeating: KeySetting(), count: PersistedState.keyCount - normalized.count))
        }
        var packets: [[UInt8]] = []
        for type in [KeyPointType.actuationPoint, .downstroke, .upstroke] {
            let values = normalized.map { quantized($0, type: type, precision: precision) }
            packets.append(keyPointPacket(type: type, packetNumber: 0, values: values[0..<59]))
            packets.append(keyPointPacket(type: type, packetNumber: 1, values: values[59..<118]))
            packets.append(keyPointPacket(type: type, packetNumber: 2, values: values[118..<126]))
        }
        return packets
    }

    /// Nine key-point packets followed by the final common-switch packet.
    public static func keyPointApplySequence(settings: [KeySetting], precision: WirePrecision, rt: Bool, device: DeviceSpecs) -> [[UInt8]] {
        var packets = keyPointPackets(settings: settings, precision: precision)
        packets.append(commonSwitch(device.switchState(rapidTrigger: rt)))
        return packets
    }

    private static func pad(_ bytes: [UInt8], to size: Int = packetSize) -> [UInt8] {
        var packet = [UInt8](repeating: 0, count: size)
        for (index, value) in bytes.enumerated() where index < size { packet[index] = value }
        return packet
    }

    // MARK: Live key tracking

    public static func trackingStart() -> [UInt8] { pad([0xB6, 0x03, 0x01]) }
    public static func trackingStop() -> [UInt8] { pad([0xB6, 0x03, 0x00]) }

    // MARK: Remap tables

    /// Official modifier entries use a modifier mask in byte 2 (`keyType = 1`) rather than the
    /// HID usage in byte 3; this matches the captured A75 baseline and the official driver.
    private static let modifierMasks: [UInt8: UInt8] = [
        0xE0: 0x01, // Left Ctrl
        0xE1: 0x02, // Left Shift
        0xE2: 0x04, // Left Alt
        0xE4: 0x08, // Right Ctrl
        0xE5: 0x20, // Right Shift
        0xE6: 0x40, // Right Alt
    ]

    private static func tableEntry(from binding: RemapBinding?) -> RemapTableEntry {
        guard let binding, !binding.isEmpty else { return RemapTableEntry() }
        return RemapTableEntry(keyCmd: binding.keyCmd, keyType: binding.keyType, keyCode: binding.keyCode)
    }

    private static func writeTableEntry(_ entry: RemapTableEntry, slot: Int, at offset: Int, into packet: inout [UInt8]) {
        guard entry.keyCmd != 0 else { return }
        packet[offset] = UInt8(slot)
        switch entry.keyType {
        case 0:
            packet[offset + 1] = entry.keyCmd
            if entry.keyCmd == 0xFC, let mask = modifierMasks[entry.keyCode] {
                packet[offset + 2] = mask
                return
            }
            packet[offset + 3] = entry.keyCode
        case 1, 2:
            packet[offset + 1] = entry.keyCmd
            packet[offset + 2] = entry.keyCode
        case 3:
            packet[offset + 1] = entry.keyCmd
        case 4:
            packet[offset + 1] = 0xF8
            packet[offset + 2] = entry.rtpNumber
            packet[offset + 3] = entry.groupNumber
            packet[offset + 4] = entry.posInGroup
            packet[offset + 5] = entry.rtFlag
        default:
            packet[offset + 1] = entry.keyCmd
        }
    }

    private static func remapPackets(entries: [RemapBinding?], group: UInt8) -> [[UInt8]] {
        precondition(entries.count == PersistedState.keyCount, "remap table must contain 126 slots")
        return remapPackets(tableEntries: entries.map(tableEntry(from:)), group: group)
    }

    /// Fourteen packets for one layer; each slot occupies a fixed 6-byte cell (slots 0…8 in
    /// packet 1, etc.), matching the official `sendRemapKeyData` writer.
    public static func remapPackets(tableEntries entries: [RemapTableEntry], group: UInt8) -> [[UInt8]] {
        precondition(entries.count == PersistedState.keyCount, "remap table must contain 126 slots")
        return (1...14).map { packetNumber in
            var packet = [UInt8](repeating: 0, count: packetSize)
            packet[0] = 0xA0
            packet[1] = 0x02
            packet[2] = 0x04
            packet[3] = UInt8(packetNumber)
            packet[4] = 0x0E
            packet[5] = group
            for entryIndex in 0..<9 {
                let slot = (packetNumber - 1) * 9 + entryIndex
                writeTableEntry(entries[slot], slot: slot, at: 6 + entryIndex * 6, into: &packet)
            }
            packet[60] = 0xA5
            return packet
        }
    }

    private static func effectiveOverrides(_ overrides: [Int: RemapBinding], layer: RemapLayer) -> [Int: RemapBinding] {
        let defaults = RemapDefaults.bindings(for: layer)
        var result: [Int: RemapBinding] = [:]
        for (slot, binding) in overrides where defaults.indices.contains(slot) {
            guard !binding.isEmpty, RemapDefaults.isEditable(layer: layer, slot: slot) else { continue }
            if defaults[slot] != binding { result[slot] = binding }
        }
        return result
    }

    /// Fourteen remap packets for one layer: the layer's factory table with user overrides applied.
    public static func layerRemapPackets(layer: RemapLayer, overrides: [Int: RemapBinding]) -> [[UInt8]] {
        var entries = RemapDefaults.bindings(for: layer)
        for (slot, binding) in effectiveOverrides(overrides, layer: layer) {
            entries[slot] = binding
        }
        return remapPackets(entries: entries, group: layer.group)
    }

    public static func fullRemapSequence(
        baseOverrides: [Int: RemapBinding],
        fn1Overrides: [Int: RemapBinding] = [:],
        fn2Overrides: [Int: RemapBinding] = [:]
    ) -> [[UInt8]] {
        layerRemapPackets(layer: .base, overrides: baseOverrides)
            + layerRemapPackets(layer: .fn1, overrides: fn1Overrides)
            + layerRemapPackets(layer: .fn2, overrides: fn2Overrides)
    }

    // MARK: RDT / Last Win pairs (legacy A75 flow)

    private static func authorityCode(for binding: RemapBinding?) -> UInt8 {
        guard let binding, !binding.isEmpty else { return 0 }
        // Modifier bindings store the HID usage (0xE0…) in keyCode, which is the hotKeyCode the
        // official driver uses for RTP authority; other commands use keyCode as-is.
        return binding.keyCode
    }

    /// Mirrors the official web driver's `qA()` for A75: copies the effective Default layer and
    /// replaces pair slots with `keyType = 4` entries, producing the authority pairs to send
    /// after the 14-packet base remap and `0xAA 0x00 0x01` clear sentinel.
    public static func rtpPairPlan(
        baseOverrides: [Int: RemapBinding],
        rdtGroups: [RDTGroup],
        lwGroups: [LWGroup],
        rt: Bool
    ) -> RtpPairPlan {
        var bindings = RemapDefaults.bindings(for: .base)
        for (slot, binding) in effectiveOverrides(baseOverrides, layer: .base) {
            bindings[slot] = binding
        }
        var entries = bindings.map(tableEntry(from:))
        let rtFlag: UInt8 = rt ? 1 : 0

        struct RtpInfo {
            let number: UInt8
            let group: UInt8
            let keyCode: UInt8
        }
        var bySlot: [Int: RtpInfo] = [:]
        var order: [Int] = []
        var nextNumber: UInt8 = 1
        var nextGroup: UInt8 = 0

        // RDT: the press key becomes a type-4 entry referencing the release key's RTP slot.
        for group in rdtGroups where group.isComplete {
            guard let main = group.mainSlot, let trigger = group.triggerSlot,
                  entries.indices.contains(main), entries.indices.contains(trigger),
                  main != trigger, !RemapDefaults.protectedPhysicalSlots.contains(main),
                  !RemapDefaults.protectedPhysicalSlots.contains(trigger) else { continue }
            let info: RtpInfo
            if let existing = bySlot[trigger] {
                info = existing
            } else {
                let created = RtpInfo(number: nextNumber, group: nextGroup, keyCode: authorityCode(for: bindings[trigger]))
                nextNumber &+= 1
                nextGroup &+= 1
                bySlot[trigger] = created
                order.append(trigger)
                info = created
            }
            entries[main] = RemapTableEntry(
                keyCmd: 0xFC, keyType: 4, keyCode: 0,
                rtpNumber: info.number, groupNumber: info.group, posInGroup: 0, rtFlag: rtFlag
            )
        }

        // Last Win: both keys become type-4 entries sharing a group; each keeps its own authority.
        for group in lwGroups where group.isComplete {
            guard let first = group.firstSlot, let second = group.secondSlot,
                  first != second, entries.indices.contains(first), entries.indices.contains(second),
                  !RemapDefaults.protectedPhysicalSlots.contains(first),
                  !RemapDefaults.protectedPhysicalSlots.contains(second) else { continue }
            // The web UI rejects a key used in two pairs; skip duplicates defensively.
            guard bySlot[first] == nil, bySlot[second] == nil else { continue }
            let groupNumber = nextGroup
            nextGroup &+= 1
            let firstInfo = RtpInfo(number: nextNumber, group: groupNumber, keyCode: authorityCode(for: bindings[first]))
            nextNumber &+= 1
            let secondInfo = RtpInfo(number: nextNumber, group: groupNumber, keyCode: authorityCode(for: bindings[second]))
            nextNumber &+= 1
            bySlot[first] = firstInfo
            order.append(first)
            bySlot[second] = secondInfo
            order.append(second)
            entries[first] = RemapTableEntry(
                keyCmd: 0xFC, keyType: 4, keyCode: 0,
                rtpNumber: 0, groupNumber: groupNumber, posInGroup: 0, rtFlag: rtFlag
            )
            entries[second] = RemapTableEntry(
                keyCmd: 0xFC, keyType: 4, keyCode: 0,
                rtpNumber: 0, groupNumber: groupNumber, posInGroup: 1, rtFlag: rtFlag
            )
        }

        let authorities = order.compactMap { slot -> RtpAuthorityEntry? in
            guard let info = bySlot[slot] else { return nil }
            return RtpAuthorityEntry(number: info.number, keyCode: info.keyCode)
        }
        return RtpPairPlan(baseEntries: entries, authorities: authorities)
    }

    public static func clearRtpUpper() -> [UInt8] {
        var packet = [UInt8](repeating: 0, count: packetSize)
        packet[0] = 0xAA
        packet[1] = 0x00
        packet[2] = 0x01
        return packet
    }

    public static func rtpAuthority(_ number: UInt8) -> [UInt8] {
        pad([0xA7, number, 0x00, 0x2B, 0x01])
    }

    public static func rtpAuthorityDownload(_ number: UInt8, usage: UInt8) -> [UInt8] {
        var packet = [UInt8](repeating: 0, count: packetSize)
        packet[0] = 0xA8
        packet[1] = number
        packet[2] = 0x01
        packet[3] = 0x01
        packet[4] = 0x01
        packet[5] = 0x26
        packet[6] = 0x01
        packet[37] = 0x02
        packet[38] = usage
        packet[39] = 0x01
        packet[40] = 0x00
        packet[41] = 0x6D
        packet[42] = 0x03
        packet[43] = usage
        return packet
    }

    public static func lastWinReplace(_ enabled: Bool) -> [UInt8] {
        pad([0xFC, 0x0B, enabled ? 0x01 : 0x00])
    }

    public static func autoMatchMode(_ mode: UInt8) -> [UInt8] {
        pad([0xFD, 0x0C, mode])
    }

    /// Builds the full save stream: PreQuiesce → 42 remap packets (Default/Fn/Fn2, with RDT/LW
    /// type-4 entries in the Default layer when enabled) → optional sentinel + RTP authority
    /// pairs for RDT/LW → final common switch → outlier toggles. Plain overrides are written
    /// through the remap table only, matching the official web driver.
    public static func remapSequence(
        baseOverrides: [Int: RemapBinding],
        fn1Overrides: [Int: RemapBinding] = [:],
        fn2Overrides: [Int: RemapBinding] = [:],
        rt: Bool,
        device: DeviceSpecs,
        rdtGroups: [RDTGroup] = [],
        lwGroups: [LWGroup] = [],
        rdtEnabled: Bool? = nil,
        lwEnabled: Bool? = nil,
        lwReplace: Bool? = nil,
        turboEnabled: Bool? = nil
    ) -> RemapSequence {
        let rdt = rdtEnabled ?? device.rdt
        let lw = lwEnabled ?? device.lastWin
        let replace = lwReplace ?? device.lwReplace
        let turbo = turboEnabled ?? device.turbo
        let plan = rtpPairPlan(
            baseOverrides: baseOverrides,
            rdtGroups: rdt ? rdtGroups : [],
            lwGroups: lw ? lwGroups : [],
            rt: rt
        )
        let basePackets = remapPackets(tableEntries: plan.baseEntries, group: RemapLayer.base.group)
        let remap = basePackets
            + layerRemapPackets(layer: .fn1, overrides: fn1Overrides)
            + layerRemapPackets(layer: .fn2, overrides: fn2Overrides)

        // Plain remaps are written as the 42 remap packets alone, exactly like the official
        // web driver's `remapSaveToKeyboard`. RTP authority packets (`0xA7`/`0xA8`) and the
        // clear sentinel belong only to RDT / Last Win type-4 pairs; sending them for ordinary
        // overrides made the keyboard's remap table unreliable.
        var authority: [[UInt8]] = []
        for entry in plan.authorities {
            authority.append(rtpAuthority(entry.number))
            authority.append(rtpAuthorityDownload(entry.number, usage: entry.keyCode))
        }
        let rtpActive = rdt || lw || device.rdt || device.lastWin || !plan.authorities.isEmpty
        let quiet = SwitchState(rapidTrigger: rt, turbo: turbo, lastWin: false, rdt: false, rtMatch: device.rtMatch)
        let target = SwitchState(rapidTrigger: rt, turbo: turbo, lastWin: lw, rdt: rdt, rtMatch: device.rtMatch)
        return RemapSequence(
            preQuiesce: commonSwitch(quiet),
            remap: remap,
            clearRtpUpper: rtpActive ? clearRtpUpper() : nil,
            authority: authority,
            commonSwitch: commonSwitch(target),
            fireAndForget: [lastWinReplace(replace), autoMatchMode(device.autoMatch)]
        )
    }

    // MARK: Lighting

    public static func ledMode(_ lighting: LightingState) -> [UInt8] {
        let effect: LightingEffect? = LightingCatalog.isValid(code: lighting.effect) ? LightingCatalog.effect(code: lighting.effect) : nil
        let mode = effect?.code ?? 0
        if mode == 0 {
            // Known-good Off packet: mode=0, speed=0, brightness=0, colour=0.
            return pad([0xAE, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00])
        }
        let brightness = min(lighting.brightness, PersistedState.maxLevel)
        let speed = min(lighting.speed, PersistedState.maxLevel)
        // UI/state palette slots 0…6 (Red…White); the firmware expects wire values 1…7
        // (A75 palette 0 is the unknown/unused slot). Sending the raw 0…6 shifted every colour
        // one step, so the previous palette entry was displayed on the keyboard.
        let color = effect?.supportsColor == true ? min(lighting.colorIndex, PersistedState.maxColorIndex) + 1 : 0
        return pad([0xAE, 0x01, 0x00, 0x00, mode, speed, brightness, color])
    }

    /// Visual-layout key value used by the custom-light packets: the A75 web layout assigns
    /// End to 99, while the remap table uses slot 100 for the same key.
    public static func customLightingKeyValue(forSlot slot: Int) -> UInt8 {
        UInt8(clamping: slot == 100 ? 99 : slot)
    }

    private static func parseHexRGB(_ hex: String) -> (UInt8, UInt8, UInt8)? {
        let cleaned = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")).uppercased()
        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else { return nil }
        return (UInt8((value >> 16) & 0xFF), UInt8((value >> 8) & 0xFF), UInt8(value & 0xFF))
    }

    /// Builds one «Своя подсветка» packet from at most 13 `[128+slot, R, G, B]` entries.
    private static func customLightingPacket(entries: [[UInt8]], brightness: UInt8) -> [UInt8] {
        let level = min(brightness, PersistedState.maxLevel)
        var packet = [UInt8](repeating: 0, count: packetSize)
        packet[0] = 0xAE
        packet[1] = 0x01
        packet[2] = 0x00
        packet[3] = 0x00
        packet[4] = LightingCatalog.customLightingCode
        packet[5] = 0x06
        packet[6] = level
        packet[7] = 0xFF
        let chunk = entries.prefix(13)
        for (offset, entry) in chunk.enumerated() {
            let base = 8 + offset * 4
            packet[base] = entry[0]
            packet[base + 1] = entry[1]
            packet[base + 2] = entry[2]
            packet[base + 3] = entry[3]
        }
        let terminator = 8 + chunk.count * 4
        if terminator < packetSize {
            packet[terminator] = 0xFF
        }
        return packet
    }

    /// Mode-select packet that makes «Своя подсветка» (wire code 19) the keyboard's current
    /// lighting mode: `AE 01 00 00 13 00 <brightness> 00` (speed 0, colour 0). Sent once before
    /// the 7 colour packets: without it the keyboard keeps its previously saved preset mode
    /// (for example a cycling effect) and briefly falls back to it over the host-driven frames —
    /// the whole-keyboard orange/red flash seen while the equalizer was running.
    public static func customLightingModeSelect(brightness: UInt8) -> [UInt8] {
        ledMode(LightingState(
            effect: LightingCatalog.customLightingCode,
            colorIndex: 0,
            brightness: brightness,
            speed: 0
        ))
    }

    /// «Своя подсветка» (custom light, wire code 19): 7 packets of 13 keys × `[128+slot, R, G, B]`
    /// in visual keyboard order, each packet terminated by 0xFF. Mirrors the official
    /// `buildPkt_custom_led_mode_select` + `sendTurboLedModeData` path for A75.
    public static func customLightingPackets(colors: [Int: String], brightness: UInt8) -> [[UInt8]] {
        var entries: [[UInt8]] = []
        entries.reserveCapacity(KeyboardLayout.flat.count)
        for key in KeyboardLayout.flat {
            let value = 128 &+ customLightingKeyValue(forSlot: key.slot)
            let rgb = colors[key.slot].flatMap(parseHexRGB) ?? (0, 0, 0)
            entries.append([value, rgb.0, rgb.1, rgb.2])
        }
        var packets: [[UInt8]] = []
        let perPacket = 13
        var index = 0
        while index < entries.count {
            let chunk = Array(entries[index..<min(index + perPacket, entries.count)])
            packets.append(customLightingPacket(entries: chunk, brightness: brightness))
            index += perPacket
        }
        return packets
    }

    /// Incremental «Своя подсветка» update: packets carry only the keys whose colour changed
    /// (up to 12 entries each, in visual keyboard order). The keyboard updates the listed keys
    /// in place, so one level step of the volume/brightness indicator needs 1–2 packets instead
    /// of 7 and does not blank the whole keyboard on every step.
    ///
    /// 12, not 13 entries per packet: the A75 firmware briefly falls back to its stored preset
    /// effect (the orange/red flash over the equalizer) when a full 13-entry colour packet is
    /// followed a few milliseconds later by a small packet — the leftover 1–5 keys of a frame
    /// with 14+ changed keys. Up to 12 entries the keyboard stayed clean for every follow-up
    /// packet size (12+1 … 12+12 measured 0 glitches; 13+1/2/5 glitched dozens of times per
    /// minute).
    public static func customLightingChangePackets(changes: [Int: String], brightness: UInt8) -> [[UInt8]] {
        var entries: [[UInt8]] = []
        entries.reserveCapacity(changes.count)
        for key in KeyboardLayout.flat {
            guard let hex = changes[key.slot], let rgb = parseHexRGB(hex) else { continue }
            let value = 128 &+ customLightingKeyValue(forSlot: key.slot)
            entries.append([value, rgb.0, rgb.1, rgb.2])
        }
        var packets: [[UInt8]] = []
        let perPacket = 12
        var index = 0
        while index < entries.count {
            let chunk = Array(entries[index..<min(index + perPacket, entries.count)])
            packets.append(customLightingPacket(entries: chunk, brightness: brightness))
            index += perPacket
        }
        return packets
    }
}
