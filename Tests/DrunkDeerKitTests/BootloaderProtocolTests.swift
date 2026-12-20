import Foundation
import Testing
@testable import DrunkDeerKit

@Suite struct BootloaderProtocolTests {
    private func le32(_ value: UInt32) -> [UInt8] {
        [
            UInt8(value & 0xFF),
            UInt8((value >> 8) & 0xFF),
            UInt8((value >> 16) & 0xFF),
            UInt8((value >> 24) & 0xFF),
        ]
    }

    @Test func enterBootloaderAndGetvFraming() {
        let enter = BootloaderProtocol.enterBootloaderReport()
        #expect(enter.count == 64)
        #expect(Array(enter.prefix(3)) == [0x04, 0xA5, 0x01])
        #expect(enter.dropFirst(3).allSatisfy { $0 == 0xFF })

        let getv = BootloaderProtocol.getvCommand()
        #expect(getv.count == 12)
        #expect(getv == [0x00, 0x00, 0x00, 0x00, 0x04, 0x00, 0x10, 0x00, 0x67, 0x65, 0x74, 0x76])
        let frames = BootloaderProtocol.bootFrames(for: getv)
        #expect(frames.count == 1)
        #expect(frames[0].count == 65)
        #expect(frames[0][0] == 0x00)
        #expect(Array(frames[0][1..<13]) == getv)
        #expect(frames[0][13...].allSatisfy { $0 == 0 })
        #expect(BootloaderProtocol.isBootloader(vendorID: 0x352D, productID: 0x1101))
        #expect(!BootloaderProtocol.isBootloader(vendorID: 0x352D, productID: 0x2383))
    }

