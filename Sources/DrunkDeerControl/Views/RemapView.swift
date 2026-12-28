import SwiftUI
import DrunkDeerKit

struct RemapView: View {
    @EnvironmentObject var model: AppModel

    private var layer: RemapLayer { model.selectedRemapLayer }
    private var slot: Int { model.selectedRemapSlot }
    private var hasOverride: Bool { model.hasRemapOverride(for: slot) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(L10n.t("Клавиши", "Keys"), L10n.t("Переназначение клавиш на слоях Основной, Fn и Fn2.", "Remap keys on the Base, Fn and Fn2 layers."))

            layerPicker

            KeyboardMapView(
                selectedSlot: model.selectedRemapSlot,
                highlightedSlots: model.remapHighlightedSlots(for: layer),
                disabledSlots: model.disabledRemapSlots(for: layer),
                height: 164,
                onSelect: { model.selectRemapSlot($0) }
            )
            .deerPanel(padding: 10, cornerRadius: 18)

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(model.remapKeyLabel(for: slot)) → \(model.remapTitle(for: slot))")
                        .font(.title3.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if hasOverride {
                        PillLabel(text: L10n.t("изменено", "changed"), color: .deerAccent)
                    }
                    Spacer()
                }

                Text(layerExplanation)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    Text(L10n.t("Новая клавиша", "New key"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    DeerGlassMenuButton(
                        model.remapMenuTitle(for: slot),
                        width: 290,
                        accessibilityLabel: L10n.t("Новая клавиша", "New key"),
                        accessibilityValue: model.remapMenuTitle(for: slot)
                    ) {
                        Button(model.remapDefaultOptionTitle(for: slot)) {
                            model.setRemapBinding(nil)
                        }
                        Divider()
                        ForEach(RemapKeyCatalog.sections) { section in
                            Section(L10n.catalog(section.title)) {
                                ForEach(section.options) { option in
                                    Button {
                                        model.setRemapBinding(option.binding)
                                    } label: {
                                        if option.binding == model.effectiveRemapBinding(for: slot) {
                                            Label(L10n.catalog(option.title), systemImage: "checkmark")
                                        } else {
                                            Text(L10n.catalog(option.title))
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .controlSize(.small)
                    .disabled(model.isFlashing)
                    Spacer(minLength: 0)
                }

                HStack(alignment: .center, spacing: 8) {
                    Text(L10n.t("При применении записываются все три слоя; заводские сочетания Fn2 сохраняются.", "Applying writes all three layers; factory Fn2 shortcuts are preserved."))
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    DeerGlassButtonGroup {
                        DeerGlassButtonGroupItem(
                            L10n.t("Сбросить слой", "Reset layer"),
                            disabled: model.overrides(for: layer).isEmpty || model.isFlashing
                        ) {
                            model.resetRemapLayer()
                        }
                        DeerGlassButtonGroupItem(
                            L10n.t("Сбросить всё", "Reset all"),
                            disabled: model.remapOverrideCount == 0 || model.isFlashing
                        ) {
                            model.resetAllRemapLayers()
                        }
                    }
                    .controlSize(.small)
                    Button(L10n.t("Применить", "Apply")) {
                        model.applyRemap()
                    }
                    .buttonStyle(DeerGlassButtonStyle(prominent: true))
                    .controlSize(.small)
                    .disabled(!model.remapDirty || model.busyCount > 0 || model.isFlashing)
                }
            }
            .deerPanel(padding: 14, cornerRadius: 20)

            knobModifierCard
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var knobModifierCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.t("Яркость нобом", "Knob brightness"))
                        .font(.headline)
                    Text(L10n.t("Поворотный энкодер (ноб): при удержании Fn вращение меняет яркость монитора вместо громкости. Приложение отправляет системе стандартную команду яркости — какой экран менять, решают система и ваши приложения.", "Rotary encoder (knob): while Fn is held, rotating it changes display brightness instead of volume. The app sends the standard system brightness command — the system and your apps decide which display to change."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Toggle("", isOn: Binding(
                    get: { model.fnKnobBrightnessEnabled },
                    set: { model.setKnobBrightnessEnabled($0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(.deerAccent)
                .controlSize(.small)
                .accessibilityLabel(L10n.t("Яркость нобом: Fn + вращение ноба", "Knob brightness: Fn + knob rotation"))
                .disabled(model.isFlashing || model.equalizerEnabled)
            }

            HStack(spacing: 8) {
                if model.equalizerEnabled {
                    PillLabel(text: L10n.t("Отключено, пока включён звуковой эквалайзер", "Paused while the audio equalizer is on"), color: .secondary)
                    Spacer(minLength: 0)
                } else if model.fnKnobBrightnessEnabled {
                    if model.knobMonitorUnavailable {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.orange)
                        Text(L10n.t("Нужно разрешение «Универсальный доступ»: без него нельзя перехватить громкость ноба.", "Accessibility permission is required to intercept the knob volume events."))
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
                        PillLabel(
                            text: model.fnKeyHeld ? L10n.t("Fn удерживается — ноб меняет яркость", "Fn is held — the knob changes brightness") : L10n.t("Активно · зажмите Fn и вращайте ноб", "Active · hold Fn and rotate the knob"),
                            color: model.fnKeyHeld ? .deerAccent : .secondary
                        )
                        Spacer(minLength: 0)
                    } else {
                        Text(L10n.t("Подключите DrunkDeer A75 — модификатор включится автоматически.", "Connect DrunkDeer A75 — the modifier will activate automatically."))
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                        Spacer(minLength: 0)
                    }
                } else {
                    Text(L10n.t("Выключено: ноб всегда меняет громкость.", "Disabled: the knob always changes volume."))
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Spacer(minLength: 0)
                }
            }
        }
        .deerPanel(padding: 14, cornerRadius: 20)
    }

    private var layerExplanation: String {
        switch layer {
        case .base:
            return L10n.t("Основной слой: обычные действия клавиш. Клавиши Fn и Fn2 — служебные и не переназначаются.", "Base layer: normal key actions. Fn and Fn2 are service keys and cannot be remapped.")
        case .fn1:
            return L10n.t("Слой Fn: назначение срабатывает при удержании Fn + выбранная клавиша. «Не назначено» — на этом слое клавиша ничего не делает.", "Fn layer: the assignment triggers while holding Fn + the selected key. “Not assigned” means the key does nothing on this layer.")
        case .fn2:
            return L10n.t("Слой Fn2: назначение срабатывает при удержании Fn2 + выбранная клавиша. Сочетания Fn2 + Esc / W / M зарезервированы прошивкой (сброс и смена режима ОС) и защищены.", "Fn2 layer: the assignment triggers while holding Fn2 + the selected key. Fn2 + Esc / W / M are reserved by the firmware (reset and OS mode switch) and protected.")
        }
    }

    private var layerPicker: some View {
        HStack(alignment: .center, spacing: 12) {
            DeerGlassTabs(
                selection: Binding(
                    get: { model.selectedRemapLayer },
                    set: { model.selectRemapLayer($0) }
                ),
                options: RemapLayer.allCases.map { candidate in
                    let count = model.overrides(for: candidate).count
                    return DeerGlassTabOption(
                        value: candidate,
                        title: L10n.catalog(candidate.title),
                        systemImage: candidate == .fn2 ? "square.3.layers.3d" : nil,
                        badge: count > 0 ? count : nil
                    )
                },
                accessibilityLabel: L10n.t("Слой переназначения", "Remap layer")
            )
            .controlSize(.small)
            .fixedSize(horizontal: true, vertical: false)
            .disabled(model.isFlashing)
            Spacer(minLength: 0)
            Text(layerSummary)
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.trailing, 4)
        }
    }

    private var layerSummary: String {
        switch layer {
        case .base: return L10n.t("Базовые действия клавиш", "Base key actions")
        case .fn1: return L10n.t("Удержание Fn", "While Fn is held")
        case .fn2: return L10n.t("Удержание Fn2", "While Fn2 is held")
        }
    }
}
