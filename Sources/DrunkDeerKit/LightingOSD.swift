import Foundation

/// Host-driven lighting overlay shown on the keyboard while the knob changes the system volume
/// or display brightness. The A75 firmware has no on-device OSD, so the app temporarily streams
/// «Своя подсветка» frames (wire code 19) and restores the saved effect afterwards.
public enum LightingOSD {
    public enum Kind: Equatable, Sendable {
        case volume
        case brightness
    }

    /// Bottom row first, left to right, then rows upwards: the fill order of the level bar.
    public static let fillOrder: [KeyboardLayout.LayoutKey] = KeyboardLayout.rows.reversed().flatMap { $0 }

    public static let offColor = "000000"
    public static let whiteColor = "FFFFFF"

    /// Number of keys lit for a 0…1 level (rounded, clamped).
    public static func litCount(for level: Double) -> Int {
        let finite = level.isFinite ? level : 0
        let clamped = min(max(finite, 0), 1)
        return Int((clamped * Double(fillOrder.count)).rounded())
    }

    /// Vertical gradient of the volume bar: top row is red, bottom row is green.
    public static func volumeGradientHex(rowFromTop row: Int, rowCount: Int = KeyboardLayout.rows.count) -> String {
        guard rowCount > 1 else { return "00FF00" }
        let t = min(max(Double(row) / Double(rowCount - 1), 0), 1)
        let red = Int((255 * (1 - t)).rounded())
        let green = Int((255 * t).rounded())
        return String(format: "%02X%02X%02X", red, green, 0)
    }

    private static let rowBySlot: [Int: Int] = {
        var map: [Int: Int] = [:]
        for (rowIndex, row) in KeyboardLayout.rows.enumerated() {
            for key in row { map[key.slot] = rowIndex }
        }
        return map
    }()

    /// Keys whose colour differs between the frame shown on the keyboard and the next frame
    /// (slot → new RRGGBB). Missing or equal colours are left untouched.
    public static func changedColors(from shown: [Int: String], to target: [Int: String]) -> [Int: String] {
        var result: [Int: String] = [:]
        for (slot, hex) in target where shown[slot] != hex {
            result[slot] = hex
        }
        return result
    }

    /// Per-key colours (slot → RRGGBB) for one OSD frame. Keys below the level are lit from the
    /// bottom row upwards; volume uses the green→red vertical gradient, brightness is white.
    public static func colors(kind: Kind, level: Double) -> [Int: String] {
        let lit = litCount(for: level)
        var result: [Int: String] = [:]
        result.reserveCapacity(fillOrder.count)
        for (index, key) in fillOrder.enumerated() {
            if index < lit {
                switch kind {
                case .volume:
                    result[key.slot] = volumeGradientHex(rowFromTop: rowBySlot[key.slot] ?? 0)
                case .brightness:
                    result[key.slot] = whiteColor
                }
            } else {
                result[key.slot] = offColor
            }
        }
        return result
    }
}
