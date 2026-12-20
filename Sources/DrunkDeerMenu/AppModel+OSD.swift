import Foundation
import DrunkDeerKit

/// Keyboard level indicator (OSD): while the knob changes system volume or display brightness,
/// the app temporarily streams «Своя подсветка» frames showing the level as a bottom-up bar
/// (volume — green→red gradient, brightness — white) and then restores the saved lighting.
@MainActor
extension AppModel {
    static let osdHideDelay: UInt64 = 1_200_000_000
    static let osdPollInterval: UInt64 = 50_000_000
    static let osdSystemSettleDelay: UInt64 = 45_000_000

    /// Entry point from `KnobBrightnessMonitor`: volume keys (0/1/7) and brightness keys (2/3).
    func handleKnobKey(_ keyType: Int) {
        guard lightingOSDEnabled, isReady, !isFlashing else { return }
        let kind: LightingOSD.Kind
        if KnobModifier.isBrightnessKeyType(keyType) {
            kind = .brightness
        } else if KnobModifier.isVolumeKeyType(keyType) {
            kind = .volume
        } else {
            return
        }
        showLightingOSD(kind)
    }

    private func showLightingOSD(_ kind: LightingOSD.Kind) {
        if osdKind != kind {
            osdKind = kind
            osdRenderedLevel = -1
        }
        osdActive = true
        // The OSD temporarily takes the keyboard over; the analog press lighting / equalizer
        // resume from their baseline frames when the OSD hides.
        analogShownColors = nil
        equalizerShownColors = nil
        osdHideTask?.cancel()
        osdHideTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.osdHideDelay)
            guard !Task.isCancelled, let self else { return }
            self.finishLightingOSD()
        }
        guard osdRefreshTask == nil else { return }
        osdRefreshTask = Task { [weak self] in
            // The system applies the volume/brightness key only after the event tap returns, so
            // give it a moment before reading the new level.
            try? await Task.sleep(nanoseconds: Self.osdSystemSettleDelay)
            await self?.runLightingOSDLoop()
        }
    }

    /// Polls the system level until the OSD hides, sending a frame only when the level changes.
    /// Runs on the main actor and awaits every frame, so knob detents never build up a backlog.
    private func runLightingOSDLoop() async {
        while !Task.isCancelled, osdActive, isReady, !isFlashing, let kind = osdKind {
            let level = SystemLevelReader.level(for: kind)
            if level != osdRenderedLevel {
                osdRenderedLevel = level
                await applyLightingOSDFrame(kind: kind, level: level)
            } else {
                try? await Task.sleep(nanoseconds: Self.osdPollInterval)
            }
        }
        osdRefreshTask = nil
    }

    private var osdBrightness: UInt8 {
        let level = lighting.brightness
        return level == 0 ? 5 : level
    }

    private func applyLightingOSDFrame(kind: LightingOSD.Kind, level: Double) async {
        guard osdActive, isReady, let device, device.specs.isSupported, !isFlashing else { return }
        let target = LightingOSD.colors(kind: kind, level: level)
        let brightness = osdBrightness
        if let shown = osdShownColors {
            // Level step: the keyboard updates listed keys in place, so send only the keys whose
            // colour changed (1–2 packets instead of 7). A full 7-packet frame briefly blanks the
            // keyboard, which is what made every volume step blink.
            let changes = LightingOSD.changedColors(from: shown, to: target)
            guard !changes.isEmpty else {
                osdShownColors = target
                return
            }
            do {
                try await session.applyCustomLightingChanges(changes, brightness: brightness, suspendTracking: false)
                osdShownColors = target
            } catch {
                // Unknown keyboard state after a failure: fall back to a full frame next time.
                osdShownColors = nil
            }
            return
        }
        let state = LightingState(
            effect: LightingCatalog.customLightingCode,
            colorIndex: 0,
            brightness: brightness,
            speed: 0
        )
        do {
            try await session.applyLighting(state, customColors: target)
            osdShownColors = target
        } catch {
            // Best-effort: the hide timer restores the saved lighting and reports failures.
        }
    }

    /// Hides the OSD after the idle delay and brings the saved lighting back on the keyboard.
    func finishLightingOSD() {
        guard osdActive else { return }
        cancelLightingOSD(restore: true)
    }

    /// Last-chance restore when the app quits while an OSD frame is still on the keyboard.
    /// Sends the saved lighting packets without waiting for ACKs (the run loop is about to end).
    func restoreLightingBeforeTermination() {
        audioTap.stop()
        guard osdActive || analogShownColors != nil || equalizerShownColors != nil, isReady, let device, device.specs.isSupported, !isFlashing else { return }
        let packets: [[UInt8]]
        if lighting.effect == LightingCatalog.customLightingCode {
            packets = Packets.customLightingPackets(colors: customLightingColors, brightness: lighting.brightness)
        } else {
            packets = [Packets.ledMode(lighting)]
        }
        for (index, packet) in packets.enumerated() {
            try? hid.sendNoAck(packet)
            if index < packets.count - 1 { usleep(15_000) }
        }
        osdActive = false
        osdShownColors = nil
        analogShownColors = nil
        analogDirty = false
        equalizerShownColors = nil
        equalizerDirty = false
    }

    /// Stops the OSD timers immediately. With `restore` the saved lighting is re-applied
    /// (unless the keyboard is gone); without it the caller is already pushing new lighting.
    func cancelLightingOSD(restore: Bool) {
        let wasActive = osdActive
        osdActive = false
        osdKind = nil
        osdRenderedLevel = -1
        osdShownColors = nil
        osdHideTask?.cancel()
        osdHideTask = nil
        guard restore, wasActive else { return }
        Task { [weak self] in
            await self?.pushLighting(announce: false)
        }
    }
}
