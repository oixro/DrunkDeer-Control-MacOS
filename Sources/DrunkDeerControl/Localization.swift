import Foundation
import DrunkDeerKit

/// Runtime localization helper. `language` is updated by `AppModel.setLanguage(_:)`; views that
/// observe `AppModel` re-render when the published language changes and pick up new strings.
enum L10n {
    static var language: AppLanguage = .ru

    static func t(_ ru: String, _ en: String) -> String {
        language == .ru ? ru : en
    }

    /// Translation table for fixed strings coming from DrunkDeerKit catalogs (lighting effects,
    /// remap options/sections, HID key sections, status-bar icon names, palette colours).
    private static let catalogEN: [String: String] = [
        // Lighting effects
        "Выкл.": "Off",
        "Своя подсветка": "Custom lighting",
        "Вращение": "Rotate",
        "Постоянный свет": "Always on",
        "Спектр": "Spectrum",
        "Дыхание": "Breath",
        "Подсветка нажатия": "Press light",
        "Звёзды": "Stars",
        "Спектральная волна": "Spectral wave",
        "Волна к центру": "Surf to center",
        "Волна сверху вниз": "Surf down",
        "Рябь": "Ripple",
        "Светящаяся рыбка": "Glowing fish",
        "Цветной фонтан": "Rainbow fountain",
        "Светофор": "Traffic lights",
        "Змейка": "Snake",
        "Волна туда-обратно": "Surf back and forth",
        "Перекрёстная волна": "Cross surf",
        "Лазерная клавиша": "Laser key",
        "Случайный фонтан": "Random fountain",
        // Palette colours
        "Красный": "Red",
        "Зелёный": "Green",
        "Синий": "Blue",
        "Жёлтый": "Yellow",
        "Пурпурный": "Magenta",
        "Голубой": "Cyan",
        "Белый": "White",
        // Remap groups / options
        "Подсветка и режимы": "Lighting & modes",
        "Свет вкл/выкл": "Light on/off",
        "Цикл эффектов": "Cycle effects",
        "Цикл цветов": "Cycle colours",
        "Пауза эффекта": "Pause effect",
        "Предыдущий эффект": "Previous effect",
        "Следующий эффект": "Next effect",
        "Яркость +": "Brightness +",
        "Яркость −": "Brightness −",
        "Скорость +": "Speed +",
        "Скорость −": "Speed −",
        "Блокировка Win": "Win lock",
        "Мультимедиа": "Multimedia",
        "Громкость +": "Volume +",
        "Громкость −": "Volume −",
        "Предыдущий трек": "Previous track",
        "Следующий трек": "Next track",
        "Без звука": "Mute",
        "Воспроизведение / пауза": "Play / pause",
        "Стоп": "Stop",
        "Мышь": "Mouse",
        "Левый клик": "Left click",
        "Средний клик": "Middle click",
        "Правый клик": "Right click",
        "Прокрутка вверх": "Scroll up",
        "Прокрутка вниз": "Scroll down",
        "Прокрутка влево": "Scroll left",
        "Прокрутка вправо": "Scroll right",
        "Цифровой блок": "Numpad",
        // HID key sections
        "Буквы": "Letters",
        "Цифры": "Digits",
        "Функции": "Functions",
        "Управление": "Navigation",
        "Стрелки": "Arrows",
        "Символы": "Symbols",
        "Модификаторы": "Modifiers",
        // Status-bar icon names
        "Иконка приложения · залитая": "App icon · filled",
        "Иконка приложения": "App icon",
        "Клавиатура": "Keyboard",
        "Клавиатура · залитая": "Keyboard · filled",
        "Лампочка": "Lightbulb",
        "Лампочка · залитая": "Lightbulb · filled",
        "Искры": "Sparkles",
        "Молния": "Bolt",
        // Misc catalog strings
        "Основной": "Base",
    ]

    static func catalog(_ ru: String) -> String {
        guard language == .en else { return ru }
        if let exact = catalogEN[ru] { return exact }
        if ru.hasPrefix("Команда ") { return "Command " + ru.dropFirst("Команда ".count) }
        return ru
    }

    /// Displays auto-generated default profile names in the selected language while leaving
    /// user-chosen names untouched.
    static func profileName(_ name: String) -> String {
        guard language == .en else { return name }
        if name == "Импортированный профиль" { return "Imported profile" }
        if name.hasPrefix("Профиль ") {
            let rest = name.dropFirst("Профиль ".count)
            if !rest.isEmpty, rest.allSatisfy({ $0.isNumber }) { return "Profile \(rest)" }
        }
        return name
    }
}
