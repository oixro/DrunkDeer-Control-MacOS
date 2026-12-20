import Foundation

/// A single remap-table entry: `keyCmd`, `keyType`, `keyCode` mirror the fields the official
/// Keyboard 1.0 driver stores in its profile arrays and serializes in `sendRemapKeyData`.
public struct RemapBinding: Hashable, Sendable, Codable {
    public var keyCmd: UInt8
    public var keyType: UInt8
    public var keyCode: UInt8

    public init(keyCmd: UInt8, keyType: UInt8, keyCode: UInt8) {
        self.keyCmd = keyCmd
        self.keyType = keyType
        self.keyCode = keyCode
    }

    public static let empty = RemapBinding(keyCmd: 0, keyType: 0, keyCode: 0)

    /// Plain HID keyboard/consumer usage (`keyCmd = 0xFC`, `keyType = 0`).
    public static func hid(_ usage: UInt8) -> RemapBinding {
        RemapBinding(keyCmd: 0xFC, keyType: 0, keyCode: usage)
    }

    /// Lighting / mode commands (`keyCmd = 0xFB`, `keyType = 2`).
    public static func lighting(_ code: UInt8) -> RemapBinding {
        RemapBinding(keyCmd: 0xFB, keyType: 2, keyCode: code)
    }

    /// Media keys (`keyCmd = keyCode`, `keyType = 3`).
    public static func media(_ cmd: UInt8) -> RemapBinding {
        RemapBinding(keyCmd: cmd, keyType: 3, keyCode: cmd)
    }

    /// Mouse buttons / wheel (`keyCmd = keyCode`, `keyType = 3`).
    public static func mouse(_ cmd: UInt8) -> RemapBinding {
        RemapBinding(keyCmd: cmd, keyType: 3, keyCode: cmd)
    }

    public var isEmpty: Bool { keyCmd == 0 }

    public var isPlainHID: Bool { keyCmd == 0xFC && keyType == 0 }

    private struct CodingKeys: CodingKey {
        var intValue: Int?
        var stringValue: String
        init?(intValue: Int) { self.intValue = intValue; self.stringValue = String(intValue) }
        init?(stringValue: String) { self.stringValue = stringValue; self.intValue = nil }
    }

    /// Legacy state stored plain overrides as bare HID usages; keep that compact form for plain
    /// HID bindings and encode special functions as `"CMD:TYP:CODE"` hex (e.g. `"FB:02:0E"`).
    public init(from decoder: Decoder) throws {
        if let single = try? decoder.singleValueContainer() {
            if let usage = try? single.decode(UInt8.self) {
                self = .hid(usage)
                return
            }
            if let encoded = try? single.decode(String.self) {
                let parts = encoded.split(separator: ":").compactMap { UInt8($0, radix: 16) }
                guard parts.count == 3 else {
                    throw DecodingError.dataCorruptedError(in: single, debugDescription: "Invalid remap binding \(encoded)")
                }
                self.init(keyCmd: parts[0], keyType: parts[1], keyCode: parts[2])
                return
            }
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let cmd = try container.decode(UInt8.self, forKey: CodingKeys(stringValue: "keyCmd")!)
        let type = try container.decode(UInt8.self, forKey: CodingKeys(stringValue: "keyType")!)
        let code = try container.decode(UInt8.self, forKey: CodingKeys(stringValue: "keyCode")!)
        self.init(keyCmd: cmd, keyType: type, keyCode: code)
    }

    public func encode(to encoder: Encoder) throws {
        var single = encoder.singleValueContainer()
        if isPlainHID {
            try single.encode(keyCode)
        } else {
            try single.encode(String(format: "%02X:%02X:%02X", keyCmd, keyType, keyCode))
        }
    }
}

public enum RemapLayer: String, CaseIterable, Codable, Identifiable, Sendable {
    case base
    case fn1
    case fn2

    public var id: String { rawValue }

    /// Layer group byte in the 42-packet remap stream (`packet[5]`).
    public var group: UInt8 {
        switch self {
        case .base: return 1
        case .fn1: return 2
        case .fn2: return 3
        }
    }

    public var title: String {
        switch self {
        case .base: return "Основной"
        case .fn1: return "Fn"
        case .fn2: return "Fn2"
        }
    }
}

public struct RemapOption: Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let binding: RemapBinding
    public let group: String

    public init(title: String, binding: RemapBinding, group: String) {
        self.id = String(format: "%02X-%02X-%02X", binding.keyCmd, binding.keyType, binding.keyCode)
        self.title = title
        self.binding = binding
        self.group = group
    }
}

