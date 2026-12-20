import Foundation

public struct StatusBarIconOption: Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String

    public init(symbol: String, title: String) {
        self.id = symbol
        self.title = title
    }

    public var symbol: String { id }
}

/// Curated SF Symbols offered for the menu-bar status item in «Настройки».
public enum StatusBarIconCatalog {
    /// Monochrome template options rendered from the app's own Dock icon
    /// (StatusBarIcon*.png / StatusBarIconFill*.png resources).
    public static let appIconSymbol = "app-icon"
    public static let appIconFillSymbol = "app-icon.fill"
    public static let defaultSymbol = appIconFillSymbol

    public static let options: [StatusBarIconOption] = [
        StatusBarIconOption(symbol: appIconFillSymbol, title: "Иконка приложения · залитая"),
        StatusBarIconOption(symbol: appIconSymbol, title: "Иконка приложения"),
        StatusBarIconOption(symbol: "keyboard", title: "Клавиатура"),
        StatusBarIconOption(symbol: "keyboard.fill", title: "Клавиатура · залитая"),
        StatusBarIconOption(symbol: "light.max", title: "Подсветка"),
        StatusBarIconOption(symbol: "lightbulb", title: "Лампочка"),
        StatusBarIconOption(symbol: "lightbulb.fill", title: "Лампочка · залитая"),
        StatusBarIconOption(symbol: "command", title: "Command"),
        StatusBarIconOption(symbol: "sparkles", title: "Искры"),
        StatusBarIconOption(symbol: "bolt.fill", title: "Молния"),
    ]

    public static func isValid(_ symbol: String) -> Bool {
        options.contains { $0.id == symbol }
    }

    public static func normalized(_ symbol: String) -> String {
        isValid(symbol) ? symbol : defaultSymbol
    }

    public static func title(for symbol: String) -> String {
        options.first { $0.id == symbol }?.title ?? "Иконка приложения · залитая"
    }
}
