import Foundation
import Testing
@testable import DrunkDeerKit

private func makeSpecs(patch: [(Int, UInt8)] = []) -> DeviceSpecs {
    var report = [UInt8](repeating: 0, count: 64)
    let base: [UInt8] = [0x04, 0xA0, 0x02, 0x00, 0x01, 0x0B, 0x04, 0x01, 0x21]
    report.replaceSubrange(0..<base.count, with: base)
    for (index, value) in patch { report[index + 1] = value } // protocol offsets exclude report ID
    return DeviceSpecs(report: report)!
}

private func allKeys(_ setting: KeySetting) -> [KeySetting] {
    Array(repeating: setting, count: 126)
}

private func entry(_ packets: [[UInt8]], slot: Int) -> [UInt8] {
    let packet = packets[slot / 9]
    let offset = 6 + (slot % 9) * 6
    return Array(packet[offset..<(offset + 6)])
}

@Suite struct PacketsTests {
    @Test func identityRequest() {
        let packet = Packets.identityRequest()
        #expect(packet.count == 63)
        #expect(Array(packet.prefix(2)) == [0xA0, 0x02])
        #expect(packet.dropFirst(2).allSatisfy { $0 == 0 })
    }

    @Test func commonSwitch() {
        let all = Packets.commonSwitch(SwitchState(rapidTrigger: true, turbo: true, lastWin: true, rdt: true, rtMatch: true))
        #expect(all.count == 63)
        #expect(Array(all.prefix(12)) == [0xB5, 0x00, 0x1E, 0x01, 0x00, 0x00, 0x01, 0x01, 0x01, 0x00, 0x03, 0x01])
        #expect(all.dropFirst(12).allSatisfy { $0 == 0 })

        let rtOnly = Packets.commonSwitch(SwitchState(rapidTrigger: true))
        #expect(Array(rtOnly.prefix(12)) == [0xB5, 0x00, 0x1E, 0x01, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00, 0x00])
        #expect(Packets.commonSwitch(SwitchState(lastWin: true))[10] == 0x01)
        #expect(Packets.commonSwitch(SwitchState(rdt: true))[10] == 0x02)
        #expect(Packets.commonSwitch(SwitchState())[10] == 0x00)
    }

    @Test func keyTrackingRequests() {
        #expect(Array(Packets.trackingStart().prefix(4)) == [0xB6, 0x03, 0x01, 0x00])
        #expect(Array(Packets.trackingStop().prefix(4)) == [0xB6, 0x03, 0x00, 0x00])
        #expect(Packets.trackingStart().count == 63)
        #expect(Packets.trackingStart().dropFirst(3).allSatisfy { $0 == 0 })
        #expect(Packets.trackingStop().dropFirst(3).allSatisfy { $0 == 0 })
    }

    @Test func legacyKeyPoints() {
        let packets = Packets.keyPointPackets(settings: allKeys(KeySetting(actuationPoint: 2.0, downstroke: 0.2, upstroke: 0.2)), precision: .legacy)
        #expect(packets.count == 9)
        #expect(packets.allSatisfy { $0.count == 63 })
        #expect(Array(packets[0].prefix(4)) == [0xB6, 0x01, 0x00, 0x00])
        #expect(Array(packets[0].dropFirst(4)) == Array(repeating: UInt8(20), count: 59))
        #expect(Array(packets[1].prefix(4)) == [0xB6, 0x01, 0x00, 0x01])
        #expect(Array(packets[1].dropFirst(4)) == Array(repeating: UInt8(20), count: 59))
        #expect(Array(packets[2].prefix(4)) == [0xB6, 0x01, 0x00, 0x02])
        #expect(Array(packets[2][4..<12]) == Array(repeating: UInt8(20), count: 8))
        #expect(packets[2][12..<63].allSatisfy { $0 == 0 })
        #expect(packets[3][1] == 0x04)
        #expect(packets[3][4] == 2)
        #expect(packets[6][1] == 0x05)
        #expect(packets[8][1] == 0x05)
        #expect(packets[8][11] == 2)
        #expect(packets[8][12] == 0)

        let low = Packets.keyPointPackets(settings: allKeys(KeySetting(actuationPoint: 0.0, downstroke: -1.0, upstroke: 9.0)), precision: .legacy)
        #expect(low[0][4] == 2)
        #expect(low[3][4] == 0)
        #expect(low[6][4] == 31)

        let high = Packets.keyPointPackets(settings: allKeys(KeySetting(actuationPoint: 9.0, downstroke: 9.0, upstroke: 9.0)), precision: .legacy)
        #expect(high[0][4] == 33)
        #expect(high[3][4] == 31)
        #expect(high[6][4] == 31)

        let rounding = Packets.keyPointPackets(settings: allKeys(KeySetting(actuationPoint: 0.26, downstroke: 0, upstroke: 0)), precision: .legacy)
        #expect(rounding[0][4] == 3)
    }

