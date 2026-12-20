import Foundation
import DrunkDeerKit

@MainActor
extension AppModel {
    // MARK: RDT / Last Win toggles

    func requestRDT(_ enabled: Bool) {
        guard isReady, let device, device.specs.isSupported, !isFlashing else { return }
        let previous = (rtEnabled, rdtEnabled, lwEnabled, rdtGroups, activeRtpTarget)
        if enabled {
            rdtEnabled = true
            lwEnabled = false
            rtEnabled = true
            if rdtGroups.isEmpty {
                rdtGroups = [RDTGroup()]
            }
            armFirstIncompleteRDT()
        } else {
            rdtEnabled = false
            if case .rdtMain = activeRtpTarget { activeRtpTarget = nil }
            if case .rdtTrigger = activeRtpTarget { activeRtpTarget = nil }
        }
        persist()
        applyTriggerConfiguration(
            status: enabled ? L10n.t("Release Dual-Trigger включён", "Release Dual-Trigger enabled") : L10n.t("Release Dual-Trigger выключен", "Release Dual-Trigger disabled"),
            failurePrefix: L10n.t("Не удалось переключить Release Dual-Trigger", "Failed to toggle Release Dual-Trigger")
        ) { [weak self] in
            guard let self else { return }
            self.rtEnabled = previous.0
            self.rdtEnabled = previous.1
            self.lwEnabled = previous.2
            self.rdtGroups = previous.3
            self.activeRtpTarget = previous.4
        }
    }

    func requestLastWin(_ enabled: Bool) {
        guard isReady, let device, device.specs.isSupported, !isFlashing else { return }
        let previous = (rtEnabled, rdtEnabled, lwEnabled, lwGroups, activeRtpTarget)
        if enabled {
            lwEnabled = true
            rdtEnabled = false
            rtEnabled = true
            if lwGroups.isEmpty {
                lwGroups = [LWGroup()]
            }
            armFirstIncompleteLW()
        } else {
            lwEnabled = false
            if case .lwFirst = activeRtpTarget { activeRtpTarget = nil }
            if case .lwSecond = activeRtpTarget { activeRtpTarget = nil }
        }
        persist()
        applyTriggerConfiguration(
            status: enabled ? L10n.t("Last Win (SOCD) включён", "Last Win (SOCD) enabled") : L10n.t("Last Win (SOCD) выключен", "Last Win (SOCD) disabled"),
            failurePrefix: L10n.t("Не удалось переключить Last Win", "Failed to toggle Last Win")
        ) { [weak self] in
            guard let self else { return }
            self.rtEnabled = previous.0
            self.rdtEnabled = previous.1
            self.lwEnabled = previous.2
            self.lwGroups = previous.3
            self.activeRtpTarget = previous.4
        }
    }

    func requestLwReplace(_ enabled: Bool) {
        guard isReady, let device, device.specs.isSupported, !isFlashing else { return }
        let previous = lwReplaceEnabled
        lwReplaceEnabled = enabled
        persist()
        enqueue { [weak self] in
            guard let self else { return }
            do {
                try await self.session.setLwReplace(enabled)
                self.showStatus(
                    enabled ? L10n.t("Last Win: полная замена действия включена", "Last Win: replace full action enabled") : L10n.t("Last Win: полная замена действия выключена", "Last Win: replace full action disabled"),
                    .success
                )
            } catch {
                self.lwReplaceEnabled = previous
                self.persist()
                self.showStatus(L10n.t("Не удалось переключить замену действия: \(error.localizedDescription)", "Failed to toggle replace full action: \(error.localizedDescription)"), .error, autoClear: false)
            }
        }
    }

    // MARK: Group editing

    func addRDTGroup() {
        guard rdtGroups.count < PersistedState.maxRtpGroups else {
            showStatus(L10n.t("Можно создать не более \(PersistedState.maxRtpGroups) групп RDT", "You can create at most \(PersistedState.maxRtpGroups) RDT groups"), .error)
            return
        }
        rdtGroups.append(RDTGroup())
        activeRtpTarget = .rdtMain(rdtGroups.count - 1)
        keyPointsDirty = true
        persist()
    }

