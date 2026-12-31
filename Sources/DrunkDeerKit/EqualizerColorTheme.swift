import Foundation

/// Colour theme of the audio equalizer visualizer: the classic green→red vertical gradient
/// or a single user-selected colour.
public enum EqualizerColorTheme: String, Codable, CaseIterable, Sendable {
    case gradient
    case solid
}
