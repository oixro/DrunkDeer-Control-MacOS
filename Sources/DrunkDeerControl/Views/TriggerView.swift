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
        String(format: precision == .legacy ? L10n.t("%.1f мм", "%.1f mm") : L10n.t("%.2f мм", "%.2f mm"), value)
    }

    private var liveStateBadge: some View {
        let depth = model.livePercent(for: slot)
        let pressed = depth > 0
        let percent = Int(depth.rounded())
        return HStack(spacing: 6) {
            Circle()
                .fill(pressed ? Color.green : Color.secondary.opacity(0.45))
                .frame(width: 6, height: 6)
            Text(pressed ? L10n.t("Нажата · \(percent)%", "Pressed · \(percent)%") : L10n.t("Не нажата", "Released"))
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
        .accessibilityLabel(L10n.t("Состояние клавиши \(model.selectedTriggerKey.label)", "State of key \(model.selectedTriggerKey.label)"))
        .accessibilityValue(pressed ? L10n.t("Нажата, \(percent) процентов", "Pressed, \(percent) percent") : L10n.t("Не нажата", "Released"))
        .help(L10n.t("Основная клавиша \(model.selectedTriggerKey.label). Датчик нажатия: \(pressed ? "\(percent)%" : "не нажата")", "Primary key \(model.selectedTriggerKey.label). Travel sensor: \(pressed ? "\(percent)%" : "released")"))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Rapid Trigger", L10n.t("Точка срабатывания, чувствительность и расширенные функции. Живое нажатие; ⌥ + клик — выбрать несколько клавиш.", "Actuation point, sensitivity and advanced features. Live key travel; ⌥ + click to select multiple keys."))

            featureCard

            KeyboardMapView(
                selectedSlot: model.selectedTriggerSlot,
                multiSelectedSlots: model.selectedTriggerSlots.subtracting([model.selectedTriggerSlot]),
                highlightedSlots: model.rtpPairHighlightedSlots,
                liveDepths: model.liveDepthPercent,
                height: 150,
                onSelect: { clicked in
                    if model.activeRtpTarget != nil {
                        model.assignTriggerKey(clicked)
                    } else if NSEvent.modifierFlags.contains(.option) {
                        model.toggleTriggerSlotSelection(clicked)
                    } else {
                        model.selectTriggerSlot(clicked)
                    }
                }
            )
            .deerPanel(padding: 10, cornerRadius: 18)

            if let hint = model.activeRtpHint {
                activeHintBanner(hint)
            }

            if model.rdtEnabled {
                rdtCard
            }
            if model.lwEnabled {
                lwCard
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Text(selectedCount > 1 ? L10n.t("Выбрано клавиш: \(selectedCount)", "Keys selected: \(selectedCount)") : L10n.t("Клавиша \(model.selectedTriggerKey.label)", "Key \(model.selectedTriggerKey.label)"))
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Spacer(minLength: 8)
                    Button(L10n.t("Скопировать на все", "Copy to all")) {
                        model.copyTriggerToAllKeys()
                    }
                    .buttonStyle(DeerGlassButtonStyle())
                    .controlSize(.small)
                    .disabled(model.isFlashing)
                }
                HStack(spacing: 8) {
                    if selectedCount > 1 {
                        PillLabel(text: L10n.t("основная — \(model.selectedTriggerKey.label)", "primary — \(model.selectedTriggerKey.label)"), color: .deerAccent)
                    }
                    if model.keyPointsDirty {
                        PillLabel(text: L10n.t("Есть изменения", "Unsaved changes"), color: .deerAccent)
                    }
                    liveStateBadge
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 2)

            presetRow
                .padding(.horizontal, 2)

            VStack(alignment: .leading, spacing: 6) {
                if selectedCount > 1 {
                    Text(L10n.t("Ползунки применяются ко всем выбранным клавишам (\(selectedCount)). «Скопировать на все» перенесёт значения основной клавиши \(model.selectedTriggerKey.label) на все 126 слотов.", "Sliders apply to all selected keys (\(selectedCount)). “Copy to all” copies the primary key \(model.selectedTriggerKey.label) values to all 126 slots."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if model.rdtEnabled || model.lwEnabled {
                    Text(L10n.t("Ползунки ниже настраивают выбранную клавишу пары: точку срабатывания и чувствительность. После изменения пар нажмите «Применить».", "The sliders below configure the selected pair key: actuation point and sensitivity. After changing pairs, press Apply."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                PanelSlider(
                    title: L10n.t("Точка срабатывания", "Actuation point"),
                    valueText: mm(setting(for: .actuation)),
                    range: 0.2...apMax,
                    step: step,
                    value: binding(.actuation)
                )
                PanelSlider(
                    title: L10n.t("Чувствительность вниз", "Downstroke sensitivity"),
                    valueText: mm(setting(for: .downstroke)),
                    range: 0.0...dsusMax,
                    step: step,
                    value: binding(.downstroke),
                    dimmed: !model.rtEnabled
                )
                PanelSlider(
                    title: L10n.t("Чувствительность вверх", "Upstroke sensitivity"),
                    valueText: mm(setting(for: .upstroke)),
                    range: 0.0...dsusMax,
                    step: step,
                    value: binding(.upstroke),
                    dimmed: !model.rtEnabled
                )

                Divider()
                    .padding(.vertical, 2)

                PanelSlider(
                    title: L10n.t("Порог сканирования", "Scan threshold"),
                    valueText: "\(model.scanThresholdPercent)%",
                    range: 0...Double(PersistedState.maxScanThresholdPercent),
                    step: 1,
                    value: Binding(
                        get: { Double(model.scanThresholdPercent) },
                        set: { model.setScanThresholdPercent($0) }
                    ),
                    disabled: model.isFlashing
                )
                Text(L10n.t("Скрывает нажатия ниже порога на схеме и в бейдже. Только отображение — на клавиатуру не записывается.", "Hides presses below the threshold on the map and badge. Display only — not written to the keyboard."))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(alignment: .center, spacing: 8) {
                    Text(L10n.t("Значения точек и пары RDT/Last Win хранятся в приложении и записываются на клавиатуру.", "Key point values and RDT/Last Win pairs are stored in the app and written to the keyboard."))
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    DeerGlassButtonGroup {
                        DeerGlassButtonGroupItem(
                            L10n.t("Сбросить клавишу", "Reset key"),
                            disabled: model.isFlashing
                        ) {
                            model.resetTriggerKey()
                        }
                        DeerGlassButtonGroupItem(
                            L10n.t("Сбросить все", "Reset all"),
                            disabled: model.isFlashing
                        ) {
                            model.resetAllTriggerKeys()
                        }
                    }
                    .controlSize(.small)
                    Button(L10n.t("Применить", "Apply")) {
                        model.applyKeyPoints()
                    }
                    .buttonStyle(DeerGlassButtonStyle(prominent: true))
                    .controlSize(.small)
                    .disabled(!model.keyPointsDirty || model.busyCount > 0 || model.isFlashing)
                }
            }
            .deerPanel(padding: 12)
        }
        .padding(.horizontal, 24)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    // MARK: Feature switches

    private var featureCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            featureRow(
                title: "Rapid Trigger",
                subtitle: L10n.t("Сброс при подъёме и повторное срабатывание", "Reset on release and re-trigger on press"),
                isOn: Binding(
                    get: { model.rtEnabled },
                    set: { model.requestRapidTrigger($0) }
                ),
                accessibility: "Rapid Trigger"
            )
            Divider().padding(.vertical, 8)
            featureRow(
                title: "Release Dual-Trigger (DKS)",
                subtitle: L10n.t("Действие при нажатии и отдельное действие при отпускании клавиши", "One action on press and a separate action on release"),
                isOn: Binding(
                    get: { model.rdtEnabled },
                    set: { model.requestRDT($0) }
                ),
                accessibility: "Release Dual-Trigger (DKS)"
            )
            Divider().padding(.vertical, 8)
            featureRow(
                title: "Last Win (SOCD)",
                subtitle: L10n.t("При одновременном нажатии пары клавиш приоритет у последней нажатой", "When both keys of a pair are pressed, the last pressed one wins"),
                isOn: Binding(
                    get: { model.lwEnabled },
                    set: { model.requestLastWin($0) }
                ),
                accessibility: "Last Win (SOCD)"
            )
        }
        .deerPanel(padding: 12)
    }

    private func featureRow(
        title: String,
        subtitle: String,
        isOn: Binding<Bool>,
        accessibility: String
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.callout.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(.deerAccent)
                .controlSize(.small)
                .accessibilityLabel(accessibility)
                .disabled(model.isFlashing || model.busyCount > 0)
        }
    }

    // MARK: RDT / Last Win editors

    private func activeHintBanner(_ hint: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "cursorarrow.click.2")
                .font(.system(size: 12, weight: .semibold))
            Text(hint)
                .font(.caption.weight(.semibold))
            Spacer(minLength: 4)
            Text(L10n.t("Повторный клик по слоту отменит выбор", "Click the slot again to cancel"))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .foregroundStyle(Color.black.opacity(0.86))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.deerAccent.opacity(0.92))
        )
        .accessibilityElement(children: .combine)
    }

    private var rdtCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Release Dual-Trigger (DKS)")
                        .font(.headline)
                    Text(L10n.t("Группа — это клавиша нажатия и клавиша отпускания. Нажмите на слот, затем кликните клавишу на схеме выше. До 5 групп.", "A group is a press key and a release key. Click a slot, then click a key on the map above. Up to 5 groups."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Button {
                    model.addRDTGroup()
                } label: {
                    Label(L10n.t("Добавить группу", "Add group"), systemImage: "plus")
                }
                .buttonStyle(DeerGlassButtonStyle())
                .controlSize(.small)
                .disabled(model.rdtGroups.count >= PersistedState.maxRtpGroups || model.isFlashing)
            }

            ForEach(Array(model.rdtGroups.enumerated()), id: \.offset) { index, group in
                HStack(spacing: 8) {
                    Text("\(index + 1)")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 16)
                    slotButton(
                        title: L10n.t("Нажатие", "Press"),
                        slot: group.mainSlot,
                        target: .rdtMain(index)
                    )
                    Image(systemName: "arrow.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                    slotButton(
                        title: L10n.t("Отпускание", "Release"),
                        slot: group.triggerSlot,
                        target: .rdtTrigger(index)
                    )
                    Spacer(minLength: 6)
                    Button {
                        model.removeRDTGroup(index)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 11, weight: .semibold))
                            .frame(width: 26, height: 26)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help(L10n.t("Удалить группу \(index + 1)", "Delete group \(index + 1)"))
                    .accessibilityLabel(Text(L10n.t("Удалить группу \(index + 1)", "Delete group \(index + 1)")))
                    .disabled(model.isFlashing)
                }
            }
        }
        .deerPanel(padding: 12)
    }

    private var lwCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Last Win (SOCD)")
                        .font(.headline)
                    Text(L10n.t("Пара клавиш, между которыми побеждает последнее нажатие (например, A и D). Нажмите на слот, затем кликните клавишу на схеме выше. До 5 групп.", "A pair of keys where the last pressed one wins (for example A and D). Click a slot, then click a key on the map above. Up to 5 groups."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Button {
                    model.addLWGroup()
                } label: {
                    Label(L10n.t("Добавить группу", "Add group"), systemImage: "plus")
                }
                .buttonStyle(DeerGlassButtonStyle())
                .controlSize(.small)
                .disabled(model.lwGroups.count >= PersistedState.maxRtpGroups || model.isFlashing)
            }

            ForEach(Array(model.lwGroups.enumerated()), id: \.offset) { index, group in
                HStack(spacing: 8) {
                    Text("\(index + 1)")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 16)
                    slotButton(
                        title: L10n.t("Клавиша 1", "Key 1"),
                        slot: group.firstSlot,
                        target: .lwFirst(index)
                    )
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                    slotButton(
                        title: L10n.t("Клавиша 2", "Key 2"),
                        slot: group.secondSlot,
                        target: .lwSecond(index)
                    )
                    Spacer(minLength: 6)
                    Button {
                        model.removeLWGroup(index)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 11, weight: .semibold))
                            .frame(width: 26, height: 26)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help(L10n.t("Удалить группу \(index + 1)", "Delete group \(index + 1)"))
                    .accessibilityLabel(Text(L10n.t("Удалить группу \(index + 1)", "Delete group \(index + 1)")))
                    .disabled(model.isFlashing)
                }
            }

            Divider()

            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.t("Заменять действие полностью", "Replace full action"))
                        .font(.callout.weight(.medium))
                    Text(L10n.t("Оба нажатия обрабатываются как обычно до упора — для более естественного ощущения.", "Both presses are processed normally to the bottom — for a more natural feel."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Toggle("", isOn: Binding(
                    get: { model.lwReplaceEnabled },
                    set: { model.requestLwReplace($0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(.deerAccent)
                .controlSize(.small)
                .accessibilityLabel(L10n.t("Заменять действие полностью", "Replace full action"))
                .disabled(model.isFlashing || model.busyCount > 0)
            }
        }
        .deerPanel(padding: 12)
    }

    private func slotButton(title: String, slot: Int?, target: RtpEditTarget) -> some View {
        let armed = model.isArmed(target)
        return Button {
            model.armRtpTarget(target)
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(armed ? Color.black.opacity(0.62) : Color.secondary)
                Text(model.rtpKeyLabel(slot))
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(armed ? Color.black : Color.primary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .frame(minWidth: 96, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(armed ? Color.deerAccent : Color.primary.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(armed ? Color.black.opacity(0.18) : Color.primary.opacity(0.08), lineWidth: 0.7)
            )
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(model.isFlashing)
        .help(armed ? L10n.t("Кликните клавишу на схеме (повторный клик отменит выбор)", "Click a key on the map (click the slot again to cancel)") : L10n.t("Нажмите, чтобы выбрать клавишу на схеме", "Click to pick a key on the map"))
        .accessibilityLabel("\(title): \(model.rtpKeyLabel(slot))")
        .accessibilityValue(armed ? L10n.t("Ожидает выбора клавиши", "Waiting for a key") : "")
    }

    // MARK: Selection presets

    private var presetRow: some View {
        HStack(spacing: 8) {
            Text(L10n.t("Выбор:", "Select:"))
                .font(.caption)
                .foregroundStyle(.secondary)
            DeerGlassButtonGroup {
                DeerGlassButtonGroupItem("WASD") { model.selectTriggerPresetWASD() }
                DeerGlassButtonGroupItem(L10n.t("Все", "All")) { model.selectTriggerPresetAll() }
                DeerGlassButtonGroupItem(L10n.t("Буквы", "Letters")) { model.selectTriggerPresetLetters() }
                DeerGlassButtonGroupItem(L10n.t("Цифры", "Digits")) { model.selectTriggerPresetDigits() }
                DeerGlassButtonGroupItem(L10n.t("Только основная", "Primary only")) {
                    model.clearTriggerSelection()
                }
            }
            .controlSize(.small)
            .disabled(model.isFlashing)
            Spacer(minLength: 0)
        }
    }
}
