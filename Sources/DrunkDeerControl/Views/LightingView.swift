import AppKit
import Combine
import SwiftUI
import DrunkDeerKit

private final class LightingEditorState: ObservableObject {
    @Published var customSelection: Set<Int> = []
    @Published var customColor: Color = Color(red: 1, green: 0, blue: 0)
}

struct LightingView: View {
    @EnvironmentObject var model: AppModel
    @StateObject private var editor = LightingEditorState()

    private var customSelection: Set<Int> {
        get { editor.customSelection }
        nonmutating set { editor.customSelection = newValue }
    }

    private var customColor: Color {
        get { editor.customColor }
        nonmutating set { editor.customColor = newValue }
    }

    private var palette: [Color] { LightingPalette.colors }
    private static let customPaletteHex = ["FF0000", "00FF00", "0000FF", "FFFF00", "FF00FF", "00FFFF", "FFFFFF"]

    private var currentEffect: LightingEffect? {
        LightingCatalog.effect(code: model.lighting.effect)
    }

    private var visibleEffects: [LightingEffect] {
        LightingCatalog.effects.filter { !model.hiddenLightingEffects.contains($0.code) }
    }

    private var hiddenEffects: [LightingEffect] {
        LightingCatalog.effects.filter { model.hiddenLightingEffects.contains($0.code) }
    }

    private var isCustomLighting: Bool {
        model.lighting.effect == LightingCatalog.customLightingCode
    }

    private var isAnalogPressLightingAvailable: Bool {
        model.lighting.effect == LightingCatalog.pressToLightCode
    }

    private var defaultMicrophoneOptionTitle: String {
        if let name = MicrophoneCatalog.defaultInputName() {
            return L10n.t("По умолчанию (сейчас: \(name))", "System default (currently: \(name))")
        }
        return L10n.t("По умолчанию (macOS)", "System default (macOS)")
    }

    private var microphoneMenuTitle: String {
        if let uid = model.equalizerMicrophoneUID {
            if let device = model.availableMicrophones.first(where: { $0.uid == uid }) {
                return device.name
            }
            return L10n.t("Недоступный микрофон", "Unavailable microphone")
        }
        return defaultMicrophoneOptionTitle
    }

    private var microphoneCaption: String {
        if let uid = model.equalizerMicrophoneUID {
            if let device = model.availableMicrophones.first(where: { $0.uid == uid }) {
                return L10n.t("Выбранный микрофон: \(device.name).", "Selected microphone: \(device.name).")
            }
            return L10n.t("Выбранный микрофон недоступен. Подключите его или выберите другой в списке выше.", "The selected microphone is unavailable. Connect it or choose another one above.")
        }
        if let name = MicrophoneCatalog.defaultInputName() {
            return L10n.t("Микрофон по умолчанию: \(name).", "Default microphone: \(name).")
        }
        return L10n.t("Микрофон не найден. Подключите его и выберите в «Системные настройки → Звук → Вход».", "No microphone found. Connect one and select it in System Settings → Sound → Input.")
    }

    private var equalizerActiveLabel: String {
        if model.equalizerSource == .microphone {
            return L10n.t("Активно · говорите или включите звук", "Active · speak or play a sound")
        }
        return L10n.t("Активно · включите музыку", "Active · play some music")
    }

    private var equalizerSilentHintText: String {
        if model.equalizerSource == .microphone {
            return L10n.t("Столбцы не двигаются? Проверьте, что выбранный микрофон работает и приложению разрешён доступ к микрофону в Настройках → Конфиденциальность и безопасность.", "Bars not moving? Make sure the selected microphone works and the app is allowed to use the microphone in System Settings → Privacy & Security.")
        }
        return L10n.t("Столбцы не двигаются? Если музыка играет — разрешите приложению «Запись экрана и системного аудио» в Настройках → Конфиденциальность и безопасность.", "Bars not moving? If music is playing, allow “Screen & System Audio Recording” for the app in System Settings → Privacy & Security.")
    }

    private var sectionSubtitle: String {
        if model.equalizerEnabled {
            return L10n.t("Звуковой эквалайзер. Остальные эффекты и дополнительные функции (яркость нобом, индикатор громкости и яркости, аналоговая подсветка) отключены, пока он включён.", "Audio equalizer. Other effects and add-ons (knob brightness, volume & brightness indicator, analog press lighting) are off while it is on.")
        }
        return L10n.t("Эффект, цвет, яркость и скорость. Изменения применяются сразу.", "Effect, colour, brightness and speed. Changes apply immediately.")
    }

