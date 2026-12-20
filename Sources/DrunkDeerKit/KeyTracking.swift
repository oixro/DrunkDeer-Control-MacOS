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
/// Units match the official Keyboard 1.0 driver's `updateKeyHeight` scaling:
/// - Legacy firmware (< 0x23): raw byte is 0.1 mm-ish sensor units with full travel at 33 counts
///   (`bg = 3.3`, `raw / 33`); display dead-band is 0.2 mm → raw < 2.
/// - OldHighPrec firmware (≥ 0x23): raw is 0.01 mm units with 2.00 mm at 200 counts
///   (`raw / 200`); display noise floor is 0.2 mm → raw < 20 (matching A75 Control Lab's display).
///
/// The on-screen fill uses that 0…100 % travel fraction, not `raw / 255` (which made a full
/// bottom-out press on a 0.033 Legacy board read only ~15 %).
public enum KeyTracking {
    public static let reportHeader: UInt8 = 0xB7
    public static let chunkLayout: [(start: Int, count: Int)] = [
        (0, 59),
        (59, 59),
        (118, 8),
    ]
    public static let lastChunkIndex = 2
    public static let legacyDeadband: UInt8 = 2
    public static let highPrecisionDeadband: UInt8 = 20
    public static let legacyFullScaleRaw = 33.0
    public static let highPrecisionFullScaleRaw = 200.0

    /// Backwards-compatible name for the legacy full-scale count.
    public static let sensorMax: Double = legacyFullScaleRaw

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

    public static func deadband(for precision: WirePrecision) -> UInt8 {
        precision == .legacy ? legacyDeadband : highPrecisionDeadband
    }

    /// Fraction of configured travel (0…1), clamped at full press.
    public static func fraction(raw: UInt8, precision: WirePrecision) -> Double {
        guard raw >= deadband(for: precision) else { return 0 }
        let fullScale = precision == .legacy ? legacyFullScaleRaw : highPrecisionFullScaleRaw
        return min(1, Double(raw) / fullScale)
    }

    public static func percent(raw: UInt8, precision: WirePrecision) -> Int {
        Int((fraction(raw: raw, precision: precision) * 100).rounded())
    }

    /// Live-display percentage after the user's «Порог сканирования» filter. Values below the
    /// threshold are treated as not pressed (0); the threshold only affects the on-screen
    /// visualisation, never the keyboard's Rapid Trigger settings.
    public static func filteredPercent(raw: UInt8, precision: WirePrecision, thresholdPercent: Double) -> Double {
        let value = fraction(raw: raw, precision: precision) * 100
        return value >= thresholdPercent ? value : 0
    }
}
