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
        #expect(state.selectedArchive == nil)
        #expect(state.needsReapply == false)
    }

    @Test func saveLoadRoundTrip() throws {
        try withTempDirectory { dir in
            let store = StateStore(directory: dir)
            var state = PersistedState.default()
            state.keySettings[44] = KeySetting(actuationPoint: 0.4, downstroke: 0.1, upstroke: 0.2)
            state.remapOverrides = [63: 0x29]
            state.lighting = LightingState(effect: 4, colorIndex: 2, brightness: 7, speed: 3)
            state.selectedArchive = "/tmp/DrunkdeerUpdaterV2.3.4.7z"
            state.needsReapply = true

            try store.save(state)
            let loaded = StateStore(directory: dir).load()
            #expect(loaded == state)
            #expect(StateStore(directory: dir).loadResult().recoveredFromCorruption == false)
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
        state.remapOverrides = [200: 4, 300: 9, 63: 0x29]
        state.lighting = LightingState(effect: 1, colorIndex: 9, brightness: 99, speed: 99)

        let normalized = state.normalized()
        #expect(normalized.keySettings.count == 126)
        #expect(normalized.remapOverrides == [63: 0x29])
        #expect(normalized.lighting.colorIndex == 6)
        #expect(normalized.lighting.brightness == 9)
        #expect(normalized.lighting.speed == 9)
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