    private let gridColumns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(L10n.t("Подсветка", "Lighting"), sectionSubtitle)

            if model.equalizerEnabled {
                equalizerCard
            } else {
                HStack(alignment: .top, spacing: 16) {
                    effectGrid
                    settingsCard
                }

                if isCustomLighting {
                    customLightingCard
                }

                if isAnalogPressLightingAvailable {
                    analogPressLightingCard
                }

                equalizerCard
            }

            if !model.equalizerEnabled {
                osdCard
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var effectGrid: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.t("Эффект", "Effect"))
                .font(.headline)
            LazyVGrid(columns: gridColumns, spacing: 8) {
                ForEach(visibleEffects) { effect in
                    effectTile(effect)
                }
            }

            Divider()
                .padding(.vertical, 2)

            DisclosureGroup(isExpanded: Binding(
                get: { model.showHiddenLightingEffects },
                set: { model.showHiddenLightingEffects = $0 }
            )) {
                if hiddenEffects.isEmpty {
                    Text(L10n.t("Скрытых пресетов нет. Нажмите значок перечёркнутого глаза на пресете, чтобы убрать его сюда.", "No hidden presets. Click the crossed-out eye on a preset to move it here."))
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 6)
                } else {
                    LazyVGrid(columns: gridColumns, spacing: 8) {
                        ForEach(hiddenEffects) { effect in
                            hiddenEffectTile(effect)
                        }
                    }
                    .padding(.top, 8)
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "eye.slash")
                        .font(.system(size: 11, weight: .semibold))
                    Text(L10n.t("Скрытое", "Hidden"))
                        .font(.callout.weight(.semibold))
                    if !hiddenEffects.isEmpty {
                        Text("\(hiddenEffects.count)")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.primary.opacity(0.09)))
                    }
                    Spacer(minLength: 0)
                }
                .foregroundStyle(.secondary)
                .contentShape(Rectangle())
            }
        }
        .deerPanel(padding: 14, cornerRadius: 20)
        .frame(maxWidth: .infinity)
    }

    private func effectTile(_ effect: LightingEffect) -> some View {
        let selected = model.lighting.effect == effect.code
        return HStack(spacing: 0) {
            Button {
                model.updateLighting(effect: effect.code)
            } label: {
                HStack(spacing: 6) {
                    Text(L10n.catalog(effect.title))
                        .font(.callout.weight(selected ? .semibold : .regular))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Spacer(minLength: 0)
                    if selected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                    }
                }
                .padding(.leading, 10)
                .padding(.trailing, 4)
                .frame(height: 32)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(model.isFlashing)
            .accessibilityLabel(Text(L10n.catalog(effect.title)))
            .accessibilityAddTraits(selected ? .isSelected : [])

            if effect.code != 0 {
                Button {
                    model.hideLightingEffect(effect.code)
                } label: {
                    Image(systemName: "eye.slash")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(width: 26, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(selected ? Color.black.opacity(0.65) : Color.secondary.opacity(0.75))
                .help(L10n.t("Скрыть пресет «\(L10n.catalog(effect.title))»", "Hide preset “\(L10n.catalog(effect.title))”"))
                .accessibilityLabel(Text(L10n.t("Скрыть пресет \(L10n.catalog(effect.title))", "Hide preset \(L10n.catalog(effect.title))")))
                .disabled(model.isFlashing)
            } else {
                Color.clear.frame(width: 8, height: 32)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(selected ? Color.deerAccent : Color.primary.opacity(0.055))
        )
        .foregroundStyle(selected ? Color.black : Color.primary)
    }

    private func hiddenEffectTile(_ effect: LightingEffect) -> some View {
        let selected = model.lighting.effect == effect.code
        return HStack(spacing: 0) {
            Button {
                model.updateLighting(effect: effect.code)
            } label: {
                HStack(spacing: 6) {
                    Text(L10n.catalog(effect.title))
                        .font(.callout.weight(selected ? .semibold : .regular))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Spacer(minLength: 0)
                    if selected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                    }
                }
                .padding(.leading, 10)
                .padding(.trailing, 4)
                .frame(height: 32)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(model.isFlashing)
            .accessibilityLabel(Text(L10n.catalog(effect.title)))
            .accessibilityAddTraits(selected ? .isSelected : [])

            Button {
                model.unhideLightingEffect(effect.code)
            } label: {
                Image(systemName: "eye")
                    .font(.system(size: 10, weight: .semibold))
                    .frame(width: 26, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(selected ? Color.black.opacity(0.65) : Color.secondary)
            .help(L10n.t("Вернуть пресет «\(L10n.catalog(effect.title))»", "Restore preset “\(L10n.catalog(effect.title))”"))
            .accessibilityLabel(Text(L10n.t("Вернуть пресет \(L10n.catalog(effect.title))", "Restore preset \(L10n.catalog(effect.title))")))
            .disabled(model.isFlashing)
        }
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(selected ? Color.deerAccent : Color.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.primary.opacity(selected ? 0 : 0.10), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
        )
        .foregroundStyle(selected ? Color.black : Color.primary.opacity(0.82))
    }

    private var settingsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.t("Настройки", "Settings"))
                .font(.headline)

            if isCustomLighting {
                Text(L10n.t("Цвет каждой клавиши выбирается на схеме ниже. Цвета хранятся в приложении и отправляются на клавиатуру.", "Each key’s colour is chosen on the map below. Colours are stored in the app and sent to the keyboard."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let effect = currentEffect, effect.supportsColor {
                Text(L10n.t("Цвет", "Colour"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                HStack(spacing: 9) {
                    ForEach(0..<7, id: \.self) { index in
                        let selected = Int(model.lighting.colorIndex) == index
                        Button {
                            model.updateLighting(colorIndex: UInt8(index))
                        } label: {
                            Circle()
                                .fill(palette[index])
                                .frame(width: 22, height: 22)
                                .overlay(
                                    Circle()
                                        .stroke(Color.primary, lineWidth: selected ? 2 : 0)
                                        .padding(-3)
                                )
                                .overlay(
                                    Circle().stroke(Color.primary.opacity(0.18), lineWidth: 1)
                                )
                                .shadow(color: selected ? Color.black.opacity(0.25) : .clear, radius: 3, y: 1)
                        }
                        .buttonStyle(.plain)
                        .help(colorName(index))
                        .accessibilityLabel(Text(colorName(index)))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .disabled(model.isFlashing)
                    }
                }
            } else if model.lighting.effect != 0 {
                Text(L10n.t("Цвет не настраивается", "Colour is not adjustable"))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            if model.lighting.effect == 0 {
                Text(L10n.t("Подсветка выключена", "Lighting is off"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            PanelSlider(
                title: L10n.t("Яркость", "Brightness"),
                valueText: "\(model.lighting.brightness)",
                range: 0...9,
                step: 1,
                value: Binding(
                    get: { Double(model.lighting.brightness) },
                    set: { model.updateLighting(brightness: UInt8($0.rounded())) }
                ),
                disabled: model.isFlashing || !(currentEffect?.supportsBrightness ?? false),
                dimmed: model.lighting.effect == 0
            )

            if model.lighting.effect != 0 {
                if currentEffect?.supportsSpeed == true {
                    PanelSlider(
                        title: L10n.t("Скорость", "Speed"),
                        valueText: "\(model.lighting.speed)",
                        range: 0...9,
                        step: 1,
                        value: Binding(
                            get: { Double(model.lighting.speed) },
                            set: { model.updateLighting(speed: UInt8($0.rounded())) }
                        ),
                        disabled: model.isFlashing
                    )
                } else {
                    Text(L10n.t("Скорость не используется", "Speed is not used"))
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }

            Text(L10n.t("Диапазон яркости и скорости — 0…9, как в официальном драйвере.", "Brightness and speed range — 0…9, as in the official driver."))
                .font(.caption)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .deerPanel(padding: 14, cornerRadius: 20)
        .frame(width: 256)
    }

    private var customLightingCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(L10n.t("Своя подсветка", "Custom lighting"))
                    .font(.headline)
                if customSelection.isEmpty {
                    Text(L10n.t("Кликните клавишу на схеме; ⌥ + клик — выбрать несколько", "Click a key on the map; ⌥ + click to select several"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    PillLabel(text: L10n.t("Выбрано клавиш: \(customSelection.count)", "Keys selected: \(customSelection.count)"), color: .deerAccent)
                }
                Spacer(minLength: 8)
                DeerGlassButtonGroup {
                    DeerGlassButtonGroupItem(
                        L10n.t("Выбрать все", "Select all"),
                        disabled: model.isFlashing
                    ) {
                        customSelection = Set(KeyboardLayout.flat.map(\.slot))
                    }
                    DeerGlassButtonGroupItem(
                        L10n.t("Снять выбор", "Clear selection"),
                        disabled: customSelection.isEmpty || model.isFlashing
                    ) {
                        customSelection = []
                    }
                }
                .controlSize(.small)
            }

            HStack(alignment: .top, spacing: 12) {
                CustomLightingMapView(
                    colors: model.customLightingColors,
                    selectedSlots: customSelection,
                    height: 150,
                    onSelect: { slot in
                        if NSEvent.modifierFlags.contains(.option) {
                            if customSelection.contains(slot) {
                                customSelection.remove(slot)
                            } else {
                                customSelection.insert(slot)
                            }
                        } else {
                            customSelection = [slot]
                        }
                    }
                )
                .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.t("Цвет выбранных клавиш", "Colour of selected keys"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(24), spacing: 6), count: 4), spacing: 6) {
                        ForEach(0..<7, id: \.self) { index in
                            Button {
                                applyCustomColor(Self.customPaletteHex[index])
                            } label: {
                                Circle()
                                    .fill(palette[index])
                                    .frame(width: 22, height: 22)
                                    .overlay(Circle().stroke(Color.primary.opacity(0.18), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                            .help(colorName(index))
                            .accessibilityLabel(Text(colorName(index)))
                            .disabled(model.isFlashing || customSelection.isEmpty)
                        }
                    }
                    HStack(spacing: 6) {
                        ColorPicker("", selection: $editor.customColor, supportsOpacity: false)
                            .labelsHidden()
                            .frame(width: 32)
                            .disabled(model.isFlashing || customSelection.isEmpty)
                            .help(L10n.t("Выбрать произвольный цвет для выбранных клавиш", "Pick a custom colour for selected keys"))
                            .accessibilityLabel(L10n.t("Свой цвет", "Custom colour"))
                            .onChange(of: editor.customColor) { _, newValue in
                                guard !customSelection.isEmpty else { return }
                                if let hex = hexString(from: newValue) {
                                    model.setCustomLightingColor(hex: hex, for: customSelection)
                                }
                            }
                        Text(L10n.t("Свой цвет", "Custom colour"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Button(L10n.t("Очистить цвет", "Clear colour")) {
                        model.clearCustomLightingColors(for: customSelection)
                    }
                    .buttonStyle(DeerGlassButtonStyle())
                    .controlSize(.small)
                    .disabled(model.isFlashing || customSelection.isEmpty)
                    Spacer(minLength: 0)
                    Text(L10n.t("Цвета хранятся в приложении и сразу отправляются на клавиатуру.", "Colours are stored in the app and sent to the keyboard immediately."))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(width: 138, alignment: .leading)
            }
        }
        .deerPanel(padding: 12, cornerRadius: 20)
    }

    private var analogPressLightingCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.t("Аналоговая подсветка нажатия", "Analog press lighting"))
                        .font(.headline)
                    Text(L10n.t("Дополнение к «Подсветке нажатия»: яркость клавиши плавно растёт с глубиной нажатия — чем сильнее нажата клавиша, тем ярче она светится выбранным цветом. Цвет и яркость берутся из настроек эффекта выше. Работает, пока приложение запущено; при выходе клавиатура возвращается к обычной «Подсветке нажатия».", "An add-on to “Press-to-light”: a key’s brightness grows smoothly with its travel depth — the deeper the press, the brighter it glows in the selected colour. Colour and brightness come from the effect settings above. Works while the app is running; on quit the keyboard returns to the regular “Press-to-light”."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Toggle("", isOn: Binding(
                    get: { model.analogPressLightingEnabled },
                    set: { model.setAnalogPressLightingEnabled($0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(.deerAccent)
                .controlSize(.small)
                .accessibilityLabel(L10n.t("Аналоговая подсветка нажатия", "Analog press lighting"))
                .disabled(model.isFlashing)
            }

            HStack(spacing: 8) {
                if model.analogPressLightingEnabled {
                    if model.isReady {
                        PillLabel(text: L10n.t("Активно · нажимайте клавиши", "Active · press the keys"), color: .deerAccent)
                        Spacer(minLength: 0)
                    } else {
                        Text(L10n.t("Подключите DrunkDeer A75 — аналоговая подсветка включится автоматически.", "Connect DrunkDeer A75 — analog lighting will activate automatically."))
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                        Spacer(minLength: 0)
                    }
                } else {
                    Text(L10n.t("Выключено: работает обычная «Подсветка нажатия».", "Disabled: the regular “Press-to-light” effect is used."))
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Spacer(minLength: 0)
                }
            }
        }
        .deerPanel(padding: 14, cornerRadius: 20)
    }

    private var equalizerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.t("Звуковой эквалайзер", "Audio equalizer"))
                        .font(.headline)
                    Text(L10n.t("Клавиатура становится эквалайзером: 12 столбцов-полос растут снизу вверх под звук из выбранного источника — системный звук Mac или микрофон (голос, хлопки, окружающие звуки); цвет — градиент от зелёного к красному или один выбранный цвет. Звук не записывается и не сохраняется — приложение только измеряет громкость полос. Пока эквалайзер включён, остальные эффекты и дополнительные функции (яркость нобом, индикатор громкости и яркости, аналоговая подсветка, живое нажатие) отключены, чтобы не мешать плавной работе эквалайзера. Для системного звука нужно разрешение «Запись экрана и системное аудио», для микрофона — «Микрофон».", "The keyboard becomes an equalizer: 12 frequency columns rise bottom-up with audio from the selected source — Mac system audio or the microphone (voice, claps, ambient sounds); colour is a green→red gradient or one chosen colour. Audio is not recorded or saved — the app only measures band loudness. While the equalizer is on, the other effects and add-ons (knob brightness, volume & brightness indicator, analog press lighting, live key tracking) are off so the equalizer runs smoothly. System audio requires the “Screen & System Audio Recording” permission; the microphone requires “Microphone”."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Toggle("", isOn: Binding(
                    get: { model.equalizerEnabled },
                    set: { model.setEqualizerEnabled($0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(.deerAccent)
                .controlSize(.small)
                .accessibilityLabel(L10n.t("Звуковой эквалайзер", "Audio equalizer"))
                .disabled(model.isFlashing)
            }

            VStack(alignment: .leading, spacing: 5) {
                DeerGlassTabs(
                    selection: Binding(
                        get: { model.equalizerSource },
                        set: { model.setEqualizerSource($0) }
                    ),
                    options: [
                        DeerGlassTabOption(
                            value: EqualizerAudioSource.systemAudio,
                            title: L10n.t("Системный звук", "System audio"),
                            systemImage: "speaker.wave.2.fill"
                        ),
                        DeerGlassTabOption(
                            value: EqualizerAudioSource.microphone,
                            title: L10n.t("Микрофон", "Microphone"),
                            systemImage: "mic.fill"
                        ),
                    ],
                    accessibilityLabel: L10n.t("Источник звука", "Audio source")
                )
                .controlSize(.small)
                .frame(maxWidth: 320, alignment: .leading)
                .disabled(model.isFlashing)

                if model.equalizerSource == .microphone {
                    DeerGlassMenuButton(
                        microphoneMenuTitle,
                        systemImage: "mic.fill",
                        width: 320,
                        accessibilityLabel: L10n.t("Микрофон", "Microphone"),
                        accessibilityValue: microphoneMenuTitle
                    ) {
                        Button {
                            model.setEqualizerMicrophone(nil)
                        } label: {
                            if model.equalizerMicrophoneUID == nil {
                                Label(defaultMicrophoneOptionTitle, systemImage: "checkmark")
                            } else {
                                Text(defaultMicrophoneOptionTitle)
                            }
                        }
                        Divider()
                        ForEach(model.availableMicrophones) { device in
                            Button {
                                model.setEqualizerMicrophone(device.uid)
                            } label: {
                                if model.equalizerMicrophoneUID == device.uid {
                                    Label(device.name, systemImage: "checkmark")
                                } else {
                                    Text(device.name)
                                }
                            }
                        }
                        if let selected = model.equalizerMicrophoneUID,
                           !model.availableMicrophones.contains(where: { $0.uid == selected }) {
                            Divider()
                            Button {
                                model.setEqualizerMicrophone(selected)
                            } label: {
                                Label(L10n.t("Недоступный микрофон", "Unavailable microphone"), systemImage: "checkmark")
                            }
                        }
                    }
                    .controlSize(.small)
                    .disabled(model.isFlashing)

                    Text(microphoneCaption)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(L10n.t("Цветовая тема", "Colour theme"))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                DeerGlassTabs(
                    selection: Binding(
                        get: { model.equalizerColorTheme },
                        set: { model.setEqualizerColorTheme($0) }
                    ),
                    options: [
                        DeerGlassTabOption(
                            value: EqualizerColorTheme.gradient,
                            title: L10n.t("Цветной", "Coloured"),
                            systemImage: "rainbow"
                        ),
                        DeerGlassTabOption(
                            value: EqualizerColorTheme.solid,
                            title: L10n.t("Один цвет", "Single colour"),
                            systemImage: "circle.fill"
                        ),
                    ],
                    accessibilityLabel: L10n.t("Цветовая тема эквалайзера", "Equalizer colour theme")
                )
                .controlSize(.small)
                .frame(maxWidth: 320, alignment: .leading)
                .disabled(model.isFlashing)

                if model.equalizerColorTheme == .solid {
                    HStack(spacing: 9) {
                        ForEach(0..<Self.customPaletteHex.count, id: \.self) { index in
                            let hex = Self.customPaletteHex[index]
                            let selected = model.equalizerSolidColorHex == hex
                            Button {
                                model.setEqualizerSolidColorHex(hex)
                            } label: {
                                Circle()
                                    .fill(color(fromHex: hex))
                                    .frame(width: 22, height: 22)
                                    .overlay(
                                        Circle()
                                            .stroke(Color.primary, lineWidth: selected ? 2 : 0)
                                            .padding(-3)
                                    )
                                    .overlay(
                                        Circle().stroke(Color.primary.opacity(0.18), lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                            .help(colorName(index))
                            .accessibilityLabel(Text(colorName(index)))
                            .accessibilityAddTraits(selected ? .isSelected : [])
                            .disabled(model.isFlashing)
                        }
                        ColorPicker("", selection: equalizerSolidColorBinding, supportsOpacity: false)
                            .labelsHidden()
                            .frame(width: 32)
                            .disabled(model.isFlashing)
                            .help(L10n.t("Выбрать произвольный цвет эквалайзера", "Pick a custom equalizer colour"))
                            .accessibilityLabel(L10n.t("Свой цвет", "Custom colour"))
                        Text(L10n.t("Свой цвет", "Custom colour"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 3)
                }
            }

            HStack(spacing: 8) {
                if let error = model.equalizerError {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.orange)
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 6)
                    Button(L10n.t("Открыть настройки", "Open Settings")) {
                        model.openAudioCaptureSettings()
                    }
                    .buttonStyle(DeerGlassButtonStyle())
                    .controlSize(.small)
                } else if model.equalizerEnabled {
                    if model.equalizerAwaitingPermission {
                        PillLabel(text: L10n.t("Запрос доступа к микрофону…", "Requesting microphone access…"), color: .orange)
                        Spacer(minLength: 0)
                    } else if model.equalizerSilentHint {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.orange)
                        Text(equalizerSilentHintText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 6)
                        Button(L10n.t("Открыть настройки", "Open Settings")) {
                            model.openAudioCaptureSettings()
                        }
                        .buttonStyle(DeerGlassButtonStyle())
                        .controlSize(.small)
                    } else if model.isReady {
                        PillLabel(text: equalizerActiveLabel, color: .deerAccent)
                        Spacer(minLength: 0)
                    } else {
                        Text(L10n.t("Подключите DrunkDeer A75 — эквалайзер включится автоматически.", "Connect DrunkDeer A75 — the equalizer will activate automatically."))
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                        Spacer(minLength: 0)
                    }
                } else {
                    Text(L10n.t("Выключено: работает выбранный эффект.", "Disabled: the selected effect is used."))
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Spacer(minLength: 0)
                }
            }

            DisclosureGroup(isExpanded: Binding(
                get: { model.equalizerPreviewExpanded },
                set: { model.setEqualizerPreviewExpanded($0) }
            )) {
                EqualizerPreviewView(
                    preview: model.equalizerPreview,
                    live: model.equalizerEnabled || model.equalizerPreviewLive,
                    height: 140
                )
                    .padding(.top, 6)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "keyboard")
                        .font(.system(size: 11, weight: .semibold))
                    Text(L10n.t("Превью на клавиатуре", "Keyboard preview"))
                        .font(.callout.weight(.semibold))
                    PillLabel(
                        text: (model.equalizerEnabled || model.equalizerPreviewLive)
                            ? L10n.t("В реальном времени", "Live")
                            : L10n.t("Демо", "Demo"),
                        color: (model.equalizerEnabled || model.equalizerPreviewLive) ? .deerAccent : .secondary
                    )
                    Spacer(minLength: 0)
                }
                .foregroundStyle(.secondary)
                .contentShape(Rectangle())
                .accessibilityLabel(Text(L10n.t("Превью эквалайзера на клавиатуре", "Equalizer keyboard preview")))
                .accessibilityValue(Text(model.equalizerPreviewExpanded ? L10n.t("Развёрнуто", "Expanded") : L10n.t("Свёрнуто", "Collapsed")))
            }
            .accessibilityIdentifier("equalizerPreviewDisclosure")
        }
        .deerPanel(padding: 14, cornerRadius: 20)
    }

    private var osdCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.t("Индикатор громкости и яркости", "Volume & brightness indicator"))
                        .font(.headline)
                    Text(L10n.t("При вращении ноба клавиатура показывает уровень: громкость — градиент от зелёного к красному снизу вверх, яркость — белая заливка снизу вверх. Через 1,2 секунды возвращается выбранный эффект.", "While the knob is turning, the keyboard shows the level: volume as a green-to-red gradient filling bottom-up, brightness as a white fill. After 1.2 seconds the selected effect returns."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Toggle("", isOn: Binding(
                    get: { model.lightingOSDEnabled },
                    set: { model.setLightingOSDEnabled($0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(.deerAccent)
                .controlSize(.small)
                .accessibilityLabel(L10n.t("Индикатор громкости и яркости на клавиатуре", "Volume & brightness indicator on the keyboard"))
                .disabled(model.isFlashing)
            }

            HStack(spacing: 8) {
                if model.lightingOSDEnabled {
                    if model.knobMonitorUnavailable {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.orange)
                        Text(L10n.t("Нужно разрешение «Универсальный доступ»: без него приложение не видит вращение ноба.", "Accessibility permission is required to see the knob events."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 6)
                        DeerGlassButtonGroup {
                            DeerGlassButtonGroupItem(L10n.t("Открыть настройки", "Open Settings")) {
                                model.openAccessibilitySettings()
                            }
                            DeerGlassButtonGroupItem(L10n.t("Проверить снова", "Check again")) {
                                model.retryKnobMonitor()
                            }
                        }
                        .controlSize(.small)
                    } else if model.isReady {
                        PillLabel(text: L10n.t("Активно · вращайте ноб", "Active · rotate the knob"), color: .secondary)
                        Spacer(minLength: 0)
                    } else {
                        Text(L10n.t("Подключите DrunkDeer A75 — индикатор включится автоматически.", "Connect DrunkDeer A75 — the indicator will activate automatically."))
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                        Spacer(minLength: 0)
                    }
                } else {
                    Text(L10n.t("Выключено: подсветка не меняется при вращении ноба.", "Disabled: lighting does not change while the knob turns."))
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Spacer(minLength: 0)
                }
            }
        }
        .deerPanel(padding: 14, cornerRadius: 20)
    }

    private func applyCustomColor(_ hex: String) {
        guard !customSelection.isEmpty else {
            model.showStatus(L10n.t("Сначала выберите клавишу на схеме", "Select a key on the map first"), .info)
            return
        }
        model.setCustomLightingColor(hex: hex, for: customSelection)
    }

    private func hexString(from color: Color) -> String? {
        guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        let r = Int((min(max(rgb.redComponent, 0), 1) * 255).rounded())
        let g = Int((min(max(rgb.greenComponent, 0), 1) * 255).rounded())
        let b = Int((min(max(rgb.blueComponent, 0), 1) * 255).rounded())
        return String(format: "%02X%02X%02X", r, g, b)
    }

    private var equalizerSolidColorBinding: Binding<Color> {
        Binding(
            get: { color(fromHex: EqualizerLayout.normalizedSolidColorHex(model.equalizerSolidColorHex)) },
            set: { newValue in
                if let hex = hexString(from: newValue) {
                    model.setEqualizerSolidColorHex(hex)
                }
            }
        )
    }

    private func color(fromHex hex: String) -> Color {
        let normalized = EqualizerLayout.normalizedSolidColorHex(hex)
        guard let value = UInt32(normalized, radix: 16) else {
            return Color(red: 0, green: 1, blue: 0)
        }
        return Color(
            red: Double((value >> 16) & 0xFF) / 255.0,
            green: Double((value >> 8) & 0xFF) / 255.0,
            blue: Double(value & 0xFF) / 255.0
        )
    }

    private func colorName(_ index: Int) -> String {
        LightingPalette.name(index)
    }
}

/// Keyboard map for the «Своя подсветка» effect: each key is filled with its assigned colour
/// (or neutral when unset); clicking selects keys for colouring.
private struct CustomLightingMapView: View {
    let colors: [Int: String]
    let selectedSlots: Set<Int>
    var height: CGFloat = 150
    let onSelect: (Int) -> Void

    private let gap: CGFloat = 4

    var body: some View {
        GeometryReader { geometry in
            let keyHeight = (height - gap * 5) / 6
            VStack(spacing: gap) {
                ForEach(Array(KeyboardLayout.rows.enumerated()), id: \.offset) { _, row in
                    let unit = (geometry.size.width - CGFloat(row.count - 1) * gap) / 16.0
                    HStack(alignment: .top, spacing: gap) {
                        ForEach(row, id: \.slot) { key in
                            keyButton(key, width: unit * CGFloat(key.width), height: keyHeight)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(height: height)
    }

    private func rgb(for hex: String?) -> (r: Double, g: Double, b: Double)? {
        guard let hex else { return nil }
        let cleaned = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")).uppercased()
        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else { return nil }
        return (Double((value >> 16) & 0xFF) / 255.0, Double((value >> 8) & 0xFF) / 255.0, Double(value & 0xFF) / 255.0)
    }

    private func keyButton(_ key: KeyboardLayout.LayoutKey, width: CGFloat, height: CGFloat) -> some View {
        let selected = selectedSlots.contains(key.slot)
        let rgb = rgb(for: colors[key.slot])
        let fill: Color = rgb.map { Color(red: $0.r, green: $0.g, blue: $0.b) } ?? Color.primary.opacity(0.06)
        let luminance: Double = rgb.map { 0.299 * $0.r + 0.587 * $0.g + 0.114 * $0.b } ?? 0
        let textColor: Color = rgb == nil ? Color.primary.opacity(0.86) : (luminance > 0.62 ? Color.black.opacity(0.86) : Color.white.opacity(0.94))
        let longLabel = key.isModifier || key.label.count > 2
        let fontSize: CGFloat = key.label.count > 4 ? 7.0 : (longLabel ? 7.5 : 9.0)
        return Button {
            onSelect(key.slot)
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(fill)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(
                                selected ? Color.deerAccent : Color.primary.opacity(0.10),
                                lineWidth: selected ? 1.8 : 0.6
                            )
                    )
                    .shadow(color: selected ? Color.deerAccent.opacity(0.45) : .clear, radius: 4, y: 1)
                if let sub = key.sub, width >= 24 {
                    Text(sub)
                        .font(.system(size: 6, weight: .medium))
                        .foregroundStyle(textColor.opacity(0.7))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(.top, 2)
                        .padding(.trailing, 3)
                }
                Text(key.code == "space" ? "Space" : key.label)
                    .font(.system(size: fontSize, weight: selected ? .bold : .semibold))
                    .foregroundStyle(textColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, 1)
            }
            .frame(width: width, height: height)
        }
        .buttonStyle(.plain)
        .help(rgb == nil ? L10n.t("\(key.label) — цвет не задан", "\(key.label) — no colour") : "\(key.label) — #\(colors[key.slot] ?? "")")
        .accessibilityLabel(Text(key.label))
        .accessibilityValue(Text(colors[key.slot].map { L10n.t("Цвет \($0)", "Colour \($0)") } ?? L10n.t("Цвет не задан", "No colour")))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
