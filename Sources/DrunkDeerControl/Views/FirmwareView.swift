import SwiftUI
import DrunkDeerKit

struct FirmwareView: View {
    @EnvironmentObject var model: AppModel

    private var device: ConnectedDevice? { model.device }
    private var currentVersion: FirmwareVersion? { device?.specs.firmware }
    private var evaluation: FirmwareEvaluation? { model.firmware.evaluation }
    private var target: FirmwareVersion? { evaluation?.compatible.version }
    private var isChecking: Bool { model.firmware.phase == .checking }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(L10n.t("Прошивка", "Firmware"), L10n.t("Текущая версия, проверка на официальном сайте DrunkDeer и обновление по USB.", "Current version, checks on the official DrunkDeer website and USB updates."))

            currentCard
            sourceCard
            resultSection
            caption
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var currentCard: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.t("Текущая прошивка", "Current firmware"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(currentVersion?.display ?? "—")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }
            Spacer(minLength: 12)
            if let desc = device?.descriptor {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("DrunkDeer A75 ANSI")
                        .font(.callout.weight(.medium))
                    Text(String(format: "%04X:%04X", desc.vendorID, desc.productID))
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .deerPanel()
    }

    private var sourceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.t("Источник обновления", "Update source"))
                .font(.headline)
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "globe")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(.secondary)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(sourceTitle)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(sourceSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Button(L10n.t("Проверить обновления", "Check for updates")) {
                    Task { await model.checkFirmware() }
                }
                .buttonStyle(DeerGlassButtonStyle())
                .controlSize(.small)
                .disabled(isChecking || !model.isReady)
            }

            if isChecking {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(L10n.t("Проверяю официальный сайт DrunkDeer…", "Checking the official DrunkDeer website…"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .deerPanel()
    }

    private var sourceTitle: String {
        if let evaluation { return "DrunkDeer Antler · \(evaluation.sourceName)" }
        return L10n.t("Официальный сайт DrunkDeer Antler", "Official DrunkDeer Antler website")
    }

    private var sourceSubtitle: String {
        if let evaluation, let package = evaluation.packageVersion {
            return L10n.t("Пакет обновлятора \(package) с официального сайта", "Updater package \(package) from the official website")
        }
        return "drunkdeer-antler.com"
    }

    @ViewBuilder
    private var resultSection: some View {
        switch model.firmware.phase {
        case .failed:
            failedCard
        case .result:
            if let evaluation, let current = currentVersion, let target {
                resultCard(evaluation: evaluation, current: current, target: target)
            } else {
                EmptyView()
            }
        default:
            EmptyView()
        }
    }

    private func resultCard(evaluation: FirmwareEvaluation, current: FirmwareVersion, target: FirmwareVersion) -> some View {
        let available = target > current
        let newerSibling = otherImages(evaluation).first { $0.version > current }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: available ? "arrow.down.circle.fill" : "checkmark.seal.fill")
                    .font(.system(size: 26, weight: .regular))
                    .foregroundStyle(available ? Color.deerAccent : Color.green)
                VStack(alignment: .leading, spacing: 4) {
                    Text(available ? L10n.t("Доступно обновление \(target.display)", "Update available: \(target.display)") : L10n.t("Всё отлично — установлена последняя версия", "All good — the latest version is installed"))
                        .font(.headline)
                    if available {
                        Text(L10n.t("На сайте DrunkDeer доступна версия \(target.display) для вашего подключения (образ \(evaluation.compatible.folder)); установлена \(current.display).", "The DrunkDeer website offers version \(target.display) for your connection (image \(evaluation.compatible.folder)); installed: \(current.display)."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button(L10n.t("Обновить прошивку…", "Update firmware…")) {
                            model.showFlashConfirm = true
                        }
                        .buttonStyle(DeerGlassButtonStyle(prominent: true))
                        .controlSize(.small)
                        .padding(.top, 4)
                    } else {
                        Text(L10n.t("На сайте DrunkDeer для вашего подключения доступна версия \(evaluation.compatible.version.display) (образ \(evaluation.compatible.folder)) — она уже установлена.", "The DrunkDeer website offers version \(evaluation.compatible.version.display) for your connection (image \(evaluation.compatible.folder)) — it is already installed."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button(L10n.t("Перепрошить \(target.display)…", "Reflash \(target.display)…")) {
                            model.showFlashConfirm = true
                        }
                        .buttonStyle(DeerGlassButtonStyle())
                        .controlSize(.small)
                        .padding(.top, 4)
                        .disabled(model.isFlashing)
                    }
                }
                Spacer(minLength: 0)
            }

            if let newerSibling {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                        .font(.callout)
                        .foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L10n.t("В другом режиме есть более новая прошивка \(newerSibling.version.display)", "A newer firmware \(newerSibling.version.display) is available in the other mode"))
                            .font(.callout.weight(.semibold))
                        Text(switchModeHint(for: newerSibling, current: target))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.orange.opacity(0.12))
                )
            }

            ForEach(otherImages(evaluation).filter { $0.folder != newerSibling?.folder }, id: \.folder) { sibling in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Text(L10n.t("На сайте также есть образ \(sibling.folder) версии \(sibling.version.display) — он предназначен для другого подключения (VID/PID) и не устанавливается на вашу клавиатуру.", "The website also has image \(sibling.folder) version \(sibling.version.display) — it is intended for a different connection (VID/PID) and will not be installed on your keyboard."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.045))
                )
            }
        }
        .deerPanel()
    }

    private func switchModeHint(for sibling: FirmwareImage, current: FirmwareVersion) -> String {
        let folder = sibling.folder.uppercased()
        let targetMode: String
        let shortcut: String
        if folder.contains("WIN") {
            targetMode = "Windows"
            shortcut = "Fn2 + W"
        } else if folder.contains("MAC") {
            targetMode = "Mac"
            shortcut = "Fn2 + M"
        } else {
            targetMode = L10n.t("другой", "the other")
            shortcut = L10n.t("см. инструкцию", "see instructions")
        }
        let currentMode = folder.contains("WIN") ? "Mac" : "Windows"
        return L10n.t("Сейчас клавиатура в режиме \(currentMode), для него последняя версия — \(current.display). Чтобы обновить прошивку до \(sibling.version.display), переключите клавиатуру в режим \(targetMode) сочетанием \(shortcut) и снова нажмите «Проверить обновления».", "The keyboard is currently in \(currentMode) mode, where the latest version is \(current.display). To update to \(sibling.version.display), switch the keyboard to \(targetMode) mode with \(shortcut) and press Check for updates again.")
    }

    private func otherImages(_ evaluation: FirmwareEvaluation) -> [FirmwareImage] {
        evaluation.siblings.filter {
            $0.folder != evaluation.compatible.folder && $0.version != evaluation.compatible.version
        }
    }

    private var failedCard: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 24, weight: .regular))
                .foregroundStyle(.red)
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.t("Не удалось проверить обновление на сайте", "Failed to check for updates on the website"))
                    .font(.headline)
                Text(model.firmware.errorMessage ?? L10n.t("Неизвестная ошибка", "Unknown error"))
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                Text(L10n.t("Проверьте подключение к интернету и повторите. Приложение обращается только к официальному сайту DrunkDeer.", "Check your internet connection and try again. The app only contacts the official DrunkDeer website."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .deerPanel()
    }

    private var caption: some View {
        Text(L10n.t("Прошивка выполняется только для совместимого образа с официального сайта и только по кнопке. Не отключайте клавиатуру во время обновления.", "Flashing only uses a compatible image from the official website and only when you press the button. Do not disconnect the keyboard during the update."))
            .font(.caption)
            .foregroundStyle(.tertiary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
