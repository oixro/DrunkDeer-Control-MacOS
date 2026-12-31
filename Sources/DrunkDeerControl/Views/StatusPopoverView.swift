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
            ScrollView(.vertical, showsIndicators: true) {
                Group {
                    if model.isFlashing {
                        flashing
                    } else if model.isReady {
                        dashboard
                    } else {
                        disconnected
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .scrollIndicators(.visible)
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Button(L10n.t("Открыть приложение", "Open app"), action: onOpenWindow)
                .buttonStyle(DeerGlassButtonStyle(prominent: true, fullWidth: true))
                .controlSize(.small)
            if !model.isReady && !model.isFlashing {
                Button(L10n.t("Проверить снова", "Check again"), action: onRefresh)
                    .buttonStyle(DeerGlassButtonStyle(fullWidth: true))
                    .controlSize(.small)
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
                            .accessibilityLabel(L10n.t("Режим \(mode)", "\(mode) mode"))
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var headerTitle: String {
        switch model.connection {
        case .ready: return "DrunkDeer A75"
        case .searching: return L10n.t("Клавиатура не найдена", "Keyboard not found")
        case .permissionDenied: return L10n.t("Нужен доступ", "Access needed")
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
            if model.equalizerEnabled {
                // Keep the equalizer colour controls above the fold while it is on.
                lightingControls
                statusPanel
            } else {
                statusPanel
                lightingControls
            }
        }
    }

    private var statusPanel: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.t("Сейчас на клавиатуре", "Currently on the keyboard"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            DashboardRow(label: "Rapid Trigger", value: model.rtEnabled ? L10n.t("Включён", "Enabled") : L10n.t("Выключен", "Disabled"), valueColor: model.rtEnabled ? .deerAccent : .secondary)
            DashboardRow(label: L10n.t("Точка срабатывания", "Actuation point"), value: triggerSummary)
            DashboardRow(label: L10n.t("Чувствительность", "Sensitivity"), value: sensitivitySummary, valueColor: model.rtEnabled ? .primary : .secondary)
            DashboardRow(label: L10n.t("Раскладка", "Keymap"), value: remapSummary)
            DashboardRow(label: L10n.t("Прошивка", "Firmware"), value: firmwareSummary)
        }
        .deerPanel(padding: 10, cornerRadius: 16)
    }

    private var lightingControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(L10n.t("Подсветка", "Lighting"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Toggle("", isOn: Binding(
                    get: { model.equalizerEnabled ? model.equalizerEnabled : model.lighting.effect != 0 },
                    set: { newValue in
                        if model.equalizerEnabled {
                            model.setEqualizerEnabled(newValue)
                        } else {
                            model.setLightingEnabled(newValue)
                        }
                    }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
                .tint(.deerAccent)
                .accessibilityLabel(L10n.t("Подсветка", "Lighting"))
                .disabled(model.isFlashing)
            }

            if model.equalizerEnabled {
                Text(L10n.t("Остальные эффекты и дополнительные функции отключены, пока эквалайзер включён.", "Other effects and add-ons are off while the equalizer is on."))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
            HStack(spacing: 8) {
                Text(L10n.t("Эффект", "Effect"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                DeerGlassMenuButton(
                    currentEffectTitle,
                    width: 170,
                    accessibilityLabel: L10n.t("Эффект подсветки", "Lighting effect"),
                    accessibilityValue: currentEffectTitle
                ) {
                    ForEach(visibleEffects) { effect in
                        Button {
                            model.updateLighting(effect: effect.code)
                        } label: {
                            if effect.code == model.lighting.effect {
                                Label(L10n.catalog(effect.title), systemImage: "checkmark")
                            } else {
                                Text(L10n.catalog(effect.title))
                            }
                        }
                    }
                    if !hiddenEffects.isEmpty {
                        Divider()
                        Menu(L10n.t("Скрытое", "Hidden")) {
                            ForEach(hiddenEffects) { effect in
                                Button(L10n.catalog(effect.title)) {
                                    model.unhideLightingEffect(effect.code)
                                    model.updateLighting(effect: effect.code)
                                }
                            }
                        }
                    }
                }
                .controlSize(.small)
                .disabled(model.isFlashing)
            }

            if let effect = currentEffect, effect.supportsColor {
                HStack(spacing: 7) {
                    Text(L10n.t("Цвет", "Colour"))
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
                    Text(L10n.t("Цвет", "Colour"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    Text(model.lighting.effect == 0
                         ? L10n.t("Подсветка выключена", "Lighting is off")
                         : L10n.t("Недоступен для эффекта «\(currentEffectTitle)»", "Not available for effect “\(currentEffectTitle)”"))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                }
                .padding(.vertical, 4)
            }
            }

            Divider()
                .opacity(0.6)

            equalizerRow
        }
        .deerPanel(padding: 10, cornerRadius: 16)
    }

    /// Quick on/off for the «Звуковой эквалайзер» effect straight from the menu bar popover:
    /// the keyboard becomes a 12-band equalizer driven by the selected source (system audio or
    /// the microphone). Add-ons and other effects are paused while it is on; the same toggle and
    /// the source picker live in the app's Lighting tab.
    private var equalizerRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "waveform")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(model.equalizerEnabled ? Color.deerAccent : Color.secondary)
                    .frame(width: 16)
                VStack(alignment: .leading, spacing: 1) {
                    Text(L10n.t("Звуковой эквалайзер", "Audio equalizer"))
                        .font(.caption.weight(.medium))
                    Text(equalizerSubtitle)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                Spacer(minLength: 4)
                Toggle("", isOn: Binding(
                    get: { model.equalizerEnabled },
                    set: { model.setEqualizerEnabled($0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
                .tint(.deerAccent)
                .accessibilityLabel(L10n.t("Звуковой эквалайзер", "Audio equalizer"))
                .disabled(model.isFlashing)
            }
            if let error = model.equalizerError {
                Text(error)
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if model.equalizerEnabled {
                equalizerColorControls
            }
        }
    }

    /// Colour theme and solid colour of the equalizer, shown only while it is on (otherwise the
    /// popover stays compact and the effect/colour block above is already visible).
    private var equalizerColorControls: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(L10n.t("Цветовая тема", "Colour theme"))
                .font(.caption2)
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
            .controlSize(.mini)
            .disabled(model.isFlashing)

            if model.equalizerColorTheme == .solid {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 7) {
                        ForEach(0..<LightingPalette.hexColors.count, id: \.self) { index in
                            let hex = LightingPalette.hexColors[index]
                            let selected = model.equalizerSolidColorHex == hex
                            Button {
                                model.setEqualizerSolidColorHex(hex)
                            } label: {
                                Circle()
                                    .fill(colorFromHex(hex))
                                    .frame(width: 16, height: 16)
                                    .overlay(
                                        Circle()
                                            .stroke(Color.primary, lineWidth: selected ? 2 : 0)
                                            .padding(-3)
                                    )
                                    .overlay(
                                        Circle().stroke(Color.primary.opacity(0.18), lineWidth: 1)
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
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: 8) {
                        Text(L10n.t("Свой цвет", "Custom colour"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: 4)
                        ColorPicker("", selection: equalizerSolidColorBinding, supportsOpacity: false)
                            .labelsHidden()
                            .frame(width: 32)
                            .disabled(model.isFlashing)
                            .help(L10n.t("Выбрать произвольный цвет эквалайзера", "Pick a custom equalizer colour"))
                            .accessibilityLabel(L10n.t("Свой цвет", "Custom colour"))
                    }
                }
                .padding(.top, 1)
            }
        }
        .padding(.top, 2)
    }

    private var equalizerSolidColorBinding: Binding<Color> {
        Binding(
            get: { colorFromHex(model.equalizerSolidColorHex) },
            set: { newValue in
                if let hex = hexString(from: newValue) {
                    model.setEqualizerSolidColorHex(hex)
                }
            }
        )
    }

    private var equalizerSubtitle: String {
        if model.equalizerAwaitingPermission {
            return L10n.t("Запрос доступа к микрофону…", "Requesting microphone access…")
        }
        if model.equalizerSource == .microphone {
            return L10n.t("12 полос под микрофон", "12 bands driven by the microphone")
        }
        return L10n.t("12 полос под звук с Mac", "12 bands driven by Mac audio")
    }

    private var flashing: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.t("Обновление прошивки", "Firmware update"))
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
            Text(L10n.t("Не отключайте клавиатуру и кабель", "Do not disconnect the keyboard or cable"))
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .deerPanel(padding: 10, cornerRadius: 16)
    }

    @ViewBuilder
    private var disconnected: some View {
        switch model.connection {
        case .searching:
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text(L10n.t("Подключите DrunkDeer A75 по USB — приложение найдёт клавиатуру автоматически.", "Connect DrunkDeer A75 via USB — the app will find the keyboard automatically."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .deerPanel(padding: 10, cornerRadius: 16)
        case .permissionDenied:
            VStack(alignment: .leading, spacing: 10) {
                Text(L10n.t("Разрешите «Мониторинг ввода» для DrunkDeer Control в системных настройках.", "Allow Input Monitoring for DrunkDeer Control in System Settings."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button(L10n.t("Открыть настройки", "Open Settings"), action: onOpenSettings)
                    .buttonStyle(DeerGlassButtonStyle())
                    .controlSize(.small)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .deerPanel(padding: 10, cornerRadius: 16)
        case .unsupported(let name):
            Text(L10n.t("\(name) не поддерживается. Приложение работает только с DrunkDeer A75 ANSI (TypeCode 75).", "\(name) is not supported. The app only works with DrunkDeer A75 ANSI (TypeCode 75)."))
                .font(.callout)
                .foregroundStyle(.secondary)
                .deerPanel(padding: 10, cornerRadius: 16)
        case .ready:
            EmptyView()
        }
    }

    private var precision: WirePrecision {
        model.device?.specs.precision ?? .legacy
    }

    private func mm(_ value: Double) -> String {
        String(format: precision == .legacy ? L10n.t("%.1f мм", "%.1f mm") : L10n.t("%.2f мм", "%.2f mm"), value)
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
        currentEffect.map { L10n.catalog($0.title) } ?? L10n.t("Выкл.", "Off")
    }

    private var remapSummary: String {
        let count = model.remapOverrideCount
        return count == 0 ? L10n.t("По умолчанию", "Default") : L10n.t("Изменено клавиш: \(count)", "Changed keys: \(count)")
    }

    private var firmwareSummary: String {
        guard let device = model.device else { return "—" }
        let current = device.specs.firmware
        if let target = model.firmware.evaluation?.compatible.version, target > current {
            return L10n.t("\(current.display) · доступна \(target.display)", "\(current.display) · \(target.display) available")
        }
        if model.firmware.phase == .result {
            return L10n.t("\(current.display) (последняя)", "\(current.display) (latest)")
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
