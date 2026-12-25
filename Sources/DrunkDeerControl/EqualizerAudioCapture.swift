import DrunkDeerKit
import Foundation

/// Common interface for the system-audio process tap and the microphone capture.
protocol EqualizerAudioInput: AnyObject {
    var onLevels: (([Double]) -> Void)? { get set }
    var isRunning: Bool { get }
    func start() throws
    func stop()
}

/// Owns both equalizer audio inputs and runs at most one of them — the selected source.
final class EqualizerAudioCapture {
    let systemAudio = SystemAudioTap()
    let microphone = MicrophoneAudioTap()
    private(set) var activeSource: EqualizerAudioSource?

    /// Receives smoothed band levels from the active source only.
    var onLevels: (([Double]) -> Void)?

    func input(for source: EqualizerAudioSource) -> EqualizerAudioInput {
        switch source {
        case .systemAudio: return systemAudio
        case .microphone: return microphone
        }
    }

    func isRunning(source: EqualizerAudioSource) -> Bool {
        activeSource == source && input(for: source).isRunning
    }

    /// Starts the given source. `microphoneUID` selects a specific microphone; nil uses the
    /// macOS default input device.
    func start(source: EqualizerAudioSource, microphoneUID: String? = nil) throws {
        stop()
        let input = input(for: source)
        if let microphone = input as? MicrophoneAudioTap {
            microphone.deviceUID = microphoneUID
        }
        activeSource = source
        input.onLevels = { [weak self] levels in
            guard let self, self.activeSource == source else { return }
            self.onLevels?(levels)
        }
        do {
            try input.start()
        } catch {
            input.onLevels = nil
            activeSource = nil
            throw error
        }
    }

    func stop() {
        systemAudio.stop()
        systemAudio.onLevels = nil
        microphone.stop()
        microphone.onLevels = nil
        activeSource = nil
    }
}
