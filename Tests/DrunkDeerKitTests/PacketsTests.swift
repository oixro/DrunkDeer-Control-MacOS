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

    @Test func remapPacketsStructure() {
        let base = KeyboardLayout.defaultHidMap()
        let packets = Packets.remapPackets(baseMap: base, overrides: [63: 0x29, 64: 0x05], group: 1)
        #expect(packets.count == 14)
        let p0 = packets[0]
        #expect(p0.count == 63)
        #expect(Array(p0.prefix(6)) == [0xA0, 0x02, 0x04, 0x01, 0x0E, 0x01])
        for w in 0..<9 {
            let r = 6 + w * 6
            #expect(p0[r] == UInt8(w))
            #expect(p0[r + 1] == 0xFC)
            #expect(p0[r + 2] == 0)
            #expect(p0[r + 3] == base[w])
            #expect(p0[r + 4] == 0)
            #expect(p0[r + 5] == 0)
        }
        #expect(p0[60] == 0xA5)
        #expect(p0[61] == 0 && p0[62] == 0)

        let p7 = packets[7] // slots 63...71
        #expect(p7[3] == 8)
        #expect(Array(p7[6..<12]) == [63, 0xFC, 0, 0x29, 0, 0])
        #expect(Array(p7[12..<18]) == [64, 0xFC, 0, 0x05, 0, 0])
        #expect(Array(p7[18..<24]) == [65, 0xFC, 0, base[65], 0, 0])

        let packet8 = packets[8]
        #expect(packet8[3] == 9)
        #expect(Array(packet8[6..<12]) == [72, 0xFC, 0, base[72], 0, 0])
        #expect(Array(packet8[42..<48]) == [78, 0xFC, 0, base[78], 0, 0])
    }

    @Test func fullRemapSequence() {
        let base = KeyboardLayout.defaultHidMap()
        let seq = Packets.fullRemapSequence(baseMap: base, overrides: [63: 0x29])
        #expect(seq.count == 42)
        #expect(seq.filter { $0[5] == 1 }.count == 14)
        #expect(seq.filter { $0[5] == 2 }.count == 14)
        #expect(seq.filter { $0[5] == 3 }.count == 14)
        #expect(seq.filter { $0[5] != 1 }.allSatisfy { $0[5] != 1 && $0[6..<60].allSatisfy { $0 == 0 } })
        #expect(seq.filter { $0[5] != 1 }.allSatisfy { $0[60] == 0xA5 })
        #expect(seq[0][6..<60].contains(0x29) == true)
    }

    @Test func remapSequenceWithOverrides() {
        let specs = makeSpecs(patch: [(15, 1), (18, 0), (19, 1), (30, 1), (31, 0x2A), (32, 1)])
        let base = KeyboardLayout.defaultHidMap()
        let overrides: [Int: UInt8] = [63: 0x29, 64: 0x05, 65: 0x16] // slot 65 equals default S -> not effective
        let seq = Packets.remapSequence(baseMap: base, overrides: overrides, rt: true, device: specs)

        #expect(seq.preQuiesce[0] == 0xB5)
        #expect(seq.preQuiesce[7] == 1)
        #expect(seq.preQuiesce[8] == 1)
        #expect(seq.preQuiesce[10] == 0)
        #expect(seq.preQuiesce[11] == 1)
        #expect(seq.remap.count == 42)
        #expect(seq.clearRtpUpper == Packets.clearRtpUpper())
        #expect(seq.clearRtpUpper.map { Array($0.prefix(3)) } == [0xAA, 0x00, 0x01])
        #expect(seq.authority.count == 4)

        let a0 = seq.authority[0]
        #expect(Array(a0.prefix(5)) == [0xA7, 0x01, 0x00, 0x2B, 0x01])
        #expect(a0.dropFirst(5).allSatisfy { $0 == 0 })
        let a1 = seq.authority[1]
        #expect(Array(a1.prefix(7)) == [0xA8, 0x01, 0x01, 0x01, 0x01, 0x26, 0x01])
        #expect(Array(a1[7..<37]) == Array(repeating: UInt8(0), count: 30))
        #expect(Array(a1[37..<44]) == [0x02, 0x29, 0x01, 0x00, 0x6D, 0x03, 0x29])
        #expect(Array(a1[44..<63]) == Array(repeating: UInt8(0), count: 19))
        #expect(seq.authority[2][0] == 0xA7 && seq.authority[2][1] == 2)
        #expect(Array(seq.authority[3].prefix(2)) == [0xA8, 2])
        #expect(seq.authority[3][38] == 0x05 && seq.authority[3][43] == 0x05)

        #expect(seq.commonSwitch[0] == 0xB5)
        #expect(seq.commonSwitch[8] == 1)
        #expect(seq.commonSwitch[10] == 1) // LW preserved, RDT not set
        #expect(seq.fireAndForget.count == 2)
        #expect(Array(seq.fireAndForget[0].prefix(3)) == [0xFC, 0x0B, 0x01])
        #expect(Array(seq.fireAndForget[1].prefix(3)) == [0xFD, 0x0C, 0x2A])
    }

    @Test func remapSequenceWithoutOverrides() {
        let specs = makeSpecs()
        let seq = Packets.remapSequence(baseMap: KeyboardLayout.defaultHidMap(), overrides: [:], rt: false, device: specs)
        #expect(seq.clearRtpUpper == nil)
        #expect(seq.authority.isEmpty)
        #expect(seq.remap.count == 42)
        #expect(seq.commonSwitch[8] == 0)
        #expect(Array(seq.fireAndForget[0].prefix(3)) == [0xFC, 0x0B, 0x00])
        #expect(Array(seq.fireAndForget[1].prefix(3)) == [0xFD, 0x0C, 0x00])
    }

    @Test func ledMode() {
        let packet = Packets.ledMode(LightingState(effect: 4, colorIndex: 5, brightness: 9, speed: 7))
        #expect(packet.count == 63)
        #expect(Array(packet.prefix(8)) == [0xAE, 0x01, 0x00, 0x00, 0x04, 0x07, 0x09, 0x05])
        #expect(packet.dropFirst(8).allSatisfy { $0 == 0 })

        #expect(Packets.ledMode(LightingState(effect: 99, colorIndex: 0, brightness: 5, speed: 5))[4] == 0)
        let always = Packets.ledMode(LightingState(effect: 2, colorIndex: 99, brightness: 99, speed: 99))
        #expect(Array(always[4..<8]) == [2, 9, 9, 6])
        #expect(Packets.ledMode(LightingState(effect: 4, colorIndex: 0, brightness: 5, speed: 5))[7] == 0)
        #expect(Packets.ledMode(LightingState(effect: 1, colorIndex: 5, brightness: 5, speed: 5))[4] == 1)
        #expect(Packets.ledMode(LightingState(effect: 1, colorIndex: 5, brightness: 5, speed: 5))[7] == 0)
    }
}
