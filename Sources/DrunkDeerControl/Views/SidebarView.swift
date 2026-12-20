import Combine
import SwiftUI

private final class SidebarUIState: ObservableObject {
    @Published var showModeHelp = false
}

struct SidebarView: View {
    @EnvironmentObject var model: AppModel
    @StateObject private var ui = SidebarUIState()

    private var statusColor: Color {
        switch model.connection {
        case .ready: return .green
        case .searching: return .secondary
        case .permissionDenied: return .red
        case .unsupported: return .orange
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 0.99, green: 0.72, blue: 0.33), Color.deerAccent],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Image(systemName: "keyboard.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.black)
                }
                .frame(width: 38, height: 38)
                .shadow(color: Color.deerAccent.opacity(0.3), radius: 8, y: 2)

                VStack(alignment: .leading, spacing: 2) {
                    Text(model.isReady ? "DrunkDeer A75" : model.connectionTitle)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        Circle()
                            .fill(statusColor)
                            .frame(width: 6, height: 6)
                        Text(model.sidebarConnectionSubtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        if let mode = model.connectionModeLabel {
                            modeBadge(mode)
                        }
                    }
                }
            }
            .padding(.horizontal, 4)

            Spacer().frame(height: 24)

            GlassEffectContainer(spacing: 8) {
                VStack(spacing: 4) {
                    ForEach(PanelTab.allCases) { tab in
                        navButton(tab)
                    }
                }
            }

            Spacer(minLength: 16)

            Button {
                model.refreshConnection()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "arrow.clockwise")
                    Text(L10n.t("Обновить", "Refresh"))
                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(DeerGlassButtonStyle(fullWidth: true))
            .help(L10n.t("Обновить подключение", "Refresh connection"))
            .disabled(model.isFlashing)

            Text("v\(Self.appVersion)")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .padding(.top, 10)
                .padding(.leading, 6)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    @ViewBuilder
    private func navButton(_ tab: PanelTab) -> some View {
        let selected = model.selectedTab == tab
        let button = Button {
            model.selectTab(tab)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: tab.symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 20)
                Text(tab.title)
                    .font(.system(size: 13, weight: selected ? .semibold : .medium))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading)
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .foregroundStyle(selected ? Color.black : Color.primary)
        .disabled(model.isFlashing)

        if selected {
            button
                .glassEffect(
                    .regular.tint(Color.deerAccent).interactive(),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
        } else {
            button
        }
    }

    private func modeBadge(_ mode: String) -> some View {
        Button {
            ui.showModeHelp.toggle()
        } label: {
            Text(mode)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(mode == "Mac" ? Color.black.opacity(0.82) : Color.primary.opacity(0.82))
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(
                    Capsule().fill(mode == "Mac" ? Color.deerAccent.opacity(0.85) : Color.primary.opacity(0.12))
                )
                .fixedSize()
        }
        .buttonStyle(.plain)
        .help(L10n.t("Режим \(mode). Нажмите, чтобы увидеть, как переключить режим", "\(mode) mode. Click to see how to switch the mode"))
        .accessibilityLabel(L10n.t("Режим \(mode)", "\(mode) mode"))
        .popover(isPresented: $ui.showModeHelp, arrowEdge: .bottom) {
            modeHelpPopover(mode)
        }
    }

    private func modeHelpPopover(_ mode: String) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(L10n.t("Режим клавиатуры: \(mode)", "Keyboard mode: \(mode)"))
                .font(.headline)
            Text(L10n.t("Режим переключает сама клавиатура — по USB нет команды для смены режима. При переключении она на несколько секунд отключается и подключается снова уже с другим USB-идентификатором.", "The keyboard switches the mode itself — there is no USB command to change it. During the switch it disconnects for a few seconds and reconnects with a different USB identifier."))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 5) {
                shortcutRow(keys: "Fn2 + W", title: L10n.t("режим Windows", "Windows mode"))
                shortcutRow(keys: "Fn2 + M", title: L10n.t("режим Mac", "Mac mode"))
            }
            Text(L10n.t("Прошивки для режимов разные: после переключения проверьте обновления на вкладке «Прошивка».", "Mac and Windows use different firmware images: after switching, check for updates on the Firmware tab."))
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(width: 310)
    }

    private func shortcutRow(keys: String, title: String) -> some View {
        HStack(spacing: 8) {
            Text(keys)
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(0.09))
                )
            Text(title)
                .font(.caption)
            Spacer(minLength: 0)
        }
    }

    private static var appVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "dev"
    }
}
