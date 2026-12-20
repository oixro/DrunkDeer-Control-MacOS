import Foundation

/// Interface language of the app (persisted in state.json). Native names are shown in the picker.
public enum AppLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case ru
    case en

    public var id: String { rawValue }

    public var nativeTitle: String {
        switch self {
        case .ru: return "Русский"
        case .en: return "English"
        }
    }
}

/// Window/interface appearance preference (persisted in state.json).
public enum AppTheme: String, Codable, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    public var id: String { rawValue }
}

/// Small bilingual helper for messages produced inside DrunkDeerKit (errors, etc.). The app sets
/// `language` whenever the user changes the interface language.
public enum KitL10n {
    public static var language: AppLanguage = .ru

    public static func t(_ ru: String, _ en: String) -> String {
        language == .ru ? ru : en
    }
}
