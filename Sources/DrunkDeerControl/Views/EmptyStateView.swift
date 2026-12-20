import SwiftUI

struct EmptyStateView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: 14) {
            switch model.connection {
            case .searching:
                ProgressView()
                    .controlSize(.regular)
                Text(L10n.t("Подключите DrunkDeer A75 по USB", "Connect DrunkDeer A75 via USB"))
                    .font(.title3.weight(.semibold))
                Text(L10n.t("Приложение найдёт клавиатуру автоматически", "The app will find the keyboard automatically"))
                    .font(.callout)
                    .foregroundStyle(.secondary)

            case .permissionDenied:
                Image(systemName: "lock.shield")
                    .font(.system(size: 34, weight: .regular))
                    .foregroundStyle(.secondary)
                Text(L10n.t("Нужен доступ к клавиатуре", "Keyboard access required"))
                    .font(.title3.weight(.semibold))
                Text(L10n.t("Разрешите «Мониторинг ввода» для DrunkDeer Control в системных настройках, затем нажмите «Проверить снова».", "Allow Input Monitoring for DrunkDeer Control in System Settings, then press Check again."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
                HStack(spacing: 10) {
                    Button(L10n.t("Проверить снова", "Check again")) { model.retryPermission() }
                        .buttonStyle(DeerGlassButtonStyle(prominent: true))
                    Button(L10n.t("Открыть настройки", "Open Settings")) { model.openInputMonitoringSettings() }
                        .buttonStyle(DeerGlassButtonStyle())
                }

            case .unsupported(let name):
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 34, weight: .regular))
                    .foregroundStyle(.orange)
                Text(L10n.t("\(name) не поддерживается", "\(name) is not supported"))
                    .font(.title3.weight(.semibold))
                Text(L10n.t("Приложение работает с DrunkDeer A75 ANSI (TypeCode 75).", "The app supports DrunkDeer A75 ANSI (TypeCode 75)."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button(L10n.t("Проверить снова", "Check again")) { model.refreshConnection() }
                    .buttonStyle(DeerGlassButtonStyle())

            case .ready:
                EmptyView()
            }
        }
        .padding(28)
        .frame(maxWidth: 440)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }
}
