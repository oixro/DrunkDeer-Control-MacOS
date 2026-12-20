import SwiftUI
import DrunkDeerKit

struct RemapView: View {
    @EnvironmentObject var model: AppModel

    private var slot: Int { model.selectedRemapSlot }
    private var hasOverride: Bool { model.remapOverrides[model.selectedRemapSlot] != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader("Клавиши", "Переназначение базового слоя. Fn и Fn2 не переназначаются.")

            KeyboardMapView(
                selectedSlot: model.selectedRemapSlot,
                highlightedSlots: Set(model.remapOverrides.keys),
                disabledSlots: [116, 117],
                height: 164,
                onSelect: { model.selectRemapSlot($0) }
            )
            .deerCard(padding: 10, cornerRadius: 18)

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(model.remapKeyLabel(for: slot)) → \(model.remapTitle(for: slot))")
                        .font(.title3.weight(.semibold))
                    if hasOverride {
                        PillLabel(text: "изменено", color: .deerAccent)
                    }
                    Spacer()
                }

                HStack(spacing: 10) {
                    Text("Новая клавиша")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Menu {
                        Button("По умолчанию") {
                            model.setRemapUsage(nil)
                        }
                        Divider()
                        ForEach(HIDKeyCatalog.sections) { section in
                            Section(section.title) {
                                ForEach(section.keys) { option in
                                    Button(option.title) {
                                        model.setRemapUsage(option.usage)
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
                    Text("При применении перезаписывается базовый слой; пользовательские назначения Fn-слоёв не сохраняются.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button("Сбросить переназначения") {
                        model.resetRemaps()
                    }
                    .buttonStyle(DeerGlassButtonStyle())
                    .disabled(model.remapOverrides.isEmpty || model.isFlashing)
                    Button("Применить") {
                        model.applyRemap()
                    }
                    .buttonStyle(DeerGlassButtonStyle(prominent: true))
                    .disabled(!model.remapDirty || model.busyCount > 0 || model.isFlashing)
                }
            }
            .deerCard(padding: 14, cornerRadius: 20)
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}
