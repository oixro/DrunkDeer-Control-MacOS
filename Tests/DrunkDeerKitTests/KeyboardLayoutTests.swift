import Foundation
import Testing
@testable import DrunkDeerKit

@Suite struct KeyboardLayoutTests {
    @Test func layoutHasSixRowsAnd82KeysWithSixteenUnitsPerRow() {
        #expect(KeyboardLayout.rows.count == 6)
        #expect(KeyboardLayout.rows.map(\.count) == [14, 15, 15, 14, 14, 10])
        #expect(KeyboardLayout.flat.count == 82)
        for (index, row) in KeyboardLayout.rows.enumerated() {
            let expectedUnits = index == 0 ? 14.0 : 16.0
            #expect(abs(row.reduce(0) { $0 + $1.width } - expectedUnits) < 0.0001)
        }
        let slots = KeyboardLayout.flat.map(\.slot)
        #expect(Set(slots).count == 82)
        #expect(slots.allSatisfy { $0 >= 0 && $0 < 126 })
    }

    @Test func defaultHIDMapMatchesA75Defaults() {
        let map = KeyboardLayout.defaultHidMap()
        #expect(map.count == 126)
        #expect(map.filter { $0 != 0 }.count == 80)
        #expect(map[44] == 0x1A)   // W
        #expect(map[63] == 0x39)   // Caps Lock
        #expect(map[64] == 0x04)   // A
        #expect(map[36] == 0x4A)   // Home (KP5 slot)
        #expect(map[14] == 0x4C)   // Del
        #expect(map[57] == 0x4B)   // PgUp
        #expect(map[78] == 0x4E)   // PgDn
        #expect(map[100] == 0x4D)  // End
        #expect(map[111] == 0x2C)  // Space
        #expect(map[116] == 0)     // Fn
        #expect(map[117] == 0)     // Fn2
        #expect(map[0] == 0x29)    // Esc
        #expect(map[2] == 0x3A)    // F1
        #expect(map[13] == 0x45)   // F12
        #expect(map[119] == 0x50)  // Left
        #expect(map[120] == 0x51)  // Down
        #expect(map[121] == 0x4F)  // Right
        #expect(map[98] == 0x52)   // Up
    }

    @Test func remappableSlotsExcludeFnKeys() {
        #expect(KeyboardLayout.remappableSlots.count == 80)
        #expect(!KeyboardLayout.remappableSlots.contains(116))
        #expect(!KeyboardLayout.remappableSlots.contains(117))
        #expect(KeyboardLayout.remappableSlots.contains(63))
        #expect(KeyboardLayout.key(slot: 44)?.code == "w")
        #expect(KeyboardLayout.key(slot: 63)?.label == "Caps")
        #expect(KeyboardLayout.key(slot: 999) == nil)
    }

    @Test func defaultUsageTableHighlights() {
        #expect(KeyboardLayout.defaultHIDUsage(forCode: "a") == 0x04)
        #expect(KeyboardLayout.defaultHIDUsage(forCode: "z") == 0x1D)
        #expect(KeyboardLayout.defaultHIDUsage(forCode: "1") == 0x1E)
        #expect(KeyboardLayout.defaultHIDUsage(forCode: "0") == 0x27)
        #expect(KeyboardLayout.defaultHIDUsage(forCode: "enter") == 0x28)
        #expect(KeyboardLayout.defaultHIDUsage(forCode: "esc") == 0x29)
        #expect(KeyboardLayout.defaultHIDUsage(forCode: "f12") == 0x45)
        #expect(KeyboardLayout.defaultHIDUsage(forCode: "fn") == 0)
        #expect(KeyboardLayout.defaultHIDUsage(forCode: "fn2") == 0)
        #expect(KeyboardLayout.defaultHIDUsage(forCode: "fn3") == 0)
    }
}
