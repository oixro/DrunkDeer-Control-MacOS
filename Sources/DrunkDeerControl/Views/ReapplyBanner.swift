import SwiftUI

struct ReapplyBanner: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.down.circle.fill")
                .foregroundStyle(Color.deerAccent)
            Text(L10n.t("Прошивка обновлена — сохранённые настройки не записаны автоматически", "Firmware updated — saved settings were not written automatically"))
                .font(.system(size: 12))
                .lineLimit(2)
            Spacer(minLength: 8)
            Button {
                model.dismissReapply()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.secondary)
                    .padding(6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(L10n.t("Скрыть", "Hide"))
            .accessibilityLabel(L10n.t("Скрыть уведомление", "Dismiss notification"))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .glassEffect(.regular.tint(Color.deerAccent.opacity(0.30)), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
