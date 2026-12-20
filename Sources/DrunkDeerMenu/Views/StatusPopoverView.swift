import SwiftUI
import DrunkDeerKit

struct StatusPopoverView: View {
    @ObservedObject var model: AppModel
    let onOpenWindow: () -> Void
    let onRefresh: () -> Void
    let onOpenSettings: () -> Void

    static let size = NSSize(width: 320, height: 424)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            Divider()
            Group {
                if model.isFlashing {
                    flashing
                } else if model.isReady {
                    dashboard
                } else {
                    disconnected
                }
            }
            Spacer(minLength: 0)
            Button("Открыть приложение", action: onOpenWindow)
                .buttonStyle(DeerGlassButtonStyle(prominent: true, fullWidth: true))
            if !model.isReady && !model.isFlashing {
                Button("Проверить снова", action: onRefresh)
                    .buttonStyle(DeerGlassButtonStyle(fullWidth: true))
            }
        }
        .padding(16)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .background(Color.clear)
    }

    private var header: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.deerAccent)
                Image(systemName: "keyboard.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.black)
            }
            .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(headerTitle)
                    .font(.system(size: 15, weight: .semibold))
                HStack(spacing: 6) {
                    Circle().fill(headerDot).frame(width: 6, height: 6)
                    Text(model.connectionSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let mode = model.connectionModeLabel {
                        Text(mode)
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(mode == "Mac" ? Color.black.opacity(0.82) : Color.primary.opacity(0.82))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(
                                Capsule().fill(mode == "Mac" ? Color.deerAccent.opacity(0.85) : Color.primary.opacity(0.12))
                            )
                            .accessibilityLabel("Режим \(mode)")
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var headerTitle: String {
        switch model.connection {
        case .ready: return "DrunkDeer A75"
        case .searching: return "Клавиатура не найдена"
        case .permissionDenied: return "Нужен доступ"
        case .unsupported(let name): return name
        }
    }

    private var headerDot: Color {
        switch model.connection {
        case .ready: return .green
        case .searching: return .secondary
        case .permissionDenied: return .red
        case .unsupported: return .orange
        }
    }

    @ViewBuilder
    private var dashboard: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Сейчас на клавиатуре")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                DashboardRow(label: "Rapid Trigger", value: model.rtEnabled ? "Включён" : "Выключен", valueColor: model.rtEnabled ? .deerAccent : .secondary)
                DashboardRow(label: "Точка срабатывания", value: triggerSummary)
                DashboardRow(label: "Чувствительность", value: sensitivitySummary, valueColor: model.rtEnabled ? .primary : .secondary)
                DashboardRow(label: "Раскладка", value: remapSummary)
                DashboardRow(label: "Прошивка", value: firmwareSummary)
            }
            .deerCard(padding: 12, cornerRadius: 18)

            lightingControls
        }
    }

    private var lightingControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("Подсветка")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Toggle("", isOn: Binding(
                    get: { model.lighting.effect != 0 },
                    set: { model.setLightingEnabled($0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
                .tint(.deerAccent)
                .accessibilityLabel("Подсветка")
                .disabled(model.isFlashing)
            }

            HStack(spacing: 8) {
                Text("Эффект")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Menu {
                    ForEach(visibleEffects) { effect in
                        Button {
                            model.updateLighting(effect: effect.code)
                        } label: {
                            if effect.code == model.lighting.effect {
                                Label(effect.title, systemImage: "checkmark")
                            } else {
                                Text(effect.title)
                            }
                        }
                    }
                    if !hiddenEffects.isEmpty {
                        Divider()
                        Menu("Скрытое") {
                            ForEach(hiddenEffects) { effect in
                                Button(effect.title) {
                                    model.unhideLightingEffect(effect.code)
                                    model.updateLighting(effect: effect.code)
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(currentEffectTitle)
                            .font(.system(size: 11, weight: .medium))
                            .lineLimit(1)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 8, weight: .semibold))
                    }
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 8)
                    .frame(height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.primary.opacity(0.07))
                    )
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .disabled(model.isFlashing)
                .accessibilityLabel("Эффект подсветки")
                .accessibilityValue(currentEffectTitle)
            }

            if let effect = currentEffect, effect.supportsColor {
                HStack(spacing: 7) {
                    Text("Цвет")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    ForEach(0..<7, id: \.self) { index in
                        let selected = Int(model.lighting.colorIndex) == index
                        Button {
                            model.updateLighting(colorIndex: UInt8(index))
                        } label: {
                            Circle()
                                .fill(LightingPalette.color(index))
                                .frame(width: 16, height: 16)
                                .overlay(
                                    Circle()
                                        .stroke(
                                            Color.primary.opacity(selected ? 0.9 : 0.16),
                                            lineWidth: selected ? 2 : 0.8
                                        )
                                        .padding(selected ? -2.5 : 0)
                                )
                                .shadow(color: selected ? Color.black.opacity(0.25) : .clear, radius: 3, y: 1)
                                .frame(width: 22, height: 22)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help(LightingPalette.name(index))
                        .accessibilityLabel(LightingPalette.name(index))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .disabled(model.isFlashing)
                    }
                }
            } else {
                HStack(spacing: 8) {
                    Text("Цвет")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    Text(model.lighting.effect == 0
                         ? "Подсветка выключена"
                         : "Недоступен для эффекта «\(currentEffectTitle)»")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                }
                .padding(.vertical, 4)
            }
        }
        .deerCard(padding: 11, cornerRadius: 16)
    }

    private var flashing: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Обновление прошивки")
                .font(.headline)
            HStack(spacing: 10) {
                ProgressView(value: model.flashProgress)
                    .progressViewStyle(.linear)
                    .tint(.deerAccent)
                Text("\(Int((model.flashProgress * 100).rounded())) %")
                    .font(.caption.monospacedDigit())
                    .frame(width: 38, alignment: .trailing)
            }
            Text(model.flashPhase)
                .font(.callout)
                .foregroundStyle(.secondary)
            Text("Не отключайте клавиатуру и кабель")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .deerCard(padding: 12, cornerRadius: 18)
    }

    @ViewBuilder
    private var disconnected: some View {
        switch model.connection {
        case .searching:
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text("Подключите DrunkDeer A75 по USB — приложение найдёт клавиатуру автоматически.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .deerCard(padding: 12, cornerRadius: 18)
        case .permissionDenied:
            VStack(alignment: .leading, spacing: 10) {
                Text("Разрешите «Мониторинг ввода» для DrunkDeer Menu в системных настройках.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Открыть настройки", action: onOpenSettings)
                    .buttonStyle(DeerGlassButtonStyle())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .deerCard(padding: 12, cornerRadius: 18)
        case .unsupported(let name):
            Text("\(name) не поддерживается. Приложение работает только с DrunkDeer A75 ANSI (TypeCode 75).")
                .font(.callout)
                .foregroundStyle(.secondary)
                .deerCard(padding: 12, cornerRadius: 18)
        case .ready:
            EmptyView()
        }
    }

    private var precision: WirePrecision {
        model.device?.specs.precision ?? .legacy
    }

    private func mm(_ value: Double) -> String {
        String(format: precision == .legacy ? "%.1f мм" : "%.2f мм", value)
    }

    private var triggerSummary: String {
        let setting = model.keySettings.indices.contains(model.selectedTriggerSlot)
            ? model.keySettings[model.selectedTriggerSlot]
            : KeySetting()
        return "\(model.selectedTriggerKey.label) · \(mm(setting.actuationPoint))"
    }

    private var sensitivitySummary: String {
        guard model.rtEnabled, model.keySettings.indices.contains(model.selectedTriggerSlot) else { return "—" }
        let setting = model.keySettings[model.selectedTriggerSlot]
        return "↓ \(mm(setting.downstroke)) · ↑ \(mm(setting.upstroke))"
    }

    private var visibleEffects: [LightingEffect] {
        LightingCatalog.effects.filter { !model.hiddenLightingEffects.contains($0.code) }
    }

    private var hiddenEffects: [LightingEffect] {
        LightingCatalog.effects.filter { model.hiddenLightingEffects.contains($0.code) }
    }

    private var currentEffect: LightingEffect? {
        LightingCatalog.effect(code: model.lighting.effect)
    }

    private var currentEffectTitle: String {
        currentEffect?.title ?? "Выкл."
    }

    private var remapSummary: String {
        let count = model.remapOverrideCount
        return count == 0 ? "По умолчанию" : "Изменено клавиш: \(count)"
    }

    private var firmwareSummary: String {
        guard let device = model.device else { return "—" }
        let current = device.specs.firmware
        if let target = model.firmware.evaluation?.compatible.version, target > current {
            return "\(current.display) · доступна \(target.display)"
        }
        if model.firmware.phase == .result {
            return "\(current.display) (последняя)"
        }
        return current.display
    }
}

private struct DashboardRow: View {
    let label: String
    let value: String
    var valueColor: Color = .primary

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value)
                .font(.callout.weight(.medium))
                .foregroundStyle(valueColor)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}
