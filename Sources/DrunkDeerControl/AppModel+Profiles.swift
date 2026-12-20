import Foundation
import DrunkDeerKit

@MainActor
extension AppModel {
    var activeProfileName: String {
        let stored = profiles.first { $0.id == activeProfileID }?.name ?? L10n.t("Профиль", "Profile")
        return L10n.profileName(stored)
    }

    func uniqueProfileName(base: String) -> String {
        let trimmed = base.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = trimmed.isEmpty ? L10n.t("Профиль", "Profile") : trimmed
        if !profiles.contains(where: { $0.name == fallback }) { return fallback }
        var number = 2
        while profiles.contains(where: { $0.name == "\(fallback) \(number)" }) {
            number += 1
        }
        return "\(fallback) \(number)"
    }

    private func applyProfileToLive(_ profile: ConfigurationProfile) {
        var keys = Array(profile.keySettings.prefix(PersistedState.keyCount))
        if keys.count < PersistedState.keyCount {
            keys.append(contentsOf: Array(repeating: KeySetting(), count: PersistedState.keyCount - keys.count))
        }
        keySettings = keys
        remapOverrides = profile.remapOverrides
        fn1Overrides = profile.fn1Overrides
        fn2Overrides = profile.fn2Overrides
        rdtGroups = profile.rdtGroups
        lwGroups = profile.lwGroups
        lwReplaceEnabled = profile.lwReplace
        lighting = profile.lighting
        customLightingColors = profile.customLightingColors
        activeRtpTarget = nil
        keySettingsRevision += 1
        remapRevision += 1
        keyPointsDirty = true
        remapDirty = true
    }

    func switchProfile(_ id: UUID) {
        guard id != activeProfileID, let target = profiles.first(where: { $0.id == id }) else { return }
        persist()
        activeProfileID = id
        applyProfileToLive(target)
        persist()
        showStatus(
            L10n.t("Профиль «\(L10n.profileName(target.name))» выбран — нажмите «Применить» на вкладке, чтобы записать его в клавиатуру", "Profile “\(L10n.profileName(target.name))” selected — press Apply on a tab to write it to the keyboard"),
            .info,
            autoClear: false
        )
        if isReady && !isFlashing { scheduleLightingPush() }
    }

    func createProfile() {
        persist()
        let name = uniqueProfileName(base: L10n.t("Профиль \(profiles.count + 1)", "Profile \(profiles.count + 1)"))
        let id = UUID()
        let snapshot = makeProfileSnapshot(id: id, name: name)
        profiles.append(snapshot)
        activeProfileID = id
        persist()
        showStatus(L10n.t("Создан профиль «\(name)»", "Profile “\(name)” created"), .success)
    }

    func duplicateProfile(_ id: UUID) {
        persist()
        guard let source = profiles.first(where: { $0.id == id }) else { return }
        let name = uniqueProfileName(base: L10n.t("\(L10n.profileName(source.name)) — копия", "\(L10n.profileName(source.name)) — copy"))
        var copy = source
        copy.id = UUID()
        copy.name = name
        profiles.append(copy)
        activeProfileID = copy.id
        applyProfileToLive(copy)
        persist()
        showStatus(L10n.t("Профиль скопирован: «\(name)»", "Profile copied: “\(name)”"), .success)
        if isReady && !isFlashing { scheduleLightingPush() }
    }

    func renameProfile(_ id: UUID, to rawName: String) {
        let name = String(rawName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        guard !name.isEmpty, let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        if profiles.contains(where: { $0.id != id && $0.name == name }) {
            showStatus(L10n.t("Профиль с именем «\(name)» уже существует", "A profile named “\(name)” already exists"), .error)
            return
        }
        profiles[index].name = name
        persist()
        showStatus(L10n.t("Профиль переименован в «\(name)»", "Profile renamed to “\(name)”"), .success)
    }

    func deleteProfile(_ id: UUID) {
        guard profiles.count > 1, let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        persist()
        let wasActive = id == activeProfileID
        profiles.remove(at: index)
        if wasActive {
            let next = profiles[min(index, profiles.count - 1)]
            activeProfileID = next.id
            applyProfileToLive(next)
            persist()
            if isReady && !isFlashing { scheduleLightingPush() }
        } else {
            persist()
        }
        showStatus(L10n.t("Профиль удалён", "Profile deleted"), .success)
    }

    /// Encodes a profile as pretty JSON for export (NSSavePanel). Current live fields are synced.
    func exportProfileData(_ id: UUID) -> Data? {
        persist()
        guard let profile = profiles.first(where: { $0.id == id }) else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? encoder.encode(profile)
    }

    /// Imports a previously exported profile JSON, normalizes it and makes it active.
    @discardableResult
    func importProfileData(_ data: Data) -> Bool {
        do {
            let decoded = try JSONDecoder().decode(ConfigurationProfile.self, from: data)
            let baseName = decoded.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = uniqueProfileName(base: baseName.isEmpty ? L10n.t("Импортированный профиль", "Imported profile") : baseName)
            var imported = decoded
            imported.id = UUID()
            imported.name = name
            // Normalize through the persisted-state normalizer so bad slots/colours are fixed.
            let wrapper = PersistedState(
                keySettings: imported.keySettings,
                remapOverrides: imported.remapOverrides,
                fn1Overrides: imported.fn1Overrides,
                fn2Overrides: imported.fn2Overrides,
                rdtGroups: imported.rdtGroups,
                lwGroups: imported.lwGroups,
                lwReplace: imported.lwReplace,
                lighting: imported.lighting,
                customLightingColors: imported.customLightingColors,
                profiles: [imported],
                activeProfileID: imported.id
            ).normalized()
            guard let normalized = wrapper.profiles.first else { return false }
            persist()
            profiles.append(normalized)
            activeProfileID = normalized.id
            applyProfileToLive(normalized)
            persist()
            showStatus(L10n.t("Профиль «\(normalized.name)» импортирован", "Profile “\(normalized.name)” imported"), .success)
            if isReady && !isFlashing { scheduleLightingPush() }
            return true
        } catch {
            showStatus(L10n.t("Не удалось импортировать профиль: \(error.localizedDescription)", "Failed to import profile: \(error.localizedDescription)"), .error, autoClear: false)
            return false
        }
    }
}
