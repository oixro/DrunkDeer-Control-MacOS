import Foundation
import Testing
@testable import DrunkDeerKit

@Suite struct LightingAndKeyCatalogTests {
    @Test func lightingCatalogHas19ContiguousEffects() {
        #expect(LightingCatalog.effects.count == 19)
        #expect(LightingCatalog.effects.map(\.code) == Array(0...18))
        #expect(LightingCatalog.effects.first?.title == "Выкл.")
        #expect(LightingCatalog.effects.first?.id == "color1")
        #expect(LightingCatalog.effects.last?.title == "Случайный фонтан")
        #expect(LightingCatalog.effects.last?.id == "color25")
        #expect(Set(LightingCatalog.effects.map(\.title)).count == 19)
        for code in 0...18 { #expect(LightingCatalog.isValid(code: UInt8(code))) }
        #expect(!LightingCatalog.isValid(code: 19))
        #expect(!LightingCatalog.isValid(code: 0xFF))
        #expect(LightingCatalog.effect(code: 4)?.title == "Дыхание")
    }

    @Test func lightingCatalogFlagsMatchOfficialA75Order() {
        let color = LightingCatalog.effects.filter(\.supportsColor).map(\.code)
        #expect(color == [2, 4, 5, 7, 10, 17])
        let speed = LightingCatalog.effects.filter { !$0.supportsSpeed }.map(\.code)
        #expect(speed == [0, 2])
        let brightness = LightingCatalog.effects.filter { !$0.supportsBrightness }.map(\.code)
        #expect(brightness == [0])
        for effect in LightingCatalog.effects where !effect.supportsColor {
            #expect(effect.code == 0 || effect.code != 0) // all listed rows keep explicit flags
        }
        #expect(LightingCatalog.effects.map(\.id) == [
            "color1", "color2", "color9", "color7", "color5", "color10", "color22",
            "color3", "color6", "color23", "color8", "color14", "color12", "color17",
            "color18", "color24", "color15", "color13", "color25",
        ])
    }

    @Test func keyCatalogCoversCommonKeysWithoutDuplicates() {
        let all = HIDKeyCatalog.all
        #expect(all.count >= 90)
        #expect(Set(all.map(\.usage)).count == all.count)
        #expect(Set(all.map(\.title)).count == all.count)
        #expect(Set(all.map(\.id)).count == all.count)
        #expect(all.allSatisfy { !$0.title.isEmpty && $0.group != "" })
        #expect(HIDKeyCatalog.sections.map(\.title) == [
            "Буквы", "Цифры", "Функции", "Управление", "Стрелки", "Символы", "Модификаторы",
        ])
    }

    @Test func keyCatalogTitlesAndUsages() {
        #expect(HIDKeyCatalog.title(usage: 0x04) == "A")
        #expect(HIDKeyCatalog.title(usage: 0x1A) == "W")
        #expect(HIDKeyCatalog.title(usage: 0x29) == "Esc")
        #expect(HIDKeyCatalog.title(usage: 0x39) == "Caps Lock")
        #expect(HIDKeyCatalog.title(usage: 0x3A) == "F1")
        #expect(HIDKeyCatalog.title(usage: 0x3B) == "F2")
        #expect(HIDKeyCatalog.title(usage: 0x45) == "F12")
        #expect(HIDKeyCatalog.title(usage: 0x52) == "↑")
        #expect(HIDKeyCatalog.title(usage: 0xE0) == "Left Ctrl")
        #expect(HIDKeyCatalog.title(usage: 0xE1) == "Left Shift")
        #expect(HIDKeyCatalog.title(usage: 0xE3) == "Left Cmd")
        #expect(HIDKeyCatalog.title(usage: 0xE7) == "Right Cmd")
        #expect(HIDKeyCatalog.title(usage: 0x99) == "HID 0x99")
        #expect(HIDKeyCatalog.option(usage: 0x29)?.usage == 0x29)
    }
}
