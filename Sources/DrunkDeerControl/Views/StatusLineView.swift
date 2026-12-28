import SwiftUI

struct StatusLineView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        HStack(spacing: 6) {
            if model.busyCount > 0 {
                ProgressView()
                    .controlSize(.small)
                Text(L10n.t("Выполняется…", "Working…"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if let status = model.status {
                statusIcon(status.style)
                Text(status.text)
                    .font(.caption)
                    .foregroundStyle(status.style == .error ? Color.red : Color.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(status.text)
            } else {
                Text(L10n.t("Готово", "Done"))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 32, maxHeight: 32, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.6)
        )
    }

    @ViewBuilder
    private func statusIcon(_ style: StatusMessage.Style) -> some View {
        switch style {
        case .success:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).font(.caption)
        case .error:
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red).font(.caption)
        case .info:
            Image(systemName: "info.circle").foregroundStyle(.secondary).font(.caption)
        }
    }
}
