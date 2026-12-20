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
        .alert("Обновить прошивку?", isPresented: $model.showFlashConfirm) {
            Button("Отмена", role: .cancel) {}
            Button("Обновить", role: .destructive) {
                model.startFirmwareFlash()
            }
        } message: {
            Text(currentDisplay == targetDisplay
                 ? "Перепрошить версию \(targetDisplay) заново? Не отключайте клавиатуру и кабель около 2 минут."
                 : "Версия \(currentDisplay) → \(targetDisplay). Не отключайте клавиатуру и кабель около 2 минут.")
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