    @Test func oldHighPrecKeyPoints() {
        let packets = Packets.keyPointPackets(settings: allKeys(KeySetting(actuationPoint: 1.23, downstroke: 0.2, upstroke: 0.2)), precision: .oldHighPrec)
        #expect(Array(packets[0].dropFirst(4)) == Array(repeating: UInt8(123), count: 59))
        #expect(Array(packets[1].dropFirst(4)) == Array(repeating: UInt8(123), count: 59))
        #expect(Array(packets[2][4..<12]) == Array(repeating: UInt8(123), count: 8))
        #expect(packets[2][12..<63].allSatisfy { $0 == 0 })
        #expect(packets[3][4] == 20)
        #expect(packets[6][4] == 20)

        let high = Packets.keyPointPackets(settings: allKeys(KeySetting(actuationPoint: 5.0, downstroke: 5.0, upstroke: 5.0)), precision: .oldHighPrec)
        #expect(high[0][4] == 200)
        #expect(high[3][4] == 200)
        #expect(high[6][4] == 200)

        let low = Packets.keyPointPackets(settings: allKeys(KeySetting(actuationPoint: 0.0, downstroke: -1.0, upstroke: 5.0)), precision: .oldHighPrec)
        #expect(low[0][4] == 20)
        #expect(low[3][4] == 0)
        #expect(low[6][4] == 200)
    }

    @Test func keyPointApplySequence() {
        let specs = makeSpecs(patch: [(15, 1), (30, 1), (19, 1)]) // turbo + rtMatch + LW
        let seq = Packets.keyPointApplySequence(settings: allKeys(KeySetting()), precision: specs.precision, rt: true, device: specs)
        #expect(seq.count == 10)
        #expect(seq.prefix(9).map { $0[1] } == [0x01, 0x01, 0x01, 0x04, 0x04, 0x04, 0x05, 0x05, 0x05])
        #expect(seq.prefix(9).allSatisfy { $0[0] == 0xB6 })
        let cs = seq[9]
        #expect(cs[0] == 0xB5)
        #expect(cs[7] == 1)   // turbo preserved
        #expect(cs[8] == 1)   // RT as requested
        #expect(cs[10] == 1)  // LW preserved
        #expect(cs[11] == 1)  // RTMatch preserved
    }

    @Test func baseRemapPacketsMatchOfficialFactoryTable() {
        let packets = Packets.layerRemapPackets(layer: .base, overrides: [63: .hid(0x29), 64: .hid(0x05)])
        #expect(packets.count == 14)
        let p0 = packets[0]
        #expect(p0.count == 63)
        #expect(Array(p0.prefix(6)) == [0xA0, 0x02, 0x04, 0x01, 0x0E, 0x01])
        #expect(p0[60] == 0xA5)
        #expect(p0[61] == 0 && p0[62] == 0)
        #expect(entry(packets, slot: 0) == [0, 0xFC, 0, 0x29, 0, 0])   // Esc
        #expect(entry(packets, slot: 1) == [0, 0, 0, 0, 0, 0])        // hidden slot stays empty
        #expect(entry(packets, slot: 2) == [2, 0xFC, 0, 0x3A, 0, 0])   // F1
        #expect(entry(packets, slot: 14) == [14, 0xFC, 0, 0x4C, 0, 0]) // Del
        #expect(entry(packets, slot: 15) == [0, 0, 0, 0, 0, 0])
        #expect(entry(packets, slot: 36) == [36, 0xFC, 0, 0x4A, 0, 0]) // Home
        #expect(entry(packets, slot: 56) == [56, 0xFC, 0, 0, 0, 0])    // official explicit FC-00 slot
        #expect(entry(packets, slot: 57) == [57, 0xFC, 0, 0x4B, 0, 0]) // PgUp
        #expect(entry(packets, slot: 63) == [63, 0xFC, 0, 0x29, 0, 0]) // Caps -> Esc
        #expect(entry(packets, slot: 64) == [64, 0xFC, 0, 0x05, 0, 0]) // A -> B
        #expect(entry(packets, slot: 65) == [65, 0xFC, 0, 0x16, 0, 0]) // S default
        #expect(entry(packets, slot: 84) == [84, 0xFC, 0x02, 0, 0, 0]) // LShift mask
        #expect(entry(packets, slot: 97) == [97, 0xFC, 0x20, 0, 0, 0]) // RShift mask
        #expect(entry(packets, slot: 105) == [105, 0xFC, 0x01, 0, 0, 0]) // LCtrl mask
        #expect(entry(packets, slot: 106) == [106, 0xFC, 0, 0xE3, 0, 0]) // LWin plain usage
        #expect(entry(packets, slot: 107) == [107, 0xFC, 0x04, 0, 0, 0]) // LAlt mask
        #expect(entry(packets, slot: 115) == [115, 0xFC, 0x40, 0, 0, 0]) // RAlt mask
        #expect(entry(packets, slot: 116) == [116, 0xFF, 0, 0, 0, 0])   // Fn special entry
        #expect(entry(packets, slot: 117) == [117, 0xFE, 0, 0, 0, 0])   // Fn2 special entry
    }

