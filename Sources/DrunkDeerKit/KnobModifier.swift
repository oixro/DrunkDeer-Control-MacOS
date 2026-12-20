import Foundation

/// Pure helpers for the optional "Fn + knob → monitor brightness" modifier.
///
/// The A75 rotary knob emits HID Consumer usages Volume Increment (0xE9) / Volume Decrement
/// (0xEA), which macOS turns into NX_SYSDEFINED media-key events (key type 0 = Sound Up,
/// 1 = Sound Down). When Fn is held the app swallows those events and posts the standard
/// brightness-key events instead (key type 2 = Brightness Up, 3 = Brightness Down) so the
/// system and any monitor-control utilities decide what "brightness" means.
public enum KnobModifier {
    /// NX_KEYTYPE values from IOKit/hidsystem/ev_keymap.h.
    public static let soundUpKeyType = 0
    public static let soundDownKeyType = 1
    public static let brightnessUpKeyType = 2
    public static let brightnessDownKeyType = 3

    /// Fn (slot 116) counts as held once its travel reaches this fraction. Raw sensor noise is
    /// only 1–2 counts on Legacy firmware, while a real Fn press reads ~40 counts.
    public static let fnHoldFraction = 0.25

    /// Brightness key type corresponding to a volume key type, or nil for unrelated keys.
    public static func brightnessKeyType(forSoundKeyType keyType: Int) -> Int? {
        switch keyType {
        case soundUpKeyType: return brightnessUpKeyType
        case soundDownKeyType: return brightnessDownKeyType
        default: return nil
        }
    }

    /// Whether Fn (slot 116) should be treated as held from its raw live-tracking depth.
    public static func isFnHeld(rawDepth: UInt8, precision: WirePrecision) -> Bool {
        KeyTracking.fraction(raw: rawDepth, precision: precision) >= fnHoldFraction
    }
}
