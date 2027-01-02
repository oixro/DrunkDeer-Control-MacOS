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

    // MARK: Rapid Trigger / key points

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

    /// Replaces the multi-selection (preset buttons: WASD, all keys, letters, digits).
    func selectTriggerSlots(_ slots: Set<Int>) {
        let valid = slots.filter { keySettings.indices.contains($0) }
        guard !valid.isEmpty else { return }
        selectedTriggerSlots = valid
        if !valid.contains(selectedTriggerSlot) {
            selectedTriggerSlot = valid.sorted().first ?? selectedTriggerSlot
        }
    }

    func selectTriggerPresetWASD() {
        // W=44, A=64, S=65, D=66.
        selectTriggerSlots([44, 64, 65, 66])
    }

    func selectTriggerPresetAll() {
        selectTriggerSlots(Set(KeyboardLayout.flat.map(\.slot)))
    }

    func selectTriggerPresetLetters() {
        let letters = KeyboardLayout.flat.filter { key in
            key.defaultHIDUsage >= 0x04 && key.defaultHIDUsage <= 0x1D
        }
        selectTriggerSlots(Set(letters.map(\.slot)))
    }

    func selectTriggerPresetDigits() {
        let digits = KeyboardLayout.flat.filter { key in
            key.defaultHIDUsage >= 0x1E && key.defaultHIDUsage <= 0x27
        }
        selectTriggerSlots(Set(digits.map(\.slot)))
    }

    func clearTriggerSelection() {
        selectedTriggerSlots = [selectedTriggerSlot]
    }

    func resetTriggerKey() {
        let slots = selectedTriggerSlots.isEmpty ? [selectedTriggerSlot] : Array(selectedTriggerSlots)
        for slot in slots where keySettings.indices.contains(slot) {
            keySettings[slot] = KeySetting()
        }
        keySettingsRevision += 1
        keyPointsDirty = true
        persist()
    }

    func resetAllTriggerKeys() {
        keySettings = Array(repeating: KeySetting(), count: PersistedState.keyCount)
        keySettingsRevision += 1
        keyPointsDirty = true
        persist()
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
        if kind == .upstroke {
            // Mirrors the official web driver: touching the RDT release-key sensitivity slider
            // resets the group's hidden offsets to the driver's post-interaction defaults.
            for index in rdtGroups.indices {
                if let main = rdtGroups[index].mainSlot, slots.contains(main) {
                    rdtGroups[index].x2Active = 0.05
                    rdtGroups[index].x2Reset = 1.5
                }
            }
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
        let previous = (rtEnabled, rdtEnabled, lwEnabled, activeRtpTarget)
        rtEnabled = enabled
        if !enabled {
            rdtEnabled = false
            lwEnabled = false
            activeRtpTarget = nil
        }
        applyTriggerConfiguration(
            status: enabled ? L10n.t("Rapid Trigger включён", "Rapid Trigger enabled") : L10n.t("Rapid Trigger выключен", "Rapid Trigger disabled"),
            failurePrefix: L10n.t("Не удалось переключить Rapid Trigger", "Failed to toggle Rapid Trigger")
        ) { [weak self] in
            guard let self else { return }
            self.rtEnabled = previous.0
            self.rdtEnabled = previous.1
            self.lwEnabled = previous.2
            self.activeRtpTarget = previous.3
        }
    }

    func applyKeyPoints() {
        applyTriggerConfiguration()
    }

    /// Unified save: key points, common switch, remap layers and RDT/Last Win pair entries.
    func applyTriggerConfiguration(
        status: String? = nil,
        failurePrefix: String? = nil,
        rollback: (() -> Void)? = nil
    ) {
        let status = status ?? L10n.t("Настройки срабатывания сохранены", "Trigger settings saved")
        let failurePrefix = failurePrefix ?? L10n.t("Не удалось применить настройки срабатывания", "Failed to apply trigger settings")
        guard isReady, let device, device.specs.isSupported, !isFlashing else { return }
        let keySettingsSnapshot = keySettings
        let rt = rtEnabled
        let rdt = rdtEnabled
        let lw = lwEnabled
        let lwReplace = lwReplaceEnabled
        let rdtSnapshot = rdtGroups
        let lwSnapshot = lwGroups
        let base = remapOverrides
        let fn1 = fn1Overrides
        let fn2 = fn2Overrides
        let revision = keySettingsRevision
        let remapRevisionSnapshot = remapRevision
        enqueue { [weak self] in
            guard let self else { return }
            do {
                try await self.session.applyConfiguration(
                    keySettings: keySettingsSnapshot,
                    rt: rt,
                    rdt: rdt,
                    lw: lw,
                    lwReplace: lwReplace,
                    rdtGroups: rdtSnapshot,
                    lwGroups: lwSnapshot,
                    baseOverrides: base,
                    fn1Overrides: fn1,
                    fn2Overrides: fn2
                )
                if self.keySettingsRevision == revision { self.keyPointsDirty = false }
                if self.remapRevision == remapRevisionSnapshot { self.remapDirty = false }
                self.clearReapplyIfNeeded()
                self.persist()
                self.showStatus(status, .success)
            } catch {
                rollback?()
                self.showStatus("\(failurePrefix): \(error.localizedDescription)", .error, autoClear: false)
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

    /// «Сбросить всё» on the Keys tab: clears overrides on all three layers.
    func resetAllRemapLayers() {
        guard remapOverrideCount > 0 else { return }
        remapOverrides = [:]
        fn1Overrides = [:]
        fn2Overrides = [:]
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
            return L10n.catalog(RemapKeyCatalog.title(for: binding))
        }
        if let baseline = RemapDefaults.defaultBinding(for: layer, slot: slot), !baseline.isEmpty {
            switch layer {
            case .base:
                if let key = KeyboardLayout.key(slot: slot) {
                    return L10n.t("\(key.label) (по умолчанию)", "\(key.label) (default)")
                }
                return L10n.t("\(L10n.catalog(RemapKeyCatalog.title(for: baseline))) (по умолчанию)", "\(L10n.catalog(RemapKeyCatalog.title(for: baseline))) (default)")
            case .fn2:
                return L10n.t("\(L10n.catalog(RemapKeyCatalog.title(for: baseline))) (по умолчанию)", "\(L10n.catalog(RemapKeyCatalog.title(for: baseline))) (default)")
            case .fn1:
                return L10n.catalog(RemapKeyCatalog.title(for: baseline))
            }
        }
        return layer == .base ? "—" : L10n.t("Не назначено", "Not assigned")
    }

    func remapMenuTitle(for slot: Int) -> String {
        let layer = selectedRemapLayer
        if let binding = overrides(for: layer)[slot] {
            return L10n.catalog(RemapKeyCatalog.title(for: binding))
        }
        if let baseline = RemapDefaults.defaultBinding(for: layer, slot: slot), !baseline.isEmpty {
            switch layer {
            case .base:
                if let key = KeyboardLayout.key(slot: slot) {
                    return L10n.t("По умолчанию — \(key.label)", "Default — \(key.label)")
                }
            case .fn2:
                return L10n.t("По умолчанию — \(L10n.catalog(RemapKeyCatalog.title(for: baseline)))", "Default — \(L10n.catalog(RemapKeyCatalog.title(for: baseline)))")
            case .fn1:
                break
            }
        }
        return layer == .base ? L10n.t("По умолчанию", "Default") : L10n.t("Не назначено", "Not assigned")
    }

    func remapDefaultOptionTitle(for slot: Int) -> String {
        let layer = selectedRemapLayer
        if let baseline = RemapDefaults.defaultBinding(for: layer, slot: slot), !baseline.isEmpty {
            switch layer {
            case .base:
                return L10n.t("По умолчанию", "Default")
            case .fn2:
                return L10n.t("По умолчанию — \(L10n.catalog(RemapKeyCatalog.title(for: baseline)))", "Default — \(L10n.catalog(RemapKeyCatalog.title(for: baseline)))")
            case .fn1:
                break
            }
        }
        return L10n.t("Не назначено", "Not assigned")
    }

    var remapOverrideCount: Int {
        remapOverrides.count + fn1Overrides.count + fn2Overrides.count
    }

    func applyRemap() {
        applyTriggerConfiguration(
            status: L10n.t("Раскладка сохранена", "Keymap saved"),
            failurePrefix: L10n.t("Не удалось сохранить раскладку", "Failed to save keymap")
        )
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
        if !isAnalogPressLightingSelected {
            cancelAnalogLighting()
        }
        updateLiveTracking()
        scheduleLightingPush()
    }

    func scheduleLightingPush() {
        // Any explicit lighting change replaces the transient OSD frame; the debounced push
        // below applies the new saved lighting.
        cancelLightingOSD(restore: false)
        lightingDebounceTask?.cancel()
        lightingDebounceTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 180_000_000)
            guard !Task.isCancelled, let self else { return }
            self.enqueue { [weak self] in
                await self?.pushLighting()
            }
        }
    }

    /// Applies a colour to the given keys of the «Своя подсветка» effect and pushes the custom
    /// lighting packets. Colours are stored locally in the app state.
    func setCustomLightingColor(hex: String, for slots: Set<Int>) {
        guard !isFlashing, !slots.isEmpty else { return }
        let cleaned = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")).uppercased()
        guard cleaned.count == 6, cleaned.allSatisfy({ $0.isHexDigit }) else { return }
        var changed = false
        for slot in slots where keySettings.indices.contains(slot) {
            if customLightingColors[slot] != cleaned {
                customLightingColors[slot] = cleaned
                changed = true
            }
        }
        guard changed else { return }
        if lighting.effect != LightingCatalog.customLightingCode {
            updateLighting(effect: LightingCatalog.customLightingCode)
        } else {
            persist()
            scheduleLightingPush()
        }
    }

    func clearCustomLightingColors(for slots: Set<Int>) {
        guard !isFlashing, !slots.isEmpty else { return }
        var changed = false
        for slot in slots {
            if customLightingColors.removeValue(forKey: slot) != nil { changed = true }
        }
        guard changed else { return }
        persist()
        if lighting.effect == LightingCatalog.customLightingCode {
            scheduleLightingPush()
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

    /// How often a failed lighting baseline is retried quietly.
    static let lightingRecoveryInterval: UInt64 = 1_000_000_000

    func pushLighting(announce: Bool = true, reportsErrors: Bool = true) async {
        guard isReady, let device, device.specs.isSupported, !isFlashing else { return }
        // The keyboard is about to show the saved lighting, not an OSD frame.
        osdShownColors = nil
        let state = lighting
        let colors = customLightingColors
        do {
            if equalizerEnabled {
                // The audio equalizer takes the keyboard over with a host-driven «Своя подсветка»
                // frame built from the latest interpolated display levels (all keys dark while
                // silent).
                let target = equalizerColors(levels: equalizerDisplayLevels)
                let eqState = LightingState(
                    effect: LightingCatalog.customLightingCode,
                    colorIndex: 0,
                    brightness: equalizerBrightness,
                    speed: 0
                )
                try await session.applyLighting(eqState, customColors: target)
                equalizerShownColors = target
                scheduleEqualizerUpdate()
            } else if isAnalogPressLightingSelected {
                // Analog press lighting replaces the built-in effect 5 with a host-driven
                // «Своя подсветка» frame (keys at rest are off, pressed keys follow the depth).
                let target = AnalogPressLighting.colors(depths: liveDepthPercent, colorIndex: lighting.colorIndex)
                let analogState = LightingState(
                    effect: LightingCatalog.customLightingCode,
                    colorIndex: 0,
                    brightness: lighting.brightness,
                    speed: 0
                )
                try await session.applyLighting(analogState, customColors: target)
                analogShownColors = target
                equalizerShownColors = nil
                scheduleAnalogLightingUpdate()
            } else {
                analogShownColors = nil
                equalizerShownColors = nil
                try await session.applyLighting(state, customColors: colors)
            }
            lightingRetryScheduled = false
            if let id = lightingErrorStatusID, status?.id == id { status = nil }
            lightingErrorStatusID = nil
            cancelLightingRecovery()
            persist()
            if announce {
                showStatus(L10n.t("Подсветка обновлена", "Lighting updated"), .success)
            }
        } catch is CancellationError {
            // Cancelled before anything was sent (e.g. a recovery push superseded by a newer
            // baseline): leave the state to the push that succeeded.
            return
        } catch {
            analogShownColors = nil
            equalizerShownColors = nil
            if reportsErrors {
                showStatus(L10n.t("Не удалось применить подсветку: \(error.localizedDescription)", "Failed to apply lighting: \(error.localizedDescription)"), .error, autoClear: false)
                lightingErrorStatusID = status?.id
            }
            if case HIDError.transport = error {
                if !lightingRetryScheduled {
                    // A stale HID handle (e.g. after USB re-enumeration) fails SetReport until the
                    // device is reopened. Reconnect once and re-apply the desired lighting state.
                    lightingRetryScheduled = true
                    hid.recoverConnection()
                    Task { [weak self] in
                        try? await Task.sleep(nanoseconds: 1_500_000_000)
                        guard let self, self.isReady, !self.isFlashing else { return }
                        self.scheduleLightingPush()
                    }
                }
            } else if isReady, !isFlashing {
                // Transient HID refusal (e.g. kIOReturnNotPermitted while secure input is on):
                // keep re-pushing the baseline quietly until it succeeds. If the device went
                // away mid-push (`.disconnected`/permission denied), do not re-arm: the next
                // attach pushes the baseline itself.
                lightingRecoveryPending = true
                scheduleLightingRecovery()
            }
        }
    }

    /// Retries the lighting baseline after a transient HID failure (e.g. macOS rejects
    /// `SetReport` with `kIOReturnNotPermitted` while secure input is active). Keeps retrying
    /// quietly once a second until a push succeeds, the device goes away (`deviceClosed` /
    /// permission denied / firmware start cancel it) or the app quits.
    func scheduleLightingRecovery() {
        guard lightingRecoveryTask == nil else { return }
        lightingRecoveryGeneration &+= 1
        let generation = lightingRecoveryGeneration
        lightingRecoveryTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: Self.lightingRecoveryInterval)
                guard let self, !Task.isCancelled, self.lightingRecoveryGeneration == generation else { return }
                guard self.lightingRecoveryPending else { break }
                // A missing keyboard ends the recovery loop; the next attach pushes the baseline.
                guard self.isReady else { break }
                guard !self.isFlashing, !self.osdActive else { continue }
                await self.pushLighting(announce: false, reportsErrors: false)
            }
            if let self, self.lightingRecoveryGeneration == generation {
                self.lightingRecoveryTask = nil
                self.lightingRecoveryPending = false
            }
        }
    }

    func cancelLightingRecovery() {
        lightingRecoveryPending = false
        lightingRecoveryGeneration &+= 1
        lightingRecoveryTask?.cancel()
        lightingRecoveryTask = nil
    }

    func livePercent(for slot: Int) -> Double {
        liveDepthPercent.indices.contains(slot) ? liveDepthPercent[slot] : 0
    }

    func clearReapplyIfNeeded() {
        if needsReapply { needsReapply = false }
    }
}
