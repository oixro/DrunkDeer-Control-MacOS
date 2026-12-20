import Foundation
import Testing
@testable import DrunkDeerKit

@Suite struct KeyTrackingTests {
    private func report(_ chunk: Int, depths: [UInt8], withReportID: Bool = true) -> [UInt8] {
        var payload = [UInt8](repeating: 0, count: 63)
        payload[0] = 0xB7
        payload[3] = UInt8(chunk)
        for (index, value) in depths.enumerated() where 4 + index < payload.count {
            payload[4 + index] = value
        }
        return withReportID ? [Packets.reportID] + payload : payload
    }

    @Test func parsesAllThreeChunksWithAndWithoutReportID() throws {
        let first = try #require(KeyTracking.parse(report(0, depths: [20, 21])))
        #expect(first.chunkIndex == 0)
        #expect(first.startSlot == 0)
        #expect(first.rawDepths.count == 59)
        #expect(Array(first.rawDepths.prefix(3)) == [20, 21, 0])
        #expect(first.rawDepths.last == 0)
        #expect(!KeyTracking.isLastChunk(first))

        let second = try #require(KeyTracking.parse(report(1, depths: [1, 2], withReportID: false)))
        #expect(second.chunkIndex == 1)
        #expect(second.startSlot == 59)
        #expect(second.rawDepths.count == 59)
        #expect(Array(second.rawDepths.prefix(3)) == [1, 2, 0])
        #expect(!KeyTracking.isLastChunk(second))

        let last = try #require(KeyTracking.parse(report(2, depths: [30, 40, 50, 60, 70, 80, 90, 100])))
        #expect(last.chunkIndex == 2)
        #expect(last.startSlot == 118)
        #expect(last.rawDepths == [30, 40, 50, 60, 70, 80, 90, 100])
        #expect(KeyTracking.isLastChunk(last))
    }

    @Test func rejectsNonTrackingAndMalformedReports() {
        #expect(KeyTracking.parse([0x04, 0xA0, 0x02, 0x00, 0, 0, 0]) == nil)
        #expect(KeyTracking.parse([0xB7, 0, 0]) == nil)
        #expect(KeyTracking.parse(report(3, depths: [])) == nil)
        #expect(KeyTracking.parse(report(255, depths: [])) == nil)
        #expect(KeyTracking.parse(Array(report(0, depths: []).prefix(4))) == nil) // no depth bytes
    }

    @Test func truncatesMissingTrailingDepthBytesSafely() throws {
        let short: [UInt8] = [0xB7, 0, 0, 0, 20, 21, 22] // chunk 0 but only 3 depth bytes
        let parsed = try #require(KeyTracking.parse(short))
        #expect(parsed.chunkIndex == 0)
        #expect(parsed.rawDepths == [20, 21, 22])
    }

    @Test func deadbandAndSensorPercentUseReportedRange() {
        #expect(KeyTracking.fraction(raw: 0) == 0)
        #expect(KeyTracking.fraction(raw: 19) == 0)
        #expect(KeyTracking.percent(raw: 19) == 0)
        #expect(KeyTracking.fraction(raw: 20) == 20.0 / 255.0)
        #expect(KeyTracking.percent(raw: 20) == 8)
        #expect(KeyTracking.percent(raw: 128) == 50)
        #expect(KeyTracking.percent(raw: 255) == 100)
        #expect(KeyTracking.fraction(raw: 255) == 1.0)
        #expect(KeyTracking.sensorMax == 255.0)
        #expect(KeyTracking.deadband == 20)
    }
}
