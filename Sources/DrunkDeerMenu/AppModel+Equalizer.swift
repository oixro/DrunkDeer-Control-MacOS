import AppKit
import Foundation
import DrunkDeerKit

/// «Эквалайзер под музыку»: while enabled, the app captures the system output through a Core
/// Audio process tap, analyses it into 12 frequency bands and renders them as bottom-up bars
/// (green→red vertical gradient) using incremental «Своя подсветка» packets. While it is on,
/// the other lighting effects are hidden; the volume/brightness indicator keeps working and the
/// equalizer pauses during it.
@MainActor
extension AppModel {
    /// True while the keyboard is actually driven by the equalizer: enabled, connected, not
    /// flashing, not showing the OSD and with an equalizer frame on the keyboard.
    var isEqualizerActive: Bool {
        equalizerEnabled && isReady && !isFlashing && !osdActive && equalizerShownColors != nil
    }

    /// Equalizer brightness: the lighting brightness setting, with 0 falling back to 9 so the
    /// equalizer never stays dark.
    var equalizerBrightness: UInt8 {
        lighting.brightness == 0 ? PersistedState.maxLevel : lighting.brightness
    }

    func setEqualizerEnabled(_ enabled: Bool) {
        guard equalizerEnabled != enabled else { return }
        if enabled {
            do {
                try audioTap.start()
            } catch {
                equalizerError = L10n.t(
                    "Не удалось включить эквалайзер: нет доступа к системному звуку. Разрешите приложению «Запись экрана и системного аудио» в Настройках → Конфиденциальность и безопасность.",
                    "Could not start the equalizer: no access to system audio. Allow “Screen & System Audio Recording” for the app in System Settings → Privacy & Security."
                )
                showStatus(equalizerError ?? "", .error, autoClear: false)
                return
            }
            equalizerEnabled = true
            equalizerError = nil
            equalizerSilentHint = false
            equalizerNonZeroSeen = false
            equalizerStartedAt = Date()
            equalizerLevels = Array(repeating: 0, count: EqualizerLayout.bandCount)
            equalizerPreview.colors = EqualizerLayout.colors(levels: equalizerLevels)
            cancelAnalogLighting()
            persist()
            scheduleLightingPush()
        } else {
            equalizerEnabled = false
            audioTap.stop()
            cancelEqualizerLighting()
            equalizerError = nil
            equalizerSilentHint = false
            equalizerStartedAt = nil
            equalizerPreview.colors = [:]
            persist()
            updateLiveTracking()
            scheduleLightingPush()
        }
    }

    /// Stops the equalizer update loop and forgets the frame shown on the keyboard. The caller
    /// decides what the keyboard shows next (`pushLighting` or an OSD frame).
    func cancelEqualizerLighting() {
        equalizerDirty = false
        equalizerShownColors = nil
        equalizerUpdateTask?.cancel()
        equalizerUpdateTask = nil
    }

    /// Called by the audio tap (~30 Hz) with the latest smoothed band levels.
    func handleEqualizerLevels(_ levels: [Double]) {
        guard equalizerEnabled else { return }
        equalizerLevels = levels
        // Drive the in-app keyboard preview from the same levels as the real lighting.
        equalizerPreview.colors = EqualizerLayout.colors(levels: levels)
        if levels.contains(where: { $0 > 0.01 }) {
            equalizerNonZeroSeen = true
            if equalizerSilentHint { equalizerSilentHint = false }
        } else if !equalizerNonZeroSeen, !equalizerSilentHint, let started = equalizerStartedAt,
                  Date().timeIntervalSince(started) > 5 {
            // A tap without system-audio permission delivers exact zeros; show the hint once.
            equalizerSilentHint = true
        }
        scheduleEqualizerUpdate()
    }

    /// Called after every audio frame. Only marks the state dirty; the coalescing loop renders
    /// the latest levels after each packet round-trip, so updates never pile up.
    func scheduleEqualizerUpdate() {
        guard isEqualizerActive else { return }
        equalizerDirty = true
        guard equalizerUpdateTask == nil else { return }
        equalizerUpdateTask = Task { [weak self] in
            await self?.runEqualizerLoop()
        }
    }

    private func runEqualizerLoop() async {
        while equalizerDirty, !Task.isCancelled {
            equalizerDirty = false
            guard isEqualizerActive, let shown = equalizerShownColors else { break }
            let target = EqualizerLayout.colors(levels: equalizerLevels)
            let changes = LightingOSD.changedColors(from: shown, to: target)
            guard !changes.isEmpty else { continue }
            let brightness = equalizerBrightness
            do {
                try await session.applyCustomLightingChanges(changes, brightness: brightness, suspendTracking: false)
                if isEqualizerActive {
                    equalizerShownColors = target
                } else {
                    break
                }
            } catch {
                // Unknown keyboard state: forget the frame so the next baseline push restores it.
                equalizerShownColors = nil
                break
            }
        }
        equalizerUpdateTask = nil
        if equalizerDirty { scheduleEqualizerUpdate() }
    }

    /// Restarts the audio tap after a reconnect or firmware flash when the equalizer is on.
    func restartEqualizerTapIfNeeded() {
        guard equalizerEnabled, isReady, !isFlashing, !audioTap.isRunning else { return }
        do {
            try audioTap.start()
            equalizerError = nil
        } catch {
            equalizerError = L10n.t(
                "Не удалось включить эквалайзер: нет доступа к системному звуку. Разрешите приложению «Запись экрана и системного аудио» в Настройках → Конфиденциальность и безопасность.",
                "Could not start the equalizer: no access to system audio. Allow “Screen & System Audio Recording” for the app in System Settings → Privacy & Security."
            )
        }
    }

    func openAudioCaptureSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
}
