import Foundation
import Testing
@testable import DrunkDeerKit

@Suite struct DeviceSpecsTests {
    private func identityReport(
        type: (UInt8, UInt8, UInt8) = (0x0B, 0x04, 0x01),
        low: UInt8 = 0x21,
        high: UInt8 = 0x00,
        withReportID: Bool = true,
        patch: [(Int, UInt8)] = []
    ) -> [UInt8] {
        var packet = [UInt8](repeating: 0, count: 63)
        packet[0] = 0xA0
        packet[1] = 0x02
        packet[2] = 0x00
        packet[3] = 0x01
        packet[4] = type.0
        packet[5] = type.1
        packet[6] = type.2
        packet[7] = low
        packet[8] = high
        for (index, value) in patch { packet[index] = value }
        return withReportID ? [0x04] + packet : packet
    }

    @Test func parsesCapturedA75Identity() {
        let report = identityReport()
        let specs = DeviceSpecs(report: report)
        #expect(specs != nil)
        #expect(specs?.typeBytes == TypeTriple(0x0B, 0x04, 0x01))
        #expect(specs?.typeCode == 75)
        #expect(specs?.modelName == "A75 ANSI")
        #expect(specs?.firmware.raw == 0x0021)
        #expect(specs?.firmware.display == "0.033")
        #expect(specs?.isSupported == true)
        #expect(specs?.precision == .legacy)
        #expect(specs?.rapidTrigger == false)
        #expect(specs?.turbo == false)
    }

    @Test func parsesWithoutLeadingReportID() {
        #expect(DeviceSpecs(report: identityReport(withReportID: false)) == DeviceSpecs(report: identityReport()))
    }

    @Test func firmwareDisplayAndPrecisionBoundary() {
        #expect(FirmwareVersion(raw: 0x0021).display == "0.033")
        #expect(FirmwareVersion(raw: 0x0027).display == "0.039")
        #expect(FirmwareVersion(raw: 0x0105).display == "0.15")
        #expect(DeviceSpecs(report: identityReport(low: 0x23))?.precision == .oldHighPrec)
        #expect(DeviceSpecs(report: identityReport(low: 0x27))?.precision == .oldHighPrec)
        #expect(DeviceSpecs(report: identityReport(low: 0x22))?.precision == .legacy)
        #expect(DeviceSpecs(report: identityReport(low: 0x27))?.firmware == FirmwareVersion(raw: 0x0027))
        #expect(FirmwareVersion(raw: 0x0027) > FirmwareVersion(raw: 0x0021))
    }

    @Test func modelLookupAndSupport() {
        let pro = DeviceSpecs(report: identityReport(type: (0x0B, 0x04, 0x03), low: 0x17))
        #expect(pro?.typeCode == 750)
        #expect(pro?.modelName == "A75 Pro")
        #expect(pro?.isSupported == false)
        #expect(pro?.precision == .oldHighPrec)

        let iso = DeviceSpecs(report: identityReport(type: (0x0B, 0x04, 0x02)))
        #expect(iso?.typeCode == 751)
        #expect(iso?.isSupported == false)

        let unknown = DeviceSpecs(report: identityReport(type: (0x77, 0x01, 0x02)))
        #expect(unknown?.typeCode == nil)
        #expect(unknown?.isSupported == false)
        #expect(unknown?.precision == .oldHighPrec)
    }

    @Test func rejectsBadHeaderOrShortReport() {
        var report = identityReport()
        report[1] = 0x55
        #expect(DeviceSpecs(report: report) == nil)
        #expect(DeviceSpecs(report: [0x04, 0xA0, 0x02, 0x00]) == nil)
        var badSub = identityReport()
        badSub[3] = 0x04
        #expect(DeviceSpecs(report: badSub) == nil)
    }

    @Test func parsesAndPreservesFlags() {
        let report = identityReport(patch: [
            (15, 1), (16, 1), (18, 1), (19, 1), (30, 1), (31, 0x2A), (32, 1),
        ])
        let specs = DeviceSpecs(report: report)
        #expect(specs?.turbo == true)
        #expect(specs?.rapidTrigger == true)
        #expect(specs?.rdt == true)
        #expect(specs?.lastWin == true)
        #expect(specs?.rtMatch == true)
        #expect(specs?.autoMatch == 0x2A)
        #expect(specs?.lwReplace == true)

        let state = specs?.switchState(rapidTrigger: false, lastWin: false, rdt: false)
        #expect(state == SwitchState(rapidTrigger: false, turbo: true, lastWin: false, rdt: false, rtMatch: true))
    }
}
