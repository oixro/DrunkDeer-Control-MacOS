import Foundation

public struct KeyTrackingChunk: Equatable, Sendable {
    public let chunkIndex: Int
    public let startSlot: Int
    public let rawDepths: [UInt8]

    public init(chunkIndex: Int, startSlot: Int, rawDepths: [UInt8]) {
        self.chunkIndex = chunkIndex
        self.startSlot = startSlot
        self.rawDepths = rawDepths
    }
}

/// Live key-travel stream of the original A75 (`0xB6 03 01` start / `0xB6 03 00` stop,
/// inbound `0xB7`). Each cycle is three reports: chunk 0 → slots 0..<59, chunk 1 → 59..<118,
/// chunk 2 → 118..<126. The official Keyboard 1.0 driver re-arms the stream ~20 ms after chunk 2.
///
/// The byte is the reported sensor range (0…255), not a calibrated physical distance:
/// A75 Control Lab's tracking research measured raw values up to 254 and uses a display-only
/// dead-band below 20 counts. We show the same 0…255 percentage rather than claiming millimetres.
public enum KeyTracking {
    public static let reportHeader: UInt8 = 0xB7
    public static let chunkLayout: [(start: Int, count: Int)] = [
        (0, 59),
        (59, 59),
        (118, 8),
    ]
    public static let lastChunkIndex = 2
    public static let deadband: UInt8 = 20
    public static let sensorMax: Double = 255.0

    /// Parses an inbound input report (either raw with the leading `0x04` report ID or stripped).
    public static func parse(_ report: [UInt8]) -> KeyTrackingChunk? {
        var bytes = report
        if bytes.first == Packets.reportID { bytes.removeFirst() }
        guard bytes.count >= 4, bytes[0] == reportHeader else { return nil }
        let chunkIndex = Int(bytes[3])
        guard chunkLayout.indices.contains(chunkIndex) else { return nil }
        let layout = chunkLayout[chunkIndex]
        let available = min(layout.count, bytes.count - 4)
        guard available > 0 else { return nil }
        return KeyTrackingChunk(
            chunkIndex: chunkIndex,
            startSlot: layout.start,
            rawDepths: Array(bytes[4..<(4 + available)])
        )
    }

    public static func isLastChunk(_ chunk: KeyTrackingChunk) -> Bool {
        chunk.chunkIndex == lastChunkIndex
    }

    /// Fraction of the reported 0…255 sensor range, with counts below `deadband` treated as 0.
    public static func fraction(raw: UInt8) -> Double {
        guard raw >= deadband else { return 0 }
        return min(1, Double(raw) / sensorMax)
    }

    public static func percent(raw: UInt8) -> Int {
        Int((fraction(raw: raw) * 100).rounded())
    }
}
