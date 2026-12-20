import SwiftUI
import DrunkDeerKit

struct RemapView: View {
    @EnvironmentObject var model: AppModel

    private var layer: RemapLayer { model.selectedRemapLayer }
    private var slot: Int { model.selectedRemapSlot }
    private var hasOverride: Bool { model.hasRemapOverride(for: slot) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader("Клавиши", "Переназначение клавиш на слоях Основной, Fn и Fn2.")

            layerPicker

            KeyboardMapView(
                selectedSlot: model.selectedRemapSlot,
                highlightedSlots: model.remapHighlightedSlots(for: layer),
                disabledSlots: model.disabledRemapSlots(for: layer),
                height: 164,
                onSelect: { model.selectRemapSlot($0) }
            )
            .deerCard(padding: 10, cornerRadius: 18)

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(model.remapKeyLabel(for: slot)) → \(model.remapTitle(for: slot))")
                        .font(.title3.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if hasOverride {
                        PillLabel(text: "изменено", color: .deerAccent)
                    }
                    Spacer()
                }

                Text(layerExplanation)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    Text("Новая клавиша")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Menu {
                        Button(model.remapDefaultOptionTitle(for: slot)) {
                            model.setRemapBinding(nil)
                        }
                        Divider()
                        ForEach(RemapKeyCatalog.sections) { section in
                            Section(section.title) {
                                ForEach(section.options) { option in
                                    Button {
                                        model.setRemapBinding(option.binding)
                                    } label: {
                                        if option.binding == model.effectiveRemapBinding(for: slot) {
                                            Label(option.title, systemImage: "checkmark")
                                        } else {
                                            Text(option.title)
                                        }
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Text(model.remapMenuTitle(for: slot))
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .padding(.horizontal, 10)
                        .frame(width: 290, height: 32)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.primary.opacity(0.06))
                        )
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .disabled(model.isFlashing)
                    Spacer(minLength: 0)
                }

                HStack(alignment: .center, spacing: 10) {
                    Text("При применении записываются все три слоя; заводские сочетания Fn2 сохраняются.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button("Сбросить слой") {
                        model.resetRemapLayer()
                    }
                    .buttonStyle(DeerGlassButtonStyle())
                    .disabled(model.overrides(for: layer).isEmpty || model.isFlashing)
                    Button("Сбросить всё") {
                        model.resetAllRemapLayers()
                    }
                    .buttonStyle(DeerGlassButtonStyle())
                    .disabled(model.remapOverrideCount == 0 || model.isFlashing)
                    Button("Применить") {
                        model.applyRemap()
                    }
                    .buttonStyle(DeerGlassButtonStyle(prominent: true))
                    .disabled(!model.remapDirty || model.busyCount > 0 || model.isFlashing)
                }
            }
            .deerCard(padding: 14, cornerRadius: 20)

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
                    Text("Яркость нобом")
                        .font(.headline)
                    Text("Поворотный энкодер (ноб): при удержании Fn вращение меняет яркость монитора вместо громкости. Приложение отправляет системе стандартную команду яркости — какой экран менять, решают система и ваши приложения.")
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
                .accessibilityLabel("Яркость нобом: Fn + вращение ноба")
                .disabled(model.isFlashing)
            }

            HStack(spacing: 8) {
                if model.fnKnobBrightnessEnabled {
                    if model.knobMonitorUnavailable {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.orange)
                        Text("Нужно разрешение «Универсальный доступ»: без него нельзя перехватить громкость ноба.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 6)
                        Button("Открыть настройки") {
                            model.openAccessibilitySettings()
                        }
                        .buttonStyle(DeerGlassButtonStyle())
                        .controlSize(.small)
                        Button("Проверить снова") {
                            model.retryKnobMonitor()
                        }
                        .buttonStyle(DeerGlassButtonStyle())
                        .controlSize(.small)
                    } else if model.isReady {
                        PillLabel(
                            text: model.fnKeyHeld ? "Fn удерживается — ноб меняет яркость" : "Активно · зажмите Fn и вращайте ноб",
                            color: model.fnKeyHeld ? .deerAccent : .secondary
                        )
                        Spacer(minLength: 0)
                    } else {
                        Text("Подключите DrunkDeer A75 — модификатор включится автоматически.")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                        Spacer(minLength: 0)
                    }
                } else {
                    Text("Выключено: ноб всегда меняет громкость.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Spacer(minLength: 0)
                }
            }
        }
        .deerCard(padding: 14, cornerRadius: 20)
    }

    private var layerExplanation: String {
        switch layer {
        case .base:
            return "Основной слой: обычные действия клавиш. Клавиши Fn и Fn2 — служебные и не переназначаются."
        case .fn1:
            return "Слой Fn: назначение срабатывает при удержании Fn + выбранная клавиша. «Не назначено» — на этом слое клавиша ничего не делает."
        case .fn2:
            return "Слой Fn2: назначение срабатывает при удержании Fn2 + выбранная клавиша. Сочетания Fn2 + Esc / W / M зарезервированы прошивкой (сброс и смена режима ОС) и защищены."
        }
    }

    private var layerPicker: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 6) {
                ForEach(RemapLayer.allCases) { candidate in
                    let selected = layer == candidate
                    let count = model.overrides(for: candidate).count
                    Button {
                        model.selectRemapLayer(candidate)
                    } label: {
                        HStack(spacing: 7) {
                            Text(candidate.title)
                                .font(.system(size: 13, weight: selected ? .semibold : .medium))
                            if candidate == .fn2 {
                                Image(systemName: "light.max")
                                    .font(.system(size: 10, weight: .semibold))
                                    .opacity(0.75)
                            }
                            if count > 0 {
                                Text("\(count)")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(
                                        Capsule().fill(selected ? Color.black.opacity(0.16) : Color.deerAccent.opacity(0.24))
                                    )
                            }
                        }
                        .foregroundStyle(selected ? Color.black : Color.primary)
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .glassEffect(
                        (selected ? Glass.regular.tint(Color.deerAccent) : Glass.regular).interactive(),
                        in: Capsule()
                    )
                    .disabled(model.isFlashing)
                    .accessibilityLabel("Слой \(candidate.title)")
                    .accessibilityValue(count > 0 ? "Изменено клавиш: \(count)" : "Без изменений")
                }
                Spacer(minLength: 0)
                Text(layerSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.trailing, 4)
            }
        }
    }

    private var layerSummary: String {
        switch layer {
        case .base: return "Базовые действия клавиш"
        case .fn1: return "Удержание Fn"
        case .fn2: return "Удержание Fn2"
        }
    }
}
