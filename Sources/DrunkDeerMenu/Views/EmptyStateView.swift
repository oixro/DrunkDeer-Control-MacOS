import SwiftUI

struct EmptyStateView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(spacing: 14) {
            switch model.connection {
            case .searching:
                ProgressView()
                    .controlSize(.regular)
                Text("Подключите DrunkDeer A75 по USB")
                    .font(.title3.weight(.semibold))
                Text("Приложение найдёт клавиатуру автоматически")
                    .font(.callout)
                    .foregroundStyle(.secondary)

            case .permissionDenied:
                Image(systemName: "lock.shield")
                    .font(.system(size: 34, weight: .regular))
                    .foregroundStyle(.secondary)
                Text("Нужен доступ к клавиатуре")
                    .font(.title3.weight(.semibold))
                Text("Разрешите «Мониторинг ввода» для DrunkDeer Menu в системных настройках, затем нажмите «Проверить снова».")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
                HStack(spacing: 10) {
                    Button("Проверить снова") { model.retryPermission() }
                        .buttonStyle(DeerGlassButtonStyle(prominent: true))
                    Button("Открыть настройки") { model.openInputMonitoringSettings() }
                        .buttonStyle(DeerGlassButtonStyle())
                }

            case .unsupported(let name):
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 34, weight: .regular))
                    .foregroundStyle(.orange)
                Text("\(name) не поддерживается")
                    .font(.title3.weight(.semibold))
                Text("Приложение работает с DrunkDeer A75 ANSI (TypeCode 75).")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Проверить снова") { model.refreshConnection() }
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
