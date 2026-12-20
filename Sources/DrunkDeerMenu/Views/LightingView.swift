import SwiftUI
import DrunkDeerKit

struct LightingView: View {
    @EnvironmentObject var model: AppModel

    private var palette: [Color] { LightingPalette.colors }

    private var currentEffect: LightingEffect? {
        LightingCatalog.effect(code: model.lighting.effect)
    }

    private var visibleEffects: [LightingEffect] {
        LightingCatalog.effects.filter { !model.hiddenLightingEffects.contains($0.code) }
    }

    private var hiddenEffects: [LightingEffect] {
        LightingCatalog.effects.filter { model.hiddenLightingEffects.contains($0.code) }
    }

    private let gridColumns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader("Подсветка", "Эффект, цвет, яркость и скорость. Изменения применяются сразу.")

            HStack(alignment: .top, spacing: 16) {
                effectGrid
                settingsCard
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var effectGrid: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Эффект")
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
                    Text("Скрытых пресетов нет. Нажмите значок перечёркнутого глаза на пресете, чтобы убрать его сюда.")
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
                    Text("Скрытое")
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
        .deerCard(padding: 14, cornerRadius: 20)
        .frame(maxWidth: .infinity)
    }

    private func effectTile(_ effect: LightingEffect) -> some View {
        let selected = model.lighting.effect == effect.code
        return HStack(spacing: 0) {
            Button {
                model.updateLighting(effect: effect.code)
            } label: {
                HStack(spacing: 6) {
                    Text(effect.title)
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
            .accessibilityLabel(Text(effect.title))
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
                .help("Скрыть пресет «\(effect.title)»")
                .accessibilityLabel(Text("Скрыть пресет \(effect.title)"))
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
                    Text(effect.title)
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
            .accessibilityLabel(Text(effect.title))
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
            .help("Вернуть пресет «\(effect.title)»")
            .accessibilityLabel(Text("Вернуть пресет \(effect.title)"))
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
            Text("Настройки")
                .font(.headline)

            if let effect = currentEffect, effect.supportsColor {
                Text("Цвет")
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
                        .disabled(model.isFlashing)
                    }
                }
            } else if model.lighting.effect != 0 {
                Text("Цвет не настраивается")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            if model.lighting.effect == 0 {
                Text("Подсветка выключена")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            PanelSlider(
                title: "Яркость",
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
                        title: "Скорость",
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
                    Text("Скорость не используется")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }

            Text("Диапазон яркости и скорости — 0…9, как в официальном драйвере.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .deerCard(padding: 14, cornerRadius: 20)
        .frame(width: 256)
    }

    private func colorName(_ index: Int) -> String {
        LightingPalette.name(index)
    }
}