    @Test func fnLayersKeepFactoryDefaultsAndEncodeFunctionKinds() {
        let fn1 = Packets.layerRemapPackets(layer: .fn1, overrides: [
            64: .media(0x90),   // Volume +
            65: .lighting(7),   // Speed +
            66: .hid(0x29),     // Esc
        ])
        #expect(fn1.count == 14)
        #expect(fn1.allSatisfy { $0[5] == 2 && $0[60] == 0xA5 })
        #expect(entry(fn1, slot: 63) == [0, 0, 0, 0, 0, 0])
        #expect(entry(fn1, slot: 64) == [64, 0x90, 0, 0, 0, 0])       // media: command-only
        #expect(entry(fn1, slot: 65) == [65, 0xFB, 0x07, 0, 0, 0])    // lighting: FB + code
        #expect(entry(fn1, slot: 66) == [66, 0xFC, 0, 0x29, 0, 0])    // plain HID
        #expect(entry(fn1, slot: 67) == [0, 0, 0, 0, 0, 0])

        // Default Fn2 layer carries the five factory lighting shortcuts.
        let fn2Defaults = Packets.layerRemapPackets(layer: .fn2, overrides: [:])
        #expect(fn2Defaults.allSatisfy { $0[5] == 3 })
        #expect(entry(fn2Defaults, slot: 42) == [42, 0xFB, 0x09, 0, 0, 0])
        #expect(entry(fn2Defaults, slot: 98) == [98, 0xFB, 0x04, 0, 0, 0])
        #expect(entry(fn2Defaults, slot: 119) == [119, 0xFB, 0x02, 0, 0, 0])
        #expect(entry(fn2Defaults, slot: 120) == [120, 0xFB, 0x05, 0, 0, 0])
        #expect(entry(fn2Defaults, slot: 121) == [121, 0xFB, 0x01, 0, 0, 0])
        #expect(entry(fn2Defaults, slot: 64) == [0, 0, 0, 0, 0, 0])

        let fn2Edited = Packets.layerRemapPackets(layer: .fn2, overrides: [
            42: .lighting(12),   // override factory shortcut
            64: .mouse(0xB0),    // left click
            0: .hid(0x29),       // protected Fn2+Esc slot: ignored
            44: .hid(0x04),      // protected Fn2+W slot: ignored
            92: .hid(0x10),      // protected Fn2+M slot: ignored
            116: .hid(0x29),     // Fn key: ignored on every layer
        ])
        #expect(entry(fn2Edited, slot: 42) == [42, 0xFB, 0x0C, 0, 0, 0])
        #expect(entry(fn2Edited, slot: 64) == [64, 0xB0, 0, 0, 0, 0])
        #expect(entry(fn2Edited, slot: 0) == [0, 0, 0, 0, 0, 0])
        #expect(entry(fn2Edited, slot: 44) == [0, 0, 0, 0, 0, 0])
        #expect(entry(fn2Edited, slot: 92) == [0, 0, 0, 0, 0, 0])
        #expect(entry(fn2Edited, slot: 116) == [0, 0, 0, 0, 0, 0])
        #expect(entry(fn2Edited, slot: 98) == [98, 0xFB, 0x04, 0, 0, 0]) // untouched factory binding
    }

