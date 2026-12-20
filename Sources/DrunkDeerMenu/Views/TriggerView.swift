import AppKit
import SwiftUI
import DrunkDeerKit

struct TriggerView: View {
    @EnvironmentObject var model: AppModel

    private var slot: Int { model.selectedTriggerSlot }
    private var precision: WirePrecision { model.precision }
    private var step: Double { model.triggerStep }
    private var apMax: Double { model.triggerMaxAP }
    private var dsusMax: Double { model.triggerMaxDSUS }
    private var selectedCount: Int { model.selectedTriggerSlots.count }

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

    private var liveStateBadge: some View {
        let depth = model.livePercent(for: slot)
        let pressed = depth > 0
        let percent = Int(depth.rounded())
        return HStack(spacing: 6) {
            Circle()
                .fill(pressed ? Color.green : Color.secondary.opacity(0.45))
                .frame(width: 6, height: 6)
            Text(pressed ? "Нажата · \(percent)%" : "Не нажата")
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(pressed ? Color.primary : Color.secondary)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 3)
        .background(Capsule().fill(pressed ? Color.green.opacity(0.14) : Color.primary.opacity(0.055)))
        .overlay(
            Capsule().stroke(pressed ? Color.green.opacity(0.35) : Color.primary.opacity(0.08), lineWidth: 0.7)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Состояние клавиши \(model.selectedTriggerKey.label)")
        .accessibilityValue(pressed ? "Нажата, \(percent) процентов" : "Не нажата")
        .help("Основная клавиша \(model.selectedTriggerKey.label). Датчик нажатия: \(pressed ? "\(percent)%" : "не нажата")")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Rapid Trigger", "Точка срабатывания и чувствительность. Живое нажатие; ⌥ + клик — выбрать несколько клавиш.")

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
                multiSelectedSlots: model.selectedTriggerSlots.subtracting([model.selectedTriggerSlot]),
                liveDepths: model.liveDepthPercent,
                height: 150,
                onSelect: { clicked in
                    if NSEvent.modifierFlags.contains(.option) {
                        model.toggleTriggerSlotSelection(clicked)
                    } else {
                        model.selectTriggerSlot(clicked)
                    }
                }
            )
            .deerCard(padding: 10, cornerRadius: 18)

            HStack(spacing: 10) {
                Text(selectedCount > 1 ? "Выбрано клавиш: \(selectedCount)" : "Клавиша \(model.selectedTriggerKey.label)")
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                if selectedCount > 1 {
                    PillLabel(text: "основная — \(model.selectedTriggerKey.label)", color: .deerAccent)
                }
                if model.keyPointsDirty {
                    PillLabel(text: "Есть изменения", color: .deerAccent)
                }
                liveStateBadge
                Spacer(minLength: 8)
                Button("Скопировать на все") {
                    model.copyTriggerToAllKeys()
                }
                .buttonStyle(DeerGlassButtonStyle())
                .controlSize(.small)
                .disabled(model.isFlashing)
            }
            .padding(.horizontal, 2)

            VStack(alignment: .leading, spacing: 6) {
                if selectedCount > 1 {
                    Text("Ползунки применяются ко всем выбранным клавишам (\(selectedCount)). «Скопировать на все» перенесёт значения основной клавиши \(model.selectedTriggerKey.label) на все 126 слотов.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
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

                Divider()
                    .padding(.vertical, 2)

                PanelSlider(
                    title: "Порог сканирования",
                    valueText: "\(model.scanThresholdPercent)%",
                    range: 0...Double(PersistedState.maxScanThresholdPercent),
                    step: 1,
                    value: Binding(
                        get: { Double(model.scanThresholdPercent) },
                        set: { model.setScanThresholdPercent($0) }
                    ),
                    disabled: model.isFlashing
                )
                Text("Скрывает нажатия ниже порога на схеме и в бейдже. Только отображение — на клавиатуру не записывается.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)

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
            .deerCard(padding: 12)
        }
        .padding(.horizontal, 24)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}
