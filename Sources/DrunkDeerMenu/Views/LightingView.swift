import SwiftUI
import DrunkDeerKit

struct LightingView: View {
    @EnvironmentObject var model: AppModel

    private let palette: [Color] = [
        Color(red: 1.0, green: 0.0, blue: 0.0),
        Color(red: 0.0, green: 0.85, blue: 0.0),
        Color(red: 0.0, green: 0.25, blue: 1.0),
        Color(red: 1.0, green: 0.85, blue: 0.0),
        Color(red: 1.0, green: 0.0, blue: 1.0),
        Color(red: 0.0, green: 0.85, blue: 1.0),
        Color.white,
    ]

    private var currentEffect: LightingEffect? {
        LightingCatalog.effect(code: model.lighting.effect)
    }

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
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 8),
                    GridItem(.flexible(), spacing: 8),
                ],
                spacing: 8
            ) {
                ForEach(LightingCatalog.effects) { effect in
                    let selected = model.lighting.effect == effect.code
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
                        .padding(.horizontal, 10)
                        .frame(height: 32)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(selected ? Color.deerAccent : Color.primary.opacity(0.055))
                        )
                        .foregroundStyle(selected ? Color.black : Color.primary)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(model.isFlashing)
                }
            }
        }
        .deerCard(padding: 14, cornerRadius: 20)
        .frame(maxWidth: .infinity)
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
        ["Красный", "Зелёный", "Синий", "Жёлтый", "Пурпурный", "Голубой", "Белый"][index]
    }
}
