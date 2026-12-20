import Foundation

/// Official Antler HID-app flash flow: START → DATA (56-byte chunks) → END.
public struct FlashPlan: Equatable, Sendable {
    public static let chunkSize = 56
    public static let startDelay: Duration = .milliseconds(200)
    public static let packetDelay: Duration = .milliseconds(50)
    public static let endDelay: Duration = .milliseconds(2000)

    public let start: [UInt8]
    public let dataPackets: [[UInt8]]
    public let end: [UInt8]
    public let chunkCount: Int
    public let totalBytes: Int

    public init(image: Data) {
        let bytes = [UInt8](image)
        self.totalBytes = bytes.count
        self.start = Self.startPacket(total: bytes.count)

        var data: [[UInt8]] = []
        var offset = 0
        var sequence: UInt32 = 0
        while offset < bytes.count {
            let endOffset = min(offset + Self.chunkSize, bytes.count)
            let chunk = Array(bytes[offset..<endOffset])
            data.append(Self.dataPacket(chunk: chunk, sequence: sequence))
            offset = endOffset
            sequence += 1
        }
        self.dataPackets = data
        self.chunkCount = data.count
        self.end = Self.endPacket()
    }

    public static func startPacket(total: Int) -> [UInt8] {
        var packet = [UInt8](repeating: 0, count: Packets.packetSize)
        packet[0] = 0xF9
        packet[1] = 0x00
        packet[2] = 0x00
        writeUInt32LE(UInt32(total), into: &packet, at: 3)
        return packet
    }

    public static func dataPacket(chunk: [UInt8], sequence: UInt32) -> [UInt8] {
        precondition(chunk.count <= chunkSize, "chunk exceeds \(chunkSize) bytes")
        var packet = [UInt8](repeating: 0, count: Packets.packetSize)
        packet[0] = 0xF9
        packet[1] = 0x01
        packet[2] = UInt8(chunk.count)
        writeUInt32LE(sequence, into: &packet, at: 3)
        for (index, byte) in chunk.enumerated() { packet[7 + index] = byte }
        return packet
    }

    public static func endPacket() -> [UInt8] {
        var packet = [UInt8](repeating: 0, count: Packets.packetSize)
        packet[0] = 0xF9
        packet[1] = 0x02
        return packet
    }

    private static func writeUInt32LE(_ value: UInt32, into packet: inout [UInt8], at offset: Int) {
        packet[offset] = UInt8(value & 0xFF)
        packet[offset + 1] = UInt8((value >> 8) & 0xFF)
        packet[offset + 2] = UInt8((value >> 16) & 0xFF)
        packet[offset + 3] = UInt8((value >> 24) & 0xFF)
    }
}
