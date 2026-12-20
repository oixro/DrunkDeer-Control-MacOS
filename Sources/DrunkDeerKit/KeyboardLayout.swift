import Foundation

public enum KeyboardLayout {
    public struct LayoutKey: Equatable, Sendable {
        public let code: String
        public let label: String
        public let sub: String?
        public let width: Double
        public let isModifier: Bool
        public let column: String?
        public let slot: Int

        public var defaultHIDUsage: UInt8 {
            KeyboardLayout.defaultHIDUsage(forCode: code)
        }

        public init(code: String, label: String, sub: String? = nil, width: Double = 1.0, isModifier: Bool = false, column: String? = nil, slot: Int) {
            self.code = code
            self.label = label
            self.sub = sub
            self.width = width
            self.isModifier = isModifier
            self.column = column
            self.slot = slot
        }
    }

    private static func key(_ code: String, _ label: String, _ slot: Int, sub: String? = nil, width: Double = 1.0, mod: Bool = false, column: String? = nil) -> LayoutKey {
        LayoutKey(code: code, label: label, sub: sub, width: width, isModifier: mod, column: column, slot: slot)
    }

    /// Verified A75 ANSI visual layout (82 caps, six rows, 16 units per row).
    public static let rows: [[LayoutKey]] = [
        [
            key("esc", "Esc", 0),
            key("f1", "F1", 2), key("f2", "F2", 3), key("f3", "F3", 4), key("f4", "F4", 5),
            key("f5", "F5", 6), key("f6", "F6", 7), key("f7", "F7", 8), key("f8", "F8", 9),
            key("f9", "F9", 10), key("f10", "F10", 11), key("f11", "F11", 12), key("f12", "F12", 13),
            key("del", "Del", 14),
        ],
        [
            key("grave", "~", 21, sub: "`"),
            key("1", "1", 22, sub: "!"), key("2", "2", 23, sub: "@"), key("3", "3", 24, sub: "#"),
            key("4", "4", 25, sub: "$"), key("5", "5", 26, sub: "%"), key("6", "6", 27, sub: "^"),
            key("7", "7", 28, sub: "&"), key("8", "8", 29, sub: "*"), key("9", "9", 30, sub: "("),
            key("0", "0", 31, sub: ")"),
            key("minus", "-", 32, sub: "_"), key("equal", "=", 33, sub: "+"),
            key("bksp", "Backspace", 34, width: 2.0),
            key("home", "Home", 36, column: "nav"),
        ],
        [
            key("tab", "Tab", 42, width: 1.5),
            key("q", "Q", 43), key("w", "W", 44), key("e", "E", 45), key("r", "R", 46),
            key("t", "T", 47), key("y", "Y", 48), key("u", "U", 49), key("i", "I", 50),
            key("o", "O", 51), key("p", "P", 52),
            key("lbracket", "[", 53, sub: "{"), key("rbracket", "]", 54, sub: "}"),
            key("bslash", "\\", 55, sub: "|", width: 1.5),
            key("pgup", "PgUp", 57, column: "nav"),
        ],
        [
            key("caps", "Caps", 63, width: 1.75),
            key("a", "A", 64), key("s", "S", 65), key("d", "D", 66), key("f", "F", 67),
            key("g", "G", 68), key("h", "H", 69), key("j", "J", 70), key("k", "K", 71),
            key("l", "L", 72),
            key("semi", ";", 73, sub: ":"), key("quote", "'", 74, sub: "\""),
            key("enter", "Enter", 76, width: 2.25),
            key("pgdn", "PgDn", 78, column: "nav"),
        ],
        [
            key("lshift", "Shift", 84, width: 2.25, mod: true),
            key("z", "Z", 86), key("x", "X", 87), key("c", "C", 88), key("v", "V", 89),
            key("b", "B", 90), key("n", "N", 91), key("m", "M", 92),
            key("comma", ",", 93, sub: "<"), key("period", ".", 94, sub: ">"),
            key("slash", "/", 95, sub: "?"),
            key("rshift", "Shift", 97, width: 1.75, mod: true),
            key("up", "↑", 98, column: "arrow"),
            key("end", "End", 100, column: "nav"),
        ],
        [
            key("lctrl", "Ctrl", 105, width: 1.25, mod: true),
            key("lwin", "Win", 106, width: 1.25, mod: true),
            key("lalt", "Alt", 107, width: 1.25, mod: true),
            key("space", "Spacebar", 111, width: 6.25),
            key("ralt", "Alt", 115, mod: true),
            key("fn", "Fn", 116, mod: true),
            key("fn2", "Fn", 117, mod: true),
            key("left", "←", 119, column: "arrow"),
            key("down", "↓", 120, column: "arrow"),
            key("right", "→", 121, column: "arrow"),
        ],
    ]

    public static let flat: [LayoutKey] = rows.flatMap { $0 }

    public static let remappableSlots: Set<Int> = Set(flat.filter { $0.defaultHIDUsage != 0 }.map(\.slot))

    public static func key(slot: Int) -> LayoutKey? {
        flat.first { $0.slot == slot }
    }

    public static func defaultHIDUsage(forCode code: String) -> UInt8 {
        if code.count == 1, let ascii = code.utf8.first {
            // a...z -> 0x04...0x1D, 1...9 -> 0x1E...0x26, 0 -> 0x27
            if ascii >= 97, ascii <= 122 {
                return UInt8(0x04 + Int(ascii - 97))
            }
            if ascii >= 49, ascii <= 57 {
                return UInt8(0x1E + Int(ascii - 49))
            }
            if ascii == 48 { return 0x27 }
        }
        switch code {
        case "esc": return 0x29
        case "f1": return 0x3A
        case "f2": return 0x3B
        case "f3": return 0x3C
        case "f4": return 0x3D
        case "f5": return 0x3E
        case "f6": return 0x3F
        case "f7": return 0x40
        case "f8": return 0x41
        case "f9": return 0x42
        case "f10": return 0x43
        case "f11": return 0x44
        case "f12": return 0x45
        case "print": return 0x46
        case "del": return 0x4C
        case "ins": return 0x49
        case "home": return 0x4A
        case "end": return 0x4D
        case "pgup": return 0x4B
        case "pgdn": return 0x4E
        case "grave": return 0x35
        case "minus": return 0x2D
        case "equal": return 0x2E
        case "bksp": return 0x2A
        case "tab": return 0x2B
        case "enter": return 0x28
        case "lbracket": return 0x2F
        case "rbracket": return 0x30
        case "bslash": return 0x31
        case "iso": return 0x32
        case "semi": return 0x33
        case "quote": return 0x34
        case "comma": return 0x36
        case "period": return 0x37
        case "slash": return 0x38
        case "caps": return 0x39
        case "space": return 0x2C
        case "lshift": return 0xE1
        case "rshift": return 0xE5
        case "lctrl": return 0xE0
        case "rctrl": return 0xE4
        case "lalt": return 0xE2
        case "ralt": return 0xE6
        case "lwin": return 0xE3
        case "rgui": return 0xE7
        case "up": return 0x52
        case "down": return 0x51
        case "left": return 0x50
        case "right": return 0x4F
        default: return 0
        }
    }

    public static func defaultHidMap() -> [UInt8] {
        var map = [UInt8](repeating: 0, count: PersistedState.keyCount)
        for key in flat where key.slot >= 0 && key.slot < map.count {
            let usage = key.defaultHIDUsage
            if usage != 0 { map[key.slot] = usage }
        }
        return map
    }
}