    func removeRDTGroup(_ index: Int) {
        guard rdtGroups.indices.contains(index) else { return }
        rdtGroups.remove(at: index)
        if rdtGroups.isEmpty {
            rdtGroups = [RDTGroup()]
        }
        if case .rdtMain(let active) = activeRtpTarget {
            activeRtpTarget = rdtGroups.indices.contains(active) ? .rdtMain(active) : .rdtMain(0)
        } else if case .rdtTrigger(let active) = activeRtpTarget {
            activeRtpTarget = rdtGroups.indices.contains(active) ? .rdtTrigger(active) : .rdtMain(0)
        }
        keyPointsDirty = true
        persist()
    }

    func addLWGroup() {
        guard lwGroups.count < PersistedState.maxRtpGroups else {
            showStatus(L10n.t("Можно создать не более \(PersistedState.maxRtpGroups) групп Last Win", "You can create at most \(PersistedState.maxRtpGroups) Last Win groups"), .error)
            return
        }
        lwGroups.append(LWGroup())
        activeRtpTarget = .lwFirst(lwGroups.count - 1)
        keyPointsDirty = true
        persist()
    }

    func removeLWGroup(_ index: Int) {
        guard lwGroups.indices.contains(index) else { return }
        lwGroups.remove(at: index)
        if lwGroups.isEmpty {
            lwGroups = [LWGroup()]
        }
        if case .lwFirst(let active) = activeRtpTarget {
            activeRtpTarget = lwGroups.indices.contains(active) ? .lwFirst(active) : .lwFirst(0)
        } else if case .lwSecond(let active) = activeRtpTarget {
            activeRtpTarget = lwGroups.indices.contains(active) ? .lwSecond(active) : .lwFirst(0)
        }
        keyPointsDirty = true
        persist()
    }

    func armRtpTarget(_ target: RtpEditTarget) {
        if activeRtpTarget == target {
            activeRtpTarget = nil
            return
        }
        activeRtpTarget = target
        if let slot = mainSlot(for: target), keySettings.indices.contains(slot) {
            selectedTriggerSlot = slot
            selectedTriggerSlots = [slot]
        }
    }

    private func armFirstIncompleteRDT() {
        if let index = rdtGroups.firstIndex(where: { $0.mainSlot == nil }) {
            activeRtpTarget = .rdtMain(index)
        } else if let index = rdtGroups.firstIndex(where: { $0.triggerSlot == nil }) {
            activeRtpTarget = .rdtTrigger(index)
        } else {
            activeRtpTarget = nil
        }
    }

    private func armFirstIncompleteLW() {
        if let index = lwGroups.firstIndex(where: { $0.firstSlot == nil }) {
            activeRtpTarget = .lwFirst(index)
        } else if let index = lwGroups.firstIndex(where: { $0.secondSlot == nil }) {
            activeRtpTarget = .lwSecond(index)
        } else {
            activeRtpTarget = nil
        }
    }

    private func mainSlot(for target: RtpEditTarget) -> Int? {
        switch target {
        case .rdtMain(let index), .rdtTrigger(let index):
            guard rdtGroups.indices.contains(index) else { return nil }
            return rdtGroups[index].mainSlot
        case .lwFirst(let index), .lwSecond(let index):
            guard lwGroups.indices.contains(index) else { return nil }
            return lwGroups[index].firstSlot
        }
    }