    @Test func imageNameDerivesTagAndChipID() {
        let name = "usb_hid_app_v1.0.0_E714D38E.enc"
        #expect(BootloaderProtocol.imageTag(fromFileName: name) == 0xE714D38E)
        #expect(BootloaderProtocol.chipID(fromFileName: name) == 0xA100)
        #expect(BootloaderProtocol.imageTag(fromFileName: "usb_hid_app_v1.0.0_2B61B097.enc") == 0x2B61B097)
        #expect(BootloaderProtocol.imageTag(fromFileName: "bad.enc") == nil)
        #expect(BootloaderProtocol.chipID(fromFileName: "bad.enc") == nil)

        let data = Data((0..<128).map { UInt8(truncatingIfNeeded: $0 &* 7 &+ 3) })
        let tag = BootloaderProtocol.wholeFileChecksum(data)
        let goodName = String(format: "usb_hid_app_v1.0.0_%08X.enc", tag)
        let validated = try? BootloaderProtocol.validateImage(data, fileName: goodName)
        #expect(validated?.chipID == 0xA100)
        #expect(validated?.tag == tag)
        #expect(throws: BootloaderFlashError.self) {
            _ = try BootloaderProtocol.validateImage(data, fileName: "usb_hid_app_v1.0.0_DEADBEEF.enc")
        }
    }

    @Test func deviceChecksumExcludesFirst32Bytes() {
        let data = Data((0..<0x20 + 16).map { UInt8($0) })
        let whole = BootloaderProtocol.wholeFileChecksum(data)
        var firstWords: UInt32 = 0
        let bytes = [UInt8](data.prefix(0x20))
        for i in stride(from: 0, to: 0x20, by: 4) {
            firstWords ^= UInt32(bytes[i])
                | (UInt32(bytes[i + 1]) << 8)
                | (UInt32(bytes[i + 2]) << 16)
                | (UInt32(bytes[i + 3]) << 24)
        }
        #expect(BootloaderProtocol.deviceChecksum(data) == (whole ^ firstWords))
    }

    @Test func getvParsingAndGuard() throws {
        var resp = [UInt8](repeating: 0, count: 64)
        resp[0] = 0x30
        resp[4] = 0x10
        resp[0x10] = 0xB1
        resp[0x11] = 0x23
        resp[0x14] = 0xB1
        resp[0x15] = 0x00
        for i in 0..<16 { resp[0x18 + i] = UInt8(i) }
        let info = try BootloaderProtocol.parseGetv([0x00] + resp)
        #expect(info.kind == 0x10)
        #expect(info.chipLo == 0xB123)
        #expect(info.chipHi == 0xB100)
        #expect(info.flag == 0)
        #expect(info.chip == 0xB100B123)
        #expect(info.uid == Array(0..<16).map { UInt8($0) })
        try BootloaderProtocol.checkFlashGuard(info: info, chipID: 0xA100)
        #expect(throws: BootloaderFlashError.self) {
            try BootloaderProtocol.checkFlashGuard(info: info, chipID: 0xB200)
        }

        // Old bootloader status 0x00 → flag 1, alternate opcodes/ack.
        resp[0] = 0x00
        let old = try BootloaderProtocol.parseGetv(resp)
        #expect(old.flag == 1)

        // Kind 0x10 with chip_lo low12 > 0x123 is rejected.
        resp[0] = 0x30
        resp[0x11] = 0x24
        #expect(throws: BootloaderFlashError.self) {
            _ = try BootloaderProtocol.parseGetv(resp)
        }
    }

    @Test func ackValidation() {
        var ok = [UInt8](repeating: 0, count: 64)
        ok[0] = 0x31
        ok[8] = 0x34
        #expect(BootloaderProtocol.validateAck(ok, opcode: 0x31, flag: 0))
        #expect(!BootloaderProtocol.validateAck(ok, opcode: 0x32, flag: 0))
        #expect(!BootloaderProtocol.validateAck(ok, opcode: 0x31, flag: 1))
        ok[8] = 0x04
        #expect(BootloaderProtocol.validateAck(ok, opcode: 0x31, flag: 1))
        ok[8] = 0x35
        #expect(!BootloaderProtocol.validateAck(ok, opcode: 0x31, flag: 0))
        #expect(BootloaderProtocol.validateAck([0x00] + ok, opcode: 0x31, flag: 0) == false)
    }

    @Test func a75EraseWriteAndFinalCommands() throws {
        let total = 118_816
        let data = Data((0..<total).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ 7) })
        let chipLo: UInt16 = 0xB123
        let stub = try #require(BootloaderProtocol.buildStub(chipLo: chipLo))
        #expect(stub.count == 4 + 0x19C + 4)
        #expect(Array(stub.prefix(4)) == le32(0x19C))
        #expect(Array(stub.suffix(4)) == le32(0x759562ED))
        #expect(BootloaderProtocol.buildStub(chipLo: 0xB110)?.count == 4 + 0x1B8 + 4)
        #expect(BootloaderProtocol.buildStub(chipLo: 0xB100) == nil)

        let erase = BootloaderProtocol.eraseCommand(data: data, chipID: 0xA100, chipLo: chipLo, flag: 0)
        #expect(erase.count == 8 + 40 + 4 + 0x19C + 4)
        let erasePayloadLength = UInt16(40 + 4 + 0x19C + 4)
        #expect(Array(erase.prefix(8)) == [0x31, 0, UInt8((total >> 2) & 0xFF), UInt8((total >> 10) & 0xFF), UInt8(erasePayloadLength & 0xFF), UInt8(erasePayloadLength >> 8), 0x01, 0xFF])
        #expect(Array(erase[8..<12]) == le32(UInt32(total)))
        #expect(Array(erase[12..<16]) == le32(0xA100))
        #expect(Array(erase[16..<48]) == Array(data.prefix(32)))
        #expect(BootloaderProtocol.bootFrames(for: erase).count == 8)

        let writes = BootloaderProtocol.writeCommands(data: data, flag: 0)
        #expect(writes.count == 232)
        #expect(writes[0].count == 8 + 512)
        #expect(writes[0][0] == 0x32)
        #expect(writes[0][1] == 1)
        #expect(Array(writes[0][8..<16]) == Array(data[32..<40]))
        #expect(writes[231][1] == 232)
        #expect(BootloaderProtocol.bootFrames(for: writes[0]).count == 9)

        let fixedDate = Date(timeIntervalSince1970: 1_790_000_000)
        let final = BootloaderProtocol.finalCommand(
            data: data, chunkIndex: 233, flag: 0, appStart: 0xFF, date: fixedDate,
            calendar: Calendar(identifier: .gregorian)
        )
        #expect(final.count == 8 + 12)
        #expect(Array(final.prefix(8)) == [0x33, 233, UInt8((total >> 2) & 0xFF), UInt8((total >> 10) & 0xFF), 12, 0, 0x01, 0xFF])
        #expect(Array(final[8..<12]) == le32(BootloaderProtocol.deviceChecksum(data)))
        #expect(BootloaderProtocol.bootFrames(for: final).count == 1)
    }
}
