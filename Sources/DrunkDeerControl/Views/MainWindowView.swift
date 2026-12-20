import SwiftUI
import DrunkDeerKit

struct MainWindowView: View {
    @EnvironmentObject var model: AppModel

    private var currentDisplay: String {
        model.device?.specs.firmware.display ?? "—"
    }

    private var targetDisplay: String {
        model.firmware.evaluation?.compatible.version.display ?? "—"
    }

    var body: some View {
        ZStack {
            AppBackdrop()

            HStack(spacing: 0) {
                    SidebarView()
                        .frame(width: 212)
                        .padding(.leading, 14)
                        .padding(.top, 38)
                        .padding(.bottom, 14)

                    VStack(spacing: 0) {
                        if model.needsReapply {
                            ReapplyBanner()
                                .padding(.horizontal, 18)
                                .padding(.top, 38)
                                .padding(.bottom, 2)
                        } else {
                            Color.clear.frame(height: 38)
                        }

                        Group {
                            if model.isReady {
                                ScrollView(.vertical, showsIndicators: false) {
                                    content
                                        .frame(maxWidth: .infinity, alignment: .topLeading)
                                }
                                .clipped()
                            } else {
                                EmptyStateView()
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                        StatusLineView()
                            .padding(.horizontal, 20)
                            .padding(.top, 6)
                            .padding(.bottom, 14)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if model.isFlashing {
                FlashOverlayView()
                    .environmentObject(model)
            }
        }
        .ignoresSafeArea()
        .frame(minWidth: 860, minHeight: 620)
        .alert(L10n.t("Обновить прошивку?", "Update firmware?"), isPresented: $model.showFlashConfirm) {
            Button(L10n.t("Отмена", "Cancel"), role: .cancel) {}
            Button(L10n.t("Обновить", "Update"), role: .destructive) {
                model.startFirmwareFlash()
            }
        } message: {
            Text(currentDisplay == targetDisplay
                 ? L10n.t("Перепрошить версию \(targetDisplay) заново? Не отключайте клавиатуру и кабель около 2 минут.", "Reflash version \(targetDisplay)? Do not disconnect the keyboard or cable for about 2 minutes.")
                 : L10n.t("Версия \(currentDisplay) → \(targetDisplay). Не отключайте клавиатуру и кабель около 2 минут.", "Version \(currentDisplay) → \(targetDisplay). Do not disconnect the keyboard or cable for about 2 minutes."))
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.selectedTab {
        case .trigger:
            TriggerView()
        case .lighting:
            LightingView()
        case .remap:
            RemapView()
        case .profiles:
            ProfilesView()
        case .firmware:
            FirmwareView()
        case .settings:
            SettingsView()
        }
    }
}
