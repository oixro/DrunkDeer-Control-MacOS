import Foundation

public struct LightingEffect: Equatable, Identifiable, Sendable {
    public let code: UInt8
    public let id: String
    public let title: String
    public let supportsColor: Bool
    public let supportsSpeed: Bool
    public let supportsBrightness: Bool

    public init(code: UInt8, id: String, title: String, supportsColor: Bool, supportsSpeed: Bool, supportsBrightness: Bool) {
        self.code = code
        self.id = id
        self.title = title
        self.supportsColor = supportsColor
        self.supportsSpeed = supportsSpeed
        self.supportsBrightness = supportsBrightness
    }
}

/// A75 ANSI lighting catalog from the official Antler bundle (`ddeerA75Colour.m_color_names`).
/// The bundle array is Off, Turbo, Custom, Rotate…; wire code = max(0, arrayIndex - 2), so the
/// user-facing list below is already indexed by its wire code 0…18, plus the per-key
/// «Своя подсветка» (custom light) effect at wire code 19. Order matches the official page
/// (Off, Custom light, Rotate…).
public enum LightingCatalog {
    public static let customLightingCode: UInt8 = 19
    /// Built-in «Подсветка нажатия» (press-to-light); hosts the optional analog add-on.
    public static let pressToLightCode: UInt8 = 5

    public static let effects: [LightingEffect] = [
        LightingEffect(code: 0, id: "color1", title: "Выкл.", supportsColor: false, supportsSpeed: false, supportsBrightness: false),
        LightingEffect(code: 19, id: "color21", title: "Своя подсветка", supportsColor: false, supportsSpeed: false, supportsBrightness: true),
        LightingEffect(code: 1, id: "color2", title: "Вращение", supportsColor: false, supportsSpeed: true, supportsBrightness: true),
        LightingEffect(code: 2, id: "color9", title: "Постоянный свет", supportsColor: true, supportsSpeed: false, supportsBrightness: true),
        LightingEffect(code: 3, id: "color7", title: "Спектр", supportsColor: false, supportsSpeed: true, supportsBrightness: true),
        LightingEffect(code: 4, id: "color5", title: "Дыхание", supportsColor: true, supportsSpeed: true, supportsBrightness: true),
        LightingEffect(code: pressToLightCode, id: "color10", title: "Подсветка нажатия", supportsColor: true, supportsSpeed: false, supportsBrightness: true),
        LightingEffect(code: 6, id: "color22", title: "Звёзды", supportsColor: false, supportsSpeed: true, supportsBrightness: true),
        LightingEffect(code: 7, id: "color3", title: "Спектральная волна", supportsColor: true, supportsSpeed: true, supportsBrightness: true),
        LightingEffect(code: 8, id: "color6", title: "Волна к центру", supportsColor: false, supportsSpeed: true, supportsBrightness: true),
        LightingEffect(code: 9, id: "color23", title: "Волна сверху вниз", supportsColor: false, supportsSpeed: true, supportsBrightness: true),
        LightingEffect(code: 10, id: "color8", title: "Рябь", supportsColor: true, supportsSpeed: true, supportsBrightness: true),
        LightingEffect(code: 11, id: "color14", title: "Светящаяся рыбка", supportsColor: false, supportsSpeed: true, supportsBrightness: true),
        LightingEffect(code: 12, id: "color12", title: "Цветной фонтан", supportsColor: false, supportsSpeed: true, supportsBrightness: true),
        LightingEffect(code: 13, id: "color17", title: "Светофор", supportsColor: false, supportsSpeed: true, supportsBrightness: true),
        LightingEffect(code: 14, id: "color18", title: "Змейка", supportsColor: false, supportsSpeed: true, supportsBrightness: true),
        LightingEffect(code: 15, id: "color24", title: "Волна туда-обратно", supportsColor: false, supportsSpeed: true, supportsBrightness: true),
        LightingEffect(code: 16, id: "color15", title: "Перекрёстная волна", supportsColor: false, supportsSpeed: true, supportsBrightness: true),
        LightingEffect(code: 17, id: "color13", title: "Лазерная клавиша", supportsColor: true, supportsSpeed: true, supportsBrightness: true),
        LightingEffect(code: 18, id: "color25", title: "Случайный фонтан", supportsColor: false, supportsSpeed: true, supportsBrightness: true),
    ]

    public static func effect(code: UInt8) -> LightingEffect? {
        effects.first { $0.code == code }
    }

    public static func isValid(code: UInt8) -> Bool {
        effect(code: code) != nil
    }
}