    /// Assigns a key clicked on the keyboard map to the currently armed RDT/Last Win slot.
    func assignTriggerKey(_ slot: Int) {
        guard let target = activeRtpTarget else { return }
        guard let key = KeyboardLayout.key(slot: slot) else { return }
        guard !RemapDefaults.protectedPhysicalSlots.contains(slot) else {
            showStatus(L10n.t("Клавиши Fn и Fn2 нельзя использовать в парах", "Fn and Fn2 keys cannot be used in pairs"), .error)
            return
        }
        switch target {
        case .rdtMain(let index):
            guard rdtGroups.indices.contains(index) else { activeRtpTarget = nil; return }
            if rdtGroups[index].triggerSlot == slot {
                showStatus(L10n.t("Клавиши пары должны быть разными", "The two keys in a pair must be different"), .error)
                return
            }
            if rdtGroups.indices.contains(where: { $0 != index && rdtGroups[$0].mainSlot == slot }) {
                showStatus(L10n.t("Клавиша \(key.label) уже используется как основная в другой паре RDT", "Key \(key.label) is already used as the press key in another RDT pair"), .error)
                return
            }
            rdtGroups[index].mainSlot = slot
            selectedTriggerSlot = slot
            selectedTriggerSlots = [slot]
            activeRtpTarget = rdtGroups[index].triggerSlot == nil ? .rdtTrigger(index) : nil
        case .rdtTrigger(let index):
            guard rdtGroups.indices.contains(index) else { activeRtpTarget = nil; return }
            if rdtGroups[index].mainSlot == slot {
                showStatus(L10n.t("Клавиши пары должны быть разными", "The two keys in a pair must be different"), .error)
                return
            }
            rdtGroups[index].triggerSlot = slot
            if let main = rdtGroups[index].mainSlot {
                selectedTriggerSlot = main
                selectedTriggerSlots = [main]
            }
            activeRtpTarget = nil
        case .lwFirst(let index):
            guard lwGroups.indices.contains(index) else { activeRtpTarget = nil; return }
            if lwGroups[index].secondSlot == slot || lwSlotUsedElsewhere(slot, excluding: index) {
                showStatus(L10n.t("Клавиша \(key.label) уже используется в другой паре Last Win", "Key \(key.label) is already used in another Last Win pair"), .error)
                return
            }
            lwGroups[index].firstSlot = slot
            selectedTriggerSlot = slot
            selectedTriggerSlots = [slot]
            activeRtpTarget = lwGroups[index].secondSlot == nil ? .lwSecond(index) : nil
        case .lwSecond(let index):
            guard lwGroups.indices.contains(index) else { activeRtpTarget = nil; return }
            if lwGroups[index].firstSlot == slot || lwSlotUsedElsewhere(slot, excluding: index) {
                showStatus(L10n.t("Клавиша \(key.label) уже используется в другой паре Last Win", "Key \(key.label) is already used in another Last Win pair"), .error)
                return
            }
            lwGroups[index].secondSlot = slot
            if let first = lwGroups[index].firstSlot {
                selectedTriggerSlot = first
                selectedTriggerSlots = [first]
            }
            activeRtpTarget = nil
        }
        keyPointsDirty = true
        persist()
    }

    private func lwSlotUsedElsewhere(_ slot: Int, excluding index: Int) -> Bool {
        for (other, group) in lwGroups.enumerated() where other != index {
            if group.firstSlot == slot || group.secondSlot == slot { return true }
        }
        return false
    }

    // MARK: UI helpers

    func rtpKeyLabel(_ slot: Int?) -> String {
        guard let slot, let key = KeyboardLayout.key(slot: slot) else { return L10n.t("Выбрать…", "Select…") }
        return key.code == "space" ? "Space" : key.label
    }

    /// Slots used by RDT/Last Win pairs, shown as dots on the keyboard map.
    var rtpPairHighlightedSlots: Set<Int> {
        var slots = Set<Int>()
        if rdtEnabled {
            for group in rdtGroups {
                if let slot = group.mainSlot { slots.insert(slot) }
                if let slot = group.triggerSlot { slots.insert(slot) }
            }
        }
        if lwEnabled {
            for group in lwGroups {
                if let slot = group.firstSlot { slots.insert(slot) }
                if let slot = group.secondSlot { slots.insert(slot) }
            }
        }
        return slots
    }

    var activeRtpHint: String? {
        guard let target = activeRtpTarget else { return nil }
        switch target {
        case .rdtMain(let index):
            return L10n.t("Кликните клавишу на схеме — она будет нажиматься в паре \(index + 1) (RDT)", "Click a key on the map — it will be the press key of RDT pair \(index + 1)")
        case .rdtTrigger(let index):
            return L10n.t("Кликните клавишу на схеме — при её отпускании сработает пара \(index + 1) (RDT)", "Click a key on the map — releasing it triggers RDT pair \(index + 1)")
        case .lwFirst(let index):
            return L10n.t("Кликните первую клавишу пары \(index + 1) (Last Win)", "Click the first key of Last Win pair \(index + 1)")
        case .lwSecond(let index):
            return L10n.t("Кликните вторую клавишу пары \(index + 1) (Last Win)", "Click the second key of Last Win pair \(index + 1)")
        }
    }

    func isArmed(_ target: RtpEditTarget) -> Bool {
        activeRtpTarget == target
    }
}
