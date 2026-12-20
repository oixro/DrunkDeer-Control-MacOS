import Testing
@testable import DrunkDeerKit

@Suite struct AnalogPressLightingTests {
    @Test func paletteMatchesTheSevenLightingSwatches() {
        #expect(AnalogPressLighting.paletteHex.count == 7)
        #expect(AnalogPressLighting.rgb(forColorIndex: 0) == (0xFF, 0x00, 0x00))
        #expect(AnalogPressLighting.rgb(forColorIndex: 1) == (0x00, 0xD9, 0x00))
        #expect(AnalogPressLighting.rgb(forColorIndex: 2) == (0x00, 0x40, 0xFF))
        #expect(AnalogPressLighting.rgb(forColorIndex: 3) == (0xFF, 0xD9, 0x00))
        #expect(AnalogPressLighting.rgb(forColorIndex: 4) == (0xFF, 0x00, 0xFF))
        #expect(AnalogPressLighting.rgb(forColorIndex: 5) == (0x00, 0xD9, 0xFF))
        #expect(AnalogPressLighting.rgb(forColorIndex: 6) == (0xFF, 0xFF, 0xFF))
        // Out-of-range indices clamp to the last palette entry instead of crashing.
        #expect(AnalogPressLighting.rgb(forColorIndex: 200) == (0xFF, 0xFF, 0xFF))
    }

    @Test func restingKeyboardIsDark() {
        let colors = AnalogPressLighting.colors(depths: Array(repeating: 0, count: PersistedState.keyCount), colorIndex: 0)
        #expect(colors.count == KeyboardLayout.flat.count)
        #expect(colors.values.allSatisfy { $0 == "000000" })
    }

    @Test func brightnessScalesWithTravelDepth() {
        var depths = [Double](repeating: 0, count: PersistedState.keyCount)
        depths[64] = 100   // A — full press
        depths[44] = 50    // W — half press
        depths[43] = 25    // Q — quarter press
        depths[65] = 10    // S — just above the scan threshold
        let colors = AnalogPressLighting.colors(depths: depths, colorIndex: 1) // green 00D900
        #expect(colors[64] == "00D900")
        #expect(colors[44] == "006D00") // 217 * 0.5 = 108.5 → 109 = 0x6D
        #expect(colors[43] == "003600") // 217 * 0.25 = 54.25 → 54 = 0x36
        #expect(colors[65] == "001600") // 217 * 0.1 = 21.7 → 22 = 0x16
        // Unpressed keys stay off.
        #expect(colors[45] == "000000")

        let blue = AnalogPressLighting.colors(depths: depths, colorIndex: 2) // blue 0040FF
        #expect(blue[64] == "0040FF")
        #expect(blue[44] == "002080")
    }

    @Test func depthIsClampedAndInvalidValuesAreIgnored() {
        var depths = [Double](repeating: 0, count: PersistedState.keyCount)
        depths[64] = 250
        depths[44] = -20
        depths[43] = .nan
        let colors = AnalogPressLighting.colors(depths: depths, colorIndex: 6) // white
        #expect(colors[64] == "FFFFFF")
        #expect(colors[44] == "000000")
        #expect(colors[43] == "000000")
        // Slots that are not visual keys (e.g. 1) are never emitted.
        #expect(colors[1] == nil)
        #expect(Set(colors.keys) == Set(KeyboardLayout.flat.map(\.slot)))
        // A short depths array (e.g. before the first tracking cycle) behaves like all zero.
        let empty = AnalogPressLighting.colors(depths: [], colorIndex: 0)
        #expect(empty.values.allSatisfy { $0 == "000000" })
    }

    @Test func pressingAKeyChangesOnlyThatKey() {
        let rest = AnalogPressLighting.colors(depths: Array(repeating: 0, count: PersistedState.keyCount), colorIndex: 6)
        var depths = [Double](repeating: 0, count: PersistedState.keyCount)
        depths[64] = 30
        let pressed = AnalogPressLighting.colors(depths: depths, colorIndex: 6)
        let changes = LightingOSD.changedColors(from: rest, to: pressed)
        #expect(changes.count == 1)
        #expect(changes[64] == "4D4D4D") // 255 * 0.3 = 76.5 → 77 = 0x4D
        let packets = Packets.customLightingChangePackets(changes: changes, brightness: 9)
        #expect(packets.count == 1)
        #expect(Array(packets[0][8..<12]) == [128 + 64, 0x4D, 0x4D, 0x4D])

        // Releasing the key turns it off with an explicit black entry.
        let release = LightingOSD.changedColors(from: pressed, to: rest)
        #expect(release == [64: "000000"])
    }
}
