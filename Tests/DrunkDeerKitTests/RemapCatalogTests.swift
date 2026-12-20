import Foundation
import Testing
@testable import DrunkDeerKit

@Suite struct RemapCatalogTests {
    @Test func bindingPersistsLegacyHIDAsIntegerAndSpecialAsHexString() throws {
        let map: [Int: RemapBinding] = [
            63: .hid(0x29),
            64: .lighting(7),
            65: .media(0x90),
            66: .mouse(0xB0),
        ]
        let data = try JSONEncoder().encode(map)
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(object["63"] as? Int == 0x29)
        #expect(object["64"] as? String == "FB:02:07")
        #expect(object["65"] as? String == "90:03:90")
        #expect(object["66"] as? String == "B0:03:B0")

        let decoded = try JSONDecoder().decode([Int: RemapBinding].self, from: data)
        #expect(decoded == map)

        // Old state files stored plain HID usages as bare numbers.
        let legacy = try JSONDecoder().decode([Int: RemapBinding].self, from: Data(#"{"106":226,"107":227}"#.utf8))
        #expect(legacy == [106: .hid(226), 107: .hid(227)])
    }

    @Test func defaultsMirrorOfficialA75Tables() {
        #expect(RemapDefaults.bindings(for: .base).count == 126)
        #expect(RemapDefaults.baseBindings.compactMap { $0 }.count == 83) // 82 visible keys + slot 56
        #expect(RemapDefaults.defaultBinding(for: .base, slot: 0) == .hid(0x29))
        #expect(RemapDefaults.defaultBinding(for: .base, slot: 44) == .hid(0x1A))
        #expect(RemapDefaults.defaultBinding(for: .base, slot: 56) == .hid(0))
        #expect(RemapDefaults.defaultBinding(for: .base, slot: 1) == nil)
        #expect(RemapDefaults.defaultBinding(for: .base, slot: 84) == .hid(0xE1))
        #expect(RemapDefaults.defaultBinding(for: .base, slot: 116) == RemapDefaults.fnCommand)
        #expect(RemapDefaults.defaultBinding(for: .base, slot: 117) == RemapDefaults.fn2Command)
        #expect(RemapDefaults.fnCommand == RemapBinding(keyCmd: 0xFF, keyType: 3, keyCode: 0))
        #expect(RemapDefaults.fn2Command == RemapBinding(keyCmd: 0xFE, keyType: 3, keyCode: 0))

        #expect(RemapDefaults.fn1Bindings.allSatisfy { $0 == nil })
        #expect(RemapDefaults.fn2Factory.count == 5)
        #expect(RemapDefaults.defaultBinding(for: .fn1, slot: 42) == nil)
        #expect(RemapDefaults.defaultBinding(for: .fn2, slot: 42) == RemapBinding.lighting(9))
        #expect(RemapDefaults.defaultBinding(for: .fn2, slot: 98) == RemapBinding.lighting(4))
        #expect(RemapDefaults.defaultBinding(for: .fn2, slot: 119) == RemapBinding.lighting(2))
        #expect(RemapDefaults.defaultBinding(for: .fn2, slot: 120) == RemapBinding.lighting(5))
        #expect(RemapDefaults.defaultBinding(for: .fn2, slot: 121) == RemapBinding.lighting(1))
        #expect(RemapDefaults.defaultBinding(for: .fn2, slot: 64) == nil)
        #expect(RemapLayer.base.group == 1)
        #expect(RemapLayer.fn1.group == 2)
        #expect(RemapLayer.fn2.group == 3)
        #expect(RemapLayer.allCases.map(\.title) == ["Основной", "Fn", "Fn2"])
    }

    @Test func editabilityProtectsFnKeysAndFn2RecoveryShortcuts() {
        #expect(RemapDefaults.disabledSlots(for: .base) == [116, 117])
        #expect(RemapDefaults.disabledSlots(for: .fn1) == [116, 117])
        #expect(RemapDefaults.disabledSlots(for: .fn2) == [0, 44, 92, 116, 117])

        #expect(RemapDefaults.isEditable(layer: .base, slot: 63))
        #expect(!RemapDefaults.isEditable(layer: .base, slot: 116))
        #expect(!RemapDefaults.isEditable(layer: .base, slot: 117))
        #expect(!RemapDefaults.isEditable(layer: .base, slot: 1)) // not a drawn key
        #expect(RemapDefaults.isEditable(layer: .fn1, slot: 64))
        #expect(RemapDefaults.isEditable(layer: .fn2, slot: 42))
        #expect(!RemapDefaults.isEditable(layer: .fn2, slot: 0))   // Fn2 + Esc: factory reset
        #expect(!RemapDefaults.isEditable(layer: .fn2, slot: 44))  // Fn2 + W: Windows mode
        #expect(!RemapDefaults.isEditable(layer: .fn2, slot: 92))  // Fn2 + M: Mac mode
        #expect(!RemapDefaults.isEditable(layer: .fn2, slot: 116))
    }

    @Test func catalogCoversHIDPlusOfficialFunctionGroups() {
        #expect(RemapKeyCatalog.sections.map(\.title) == [
            "Буквы", "Цифры", "Функции", "Управление", "Стрелки", "Символы", "Модификаторы",
            "Цифровой блок", "Подсветка и режимы", "Мультимедиа", "Мышь",
        ])
        let all = RemapKeyCatalog.all
        #expect(all.count == HIDKeyCatalog.all.count + RemapKeyCatalog.numpadOptions.count
            + RemapKeyCatalog.lightingOptions.count + RemapKeyCatalog.multimediaOptions.count
            + RemapKeyCatalog.mouseOptions.count)
        #expect(Set(all.map(\.binding)).count == all.count)
        #expect(Set(all.map(\.id)).count == all.count)
        #expect(all.allSatisfy { !$0.title.isEmpty && !$0.group.isEmpty })

