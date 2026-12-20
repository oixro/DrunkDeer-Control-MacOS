import SwiftUI
import DrunkDeerKit

struct TriggerView: View {
    @EnvironmentObject var model: AppModel

    private var slot: Int { model.selectedTriggerSlot }
    private var precision: WirePrecision { model.precision }
    private var step: Double { model.triggerStep }
    private var apMax: Double { model.triggerMaxAP }
    private var dsusMax: Double { model.triggerMaxDSUS }

    private func setting(for kind: KeyPointKind) -> Double {
        guard model.keySettings.indices.contains(slot) else { return 0 }
        let setting = model.keySettings[slot]
        switch kind {
        case .actuation: return setting.actuationPoint
        case .downstroke: return setting.downstroke
        case .upstroke: return setting.upstroke
        }
    }

    private func binding(_ kind: KeyPointKind) -> Binding<Double> {
        Binding(
            get: { setting(for: kind) },
            set: { value in
                switch kind {
                case .actuation: model.setActuationPoint(value)
                case .downstroke: model.setDownstroke(value)
                case .upstroke: model.setUpstroke(value)
                }
            }
        )
    }

    private func mm(_ value: Double) -> String {
        String(format: precision == .legacy ? "%.1f мм" : "%.2f мм", value)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader("Rapid Trigger", "Точка срабатывания и чувствительность для каждой клавиши.")

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Rapid Trigger")
                        .font(.headline)
                    Text("Сброс при подъёме и повторное срабатывание")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Toggle("", isOn: Binding(
                    get: { model.rtEnabled },
                    set: { model.requestRapidTrigger($0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(.deerAccent)
                .accessibilityLabel("Rapid Trigger")
                .disabled(model.isFlashing || model.busyCount > 0)
            }
            .deerCard(padding: 12)

            KeyboardMapView(
                selectedSlot: model.selectedTriggerSlot,
                height: 164,
                onSelect: { model.selectTriggerSlot($0) }
            )
            .deerCard(padding: 10, cornerRadius: 18)

            HStack(spacing: 10) {
                Text("Клавиша \(model.selectedTriggerKey.label)")
                    .font(.headline)
                if model.keyPointsDirty {
                    PillLabel(text: "Есть изменения", color: .deerAccent)
                }
                Spacer()
                Button("Скопировать на все") {
                    model.copyTriggerToAllKeys()
                }
                .buttonStyle(DeerGlassButtonStyle())
                .controlSize(.small)
                .disabled(model.isFlashing)
            }
            .padding(.horizontal, 2)

            VStack(alignment: .leading, spacing: 8) {
                PanelSlider(
                    title: "Точка срабатывания",
                    valueText: mm(setting(for: .actuation)),
                    range: 0.2...apMax,
                    step: step,
                    value: binding(.actuation)
                )
                PanelSlider(
                    title: "Чувствительность вниз",
                    valueText: mm(setting(for: .downstroke)),
                    range: 0.0...dsusMax,
                    step: step,
                    value: binding(.downstroke),
                    dimmed: !model.rtEnabled
                )
                PanelSlider(
                    title: "Чувствительность вверх",
                    valueText: mm(setting(for: .upstroke)),
                    range: 0.0...dsusMax,
                    step: step,
                    value: binding(.upstroke),
                    dimmed: !model.rtEnabled
                )

                HStack(alignment: .center, spacing: 10) {
                    Text("Значения точек хранятся в приложении и записываются на клавиатуру.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Spacer(minLength: 8)
                    Button("Применить") {
                        model.applyKeyPoints()
                    }
                    .buttonStyle(DeerGlassButtonStyle(prominent: true))
                    .disabled(!model.keyPointsDirty || model.busyCount > 0 || model.isFlashing)
                }
            }
            .deerCard(padding: 14)
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}
