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
        #expect(state.scanThresholdPercent == 10)
        #expect(state.autoCheckFirmware == true)
        #expect(state.showDockIcon == true)
        #expect(state.showStatusItem == true)
        #expect(state.statusItemIcon == "keyboard")
        #expect(state.needsReapply == false)
    }

    @Test func saveLoadRoundTrip() throws {
        try withTempDirectory { dir in
            let store = StateStore(directory: dir)
            var state = PersistedState.default()
            state.keySettings[44] = KeySetting(actuationPoint: 0.4, downstroke: 0.1, upstroke: 0.2)
            state.remapOverrides = [63: .hid(0x29)]
            state.fn1Overrides = [64: .hid(0x1E), 65: .media(0x93)]
            state.fn2Overrides = [98: .lighting(7), 100: .mouse(0xB0)]
            state.lighting = LightingState(effect: 4, colorIndex: 2, brightness: 7, speed: 3, lastActiveEffect: 4)
            state.hiddenLightingEffects = [1, 6, 18]
            state.fnKnobBrightnessEnabled = false
            state.scanThresholdPercent = 17
            state.autoCheckFirmware = false
            state.showDockIcon = false
            state.showStatusItem = true
            state.statusItemIcon = "sparkles"
            state.needsReapply = true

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
            #expect(result.state.statusItemIcon == "keyboard")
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
        // 0 (Выкл.) must never be hidden; 19/250 are not catalog effects; 2 and 17 stay.
        state.hiddenLightingEffects = [0, 2, 17, 19, 250]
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
        #expect(normalized.hiddenLightingEffects == [2, 17])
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
        #expect(appearance.statusItemIcon == "keyboard")
    }

    @Test func statusBarIconCatalogIsUniqueAndDefaultsToKeyboard() {
        let options = StatusBarIconCatalog.options
        #expect(options.count >= 6)
        #expect(Set(options.map(\.id)).count == options.count)
        #expect(Set(options.map(\.title)).count == options.count)
        #expect(StatusBarIconCatalog.isValid("keyboard"))
        #expect(StatusBarIconCatalog.isValid("sparkles"))
        #expect(!StatusBarIconCatalog.isValid("keyboard.badge.ellipsis"))
        #expect(StatusBarIconCatalog.normalized("bogus") == "keyboard")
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
}
