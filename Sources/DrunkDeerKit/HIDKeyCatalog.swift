import Foundation

public struct RemapKeyOption: Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let usage: UInt8
    public let group: String

    public init(title: String, usage: UInt8, group: String) {
        self.id = String(format: "usage-%02X", usage)
        self.title = title
        self.usage = usage
        self.group = group
    }
}

public struct RemapKeySection: Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let keys: [RemapKeyOption]

    public init(title: String, keys: [(String, UInt8)]) {
        self.id = title
        self.title = title
        self.keys = keys.map { RemapKeyOption(title: $0.0, usage: $0.1, group: title) }
    }
}

public enum HIDKeyCatalog {
    public static let sections: [RemapKeySection] = [
        RemapKeySection(title: "Буквы", keys: (0..<26).map {
            (String(UnicodeScalar(65 + $0)!), UInt8(0x04 + $0))
        }),
        RemapKeySection(title: "Цифры", keys: (1...9).map { ("\($0)", UInt8(0x1E + $0 - 1)) } + [("0", 0x27)]),
        RemapKeySection(title: "Функции", keys: [
            ("Esc", 0x29), ("F1", 0x3A), ("F2", 0x3B), ("F3", 0x3C), ("F4", 0x3D),
            ("F5", 0x3E), ("F6", 0x3F), ("F7", 0x40), ("F8", 0x41), ("F9", 0x42),
            ("F10", 0x43), ("F11", 0x44), ("F12", 0x45), ("F13", 0x68), ("F14", 0x69),
            ("F15", 0x6A), ("Print Screen", 0x46), ("Scroll Lock", 0x47), ("Pause", 0x48),
        ]),
        RemapKeySection(title: "Управление", keys: [
            ("Tab", 0x2B), ("Caps Lock", 0x39), ("Enter", 0x28), ("Backspace", 0x2A),
            ("Space", 0x2C), ("Insert", 0x49), ("Delete", 0x4C), ("Home", 0x4A),
            ("End", 0x4D), ("Page Up", 0x4B), ("Page Down", 0x4E), ("Menu", 0x65),
        ]),
        RemapKeySection(title: "Стрелки", keys: [("←", 0x50), ("↑", 0x52), ("↓", 0x51), ("→", 0x4F)]),
        RemapKeySection(title: "Символы", keys: [
            ("-", 0x2D), ("=", 0x2E), ("[", 0x2F), ("]", 0x30), ("\\", 0x31),
            (";", 0x33), ("'", 0x34), ("`", 0x35), (",", 0x36), (".", 0x37), ("/", 0x38),
        ]),
        RemapKeySection(title: "Модификаторы", keys: [
            ("Left Ctrl", 0xE0), ("Left Shift", 0xE1), ("Left Alt", 0xE2), ("Left Cmd", 0xE3),
            ("Right Ctrl", 0xE4), ("Right Shift", 0xE5), ("Right Alt", 0xE6), ("Right Cmd", 0xE7),
        ]),
    ]

    public static let all: [RemapKeyOption] = sections.flatMap(\.keys)

    private static let byUsage: [UInt8: RemapKeyOption] = Dictionary(uniqueKeysWithValues: all.map { ($0.usage, $0) })

    public static func option(usage: UInt8) -> RemapKeyOption? {
        byUsage[usage]
    }

    public static func title(usage: UInt8) -> String {
        byUsage[usage]?.title ?? String(format: "HID 0x%02X", usage)
    }
}