    @Test func fullRemapSequence() {
        let seq = Packets.fullRemapSequence(baseOverrides: [63: .hid(0x29)], fn1Overrides: [64: .hid(0x1E)], fn2Overrides: [:])
        #expect(seq.count == 42)
        #expect(seq.filter { $0[5] == 1 }.count == 14)
        #expect(seq.filter { $0[5] == 2 }.count == 14)
        #expect(seq.filter { $0[5] == 3 }.count == 14)
        #expect(seq.allSatisfy { $0[60] == 0xA5 && $0[61] == 0 && $0[62] == 0 })
        let base = Array(seq[0..<14])
        let fn1 = Array(seq[14..<28])
        let fn2 = Array(seq[28..<42])
        #expect(entry(base, slot: 63) == [63, 0xFC, 0, 0x29, 0, 0])
        #expect(entry(fn1, slot: 64) == [64, 0xFC, 0, 0x1E, 0, 0])
        #expect(entry(fn1, slot: 63) == [0, 0, 0, 0, 0, 0])
        #expect(entry(fn2, slot: 42) == [42, 0xFB, 0x09, 0, 0, 0])
    }

    @Test func remapSequenceWithOverrides() {
        let specs = makeSpecs(patch: [(15, 1), (18, 0), (19, 1), (30, 1), (31, 0x2A), (32, 1)])
        let overrides: [Int: RemapBinding] = [63: .hid(0x29), 64: .hid(0x05), 65: .hid(0x16)] // 65 equals default S -> ineffective
        let seq = Packets.remapSequence(baseOverrides: overrides, fn1Overrides: [64: .hid(0x1E)], rt: true, device: specs)

        #expect(seq.preQuiesce[0] == 0xB5)
        #expect(seq.preQuiesce[7] == 1)
        #expect(seq.preQuiesce[8] == 1)
        #expect(seq.preQuiesce[10] == 0)
        #expect(seq.preQuiesce[11] == 1)
        #expect(seq.remap.count == 42)
        // Plain remaps carry no authority packets. The device has Last Win enabled in these
        // specs, so the legacy RTP clear sentinel is still included.
        #expect(seq.clearRtpUpper == Packets.clearRtpUpper())
        #expect(seq.authority.isEmpty)
        let base = Array(seq.remap[0..<14])
        #expect(entry(base, slot: 63) == [63, 0xFC, 0, 0x29, 0, 0])
        #expect(entry(base, slot: 64) == [64, 0xFC, 0, 0x05, 0, 0])
        #expect(entry(base, slot: 65) == [65, 0xFC, 0, 0x16, 0, 0])
        let fn1 = Array(seq.remap[14..<28])
        #expect(entry(fn1, slot: 64) == [64, 0xFC, 0, 0x1E, 0, 0])

        #expect(seq.commonSwitch[0] == 0xB5)
        #expect(seq.commonSwitch[8] == 1)
        #expect(seq.commonSwitch[10] == 1) // LW preserved, RDT not set
        #expect(seq.fireAndForget.count == 2)
        #expect(Array(seq.fireAndForget[0].prefix(3)) == [0xFC, 0x0B, 0x01])
        #expect(Array(seq.fireAndForget[1].prefix(3)) == [0xFD, 0x0C, 0x2A])
    }

    @Test func remapSequenceIgnoresProtectedLayerOverrides() {
        let specs = makeSpecs()
        let seq = Packets.remapSequence(
            baseOverrides: [116: .hid(0x29)],
            fn2Overrides: [0: .hid(0x29), 98: .media(0x90)],
            rt: false,
            device: specs
        )
        // Only the editable Fn2 slot 98 override is effective; plain overrides need no
        // RTP authority packets.
        #expect(seq.authority.isEmpty)
        #expect(seq.clearRtpUpper == nil)
        let fn2 = Array(seq.remap[28..<42])
        #expect(entry(fn2, slot: 98) == [98, 0x90, 0, 0, 0, 0])
        #expect(entry(fn2, slot: 0) == [0, 0, 0, 0, 0, 0])
    }

