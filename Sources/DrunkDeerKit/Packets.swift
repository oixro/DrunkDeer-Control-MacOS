import Foundation

public struct RemapSequence: Equatable, Sendable {
    public let preQuiesce: [UInt8]
    public let remap: [[UInt8]]
    public let clearRtpUpper: [UInt8]?
    public let authority: [[UInt8]]
    public let commonSwitch: [UInt8]
    public let fireAndForget: [[UInt8]]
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

    public static func remapPackets(baseMap: [UInt8], overrides: [Int: UInt8], group: UInt8) -> [[UInt8]] {
        precondition(baseMap.count == PersistedState.keyCount, "baseMap must contain 126 slots")
        var full = baseMap
        for (slot, usage) in overrides where slot >= 0 && slot < PersistedState.keyCount {
            full[slot] = usage
        }
        var packets: [[UInt8]] = []
        for packetNumber in 1...14 {
            var packet = [UInt8](repeating: 0, count: packetSize)
            packet[0] = 0xA0
            packet[1] = 0x02
            packet[2] = 0x04
            packet[3] = UInt8(packetNumber)
            packet[4] = 0x0E
            packet[5] = group
            for entry in 0..<9 {
                let slot = (packetNumber - 1) * 9 + entry
                let offset = 6 + entry * 6
                packet[offset] = UInt8(slot)
                packet[offset + 1] = 0xFC
                packet[offset + 2] = 0x00
                packet[offset + 3] = full[slot]
                packet[offset + 4] = 0x00
                packet[offset + 5] = 0x00
            }
            packet[60] = 0xA5
            packets.append(packet)
        }
        return packets
    }

    /// Empty Fn-layer packets: standard header/tail, entry region left as KeyCmd=0 (no entries).
    private static func emptyLayerPackets(group: UInt8) -> [[UInt8]] {
        (1...14).map { packetNumber in
            var packet = [UInt8](repeating: 0, count: packetSize)
            packet[0] = 0xA0
            packet[1] = 0x02
            packet[2] = 0x04
            packet[3] = UInt8(packetNumber)
            packet[4] = 0x0E
            packet[5] = group
            packet[60] = 0xA5
            return packet
        }
    }

    public static func fullRemapSequence(baseMap: [UInt8], overrides: [Int: UInt8]) -> [[UInt8]] {
        var packets = remapPackets(baseMap: baseMap, overrides: overrides, group: 1)
        packets.append(contentsOf: emptyLayerPackets(group: 2))
        packets.append(contentsOf: emptyLayerPackets(group: 3))
        return packets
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

    /// Builds the no-pairs remap stream: PreQuiesce → 42 remap packets → optional sentinel +
    /// per-override RTPAuthority pairs → final common switch → outlier toggles.
    public static func remapSequence(baseMap: [UInt8], overrides: [Int: UInt8], rt: Bool, device: DeviceSpecs) -> RemapSequence {
        let effective = overrides.filter { slot, usage in
            slot >= 0 && slot < PersistedState.keyCount && usage != 0 && baseMap[slot] != usage
        }
        let sortedSlots = effective.keys.sorted()
        var authority: [[UInt8]] = []
        for (index, slot) in sortedSlots.enumerated() {
            let number = UInt8(index + 1)
            authority.append(rtpAuthority(number))
            authority.append(rtpAuthorityDownload(number, usage: effective[slot]!))
        }
        let quiet = SwitchState(rapidTrigger: rt, turbo: device.turbo, lastWin: false, rdt: false, rtMatch: device.rtMatch)
        return RemapSequence(
            preQuiesce: commonSwitch(quiet),
            remap: fullRemapSequence(baseMap: baseMap, overrides: effective),
            clearRtpUpper: effective.isEmpty ? nil : clearRtpUpper(),
            authority: authority,
            commonSwitch: commonSwitch(device.switchState(rapidTrigger: rt)),
            fireAndForget: [lastWinReplace(device.lwReplace), autoMatchMode(device.autoMatch)]
        )
    }

    public static func ledMode(_ lighting: LightingState) -> [UInt8] {
        let effect: LightingEffect? = LightingCatalog.isValid(code: lighting.effect) ? LightingCatalog.effect(code: lighting.effect) : nil
        let mode = effect?.code ?? 0
        if mode == 0 {
            // Known-good Off packet: mode=0, speed=0, brightness=0, colour=0.
            return pad([0xAE, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00])
        }
        let brightness = min(lighting.brightness, PersistedState.maxLevel)
        let speed = min(lighting.speed, PersistedState.maxLevel)
        let color = effect?.supportsColor == true ? min(lighting.colorIndex, PersistedState.maxColorIndex) : 0
        return pad([0xAE, 0x01, 0x00, 0x00, mode, speed, brightness, color])
    }
}
