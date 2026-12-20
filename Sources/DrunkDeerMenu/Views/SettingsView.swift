import AppKit
import SwiftUI
import DrunkDeerKit

struct SettingsView: View {
    @EnvironmentObject var model: AppModel

    private let iconColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader("Настройки", "Автозапуск, автоматическая проверка прошивки, Dock и строка меню.")

            launchCard
            appearanceCard
            helpCard
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var launchCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Запуск и обновления")
                .font(.headline)

            settingToggle(
                title: "Автозапуск приложения",
                subtitle: "Запускать DrunkDeer Menu автоматически при входе в систему.",
                isOn: Binding(
                    get: { model.launchAtLogin },
                    set: { model.setLaunchAtLogin($0) }
                )
            )

            if let detail = model.launchAtLoginDetail {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.orange)
                        .padding(.top, 1)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Divider()

            settingToggle(
                title: "Автоматически проверять обновления прошивки",
                subtitle: "При подключении клавиатуры и не чаще раза в 6 часов проверять официальный сайт DrunkDeer. Если выйдет новая версия, в строке состояния появится уведомление.",
                isOn: Binding(
                    get: { model.autoCheckFirmware },
                    set: { model.setAutoCheckFirmware($0) }
                )
            )
        }
        .deerCard(padding: 14, cornerRadius: 20)
    }

    private var appearanceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Внешний вид")
                .font(.headline)

            settingToggle(
                title: "Показывать иконку в Dock",
                subtitle: "Иконка приложения в Dock и переключение по ⌘Tab.",
                isOn: Binding(
                    get: { model.showDockIcon },
                    set: { model.setShowDockIcon($0) }
                ),
                disabled: !model.showStatusItem && model.showDockIcon
            )

            Divider()

            settingToggle(
                title: "Показывать иконку в строке меню",
                subtitle: "Значок в строке меню открывает быстрый обзор и переключатели подсветки.",
                isOn: Binding(
                    get: { model.showStatusItem },
                    set: { model.setShowStatusItem($0) }
                ),
                disabled: !model.showDockIcon && model.showStatusItem
            )

            Text("Хотя бы одна иконка должна оставаться видимой — иначе после закрытия окна приложение будет не открыть.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            if model.showStatusItem {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Иконка в строке меню")
                        .font(.callout.weight(.semibold))
                    Text("Выберите символ, который показывается в строке меню. Изменение применяется сразу.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                LazyVGrid(columns: iconColumns, spacing: 8) {
                    ForEach(StatusBarIconCatalog.options) { option in
                        let selected = model.statusItemIcon == option.id
                        Button {
                            model.setStatusItemIcon(option.id)
                        } label: {
                            VStack(spacing: 5) {
                                Image(systemName: option.symbol)
                                    .font(.system(size: 18, weight: .medium))
                                    .frame(height: 22)
                                Text(option.title)
                                    .font(.system(size: 10, weight: selected ? .semibold : .regular))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                            }
                            .padding(.vertical, 8)
                            .padding(.horizontal, 4)
                            .frame(maxWidth: .infinity)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(selected ? Color.deerAccent : Color.primary.opacity(0.055))
                            )
                            .foregroundStyle(selected ? Color.black : Color.primary)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(selected ? 0 : 0.07), lineWidth: 0.6)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(model.isFlashing)
                        .accessibilityLabel(Text("Иконка \(option.title)"))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            } else {
                Text("Включите иконку в строке меню, чтобы выбрать её значок.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .deerCard(padding: 14, cornerRadius: 20)
    }

    private var helpCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Справка")
                .font(.headline)
            HStack(spacing: 10) {
                Button("Руководство пользователя") {
                    openURL("https://drunkdeer.com/pages/user-manual-select")
                }
                .buttonStyle(DeerGlassButtonStyle())
                .controlSize(.small)
                Button("Официальный сайт DrunkDeer") {
                    openURL("https://drunkdeer-antler.com/")
                }
                .buttonStyle(DeerGlassButtonStyle())
                .controlSize(.small)
                Spacer(minLength: 0)
            }
            Text("Режимы Mac и Windows используют разные прошивки. Переключение режима — на самой клавиатуре: Fn2 + W (Windows) или Fn2 + M (Mac); после переключения проверьте обновления на вкладке «Прошивка». Нажмите на значок режима в сайдбаре, чтобы увидеть подсказку.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .deerCard(padding: 14, cornerRadius: 20)
    }

    private func openURL(_ string: String) {
        if let url = URL(string: string) {
            NSWorkspace.shared.open(url)
        }
    }

    private func settingToggle(
        title: String,
        subtitle: String,
        isOn: Binding<Bool>,
        disabled: Bool = false
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.callout.weight(.medium))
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
                .accessibilityLabel(title)
                .disabled(disabled || model.isFlashing)
        }
    }
}
