import Testing
@testable import DrunkDeerKit

@Suite struct LightingOSDTests {
    @Test func fillOrderStartsAtBottomRowAndCoversEveryKeyOnce() {
        let order = LightingOSD.fillOrder
        #expect(order.count == KeyboardLayout.flat.count)
        #expect(order.count == 82)
        #expect(order.first?.code == "lctrl")
        #expect(order.last?.code == "del")
        #expect(Set(order.map(\.slot)).count == 82)
        // Every key of the bottom row comes before every key of the top row.
        let bottomSlots = Set(KeyboardLayout.rows[5].map(\.slot))
        let topSlots = Set(KeyboardLayout.rows[0].map(\.slot))
        let firstBottom = order.firstIndex { bottomSlots.contains($0.slot) }!
        let lastBottom = order.lastIndex { bottomSlots.contains($0.slot) }!
        let firstTop = order.firstIndex { topSlots.contains($0.slot) }!
        #expect(lastBottom < firstTop)
        #expect(firstBottom == 0)
    }

    @Test func litCountScalesWithLevelAndClamps() {
        #expect(LightingOSD.litCount(for: 0) == 0)
        #expect(LightingOSD.litCount(for: 0.5) == 41)
        #expect(LightingOSD.litCount(for: 1) == 82)
        #expect(LightingOSD.litCount(for: -1) == 0)
        #expect(LightingOSD.litCount(for: 2) == 82)
        #expect(LightingOSD.litCount(for: .nan) == 0)
        // One macOS volume step is 1/16 → 5 keys of 82.
        #expect(LightingOSD.litCount(for: 1.0 / 16.0) == 5)
    }

    @Test func volumeGradientRunsFromGreenAtBottomToRedAtTop() {
        #expect(LightingOSD.volumeGradientHex(rowFromTop: 5) == "00FF00")
        #expect(LightingOSD.volumeGradientHex(rowFromTop: 0) == "FF0000")
        #expect(LightingOSD.volumeGradientHex(rowFromTop: 2) == "996600")
        #expect(LightingOSD.volumeGradientHex(rowFromTop: 3) == "669900")
    }

    @Test func volumeFrameLightsBottomUpWithGradient() {
        let full = LightingOSD.colors(kind: .volume, level: 1)
        #expect(full.count == 82)
        for key in KeyboardLayout.rows[5] { #expect(full[key.slot] == "00FF00") }
        for key in KeyboardLayout.rows[0] { #expect(full[key.slot] == "FF0000") }
        for key in KeyboardLayout.rows[1] { #expect(full[key.slot] == "CC3300") }

        let half = LightingOSD.colors(kind: .volume, level: 0.5)
        #expect(half.count == 82)
        for (index, key) in LightingOSD.fillOrder.enumerated() {
            if index < 41 {
                #expect(half[key.slot] != LightingOSD.offColor)
            } else {
                #expect(half[key.slot] == LightingOSD.offColor)
            }
        }
        // Bottom row (10 keys) is fully green, the second-from-bottom row is fully lit.
        for key in KeyboardLayout.rows[5] { #expect(half[key.slot] == "00FF00") }
        for key in KeyboardLayout.rows[4] { #expect(half[key.slot] == "33CC00") }

        let silent = LightingOSD.colors(kind: .volume, level: 0)
        #expect(silent.values.allSatisfy { $0 == LightingOSD.offColor })
    }

    @Test func changedColorsReturnsOnlyTheDifferenceBetweenFrames() {
        let half = LightingOSD.colors(kind: .volume, level: 0.5)
        #expect(LightingOSD.changedColors(from: half, to: half).isEmpty)

        // Raising the level only adds the newly lit keys.
        let up = LightingOSD.colors(kind: .volume, level: 0.6)
        let raised = LightingOSD.changedColors(from: half, to: up)
        let newlyLit = Set(LightingOSD.fillOrder[41..<LightingOSD.litCount(for: 0.6)].map(\.slot))
        #expect(Set(raised.keys) == newlyLit)
        #expect(raised.count == LightingOSD.litCount(for: 0.6) - 41)
        #expect(raised.values.allSatisfy { $0 != LightingOSD.offColor })

        // Lowering the level turns the dropped keys off with explicit black entries.
        let lowered = LightingOSD.changedColors(from: up, to: half)
        let dropped = Set(LightingOSD.fillOrder[41..<LightingOSD.litCount(for: 0.6)].map(\.slot))
        #expect(Set(lowered.keys) == dropped)
        #expect(lowered.values.allSatisfy { $0 == LightingOSD.offColor })

        // Switching the indicator type recolours the lit keys only; dark keys stay untouched.
        let white = LightingOSD.colors(kind: .brightness, level: 0.5)
        let switched = LightingOSD.changedColors(from: half, to: white)
        #expect(switched.count == 41)
        #expect(switched.values.allSatisfy { $0 == LightingOSD.whiteColor })

        // A one-step volume change touches ~5 keys — one incremental packet.
        let step = LightingOSD.colors(kind: .volume, level: 0.5 + 1.0 / 16.0)
        let stepChanges = LightingOSD.changedColors(from: half, to: step)
        #expect(stepChanges.count == 5)
        #expect(Packets.customLightingChangePackets(changes: stepChanges, brightness: 9).count == 1)
    }

    @Test func brightnessFrameIsWhiteBottomUp() {
        let full = LightingOSD.colors(kind: .brightness, level: 1)
        #expect(full.count == 82)
        #expect(full.values.allSatisfy { $0 == LightingOSD.whiteColor })

        let partial = LightingOSD.colors(kind: .brightness, level: 0.25)
        let expectedLit = LightingOSD.litCount(for: 0.25)
        #expect(expectedLit == 21)
        for (index, key) in LightingOSD.fillOrder.enumerated() {
            #expect(partial[key.slot] == (index < expectedLit ? LightingOSD.whiteColor : LightingOSD.offColor))
        }

        let dark = LightingOSD.colors(kind: .brightness, level: 0)
        #expect(dark.values.allSatisfy { $0 == LightingOSD.offColor })
    }
}