    @Test func plainOverridesUseOnlyThe42RemapPackets() {
        let specs = makeSpecs(patch: [(15, 0), (16, 0), (18, 0), (19, 0)])
        let seq = Packets.remapSequence(
            baseOverrides: [106: .hid(226), 107: .hid(227), 115: .hid(70)],
            fn1Overrides: [92: RemapBinding(keyCmd: 0x92, keyType: 0x03, keyCode: 0x92)],
            rt: false,
            device: specs,
            rdtEnabled: false,
            lwEnabled: false
        )
        #expect(seq.remap.count == 42)
        #expect(seq.authority.isEmpty)
        #expect(seq.clearRtpUpper == nil)
        let base = Array(seq.remap[0..<14])
        // Left Alt is serialized with its modifier mask in byte 2 (official A75 layout).
        #expect(entry(base, slot: 106) == [106, 0xFC, 0x04, 0, 0, 0])
        #expect(entry(base, slot: 107) == [107, 0xFC, 0, 0xE3, 0, 0])
        #expect(entry(base, slot: 115) == [115, 0xFC, 0, 0x46, 0, 0])
    }

    @Test func remapSequenceWithoutOverrides() {
        let specs = makeSpecs()
        let seq = Packets.remapSequence(baseOverrides: [:], rt: false, device: specs)
        #expect(seq.clearRtpUpper == nil)
        #expect(seq.authority.isEmpty)
        #expect(seq.remap.count == 42)
        #expect(seq.commonSwitch[8] == 0)
        #expect(Array(seq.fireAndForget[0].prefix(3)) == [0xFC, 0x0B, 0x00])
        #expect(Array(seq.fireAndForget[1].prefix(3)) == [0xFD, 0x0C, 0x00])
    }

    @Test func rtpPairPlanRDTMatchesOfficialLegacyFlow() {
        // W (44) pressed, Q (43) released: W becomes a type-4 entry pointing at Q's RTP slot.
        let plan = Packets.rtpPairPlan(
            baseOverrides: [:],
            rdtGroups: [RDTGroup(mainSlot: 44, triggerSlot: 43)],
            lwGroups: [],
            rt: true
        )
        let w = plan.baseEntries[44]
        #expect(w.keyCmd == 0xFC && w.keyType == 4)
        #expect(w.rtpNumber == 1 && w.groupNumber == 0 && w.posInGroup == 0 && w.rtFlag == 1)
        // Q keeps its normal HID entry in the remap table.
        #expect(plan.baseEntries[43].keyType == 0)
        #expect(plan.baseEntries[43].keyCode == 0x14)
        #expect(plan.authorities == [RtpAuthorityEntry(number: 1, keyCode: 0x14)])

        let packets = Packets.remapPackets(tableEntries: plan.baseEntries, group: 1)
        #expect(entry(packets, slot: 44) == [44, 0xF8, 0x01, 0x00, 0x00, 0x01])
        #expect(entry(packets, slot: 43) == [43, 0xFC, 0, 0x14, 0, 0])

        // Incomplete groups and protected Fn/Fn2 slots are ignored.
        let ignored = Packets.rtpPairPlan(
            baseOverrides: [:],
            rdtGroups: [RDTGroup(mainSlot: 44, triggerSlot: nil), RDTGroup(mainSlot: 116, triggerSlot: 43)],
            lwGroups: [],
            rt: true
        )
        #expect(ignored.authorities.isEmpty)
        #expect(ignored.baseEntries[44].keyType == 0)
    }

