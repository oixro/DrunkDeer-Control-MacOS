import AppKit
import SwiftUI
import DrunkDeerKit

struct SettingsView: View {
    @EnvironmentObject var model: AppModel

    private let iconColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                L10n.t("Настройки", "Settings"),
                L10n.t("Язык, тема, автозапуск, автоматическая проверка прошивки, Dock и строка меню.", "Language, theme, launch at login, automatic firmware checks, Dock and menu bar.")
            )

            languageThemeCard
            launchCard
            appearanceCard
            helpCard
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var languageThemeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.t("Язык и тема", "Language & theme"))
                .font(.headline)

            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.t("Язык интерфейса", "Interface language"))
                        .font(.callout.weight(.medium))
                    Text(L10n.t("Применяется сразу ко всем вкладкам, меню и подсказкам.", "Applies immediately to all tabs, menus and tooltips."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                DeerGlassTabs(
                    selection: Binding(
                        get: { model.language },
                        set: { model.setLanguage($0) }
                    ),
                    options: AppLanguage.allCases.map { language in
                        DeerGlassTabOption(value: language, title: language.nativeTitle)
                    },
                    accessibilityLabel: L10n.t("Язык интерфейса", "Interface language")
                )
                .controlSize(.small)
                .frame(width: 180)
                .disabled(model.isFlashing)
            }

            Divider()

            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.t("Тема", "Theme"))
                        .font(.callout.weight(.medium))
                    Text(L10n.t("Светлое, тёмное оформление или автоматически как в системе.", "Light, dark or follow the system appearance automatically."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                DeerGlassTabs(
                    selection: Binding(
                        get: { model.theme },
                        set: { model.setTheme($0) }
                    ),
                    options: [
                        DeerGlassTabOption(value: AppTheme.system, title: L10n.t("Авто", "Auto")),
                        DeerGlassTabOption(value: AppTheme.light, title: L10n.t("Светлая", "Light")),
                        DeerGlassTabOption(value: AppTheme.dark, title: L10n.t("Тёмная", "Dark")),
                    ],
                    accessibilityLabel: L10n.t("Тема", "Theme")
                )
                .controlSize(.small)
                .frame(width: 248)
                .disabled(model.isFlashing)
            }
        }
        .deerPanel(padding: 14, cornerRadius: 20)
    }

    private var launchCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.t("Запуск и обновления", "Launch & updates"))
                .font(.headline)

            settingToggle(
                title: L10n.t("Автозапуск приложения", "Launch at login"),
                subtitle: L10n.t("Запускать DrunkDeer Control автоматически при входе в систему.", "Start DrunkDeer Control automatically when you log in."),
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
                title: L10n.t("Автоматически проверять обновления прошивки", "Check for firmware updates automatically"),
                subtitle: L10n.t(
                    "При подключении клавиатуры и не чаще раза в 6 часов проверять официальный сайт DrunkDeer. Если выйдет новая версия, в строке состояния появится уведомление.",
                    "Check the official DrunkDeer website when the keyboard connects, at most once every 6 hours. If a newer version is available, a notification appears in the status line."
                ),
                isOn: Binding(
                    get: { model.autoCheckFirmware },
                    set: { model.setAutoCheckFirmware($0) }
                )
            )
        }
        .deerPanel(padding: 14, cornerRadius: 20)
    }

    private var appearanceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.t("Внешний вид", "Appearance"))
                .font(.headline)

            settingToggle(
                title: L10n.t("Показывать иконку в Dock", "Show Dock icon"),
                subtitle: L10n.t("Иконка приложения в Dock и переключение по ⌘Tab.", "App icon in the Dock and switching with ⌘Tab."),
                isOn: Binding(
                    get: { model.showDockIcon },
                    set: { model.setShowDockIcon($0) }
                ),
                disabled: !model.showStatusItem && model.showDockIcon
            )

            Divider()

            settingToggle(
                title: L10n.t("Показывать иконку в строке меню", "Show menu bar icon"),
                subtitle: L10n.t("Значок в строке меню открывает быстрый обзор и переключатели подсветки.", "The menu bar icon opens a quick overview and lighting switches."),
                isOn: Binding(
                    get: { model.showStatusItem },
                    set: { model.setShowStatusItem($0) }
                ),
                disabled: !model.showDockIcon && model.showStatusItem
            )

            Text(L10n.t(
                "Хотя бы одна иконка должна оставаться видимой — иначе после закрытия окна приложение будет не открыть.",
                "At least one icon must remain visible — otherwise the app cannot be reopened after closing the window."
            ))
                .font(.caption)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()

            if model.showStatusItem {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.t("Иконка в строке меню", "Menu bar icon"))
                        .font(.callout.weight(.semibold))
                    Text(L10n.t("Выберите символ, который показывается в строке меню. Изменение применяется сразу.", "Choose the symbol shown in the menu bar. The change applies immediately."))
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
                                Group {
                                    if (option.id == StatusBarIconCatalog.appIconSymbol
                                        || option.id == StatusBarIconCatalog.appIconFillSymbol),
                                       let image = StatusBarIconImage.image(for: option.id) {
                                        Image(nsImage: image)
                                            .renderingMode(.template)
                                            .resizable()
                                            .interpolation(.high)
                                            .frame(width: 20, height: 20)
                                    } else {
                                        Image(systemName: option.symbol)
                                            .font(.system(size: 18, weight: .medium))
                                    }
                                }
                                .frame(height: 22)
                                Text(L10n.catalog(option.title))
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
                        .accessibilityLabel(Text(L10n.t("Иконка \(L10n.catalog(option.title))", "Icon \(L10n.catalog(option.title))")))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            } else {
                Text(L10n.t("Включите иконку в строке меню, чтобы выбрать её значок.", "Enable the menu bar icon to choose its symbol."))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .deerPanel(padding: 14, cornerRadius: 20)
    }

    private var helpCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.t("Справка", "Help"))
                .font(.headline)
            HStack(spacing: 10) {
                DeerGlassButtonGroup {
                    DeerGlassButtonGroupItem(L10n.t("Руководство пользователя", "User manual")) {
                        openURL("https://drunkdeer.com/pages/user-manual-select")
                    }
                    DeerGlassButtonGroupItem(L10n.t("Официальный сайт DrunkDeer", "Official DrunkDeer website")) {
                        openURL("https://drunkdeer-antler.com/")
                    }
                }
                .controlSize(.small)
                Spacer(minLength: 0)
            }
            Text(L10n.t(
                "Режимы Mac и Windows используют разные прошивки. Переключение режима — на самой клавиатуре: Fn2 + W (Windows) или Fn2 + M (Mac); после переключения проверьте обновления на вкладке «Прошивка». Нажмите на значок режима в сайдбаре, чтобы увидеть подсказку.",
                "Mac and Windows modes use different firmware images. Switch the mode on the keyboard itself: Fn2 + W (Windows) or Fn2 + M (Mac); after switching, check for updates on the Firmware tab. Click the mode badge in the sidebar to see a hint."
            ))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .deerPanel(padding: 14, cornerRadius: 20)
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
