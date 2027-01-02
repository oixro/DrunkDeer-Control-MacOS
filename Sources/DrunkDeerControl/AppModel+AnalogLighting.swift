import Foundation
import DrunkDeerKit

/// «Аналоговая подсветка нажатия»: an add-on for the built-in «Подсветка нажатия» (code 5).
/// While enabled and that effect is selected, the app reads the analog travel of every key from
/// the live key-tracking stream and renders pressed keys with the palette colour scaled by their
/// depth. Updates are incremental «Своя подсветка» packets (only changed keys), so pressing and
/// releasing keys never blanks the keyboard.
@MainActor
extension AppModel {
    /// The add-on is selected only when it is switched on and the built-in «Подсветка нажатия»
    /// is the current effect.
    var isAnalogPressLightingSelected: Bool {
        analogPressLightingEnabled && lighting.effect == LightingCatalog.pressToLightCode && !equalizerEnabled
    }

    /// True while the keyboard is actually driven by the analog press lighting: selected,
    /// connected, not flashing and not showing the volume/brightness OSD.
    var isAnalogPressLightingActive: Bool {
        isAnalogPressLightingSelected && isReady && !isFlashing && !osdActive && analogShownColors != nil
    }

    func setAnalogPressLightingEnabled(_ enabled: Bool) {
        guard analogPressLightingEnabled != enabled else { return }
        analogPressLightingEnabled = enabled
        persist()
        cancelAnalogLighting()
        updateLiveTracking()
        if isReady, !isFlashing {
            scheduleLightingPush()
        }
    }

    /// Stops the analog update loop and forgets the frame shown on the keyboard. The caller
    /// decides what the keyboard shows next (`pushLighting` or an OSD frame).
    func cancelAnalogLighting() {
        analogDirty = false
        analogShownColors = nil
        analogUpdateTask?.cancel()
        analogUpdateTask = nil
    }

    /// Called after every finished key-tracking cycle. Only marks the state dirty; the coalescing
    /// loop renders the latest depths after each packet round-trip, so fast typing never builds
    /// a backlog.
    func scheduleAnalogLightingUpdate() {
        guard isAnalogPressLightingActive else { return }
        analogDirty = true
        guard analogUpdateTask == nil else { return }
        analogUpdateTask = Task { [weak self] in
            await self?.runAnalogLightingLoop()
        }
    }

    private func runAnalogLightingLoop() async {
        while analogDirty, !Task.isCancelled {
            analogDirty = false
            guard isAnalogPressLightingActive, let shown = analogShownColors else { break }
            let target = AnalogPressLighting.colors(depths: liveDepthPercent, colorIndex: lighting.colorIndex)
            let changes = LightingOSD.changedColors(from: shown, to: target)
            guard !changes.isEmpty else { continue }
            let brightness = lighting.brightness
            do {
                // Tracking is suspended around the lighting write and resumed afterwards, so the
                // live depth stream keeps flowing while the analog lighting is updated.
                try await session.applyCustomLightingChanges(changes, brightness: brightness)
                if isAnalogPressLightingActive {
                    analogShownColors = target
                } else {
                    break
                }
            } catch is CancellationError {
                break
            } catch {
                // Unknown keyboard state: forget the frame so the next baseline push restores it.
                analogShownColors = nil
                if isReady, !isFlashing {
                    lightingRecoveryPending = true
                    scheduleLightingRecovery()
                }
                break
            }
        }
        analogUpdateTask = nil
        if analogDirty { scheduleAnalogLightingUpdate() }
    }
}