public struct RemapOptionSection: Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let options: [RemapOption]

    public init(title: String, options: [RemapOption]) {
        self.id = title
        self.title = title
        self.options = options
    }
}

/// Remap choices mirroring the official Keyboard 1.0 driver: regular HID keys plus the
/// `Function` (lighting/mode), `Multimedia` and `Mouse` command groups.
public enum RemapKeyCatalog {
    public static let lightingOptions: [RemapOption] = [
        RemapOption(title: "Свет вкл/выкл", binding: .lighting(14), group: "Подсветка и режимы"),
        RemapOption(title: "Цикл эффектов", binding: .lighting(0), group: "Подсветка и режимы"),
        RemapOption(title: "Цикл цветов", binding: .lighting(9), group: "Подсветка и режимы"),
        RemapOption(title: "Пауза эффекта", binding: .lighting(13), group: "Подсветка и режимы"),
        RemapOption(title: "Предыдущий эффект", binding: .lighting(2), group: "Подсветка и режимы"),
        RemapOption(title: "Следующий эффект", binding: .lighting(1), group: "Подсветка и режимы"),
        RemapOption(title: "Яркость +", binding: .lighting(4), group: "Подсветка и режимы"),
        RemapOption(title: "Яркость −", binding: .lighting(5), group: "Подсветка и режимы"),
        RemapOption(title: "Скорость +", binding: .lighting(7), group: "Подсветка и режимы"),
        RemapOption(title: "Скорость −", binding: .lighting(8), group: "Подсветка и режимы"),
        RemapOption(title: "Блокировка Win", binding: .lighting(16), group: "Подсветка и режимы"),
        RemapOption(title: "RDT", binding: .lighting(78), group: "Подсветка и режимы"),
        RemapOption(title: "LW (Last Win)", binding: .lighting(79), group: "Подсветка и режимы"),
    ]

    public static let multimediaOptions: [RemapOption] = [
        RemapOption(title: "Громкость +", binding: .media(0x90), group: "Мультимедиа"),
        RemapOption(title: "Громкость −", binding: .media(0x91), group: "Мультимедиа"),
        RemapOption(title: "Предыдущий трек", binding: .media(0x95), group: "Мультимедиа"),
        RemapOption(title: "Следующий трек", binding: .media(0x96), group: "Мультимедиа"),
        RemapOption(title: "Без звука", binding: .media(0x92), group: "Мультимедиа"),
        RemapOption(title: "Воспроизведение / пауза", binding: .media(0x93), group: "Мультимедиа"),
        RemapOption(title: "Стоп", binding: .media(0x94), group: "Мультимедиа"),
    ]

    public static let mouseOptions: [RemapOption] = [
        RemapOption(title: "Левый клик", binding: .mouse(0xB0), group: "Мышь"),
        RemapOption(title: "Средний клик", binding: .mouse(0xB2), group: "Мышь"),
        RemapOption(title: "Правый клик", binding: .mouse(0xB1), group: "Мышь"),
        RemapOption(title: "Прокрутка вверх", binding: .mouse(0xB5), group: "Мышь"),
        RemapOption(title: "Прокрутка вниз", binding: .mouse(0xB6), group: "Мышь"),
        RemapOption(title: "Прокрутка влево", binding: .mouse(0xB7), group: "Мышь"),
        RemapOption(title: "Прокрутка вправо", binding: .mouse(0xB8), group: "Мышь"),
    ]

    public static let numpadOptions: [RemapOption] = [
        RemapOption(title: "Num Lock", binding: .hid(0x53), group: "Цифровой блок"),
        RemapOption(title: "Numpad /", binding: .hid(0x54), group: "Цифровой блок"),
        RemapOption(title: "Numpad *", binding: .hid(0x55), group: "Цифровой блок"),
        RemapOption(title: "Numpad −", binding: .hid(0x56), group: "Цифровой блок"),
        RemapOption(title: "Numpad +", binding: .hid(0x57), group: "Цифровой блок"),
        RemapOption(title: "Numpad Enter", binding: .hid(0x58), group: "Цифровой блок"),
    ] + (1...9).map { number in
        RemapOption(title: "Numpad \(number)", binding: .hid(UInt8(0x58 + number)), group: "Цифровой блок")
    } + [
        RemapOption(title: "Numpad 0", binding: .hid(0x62), group: "Цифровой блок"),
        RemapOption(title: "Numpad .", binding: .hid(0x63), group: "Цифровой блок"),
    ]

