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
                equalizerError = Self.audioAccessError
                showStatus(equalizerError ?? "", .error, autoClear: false)
                return
            }
            equalizerEnabled = true
            equalizerError = nil
            equalizerSilentHint = false
            equalizerNonZeroSeen = false
            equalizerStartedAt = Date()
            equalizerLevels = Array(repeating: 0, count: EqualizerLayout.bandCount)
            equalizerPreviewLiveUntil = nil
            equalizerPreviewLive = false
            cancelAnalogLighting()
            // The equalizer takes the keyboard's HID channel to itself: drop any OSD frame,
            // stop live tracking and the knob event tap so lighting frames are not starved.
            cancelLightingOSD(restore: false)
            persist()
            updateLiveTracking()
            syncEqualizerDisplayLoop()
            updateEqualizerPreviewAnimation()
            equalizerPreview.colors = EqualizerLayout.colors(levels: equalizerDisplayLevels)
            scheduleLightingPush()
        } else {
            equalizerEnabled = false
            cancelEqualizerLighting()
            syncEqualizerDisplayLoop()
            equalizerError = nil
            equalizerSilentHint = false
            equalizerStartedAt = nil
            equalizerPreviewLive = false
            persist()
            updateLiveTracking()
            syncEqualizerPreviewAudio()
            scheduleLightingPush()
        }
    }

    /// Expands/collapses the in-app keyboard preview. Expanding also starts the preview-only
    /// audio analysis (when the equalizer is off) and the demo animation, so the preview always
    /// shows what the equalizer will look like — with the current music or as an animated demo.
    func setEqualizerPreviewExpanded(_ expanded: Bool) {
        guard equalizerPreviewExpanded != expanded else { return }
        equalizerPreviewExpanded = expanded
        syncEqualizerPreviewAudio()
    }

    /// Keeps the audio tap and the preview demo animation in sync with the equalizer toggle and
    /// the preview expansion: audio is captured while the equalizer is on or the preview is
    /// expanded; the demo animation runs while the preview is expanded and the equalizer is off.
    func syncEqualizerPreviewAudio() {
        let needsAudio = equalizerEnabled || equalizerPreviewExpanded
        if needsAudio {
            if !audioTap.isRunning {
                do {
                    try audioTap.start()
                    if equalizerEnabled { equalizerError = nil }
                } catch {
                    // Preview-only: the demo animation covers the lack of audio access.
                    if equalizerEnabled { equalizerError = Self.audioAccessError }
                }
            }
        } else {
            audioTap.stop()
            equalizerPreviewLiveUntil = nil
            equalizerPreviewLive = false
        }
        // Start/stop the display-interpolation loop together with the audio source: on launch
        // the equalizer can already be enabled from state, and the loop is synced here when the
        // keyboard attaches (or the preview expands).
        syncEqualizerDisplayLoop()
        updateEqualizerPreviewAnimation()
    }

    private func updateEqualizerPreviewAnimation() {
        let shouldRun = equalizerPreviewExpanded && !equalizerEnabled
        equalizerPreviewGeneration &+= 1
        let generation = equalizerPreviewGeneration
        equalizerPreviewTask?.cancel()
        equalizerPreviewTask = nil
        guard shouldRun else {
            equalizerPreviewLive = false
            return
        }
        let started = Date()
        if !(equalizerPreviewLiveUntil.map { $0 > Date() } ?? false) {
            equalizerPreview.colors = EqualizerLayout.colors(levels: EqualizerLayout.demoLevels(at: 0))
        }
        equalizerPreviewTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 33_000_000)
                guard let self, !Task.isCancelled, self.equalizerPreviewGeneration == generation,
                      self.equalizerPreviewExpanded, !self.equalizerEnabled else { break }
                let live = self.equalizerPreviewLiveUntil.map { $0 > Date() } ?? false
                if self.equalizerPreviewLive != live { self.equalizerPreviewLive = live }
                if !live {
                    let t = Date().timeIntervalSince(started)
                    self.equalizerPreview.colors = EqualizerLayout.colors(levels: EqualizerLayout.demoLevels(at: t))
                }
            }
            if let self, self.equalizerPreviewGeneration == generation {
                self.equalizerPreviewTask = nil
            }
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
        guard equalizerEnabled || equalizerPreviewExpanded else { return }
        let hasSignal = levels.contains { $0 > 0.01 }
        equalizerLevels = levels
        if equalizerEnabled {
            // These are targets only: `syncEqualizerDisplayLoop` interpolates toward them at
            // ~60 Hz and drives both the keyboard and the in-app preview from the same frame.
            if hasSignal {
                equalizerNonZeroSeen = true
                if equalizerSilentHint { equalizerSilentHint = false }
            } else if !equalizerNonZeroSeen, !equalizerSilentHint, let started = equalizerStartedAt,
                      Date().timeIntervalSince(started) > 5 {
                // A tap without system-audio permission delivers exact zeros; show the hint once.
                equalizerSilentHint = true
            }
        } else if hasSignal {
            // Preview-only (equalizer off): follow real music while it plays; the demo animation
            // takes over in silence.
            equalizerPreviewLiveUntil = Date().addingTimeInterval(0.6)
            if !equalizerPreviewLive { equalizerPreviewLive = true }
            equalizerPreview.colors = EqualizerLayout.colors(levels: levels)
        }
    }

    /// Tick of the display-interpolation loop: ~60 Hz, well above the ~30 Hz analyser. The
    /// in-app preview follows every tick.
    static let equalizerDisplayInterval: UInt64 = 16_000_000
    /// Keyboard frame cadence: a steady 28 ms (~36 Hz) on its own timer, between the ~30 Hz
    /// analyser rate and the ~57 frames/s that made the keyboard flicker on keys that were not
    /// in the packet. Driving it from a dedicated timer instead of the 16 ms display ticks keeps
    /// the spacing even (no 40+ ms gaps), so the keyboard never waits long for the next frame.
    static let equalizerKeyboardInterval: UInt64 = 28_000_000

    /// Starts or stops the equalizer's two timers. While the equalizer is on:
    /// - the display loop advances `equalizerDisplayLevels` toward the latest analyser levels
    ///   every ~16 ms and updates the in-app preview (time-based smoother, so a late tick does
    ///   not change the motion);
    /// - the keyboard loop asks the coalescing sender for a frame every 28 ms; the sender diffs
    ///   the interpolated levels against the last frame shown and writes only the changed keys.
    /// Both stop and reset the levels when the equalizer is turned off.
    func syncEqualizerDisplayLoop() {
        // Idempotent while running: expanding the preview or re-attaching the keyboard calls
        // this again and must not reset the bars mid-animation.
        if equalizerEnabled, equalizerDisplayTask != nil { return }
        equalizerDisplayGeneration &+= 1
        let generation = equalizerDisplayGeneration
        equalizerDisplayTask?.cancel()
        equalizerDisplayTask = nil
        equalizerKeyboardTask?.cancel()
        equalizerKeyboardTask = nil
        equalizerDisplaySmoother.reset()
        equalizerDisplayLevels = Array(repeating: 0, count: EqualizerLayout.bandCount)
        guard equalizerEnabled else { return }
        equalizerDisplayTask = Task { [weak self] in
            var last = Date()
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: Self.equalizerDisplayInterval)
                guard let self, !Task.isCancelled, self.equalizerDisplayGeneration == generation,
                      self.equalizerEnabled else { break }
                let now = Date()
                let deltaTime = now.timeIntervalSince(last)
                last = now
                let previous = self.equalizerDisplayLevels
                let updated = self.equalizerDisplaySmoother.step(toward: self.equalizerLevels, deltaTime: deltaTime)
                guard updated != previous else { continue }
                self.equalizerDisplayLevels = updated
                self.equalizerPreview.colors = EqualizerLayout.colors(levels: updated)
            }
            if let self, self.equalizerDisplayGeneration == generation {
                self.equalizerDisplayTask = nil
            }
        }
        equalizerKeyboardTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: Self.equalizerKeyboardInterval)
                guard let self, !Task.isCancelled, self.equalizerDisplayGeneration == generation,
                      self.equalizerEnabled else { break }
                self.scheduleEqualizerUpdate()
            }
            if let self, self.equalizerDisplayGeneration == generation {
                self.equalizerKeyboardTask = nil
            }
        }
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
            let target = EqualizerLayout.colors(levels: equalizerDisplayLevels)
            var changes = LightingOSD.changedColors(from: shown, to: target)
            if changes.isEmpty {
                // Keep-alive: when the bars are steady there is nothing to change, so send one
                // unchanged key's current colour (Esc) to keep one packet per 28 ms tick.
                changes = [0: shown[0] ?? LightingOSD.offColor]
            }
            // Change packets carry at most 12 keys (`Packets.customLightingChangePackets`): the
            // A75 firmware briefly falls back to its stored preset effect (the orange/red flash
            // over the equalizer) when a full 13-entry packet is followed a few milliseconds
            // later by a small packet — exactly what a frame with 14+ changed keys produced
            // when chunks were 13 keys wide. 12-entry chunks keep the fast ACK-paced frame rate
            // without that flash (one packet per tick caused a visible lag, so frames with 14+
            // changed keys still send all their packets in the same tick).
            let brightness = equalizerBrightness
            do {
                // Suspend live tracking only for the lighting write and resume right after;
                // leaving it on while sending lighting packets starves the tracking stream and
                // breaks Fn + knob brightness detection during the equalizer.
                try await session.applyCustomLightingChanges(changes, brightness: brightness)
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

    private static var audioAccessError: String {
        L10n.t(
            "Не удалось включить эквалайзер: нет доступа к системному звуку. Разрешите приложению «Запись экрана и системного аудио» в Настройках → Конфиденциальность и безопасность.",
            "Could not start the equalizer: no access to system audio. Allow “Screen & System Audio Recording” for the app in System Settings → Privacy & Security."
        )
    }

    func openAudioCaptureSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
}
