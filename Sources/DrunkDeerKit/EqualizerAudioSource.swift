import Foundation

/// Audio input that drives the keyboard equalizer: the Mac's system output mix (music, videos)
/// or the default microphone (voice, claps, ambient sounds).
public enum EqualizerAudioSource: String, Codable, CaseIterable, Sendable {
    case systemAudio
    case microphone
}
