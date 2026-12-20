import Foundation
import DrunkDeerKit

enum KeyPointKind {
    case actuation
    case downstroke
    case upstroke
}

@MainActor
extension AppModel {
    var precision: WirePrecision {
        device?.specs.precision ?? .legacy
    }

    var triggerMaxAP: Double {
        precision == .legacy ? 3.3 : 2.0
    }

    var triggerMaxDSUS: Double {
        precision == .legacy ? 3.1 : 2.0
    }

    var triggerStep: Double {
        precision == .legacy ? 0.1 : 0.01
    }

    // MARK: Rapid Trigger

    func selectTriggerSlot(_ slot: Int) {
        guard keySettings.indices.contains(slot) else { return }
        selectedTriggerSlot = slot
    }

    private func updateTrigger(_ value: Double, kind: KeyPointKind) {
        guard keySettings.indices.contains(selectedTriggerSlot) else { return }
        let step = triggerStep
        let clamped: Double
        switch kind {
        case .actuation:
            clamped = min(max(value, 0.2), triggerMaxAP)
        case .downstroke, .upstroke:
            clamped = min(max(value, 0.0), triggerMaxDSUS)
        }
        let rounded = (clamped / step).rounded() * step
        var setting = keySettings[selectedTriggerSlot]
        switch kind {
        case .actuation: setting.actuationPoint = rounded
        case .downstroke: setting.downstroke = rounded
        case .upstroke: setting.upstroke = rounded
        }
        keySettings[selectedTriggerSlot] = setting
        keySettingsRevision += 1
        keyPointsDirty = true
        persist()
    }

    func setActuationPoint(_ value: Double) { updateTrigger(value, kind: .actuation) }
    func setDownstroke(_ value: Double) { updateTrigger(value, kind: .downstroke) }
    func setUpstroke(_ value: Double) { updateTrigger(value, kind: .upstroke) }

    func copyTriggerToAllKeys() {
        guard keySettings.indices.contains(selectedTriggerSlot) else { return }
        let setting = keySettings[selectedTriggerSlot]
        keySettings = Array(repeating: setting, count: PersistedState.keyCount)
        keySettingsRevision += 1
        keyPointsDirty = true
        persist()
    }

    func requestRapidTrigger(_ enabled: Bool) {
        guard isReady, let device, device.specs.isSupported, !isFlashing else { return }
        rtEnabled = enabled
        let settingsSnapshot = keySettings
        let revision = keySettingsRevision
        enqueue { [weak self] in
            guard let self else { return }
            do {
                try await self.session.setRapidTrigger(enabled: enabled, keySettings: settingsSnapshot)
                if enabled, self.keySettingsRevision == revision { self.keyPointsDirty = false }
                self.clearReapplyIfNeeded()
                self.persist()
                self.showStatus(enabled ? "Rapid Trigger включён" : "Rapid Trigger выключен", .success)
            } catch {
                self.rtEnabled = !enabled
                self.showStatus("Не удалось переключить Rapid Trigger: \(error.localizedDescription)", .error, autoClear: false)
            }
        }
    }

    func applyKeyPoints() {
        guard isReady, let device, device.specs.isSupported, !isFlashing else { return }
        let settingsSnapshot = keySettings
        let rtSnapshot = rtEnabled
        let revision = keySettingsRevision
        enqueue { [weak self] in
            guard let self else { return }
            do {
                try await self.session.applyKeyPoints(settings: settingsSnapshot, rtEnabled: rtSnapshot)
                if self.keySettingsRevision == revision { self.keyPointsDirty = false }
                self.clearReapplyIfNeeded()
                self.persist()
                self.showStatus("Точки срабатывания сохранены", .success)
            } catch {
                self.showStatus("Не удалось применить точки: \(error.localizedDescription)", .error, autoClear: false)
            }
        }
    }

    // MARK: Remap

    func selectRemapSlot(_ slot: Int) {
        guard KeyboardLayout.remappableSlots.contains(slot) else { return }
        selectedRemapSlot = slot
    }

    func setRemapUsage(_ usage: UInt8?) {
        guard let key = KeyboardLayout.key(slot: selectedRemapSlot),
              KeyboardLayout.remappableSlots.contains(selectedRemapSlot) else { return }
        if let usage, usage != key.defaultHIDUsage {
            remapOverrides[selectedRemapSlot] = usage
        } else {
            remapOverrides.removeValue(forKey: selectedRemapSlot)
        }
        remapRevision += 1
        remapDirty = true
        persist()
    }

    func resetRemaps() {
        guard !remapOverrides.isEmpty else { return }
        remapOverrides = [:]
        remapRevision += 1
        remapDirty = true
        persist()
    }

    func remapKeyLabel(for slot: Int) -> String {
        KeyboardLayout.key(slot: slot)?.label ?? "—"
    }

    func remapTitle(for slot: Int) -> String {
        if let usage = remapOverrides[slot] {
            return HIDKeyCatalog.title(usage: usage)
        }
        if let key = KeyboardLayout.key(slot: slot) {
            return "\(key.label) (по умолчанию)"
        }
        return "—"
    }

    func remapMenuTitle(for slot: Int) -> String {
        if let usage = remapOverrides[slot] { return HIDKeyCatalog.title(usage: usage) }
        if let key = KeyboardLayout.key(slot: slot) { return "По умолчанию — \(key.label)" }
        return "По умолчанию"
    }

    func applyRemap() {
        guard isReady, let device, device.specs.isSupported, !isFlashing else { return }
        let overrides = remapOverrides
        let rt = rtEnabled
        let revision = remapRevision
        enqueue { [weak self] in
            guard let self else { return }
            do {
                try await self.session.applyRemap(
                    baseMap: KeyboardLayout.defaultHidMap(), overrides: overrides, rtEnabled: rt
                )
                if self.remapRevision == revision { self.remapDirty = false }
                self.clearReapplyIfNeeded()
                self.persist()
                self.showStatus("Раскладка сохранена", .success)
            } catch {
                self.showStatus("Не удалось сохранить раскладку: \(error.localizedDescription)", .error, autoClear: false)
            }
        }
    }

    // MARK: Lighting

    func updateLighting(effect: UInt8? = nil, colorIndex: UInt8? = nil, brightness: UInt8? = nil, speed: UInt8? = nil) {
        guard !isFlashing else { return }
        if let effect {
            lighting.effect = LightingCatalog.isValid(code: effect) ? effect : 0
        }
        if let colorIndex {
            lighting.colorIndex = min(colorIndex, PersistedState.maxColorIndex)
        }
        if let brightness {
            lighting.brightness = min(brightness, PersistedState.maxLevel)
        }
        if let speed {
            lighting.speed = min(speed, PersistedState.maxLevel)
        }
        persist()
        lightingDebounceTask?.cancel()
        lightingDebounceTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 180_000_000)
            guard !Task.isCancelled, let self else { return }
            self.enqueue { [weak self] in
                await self?.pushLighting()
            }
        }
    }

    private func pushLighting() async {
        guard isReady, let device, device.specs.isSupported, !isFlashing else { return }
        let state = lighting
        do {
            try await session.applyLighting(state)
            clearReapplyIfNeeded()
            persist()
            showStatus("Подсветка обновлена", .success)
        } catch {
            showStatus("Не удалось применить подсветку: \(error.localizedDescription)", .error, autoClear: false)
        }
    }

    func clearReapplyIfNeeded() {
        if needsReapply { needsReapply = false }
    }
}
