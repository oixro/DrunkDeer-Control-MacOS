import Foundation
import Testing
@testable import DrunkDeerKit

@Suite struct FlashPlanTests {
    @Test func planForA75AnsiMacImage() {
        let data = Data((0..<118_816).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ 7) })
        let plan = FlashPlan(image: data)
        #expect(plan.totalBytes == 118_816)
        #expect(plan.chunkCount == 2_122)
        #expect(plan.start.count == 63)
        #expect(plan.end.count == 63)
        #expect(plan.dataPackets.count == 2_122)
        #expect(plan.start.allSatisfy { $0 == 0 || true })

        #expect(Array(plan.start.prefix(7)) == [0xF9, 0x00, 0x00, 0x20, 0xD0, 0x01, 0x00])
        #expect(plan.start.dropFirst(7).allSatisfy { $0 == 0 })

        let first = plan.dataPackets[0]
        #expect(Array(first.prefix(7)) == [0xF9, 0x01, 56, 0x00, 0x00, 0x00, 0x00])
        #expect(Array(first[7..<63]) == Array(data.prefix(56)))

        let last = plan.dataPackets[2_121]
        #expect(Array(last.prefix(7)) == [0xF9, 0x01, 40, 0x49, 0x08, 0x00, 0x00])
        let lastPayload = Array(data[(2_121 * 56)...])
        #expect(lastPayload.count == 40)
        #expect(Array(last[7..<47]) == lastPayload)
        #expect(Array(last[47..<63]) == Array(repeating: UInt8(0), count: 16))
        #expect(plan.dataPackets.allSatisfy { $0.count == 63 })

        #expect(Array(plan.end.prefix(3)) == [0xF9, 0x02, 0x00])
        #expect(plan.end.dropFirst(3).allSatisfy { $0 == 0 })
    }

    @Test func smallImageChunking() {
        let exact = FlashPlan(image: Data(repeating: 0xAB, count: 56))
        #expect(exact.chunkCount == 1)
        #expect(exact.dataPackets.count == 1)
        #expect(exact.dataPackets[0][2] == 56)
        #expect(exact.dataPackets[0][7] == 0xAB)

        let oneMore = FlashPlan(image: Data(repeating: 0xCD, count: 57))
        #expect(oneMore.chunkCount == 2)
        #expect(oneMore.dataPackets[1][2] == 1)
        #expect(Array(oneMore.dataPackets[1].prefix(7)) == [0xF9, 0x01, 1, 0x01, 0x00, 0x00, 0x00])
        #expect(oneMore.dataPackets[1][7] == 0xCD)
        #expect(Array(oneMore.dataPackets[1][8..<63]) == Array(repeating: UInt8(0), count: 55))
        #expect(Array(oneMore.start.prefix(7)) == [0xF9, 0x00, 0x00, 57, 0, 0, 0])
    }

    @Test func timingConstants() {
        #expect(FlashPlan.chunkSize == 56)
        #expect(FlashPlan.startDelay == .milliseconds(200))
        #expect(FlashPlan.packetDelay == .milliseconds(50))
        #expect(FlashPlan.endDelay == .milliseconds(2000))
    }
}