    @Test func rtpPairPlanLastWinMatchesOfficialLegacyFlow() {
        // A (64) + D (66): both become type-4 entries of group 0; each keeps its own authority.
        let plan = Packets.rtpPairPlan(
            baseOverrides: [64: .hid(0x05)], // A remapped to B: authority uses the effective code
            rdtGroups: [],
            lwGroups: [LWGroup(firstSlot: 64, secondSlot: 66), LWGroup(firstSlot: 44, secondSlot: 65)],
            rt: true
        )
        let a = plan.baseEntries[64]
        let d = plan.baseEntries[66]
        #expect(a.keyType == 4 && a.rtpNumber == 0 && a.groupNumber == 0 && a.posInGroup == 0 && a.rtFlag == 1)
        #expect(d.keyType == 4 && d.rtpNumber == 0 && d.groupNumber == 0 && d.posInGroup == 1 && d.rtFlag == 1)
        let w = plan.baseEntries[44]
        let s = plan.baseEntries[65]
        #expect(w.groupNumber == 1 && w.posInGroup == 0)
        #expect(s.groupNumber == 1 && s.posInGroup == 1)
        #expect(plan.authorities == [
            RtpAuthorityEntry(number: 1, keyCode: 0x05), // A's effective binding
            RtpAuthorityEntry(number: 2, keyCode: 0x07), // D
            RtpAuthorityEntry(number: 3, keyCode: 0x1A), // W
            RtpAuthorityEntry(number: 4, keyCode: 0x16), // S
        ])
        let packets = Packets.remapPackets(tableEntries: plan.baseEntries, group: 1)
        #expect(entry(packets, slot: 64) == [64, 0xF8, 0x00, 0x00, 0x00, 0x01])
        #expect(entry(packets, slot: 66) == [66, 0xF8, 0x00, 0x00, 0x01, 0x01])
        #expect(entry(packets, slot: 44) == [44, 0xF8, 0x00, 0x01, 0x00, 0x01])

        // Duplicate keys across pairs are skipped defensively.
        let duplicate = Packets.rtpPairPlan(
            baseOverrides: [:],
            rdtGroups: [],
            lwGroups: [LWGroup(firstSlot: 64, secondSlot: 66), LWGroup(firstSlot: 64, secondSlot: 65)],
            rt: true
        )
        #expect(duplicate.authorities.count == 2)
        #expect(duplicate.baseEntries[65].keyType == 0)
    }

    @Test func remapSequenceWithRtpPairsAndOverrides() {
        let specs = makeSpecs(patch: [(15, 0), (18, 0), (19, 0)])
        let seq = Packets.remapSequence(
            baseOverrides: [63: .hid(0x29)],
            rt: true,
            device: specs,
            rdtGroups: [RDTGroup(mainSlot: 44, triggerSlot: 43)],
            lwGroups: [],
            rdtEnabled: true,
            lwEnabled: false,
            lwReplace: false
        )
        #expect(seq.remap.count == 42)
        let base = Array(seq.remap[0..<14])
        #expect(entry(base, slot: 44) == [44, 0xF8, 0x01, 0x00, 0x00, 0x01])
        #expect(entry(base, slot: 63) == [63, 0xFC, 0, 0x29, 0, 0])
        #expect(seq.clearRtpUpper == Packets.clearRtpUpper())
        // Authority only for the RTP pair (number 1, Q=0x14); the plain Esc override is
        // written through the remap table and gets no authority packet.
        #expect(seq.authority.count == 2)
        #expect(Array(seq.authority[0].prefix(2)) == [0xA7, 1])
        #expect(seq.authority[1][0] == 0xA8 && seq.authority[1][1] == 1 && seq.authority[1][38] == 0x14)
        #expect(seq.commonSwitch[8] == 1)
        #expect(seq.commonSwitch[10] == 2) // RDT only
        #expect(Array(seq.fireAndForget[0].prefix(3)) == [0xFC, 0x0B, 0x00])

        // Disabling RDT leaves no type-4 entries and no RTP authorities.
        let plain = Packets.remapSequence(
            baseOverrides: [63: .hid(0x29)],
            rt: true,
            device: specs,
            rdtGroups: [RDTGroup(mainSlot: 44, triggerSlot: 43)],
            lwGroups: [],
            rdtEnabled: false,
            lwEnabled: false,
            lwReplace: false
        )
        #expect(entry(Array(plain.remap[0..<14]), slot: 44) == [44, 0xFC, 0, 0x1A, 0, 0])
        #expect(plain.authority.isEmpty)
        #expect(plain.clearRtpUpper == nil)
        #expect(plain.commonSwitch[10] == 0)
    }

    @Test func customLightingPacketsMatchOfficialA75Layout() {
        let colors: [Int: String] = [
            0: "FF0000",   // Esc
            100: "00FF00", // End (visual layout value 99)
            121: "0000FF", // Right arrow
        ]
        let packets = Packets.customLightingPackets(colors: colors, brightness: 7)
        #expect(packets.count == 7)
        #expect(packets.allSatisfy { $0.count == 63 })
        let first = packets[0]
        #expect(Array(first.prefix(8)) == [0xAE, 0x01, 0x00, 0x00, 19, 0x06, 7, 0xFF])
        // Esc is the first visual key: [128 + 0, FF, 00, 00].
        #expect(Array(first[8..<12]) == [128, 0xFF, 0x00, 0x00])
        // F1 (slot 2) is the second key with no colour: [128 + 2, 0, 0, 0].
        #expect(Array(first[12..<16]) == [130, 0, 0, 0])
        // 13 keys per packet, terminator at 8 + 13 * 4 = 60.
        #expect(first[60] == 0xFF)
        #expect(first[61] == 0 && first[62] == 0)

        // Last packet holds 4 keys (Fn2, Left, Down, Right); Right has the blue colour.
        let last = packets[6]
        #expect(Array(last[8..<12]) == [128 + 117, 0, 0, 0])
        #expect(Array(last[12..<16]) == [128 + 119, 0, 0, 0])
        #expect(Array(last[16..<20]) == [128 + 120, 0, 0, 0])
        #expect(Array(last[20..<24]) == [128 + 121, 0x00, 0x00, 0xFF])
        #expect(last[24] == 0xFF)
        #expect(last[25] == 0)

        // End (slot 100, visual key index 71) is in packet 6 (0-based 5), entry index 6 (71 - 65).
        // Its LED value is 99 (not the remap slot 100) and the green colour is included.
        let endOffset = 8 + 6 * 4
        #expect(Array(packets[5][endOffset..<(endOffset + 4)]) == [128 + 99, 0x00, 0xFF, 0x00])

        // Brightness is clamped to 0…9; invalid colours fall back to black.
        let clamped = Packets.customLightingPackets(colors: [0: "zzzzzz"], brightness: 99)
        #expect(clamped[0][6] == 9)
        #expect(Array(clamped[0][8..<12]) == [128, 0, 0, 0])
    }

    @Test func customLightingChangePacketsCarryOnlyChangedKeys() {
        // Three keys from different official chunks fit into one incremental packet.
        let changes: [Int: String] = [121: "0000FF", 0: "FF0000", 100: "00FF00"]
        let packets = Packets.customLightingChangePackets(changes: changes, brightness: 7)
        #expect(packets.count == 1)
        let packet = packets[0]
        #expect(packet.count == 63)
        #expect(Array(packet.prefix(8)) == [0xAE, 0x01, 0x00, 0x00, 19, 0x06, 7, 0xFF])
        // Entries follow visual keyboard order: Esc, End (LED value 99), Right arrow.
        #expect(Array(packet[8..<12]) == [128, 0xFF, 0x00, 0x00])
        #expect(Array(packet[12..<16]) == [128 + 99, 0x00, 0xFF, 0x00])
        #expect(Array(packet[16..<20]) == [128 + 121, 0x00, 0x00, 0xFF])
        #expect(packet[20] == 0xFF)
        #expect(packet[21..<63].allSatisfy { $0 == 0 })

        // Black entries are real changes (the key turns off), not omissions.
        let off = Packets.customLightingChangePackets(changes: [64: "000000"], brightness: 5)
        #expect(off.count == 1)
        #expect(Array(off[0][8..<12]) == [128 + 64, 0, 0, 0])
        #expect(off[0][12] == 0xFF)

        // More than 12 changed keys spill into another packet; invalid input is skipped.
        var many: [Int: String] = [:]
        for key in KeyboardLayout.flat.prefix(14) { many[key.slot] = "FFFFFF" }
        many[999] = "FF0000"
        many[65] = "zzzzzz"
        let spill = Packets.customLightingChangePackets(changes: many, brightness: 99)
        #expect(spill.count == 2)
        #expect(spill[0][6] == 9)
        #expect(spill[0][56] == 0xFF) // 8 header bytes + 12 entries × 4 bytes
        #expect(spill[1][8] == 128 &+ Packets.customLightingKeyValue(forSlot: KeyboardLayout.flat[12].slot))
        #expect(spill[1][12] == 128 &+ Packets.customLightingKeyValue(forSlot: KeyboardLayout.flat[13].slot))
        #expect(spill[1][16] == 0xFF)
        #expect(spill[1][17..<63].allSatisfy { $0 == 0 })

        #expect(Packets.customLightingChangePackets(changes: [:], brightness: 5).isEmpty)
    }

    @Test func customLightingChangePacketsChunkTwelve() {
        // 25 changed keys → 12 + 12 + 1 entries. No packet is a full 13-entry colour packet:
        // a 13-entry packet followed closely by a small one makes the A75 firmware show its
        // stored preset effect for a frame (the orange/red equalizer flash).
        var changes: [Int: String] = [:]
        for key in KeyboardLayout.flat.prefix(25) { changes[key.slot] = "112233" }
        let packets = Packets.customLightingChangePackets(changes: changes, brightness: 7)
        #expect(packets.count == 3)
        let counts = packets.map { packet -> Int in
            var n = 0
            while n < 13, packet[8 + n * 4] != 0xFF { n += 1 }
            return n
        }
        #expect(counts == [12, 12, 1])
        #expect(packets[0][56] == 0xFF)
        #expect(packets[1][56] == 0xFF)
        #expect(packets[2][12] == 0xFF)
        #expect(counts.allSatisfy { $0 <= 12 })

        // Exactly 12 keys still fit one packet; 13 keys already need two.
        let twelve = Dictionary(uniqueKeysWithValues: KeyboardLayout.flat.prefix(12).map { ($0.slot, "010203") })
        #expect(Packets.customLightingChangePackets(changes: twelve, brightness: 7).count == 1)
        let thirteen = Dictionary(uniqueKeysWithValues: KeyboardLayout.flat.prefix(13).map { ($0.slot, "010203") })
        let two = Packets.customLightingChangePackets(changes: thirteen, brightness: 7)
        #expect(two.count == 2)
        #expect(two[0][56] == 0xFF)
        #expect(two[1][8] == 128 &+ Packets.customLightingKeyValue(forSlot: KeyboardLayout.flat[12].slot))
        #expect(two[1][12] == 0xFF)
    }

    @Test func ledMode() {
        // UI/state palette indices 0…6 map to wire values 1…7 (A75 palette 0 is unused).
        let packet = Packets.ledMode(LightingState(effect: 4, colorIndex: 5, brightness: 9, speed: 7))
        #expect(packet.count == 63)
        #expect(Array(packet.prefix(8)) == [0xAE, 0x01, 0x00, 0x00, 0x04, 0x07, 0x09, 0x06])
        #expect(packet.dropFirst(8).allSatisfy { $0 == 0 })

        // Red (UI 0) → wire 1; White (UI 6) → wire 7; clamps stay in 1…7.
        #expect(Packets.ledMode(LightingState(effect: 2, colorIndex: 0, brightness: 5, speed: 5))[7] == 1)
        #expect(Packets.ledMode(LightingState(effect: 2, colorIndex: 6, brightness: 5, speed: 5))[7] == 7)
        #expect(Packets.ledMode(LightingState(effect: 2, colorIndex: 99, brightness: 5, speed: 5))[7] == 7)
        // Non-colour effects always send palette 0.
        #expect(Packets.ledMode(LightingState(effect: 1, colorIndex: 5, brightness: 5, speed: 5))[7] == 0)
        #expect(Packets.ledMode(LightingState(effect: 3, colorIndex: 6, brightness: 5, speed: 5))[7] == 0)

        #expect(Packets.ledMode(LightingState(effect: 99, colorIndex: 0, brightness: 5, speed: 5))[4] == 0)
        let always = Packets.ledMode(LightingState(effect: 2, colorIndex: 99, brightness: 99, speed: 99))
        #expect(Array(always[4..<8]) == [2, 9, 9, 7])
    }

    @Test func customLightingModeSelectPacket() {
        // Mode-select packet for «Своя подсветка»: mode 19, speed 0, brightness, colour 0.
        let packet = Packets.customLightingModeSelect(brightness: 9)
        #expect(packet.count == 63)
        #expect(Array(packet.prefix(8)) == [0xAE, 0x01, 0x00, 0x00, 0x13, 0x00, 0x09, 0x00])
        #expect(packet.dropFirst(8).allSatisfy { $0 == 0 })
        // Brightness is clamped to the 0…9 range like every other lighting packet.
        #expect(Packets.customLightingModeSelect(brightness: 99)[6] == 9)
        #expect(Packets.customLightingModeSelect(brightness: 5)[6] == 5)
        // It differs from the colour-packet header (byte 5 is 0x06 there) and from the saved
        // preset mode-select packet (mode 3).
        let colorPacket = Packets.customLightingPackets(colors: [:], brightness: 9)[0]
        #expect(Array(colorPacket.prefix(8)) == [0xAE, 0x01, 0x00, 0x00, 0x13, 0x06, 0x09, 0xFF])
        let preset = Packets.ledMode(LightingState(effect: 3, colorIndex: 0, brightness: 9, speed: 0))
        #expect(Array(preset.prefix(8)) == [0xAE, 0x01, 0x00, 0x00, 0x03, 0x00, 0x09, 0x00])
    }
}
