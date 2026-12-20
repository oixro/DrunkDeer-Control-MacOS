import Foundation

/// «Аналоговая подсветка нажатия»: an add-on to the built-in «Подсветка нажатия» (wire code 5).
/// Instead of switching a key on at a fixed threshold, the app reads the analog travel of every
/// key from the live key-tracking stream and renders each pressed key with the palette colour
/// scaled by its depth (0…100 %). Frames are host-driven «Своя подсветка» updates and only the
/// changed keys are sent, so pressing/releasing keys never blanks the keyboard.
public enum AnalogPressLighting {
    /// The seven A75 lighting colours (UI palette indices 0…6 → Red, Green, Blue, Yellow,
    /// Magenta, Cyan, White) as RRGGBB, matching the swatches in the app.
    public static let paletteHex: [String] = [
        "FF0000", "00D900", "0040FF", "FFD900", "FF00FF", "00D9FF", "FFFFFF",
    ]

    public static func rgb(forColorIndex index: UInt8) -> (r: UInt8, g: UInt8, b: UInt8) {
        let hex = paletteHex[Int(min(index, UInt8(paletteHex.count - 1)))]
        let value = UInt32(hex, radix: 16) ?? 0xFFFFFF
        return (UInt8((value >> 16) & 0xFF), UInt8((value >> 8) & 0xFF), UInt8(value & 0xFF))
    }

    /// Per-key colours (slot → RRGGBB) for the analog press lighting. `depths` holds the live
    /// travel percentage per slot (0…100, the same filtered depth the Rapid Trigger view shows):
    /// keys at rest are off, pressed keys are the palette colour scaled by depth.
    public static func colors(depths: [Double], colorIndex: UInt8) -> [Int: String] {
        let base = rgb(forColorIndex: colorIndex)
        var result: [Int: String] = [:]
        result.reserveCapacity(KeyboardLayout.flat.count)
        for key in KeyboardLayout.flat {
            let depth = depths.indices.contains(key.slot) ? depths[key.slot] : 0
            let fraction = depth.isFinite ? min(max(depth / 100.0, 0), 1) : 0
            if fraction <= 0 {
                result[key.slot] = "000000"
            } else {
                let r = Int((Double(base.r) * fraction).rounded())
                let g = Int((Double(base.g) * fraction).rounded())
                let b = Int((Double(base.b) * fraction).rounded())
                result[key.slot] = String(format: "%02X%02X%02X", r, g, b)
            }
        }
        return result
    }
}
