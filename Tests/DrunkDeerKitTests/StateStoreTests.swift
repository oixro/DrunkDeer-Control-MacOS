import Foundation
import Testing
@testable import DrunkDeerKit

@Suite struct StateStoreTests {
    private func withTempDirectory(_ body: (URL) throws -> Void) rethrows {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ddmenu-state-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: url) }
        try body(url)
    }

    @Test func defaultStateHas126KeysAndLightingDefaults() {
        let state = PersistedState.default()
        #expect(state.keySettings.count == 126)
        #expect(state.keySettings.first == KeySetting(actuationPoint: 2.0, downstroke: 0.2, upstroke: 0.2))
        #expect(state.lighting == LightingState(effect: 0, colorIndex: 0, brightness: 5, speed: 5))
        #expect(state.remapOverrides.isEmpty)
        #expect(state.fn1Overrides.isEmpty)
        #expect(state.fn2Overrides.isEmpty)
        #expect(state.hiddenLightingEffects.isEmpty)
        #expect(state.fnKnobBrightnessEnabled == true)
        #expect(state.lightingOSDEnabled == true)
        #expect(state.analogPressLightingEnabled == false)
        #expect(state.equalizerEnabled == false)
        #expect(state.equalizerSource == .systemAudio)
        #expect(state.equalizerMicrophoneUID == nil)
        #expect(state.equalizerColorTheme == .gradient)
        #expect(state.equalizerSolidColorHex == "00FF00")
        #expect(state.scanThresholdPercent == 10)
        #expect(state.autoCheckFirmware == true)
        #expect(state.showDockIcon == true)
        #expect(state.showStatusItem == true)
        #expect(state.statusItemIcon == "app-icon.fill")
        #expect(state.needsReapply == false)
        #expect(state.language == .ru)
        #expect(state.theme == .system)
    }

    @Test func saveLoadRoundTrip() throws {
        try withTempDirectory { dir in
            let store = StateStore(directory: dir)
            var state = PersistedState.default()
            state.keySettings[44] = KeySetting(actuationPoint: 0.4, downstroke: 0.1, upstroke: 0.2)
            state.remapOverrides = [63: .hid(0x29)]
            state.fn1Overrides = [64: .hid(0x1E), 65: .media(0x93)]
            state.fn2Overrides = [98: .lighting(7), 100: .mouse(0xB0)]
            state.rdtGroups = [RDTGroup(mainSlot: 44, triggerSlot: 43)]
            state.lwGroups = [LWGroup(firstSlot: 64, secondSlot: 66)]
            state.lwReplace = true
            state.lighting = LightingState(effect: 4, colorIndex: 2, brightness: 7, speed: 3, lastActiveEffect: 4)
            state.customLightingColors = [64: "FF8800", 100: "00FF00"]
            state.hiddenLightingEffects = [1, 6, 18]
            state.fnKnobBrightnessEnabled = false
            state.equalizerSource = .microphone
            state.equalizerMicrophoneUID = "BuiltInMicrophoneDevice"
            state.equalizerColorTheme = .solid
            state.equalizerSolidColorHex = "FF8800"
            state.scanThresholdPercent = 17
            state.autoCheckFirmware = false
            state.showDockIcon = false
            state.showStatusItem = true
            state.statusItemIcon = "sparkles"
            state.needsReapply = true
            state.language = .en
            state.theme = .dark

            try store.save(state)
            let loaded = StateStore(directory: dir).load()
            #expect(loaded == state)
            #expect(StateStore(directory: dir).loadResult().recoveredFromCorruption == false)
        }
    }

    @Test func legacyStateWithoutFnLayersLoadsWithoutCorruptionFallback() throws {
        try withTempDirectory { dir in
            let store = StateStore(directory: dir)
            var object = try #require(
                JSONSerialization.jsonObject(with: JSONEncoder().encode(PersistedState.default())) as? [String: Any]
            )
            object["remapOverrides"] = ["63": 0x29, "106": 226, "107": 227]
            object.removeValue(forKey: "fn1Overrides")
            object.removeValue(forKey: "fn2Overrides")
            object.removeValue(forKey: "hiddenLightingEffects")
            object.removeValue(forKey: "fnKnobBrightnessEnabled")
            object.removeValue(forKey: "scanThresholdPercent")
            object.removeValue(forKey: "autoCheckFirmware")
            object.removeValue(forKey: "showDockIcon")
            object.removeValue(forKey: "showStatusItem")
            object.removeValue(forKey: "statusItemIcon")
            if var lighting = object["lighting"] as? [String: Any] {
                lighting.removeValue(forKey: "lastActiveEffect")
                object["lighting"] = lighting
            }
            try FileManager.default.createDirectory(at: store.fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONSerialization.data(withJSONObject: object).write(to: store.fileURL)

            let result = store.loadResult()
            #expect(result.recoveredFromCorruption == false)
            #expect(result.state.remapOverrides == [63: .hid(0x29), 106: .hid(226), 107: .hid(227)])
            #expect(result.state.fn1Overrides.isEmpty)
            #expect(result.state.fn2Overrides.isEmpty)
            #expect(result.state.lighting.lastActiveEffect == nil)
            #expect(result.state.hiddenLightingEffects.isEmpty)
            #expect(result.state.fnKnobBrightnessEnabled == true)
            #expect(result.state.scanThresholdPercent == 10)
            #expect(result.state.autoCheckFirmware == true)
            #expect(result.state.showDockIcon == true)
            #expect(result.state.showStatusItem == true)
            #expect(result.state.statusItemIcon == "app-icon.fill")
        }
    }

    @Test func corruptJSONFallsBackToDefaultAndKeepsFile() throws {
        try withTempDirectory { dir in
            let store = StateStore(directory: dir)
            #expect(store.loadResult().recoveredFromCorruption == false)
            try FileManager.default.createDirectory(at: store.fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let garbage = Data("{not json".utf8)
            try garbage.write(to: store.fileURL)

            let result = store.loadResult()
            #expect(result.state == PersistedState.default())
            #expect(result.recoveredFromCorruption == true)
            #expect(try Data(contentsOf: store.fileURL) == garbage)
            #expect(store.load() == PersistedState.default())
        }
    }

    @Test func normalizedFixesKeyArrayAndDropsInvalidOverrides() {
        var state = PersistedState.default()
        state.keySettings = Array(state.keySettings.prefix(10))
        state.remapOverrides = [200: .hid(4), 300: .hid(9), 63: .hid(0x29)]
        state.fn1Overrides = [64: .hid(0x1E), 116: .hid(0x29)]
        // 0 = Esc is protected on Fn2; 42's lighting(9) equals the Fn2 factory binding; 98 differs.
        state.fn2Overrides = [0: .hid(0x29), 42: .lighting(9), 98: .media(0x90)]
        state.lighting = LightingState(effect: 1, colorIndex: 9, brightness: 99, speed: 99, lastActiveEffect: 250)
        // 0 (Выкл.) must never be hidden; 20/250 are not catalog effects; 2, 17 and 19 stay.
        state.hiddenLightingEffects = [0, 2, 17, 19, 20, 250]
        state.scanThresholdPercent = 999

        let normalized = state.normalized()
        #expect(normalized.keySettings.count == 126)
        #expect(normalized.remapOverrides == [63: .hid(0x29)])
        #expect(normalized.fn1Overrides == [64: .hid(0x1E)])
        #expect(normalized.fn2Overrides == [98: .media(0x90)])
        #expect(normalized.lighting.colorIndex == 6)
        #expect(normalized.lighting.brightness == 9)
        #expect(normalized.lighting.speed == 9)
        #expect(normalized.lighting.lastActiveEffect == nil)
        #expect(normalized.hiddenLightingEffects == [2, 17, 19])
        #expect(normalized.scanThresholdPercent == 50)

        state.scanThresholdPercent = -5
        #expect(state.normalized().scanThresholdPercent == 0)

        // Never allow both Dock and menu-bar icons to be hidden; invalid icon falls back.
        state.showDockIcon = false
        state.showStatusItem = false
        state.statusItemIcon = "not.a.real.symbol"
        let appearance = state.normalized()
        #expect(appearance.showDockIcon == false)
        #expect(appearance.showStatusItem == true)
        #expect(appearance.statusItemIcon == "app-icon.fill")
    }

    @Test func statusBarIconCatalogIsUniqueAndDefaultsToKeyboard() {
        let options = StatusBarIconCatalog.options
        #expect(options.count >= 6)
        #expect(Set(options.map(\.id)).count == options.count)
        #expect(Set(options.map(\.title)).count == options.count)
        #expect(StatusBarIconCatalog.isValid("app-icon"))
        #expect(StatusBarIconCatalog.isValid("app-icon.fill"))
        #expect(StatusBarIconCatalog.options.first?.id == "app-icon.fill")
        #expect(StatusBarIconCatalog.options[1].id == "app-icon")
        #expect(StatusBarIconCatalog.defaultSymbol == "app-icon.fill")
        #expect(StatusBarIconCatalog.isValid("keyboard"))
        #expect(StatusBarIconCatalog.isValid("sparkles"))
        #expect(!StatusBarIconCatalog.isValid("keyboard.badge.ellipsis"))
        #expect(StatusBarIconCatalog.normalized("bogus") == "app-icon.fill")
        #expect(StatusBarIconCatalog.normalized("bolt.fill") == "bolt.fill")
    }

    @Test func hiddenLightingPresetsRoundTripAndZeroIsNeverPersisted() throws {
        try withTempDirectory { dir in
            let store = StateStore(directory: dir)
            var state = PersistedState.default()
            state.hiddenLightingEffects = [0, 1, 5, 18]
            let normalized = state.normalized()
            #expect(normalized.hiddenLightingEffects == [1, 5, 18])
            try store.save(normalized)
            let loaded = StateStore(directory: dir).load()
            #expect(loaded.hiddenLightingEffects == [1, 5, 18])
            #expect(loaded == normalized)
        }
    }

    @Test func saveCreatesParentDirectory() throws {
        try withTempDirectory { dir in
            let nested = dir.appendingPathComponent("nested/deeper", isDirectory: true)
            let store = StateStore(directory: nested)
            try store.save(.default())
            #expect(FileManager.default.fileExists(atPath: store.fileURL.path))
            #expect(store.load() == .default())
        }
    }

    @Test func legacyStateWithoutRtpAndProfilesLoadsWithDefaults() throws {
        try withTempDirectory { dir in
            let store = StateStore(directory: dir)
            var object = try #require(
                JSONSerialization.jsonObject(with: JSONEncoder().encode(PersistedState.default())) as? [String: Any]
            )
            for key in ["rdtGroups", "lwGroups", "lwReplace", "customLightingColors", "profiles", "activeProfileID", "language", "theme", "lightingOSDEnabled", "analogPressLightingEnabled", "equalizerEnabled", "equalizerSource", "equalizerMicrophoneUID", "equalizerColorTheme", "equalizerSolidColorHex"] {
                object.removeValue(forKey: key)
            }
            try FileManager.default.createDirectory(at: store.fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONSerialization.data(withJSONObject: object).write(to: store.fileURL)

            let result = store.loadResult()
            #expect(result.recoveredFromCorruption == false)
            #expect(result.state.rdtGroups.isEmpty)
            #expect(result.state.lwGroups.isEmpty)
            #expect(result.state.lwReplace == false)
            #expect(result.state.customLightingColors.isEmpty)
            #expect(result.state.profiles.count == 1)
            #expect(result.state.profiles[0].name == "Профиль 1")
            #expect(result.state.activeProfileID == result.state.profiles[0].id)
            #expect(result.state.profiles[0].id == PersistedState.defaultProfileID)
            #expect(result.state.language == .ru)
            #expect(result.state.theme == .system)
            #expect(result.state.lightingOSDEnabled == true)
            #expect(result.state.analogPressLightingEnabled == false)
            #expect(result.state.equalizerEnabled == false)
            #expect(result.state.equalizerSource == .systemAudio)
            #expect(result.state.equalizerMicrophoneUID == nil)
            #expect(result.state.equalizerColorTheme == .gradient)
            #expect(result.state.equalizerSolidColorHex == "00FF00")
        }
    }

    @Test func unknownEqualizerColorThemeAndHexFallBack() throws {
        try withTempDirectory { dir in
            let store = StateStore(directory: dir)
            var object = try #require(
                JSONSerialization.jsonObject(with: JSONEncoder().encode(PersistedState.default())) as? [String: Any]
            )
            object["equalizerColorTheme"] = "rainbow"
            object["equalizerSolidColorHex"] = "not-hex"
            try FileManager.default.createDirectory(at: store.fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONSerialization.data(withJSONObject: object).write(to: store.fileURL)

            let result = store.loadResult()
            #expect(result.recoveredFromCorruption == false)
            #expect(result.state.equalizerColorTheme == .gradient)
            #expect(result.state.equalizerSolidColorHex == "00FF00")
        }
    }

    @Test func nonStringEqualizerSolidColorHexFallsBackWithoutCorruption() throws {
        try withTempDirectory { dir in
            let store = StateStore(directory: dir)
            var object = try #require(
                JSONSerialization.jsonObject(with: JSONEncoder().encode(PersistedState.default())) as? [String: Any]
            )
            object["equalizerSolidColorHex"] = 123
            object["scanThresholdPercent"] = 23
            try FileManager.default.createDirectory(at: store.fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONSerialization.data(withJSONObject: object).write(to: store.fileURL)

            let result = store.loadResult()
            #expect(result.recoveredFromCorruption == false)
            #expect(result.state.equalizerSolidColorHex == "00FF00")
            #expect(result.state.scanThresholdPercent == 23)
        }
    }

    @Test func unknownEqualizerSourceFallsBackToSystemAudio() throws {
        try withTempDirectory { dir in
            let store = StateStore(directory: dir)
            var object = try #require(
                JSONSerialization.jsonObject(with: JSONEncoder().encode(PersistedState.default())) as? [String: Any]
            )
            object["equalizerSource"] = "lineIn"
            try FileManager.default.createDirectory(at: store.fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONSerialization.data(withJSONObject: object).write(to: store.fileURL)

            let result = store.loadResult()
            #expect(result.recoveredFromCorruption == false)
            #expect(result.state.equalizerSource == .systemAudio)
        }
    }

    @Test func normalizedSanitizesRtpPairsColorsAndProfiles() {
        var state = PersistedState.default()
        state.rdtGroups = [
            RDTGroup(mainSlot: 44, triggerSlot: 43),
            RDTGroup(mainSlot: 44, triggerSlot: 44),
            RDTGroup(mainSlot: 116, triggerSlot: 43),
            RDTGroup(mainSlot: 999, triggerSlot: 43),
            RDTGroup(mainSlot: 65, triggerSlot: 66),
            RDTGroup(mainSlot: 64, triggerSlot: 67),
        ]
        state.lwGroups = [
            LWGroup(firstSlot: 64, secondSlot: 66),
            LWGroup(firstSlot: 64, secondSlot: 65), // first repeats -> dropped
            LWGroup(firstSlot: 67, secondSlot: 67), // same key -> dropped
            LWGroup(firstSlot: 116, secondSlot: 43), // protected -> dropped
            LWGroup(firstSlot: 44, secondSlot: 65), // second repeats -> dropped
        ]
        state.customLightingColors = [64: "#ff8800", 100: "00ff00", 200: "FFFFFF", 65: "bad", 66: "GGGGGG"]
        var first = state.makeProfile(id: UUID(), name: "  ")
        first.customLightingColors = [64: "aabbcc"]
        var second = state.makeProfile(id: first.id, name: "Дубль")
        state.profiles = [first, second]
        state.activeProfileID = UUID() // unknown -> falls back to first

        let normalized = state.normalized()
        #expect(normalized.rdtGroups.count == 5)
        #expect(normalized.rdtGroups[0] == RDTGroup(mainSlot: 44, triggerSlot: 43))
        #expect(normalized.rdtGroups[1].mainSlot == 44 && normalized.rdtGroups[1].triggerSlot == nil)
        #expect(normalized.rdtGroups[2].mainSlot == nil && normalized.rdtGroups[2].triggerSlot == 43)
        #expect(normalized.rdtGroups[3].mainSlot == nil && normalized.rdtGroups[3].triggerSlot == 43)
        #expect(normalized.rdtGroups[4] == RDTGroup(mainSlot: 65, triggerSlot: 66))

        #expect(normalized.lwGroups.count == 5)
        #expect(normalized.lwGroups[0] == LWGroup(firstSlot: 64, secondSlot: 66))
        #expect(normalized.lwGroups[1] == LWGroup(firstSlot: nil, secondSlot: 65))
        #expect(normalized.lwGroups[2] == LWGroup(firstSlot: 67, secondSlot: nil))
        #expect(normalized.lwGroups[3] == LWGroup(firstSlot: nil, secondSlot: 43))
        #expect(normalized.lwGroups[4] == LWGroup(firstSlot: 44, secondSlot: nil))

        #expect(normalized.customLightingColors == [64: "FF8800", 100: "00FF00"])
        #expect(normalized.profiles.count == 2)
        #expect(normalized.profiles[0].name == "Профиль 1")
        #expect(normalized.profiles[0].customLightingColors == [64: "AABBCC"])
        #expect(normalized.profiles[1].id != normalized.profiles[0].id)
        #expect(normalized.activeProfileID == normalized.profiles[0].id)
    }

    @Test func normalizedSanitizesEqualizerColorSettings() {
        var state = PersistedState.default()
        state.equalizerColorTheme = .solid
        state.equalizerSolidColorHex = "#ff8800"
        let normalized = state.normalized()
        #expect(normalized.equalizerColorTheme == .solid)
        #expect(normalized.equalizerSolidColorHex == "FF8800")

        state.equalizerSolidColorHex = "bad"
        #expect(state.normalized().equalizerSolidColorHex == "00FF00")

        state.equalizerSolidColorHex = "  #00ff00 "
        #expect(state.normalized().equalizerSolidColorHex == "00FF00")
    }

    @Test func migratesLegacyStateDirectoryOnFirstLaunch() throws {
        try withTempDirectory { root in
            let legacy = root.appendingPathComponent("DrunkDeerMenu", isDirectory: true)
            let current = root.appendingPathComponent("DrunkDeerControl", isDirectory: true)
            try FileManager.default.createDirectory(at: legacy, withIntermediateDirectories: true)
            var state = PersistedState.default()
            state.lighting = LightingState(effect: 4, colorIndex: 6, brightness: 9, speed: 0)
            state.remapOverrides = [115: .hid(70)]
            let legacyStore = StateStore(directory: legacy)
            try legacyStore.save(state)

            StateStore.migrateLegacyStateIfNeeded(to: current, legacyDirectory: legacy)
            let loaded = StateStore(directory: current).load()
            #expect(loaded.lighting == state.lighting)
            #expect(loaded.remapOverrides == state.remapOverrides)
            // The legacy file stays in place as a backup.
            #expect(FileManager.default.fileExists(atPath: legacy.appendingPathComponent("state.json").path))
        }
    }

    @Test func migrationDoesNotOverwriteExistingNewState() throws {
        try withTempDirectory { root in
            let legacy = root.appendingPathComponent("DrunkDeerMenu", isDirectory: true)
            let current = root.appendingPathComponent("DrunkDeerControl", isDirectory: true)
            try FileManager.default.createDirectory(at: legacy, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: current, withIntermediateDirectories: true)
            var oldState = PersistedState.default()
            oldState.scanThresholdPercent = 33
            try StateStore(directory: legacy).save(oldState)
            var newState = PersistedState.default()
            newState.scanThresholdPercent = 5
            try StateStore(directory: current).save(newState)

            StateStore.migrateLegacyStateIfNeeded(to: current, legacyDirectory: legacy)
            #expect(StateStore(directory: current).load().scanThresholdPercent == 5)
        }
    }
}
