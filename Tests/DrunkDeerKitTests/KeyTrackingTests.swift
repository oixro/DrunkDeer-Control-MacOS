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

    @Test func legacyAndHighPrecisionScalingMatchOfficialUpdateKeyHeight() {
        // Legacy A75 (e.g. 0.033): full travel = 33 raw counts (3.3 mm), display dead-band raw < 2.
        #expect(KeyTracking.fraction(raw: 0, precision: .legacy) == 0)
        #expect(KeyTracking.fraction(raw: 1, precision: .legacy) == 0)
        #expect(KeyTracking.percent(raw: 1, precision: .legacy) == 0)
        #expect(abs(KeyTracking.fraction(raw: 20, precision: .legacy) - 20.0 / 33.0) < 0.0001)
        #expect(KeyTracking.percent(raw: 20, precision: .legacy) == 61)
        #expect(KeyTracking.percent(raw: 33, precision: .legacy) == 100)
        // Full bottom-out on the user's 0.033 board reads ~38 raw counts: must clamp to 100 %,
        // not 15 % (38 / 255).
        #expect(KeyTracking.percent(raw: 38, precision: .legacy) == 100)
        #expect(KeyTracking.percent(raw: 255, precision: .legacy) == 100)
        #expect(KeyTracking.fraction(raw: 33, precision: .legacy) == 1.0)

        // OldHighPrec (fw >= 0x23): full travel = 200 raw counts (2.00 mm), noise floor raw < 20.
        #expect(KeyTracking.fraction(raw: 19, precision: .oldHighPrec) == 0)
        #expect(KeyTracking.percent(raw: 19, precision: .oldHighPrec) == 0)
        #expect(KeyTracking.percent(raw: 20, precision: .oldHighPrec) == 10)
        #expect(KeyTracking.percent(raw: 100, precision: .oldHighPrec) == 50)
        #expect(KeyTracking.percent(raw: 200, precision: .oldHighPrec) == 100)
        #expect(KeyTracking.percent(raw: 255, precision: .oldHighPrec) == 100)
        #expect(KeyTracking.fraction(raw: 200, precision: .oldHighPrec) == 1.0)
        #expect(KeyTracking.legacyDeadband == 2)
        #expect(KeyTracking.highPrecisionDeadband == 20)
        #expect(KeyTracking.legacyFullScaleRaw == 33.0)
        #expect(KeyTracking.highPrecisionFullScaleRaw == 200.0)
    }

    @Test func scanThresholdFiltersPhantomDepthsForDisplayOnly() {
        // Legacy 0.033 sensor noise: raw 2 = 6.06 %, raw 3 = 9.09 %, raw 4 = 12.12 %.
        #expect(abs(KeyTracking.filteredPercent(raw: 2, precision: .legacy, thresholdPercent: 0) - 200.0 / 33.0) < 0.0001)
        #expect(KeyTracking.filteredPercent(raw: 2, precision: .legacy, thresholdPercent: 10) == 0)
        #expect(KeyTracking.filteredPercent(raw: 3, precision: .legacy, thresholdPercent: 10) == 0)
        #expect(abs(KeyTracking.filteredPercent(raw: 4, precision: .legacy, thresholdPercent: 10) - 400.0 / 33.0) < 0.0001)
        #expect(KeyTracking.filteredPercent(raw: 33, precision: .legacy, thresholdPercent: 50) == 100)
        #expect(KeyTracking.filteredPercent(raw: 0, precision: .legacy, thresholdPercent: 0) == 0)

        // OldHighPrec: raw 20 = 10 %; threshold 10 keeps it, threshold 11 hides it.
        #expect(KeyTracking.filteredPercent(raw: 20, precision: .oldHighPrec, thresholdPercent: 10) == 10)
        #expect(KeyTracking.filteredPercent(raw: 20, precision: .oldHighPrec, thresholdPercent: 11) == 0)
        #expect(KeyTracking.filteredPercent(raw: 100, precision: .oldHighPrec, thresholdPercent: 50) == 50)
        #expect(KeyTracking.filteredPercent(raw: 200, precision: .oldHighPrec, thresholdPercent: 50) == 100)
    }
}
