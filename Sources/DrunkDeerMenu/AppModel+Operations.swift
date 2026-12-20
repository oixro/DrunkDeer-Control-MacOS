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
        selectedTriggerSlots = [slot]
    }

    /// ⌥-click adds/removes a key from the Rapid Trigger multi-selection. The last clicked key is
    /// the primary key (sliders show its values, live badge follows it, edits apply to all selected).
    func toggleTriggerSlotSelection(_ slot: Int) {
        guard keySettings.indices.contains(slot) else { return }
        var selection = selectedTriggerSlots
        if selection.contains(slot) {
            guard selection.count > 1 else { return }
            selection.remove(slot)
            if selectedTriggerSlot == slot {
                selectedTriggerSlot = selection.sorted().first ?? slot
            }
        } else {
            selection.insert(slot)
            selectedTriggerSlot = slot
        }
        selectedTriggerSlots = selection
    }

    private func updateTrigger(_ value: Double, kind: KeyPointKind) {
        let slots = selectedTriggerSlots.isEmpty ? [selectedTriggerSlot] : Array(selectedTriggerSlots)
        let step = triggerStep
        let clamped: Double
        switch kind {
        case .actuation:
            clamped = min(max(value, 0.2), triggerMaxAP)
        case .downstroke, .upstroke:
            clamped = min(max(value, 0.0), triggerMaxDSUS)
        }
        let rounded = (clamped / step).rounded() * step
        for slot in slots where keySettings.indices.contains(slot) {
            var setting = keySettings[slot]
            switch kind {
            case .actuation: setting.actuationPoint = rounded
            case .downstroke: setting.downstroke = rounded
            case .upstroke: setting.upstroke = rounded
            }
            keySettings[slot] = setting
        }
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
        guard RemapDefaults.isEditable(layer: selectedRemapLayer, slot: slot) else { return }
        selectedRemapSlot = slot
    }

    func selectRemapLayer(_ layer: RemapLayer) {
        guard selectedRemapLayer != layer else { return }
        selectedRemapLayer = layer
        if !RemapDefaults.isEditable(layer: layer, slot: selectedRemapSlot) {
            selectedRemapSlot = 63
        }
    }

    func overrides(for layer: RemapLayer) -> [Int: RemapBinding] {
        switch layer {
        case .base: return remapOverrides
        case .fn1: return fn1Overrides
        case .fn2: return fn2Overrides
        }
    }

    private func storeOverrides(_ overrides: [Int: RemapBinding], for layer: RemapLayer) {
        switch layer {
        case .base: remapOverrides = overrides
        case .fn1: fn1Overrides = overrides
        case .fn2: fn2Overrides = overrides
        }
    }

    func effectiveRemapBinding(for slot: Int, layer: RemapLayer? = nil) -> RemapBinding? {
        let layer = layer ?? selectedRemapLayer
        return overrides(for: layer)[slot] ?? RemapDefaults.defaultBinding(for: layer, slot: slot)
    }

    func setRemapBinding(_ binding: RemapBinding?) {
        let layer = selectedRemapLayer
        let slot = selectedRemapSlot
        guard RemapDefaults.isEditable(layer: layer, slot: slot) else { return }
        let baseline = RemapDefaults.defaultBinding(for: layer, slot: slot)
        var map = overrides(for: layer)
        if let binding, !binding.isEmpty, binding != baseline {
            map[slot] = binding
        } else {
            map.removeValue(forKey: slot)
        }
        storeOverrides(map, for: layer)
        remapRevision += 1
        remapDirty = true
        persist()
    }

    func resetRemapLayer() {
        let layer = selectedRemapLayer
        guard !overrides(for: layer).isEmpty else { return }
        storeOverrides([:], for: layer)
        remapRevision += 1
        remapDirty = true
        persist()
    }

    func remapHighlightedSlots(for layer: RemapLayer) -> Set<Int> {
        var slots = Set(overrides(for: layer).keys)
        if layer == .fn2 {
            slots.formUnion(RemapDefaults.fn2Factory.keys)
        }
        return slots
    }

    func disabledRemapSlots(for layer: RemapLayer) -> Set<Int> {
        RemapDefaults.disabledSlots(for: layer)
    }

    func hasRemapOverride(for slot: Int, layer: RemapLayer? = nil) -> Bool {
        overrides(for: layer ?? selectedRemapLayer)[slot] != nil
    }

    func remapKeyLabel(for slot: Int) -> String {
        KeyboardLayout.key(slot: slot)?.label ?? "—"
    }

    func remapTitle(for slot: Int) -> String {
        let layer = selectedRemapLayer
        if let binding = overrides(for: layer)[slot] {
            return RemapKeyCatalog.title(for: binding)
        }
        if let baseline = RemapDefaults.defaultBinding(for: layer, slot: slot), !baseline.isEmpty {
            switch layer {
            case .base:
                if let key = KeyboardLayout.key(slot: slot) {
                    return "\(key.label) (по умолчанию)"
                }
                return "\(RemapKeyCatalog.title(for: baseline)) (по умолчанию)"
            case .fn2:
                return "\(RemapKeyCatalog.title(for: baseline)) (по умолчанию)"
            case .fn1:
                return RemapKeyCatalog.title(for: baseline)
            }
        }
        return layer == .base ? "—" : "Не назначено"
    }

    func remapMenuTitle(for slot: Int) -> String {
        let layer = selectedRemapLayer
        if let binding = overrides(for: layer)[slot] {
            return RemapKeyCatalog.title(for: binding)
        }
        if let baseline = RemapDefaults.defaultBinding(for: layer, slot: slot), !baseline.isEmpty {
            switch layer {
            case .base:
                if let key = KeyboardLayout.key(slot: slot) { return "По умолчанию — \(key.label)" }
            case .fn2:
                return "По умолчанию — \(RemapKeyCatalog.title(for: baseline))"
            case .fn1:
                break
            }
        }
        return layer == .base ? "По умолчанию" : "Не назначено"
    }

    func remapDefaultOptionTitle(for slot: Int) -> String {
        let layer = selectedRemapLayer
        if let baseline = RemapDefaults.defaultBinding(for: layer, slot: slot), !baseline.isEmpty {
            switch layer {
            case .base:
                return "По умолчанию"
            case .fn2:
                return "По умолчанию — \(RemapKeyCatalog.title(for: baseline))"
            case .fn1:
                break
            }
        }
        return "Не назначено"
    }

    var remapOverrideCount: Int {
        remapOverrides.count + fn1Overrides.count + fn2Overrides.count
    }

    func applyRemap() {
        guard isReady, let device, device.specs.isSupported, !isFlashing else { return }
        let base = remapOverrides
        let fn1 = fn1Overrides
        let fn2 = fn2Overrides
        let rt = rtEnabled
        let revision = remapRevision
        enqueue { [weak self] in
            guard let self else { return }
            do {
                try await self.session.applyRemap(
                    overrides: base, fn1Overrides: fn1, fn2Overrides: fn2, rtEnabled: rt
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
            let previous = lighting.effect
            let valid = LightingCatalog.isValid(code: effect) ? effect : 0
            if valid == 0, previous != 0 { lighting.lastActiveEffect = previous }
            lighting.effect = valid
            if valid != 0 { lighting.lastActiveEffect = valid }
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

    /// Hides a lighting preset from the effect lists (stored locally; the keyboard is untouched).
    /// Effect 0 («Выкл.») is always available so the lighting can always be turned off.
    func hideLightingEffect(_ code: UInt8) {
        guard code != 0, LightingCatalog.isValid(code: code), !hiddenLightingEffects.contains(code) else { return }
        hiddenLightingEffects.insert(code)
        persist()
    }

    /// Brings a preset back into the normal effect lists (still available from «Скрытое»).
    func unhideLightingEffect(_ code: UInt8) {
        guard hiddenLightingEffects.remove(code) != nil else { return }
        persist()
    }

    /// Popover quick switch: Off remembers the last non-zero effect; On restores it.
    func setLightingEnabled(_ enabled: Bool) {
        if enabled {
            guard lighting.effect == 0 else { return }
            let restored: UInt8
            if let last = lighting.lastActiveEffect, last != 0, LightingCatalog.isValid(code: last) {
                restored = last
            } else {
                restored = 2 // «Постоянный свет»
            }
            updateLighting(effect: restored)
        } else {
            guard lighting.effect != 0 else { return }
            updateLighting(effect: 0)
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

    func livePercent(for slot: Int) -> Double {
        liveDepthPercent.indices.contains(slot) ? liveDepthPercent[slot] : 0
    }

    func clearReapplyIfNeeded() {
        if needsReapply { needsReapply = false }
    }
}
