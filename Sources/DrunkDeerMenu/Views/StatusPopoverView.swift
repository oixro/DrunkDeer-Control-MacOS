import SwiftUI
import DrunkDeerKit

struct StatusPopoverView: View {
    @ObservedObject var model: AppModel
    let onOpenWindow: () -> Void
    let onRefresh: () -> Void
    let onOpenSettings: () -> Void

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
        .frame(width: 320, height: 336, alignment: .topLeading)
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

    private var dashboard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Сейчас на клавиатуре")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            DashboardRow(label: "Rapid Trigger", value: model.rtEnabled ? "Включён" : "Выключен", valueColor: model.rtEnabled ? .deerAccent : .secondary)
            DashboardRow(label: "Точка срабатывания", value: triggerSummary)
            DashboardRow(label: "Чувствительность", value: sensitivitySummary, valueColor: model.rtEnabled ? .primary : .secondary)
            DashboardRow(label: "Подсветка", value: effectTitle)
            DashboardRow(label: "Раскладка", value: remapSummary)
            DashboardRow(label: "Прошивка", value: firmwareSummary)
        }
        .deerCard(padding: 12, cornerRadius: 18)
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

    private var effectTitle: String {
        LightingCatalog.effect(code: model.lighting.effect)?.title ?? "—"
    }

    private var remapSummary: String {
        model.remapOverrides.isEmpty ? "По умолчанию" : "Изменено клавиш: \(model.remapOverrides.count)"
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