    public static let sections: [RemapOptionSection] = HIDKeyCatalog.sections.map { section in
        RemapOptionSection(
            title: section.title,
            options: section.keys.map { RemapOption(title: $0.title, binding: .hid($0.usage), group: section.title) }
        )
    } + [
        RemapOptionSection(title: "Цифровой блок", options: numpadOptions),
        RemapOptionSection(title: "Подсветка и режимы", options: lightingOptions),
        RemapOptionSection(title: "Мультимедиа", options: multimediaOptions),
        RemapOptionSection(title: "Мышь", options: mouseOptions),
    ]

    public static let all: [RemapOption] = sections.flatMap(\.options)

    private static let byBinding: [RemapBinding: RemapOption] = Dictionary(
        all.map { ($0.binding, $0) },
        uniquingKeysWith: { first, _ in first }
    )

    public static func title(for binding: RemapBinding) -> String {
        if let option = byBinding[binding] { return option.title }
        if binding.isPlainHID { return HIDKeyCatalog.title(usage: binding.keyCode) }
        return String(format: "Команда 0x%02X / 0x%02X", binding.keyCmd, binding.keyCode)
    }
}

/// Factory remap tables of the original A75 ANSI, reconstructed from the official Keyboard 1.0
/// driver's `ddeerA75KeyProfile` (`keyCodeLayer0/1/2`) and cross-checked with A75 Control Lab's
/// captured baseline. The base layer also carries the Fn / Fn2 modifier entries and the
/// non-visual slot 56 entry (`FC 00`); hidden slots stay empty (all-zero entries).
public enum RemapDefaults {
    public static let fnCommand = RemapBinding(keyCmd: 0xFF, keyType: 3, keyCode: 0)
    public static let fn2Command = RemapBinding(keyCmd: 0xFE, keyType: 3, keyCode: 0)

    /// Factory Fn2 shortcuts: Tab = colour cycle, ↑/↓ = brightness ±, ←/→ = previous/next effect.
    public static let fn2Factory: [Int: RemapBinding] = [
        42: .lighting(9),
        98: .lighting(4),
        119: .lighting(2),
        120: .lighting(5),
        121: .lighting(1),
    ]

    /// Physical Fn / Fn2 keys stay firmware-handled on every layer.
    public static let protectedPhysicalSlots: Set<Int> = [116, 117]

    /// Fn2 + Esc / W / M are the firmware reset / OS-mode recovery shortcuts.
    public static let protectedFn2Slots: Set<Int> = [0, 44, 92]

    public static let baseBindings: [RemapBinding?] = makeBaseBindings()
    public static let fn1Bindings: [RemapBinding?] = Array(repeating: nil, count: PersistedState.keyCount)
    public static let fn2Bindings: [RemapBinding?] = makeFn2Bindings()

    public static func bindings(for layer: RemapLayer) -> [RemapBinding?] {
        switch layer {
        case .base: return baseBindings
        case .fn1: return fn1Bindings
        case .fn2: return fn2Bindings
        }
    }

    public static func defaultBinding(for layer: RemapLayer, slot: Int) -> RemapBinding? {
        let table = bindings(for: layer)
        guard table.indices.contains(slot) else { return nil }
        return table[slot]
    }

    /// Whether the user may assign a destination to this physical key on this layer.
    public static func isEditable(layer: RemapLayer, slot: Int) -> Bool {
        guard KeyboardLayout.key(slot: slot) != nil else { return false }
        if protectedPhysicalSlots.contains(slot) { return false }
        if layer == .fn2 && protectedFn2Slots.contains(slot) { return false }
        return true
    }

    public static func disabledSlots(for layer: RemapLayer) -> Set<Int> {
        var disabled = protectedPhysicalSlots
        if layer == .fn2 { disabled.formUnion(protectedFn2Slots) }
        // Drop slots that are not even drawn (e.g. if a protected slot is not in the layout).
        return disabled.filter { KeyboardLayout.key(slot: $0) != nil }
    }

    private static func makeBaseBindings() -> [RemapBinding?] {
        var table = [RemapBinding?](repeating: nil, count: PersistedState.keyCount)
        for key in KeyboardLayout.flat {
            guard table.indices.contains(key.slot) else { continue }
            if key.slot == 116 {
                table[key.slot] = fnCommand
            } else if key.slot == 117 {
                table[key.slot] = fn2Command
            } else {
                let usage = key.defaultHIDUsage
                table[key.slot] = usage == 0 ? nil : .hid(usage)
            }
        }
        // Official A75 profile keeps one explicit FC-00 entry at the non-visual slot 56.
        if table.indices.contains(56) { table[56] = .hid(0) }
        return table
    }

    private static func makeFn2Bindings() -> [RemapBinding?] {
        var table = fn1Bindings
        for (slot, binding) in fn2Factory where table.indices.contains(slot) {
            table[slot] = binding
        }
        return table
    }
}