        #expect(RemapKeyCatalog.title(for: .hid(0x29)) == "Esc")
        #expect(RemapKeyCatalog.title(for: .lighting(14)) == "Свет вкл/выкл")
        #expect(RemapKeyCatalog.title(for: .lighting(9)) == "Цикл цветов")
        #expect(RemapKeyCatalog.title(for: .lighting(79)) == "LW (Last Win)")
        #expect(RemapKeyCatalog.title(for: .media(0x90)) == "Громкость +")
        #expect(RemapKeyCatalog.title(for: .media(0x93)) == "Воспроизведение / пауза")
        #expect(RemapKeyCatalog.title(for: .mouse(0xB0)) == "Левый клик")
        #expect(RemapKeyCatalog.title(for: .mouse(0xB8)) == "Прокрутка вправо")
        #expect(RemapKeyCatalog.title(for: .hid(0x64)) == "HID 0x64")
        #expect(RemapKeyCatalog.title(for: RemapBinding(keyCmd: 0x77, keyType: 3, keyCode: 0x12)).hasPrefix("Команда"))
    }

    @Test func multimediaAndLightingWireLayoutsMatchOfficialDriver() {
        // Official Function group: keyCmd 0xFB, keyType 2, code in byte 2.
        #expect(RemapBinding.lighting(9) == RemapBinding(keyCmd: 0xFB, keyType: 2, keyCode: 9))
        // Legacy A75 multimedia commands: command byte only, keyType 3.
        #expect(RemapBinding.media(0x90) == RemapBinding(keyCmd: 0x90, keyType: 3, keyCode: 0x90))
        #expect(RemapBinding.mouse(0xB0) == RemapBinding(keyCmd: 0xB0, keyType: 3, keyCode: 0xB0))
        #expect(RemapBinding.empty.isEmpty)
        #expect(RemapBinding.hid(0x04).isPlainHID)
        #expect(!RemapBinding.media(0x90).isPlainHID)
    }
}
