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
            SectionHeader("Прошивка", "Текущая версия, проверка на официальном сайте DrunkDeer и обновление по USB.")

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
                Text("Текущая прошивка")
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
        .deerCard()
    }

    private var sourceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Источник обновления")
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
                Button("Проверить обновления") {
                    Task { await model.checkFirmware() }
                }
                .buttonStyle(DeerGlassButtonStyle())
                .disabled(isChecking || !model.isReady)
            }

            if isChecking {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Проверяю официальный сайт DrunkDeer…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .deerCard()
    }

    private var sourceTitle: String {
        if let evaluation { return "DrunkDeer Antler · \(evaluation.sourceName)" }
        return "Официальный сайт DrunkDeer Antler"
    }

    private var sourceSubtitle: String {
        if let evaluation, let package = evaluation.packageVersion {
            return "Пакет обновлятора \(package) с официального сайта"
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
                    Text(available ? "Доступно обновление \(target.display)" : "Всё отлично — установлена последняя версия")
                        .font(.headline)
                    if available {
                        Text("На сайте DrunkDeer доступна версия \(target.display) для вашего подключения (образ \(evaluation.compatible.folder)); установлена \(current.display).")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Обновить прошивку…") {
                            model.showFlashConfirm = true
                        }
                        .buttonStyle(DeerGlassButtonStyle(prominent: true))
                        .padding(.top, 4)
                    } else {
                        Text("На сайте DrunkDeer для вашего подключения доступна версия \(evaluation.compatible.version.display) (образ \(evaluation.compatible.folder)) — она уже установлена.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Перепрошить \(target.display)…") {
                            model.showFlashConfirm = true
                        }
                        .buttonStyle(DeerGlassButtonStyle())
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
                        Text("В другом режиме есть более новая прошивка \(newerSibling.version.display)")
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
                    Text("На сайте также есть образ \(sibling.folder) версии \(sibling.version.display) — он предназначен для другого подключения (VID/PID) и не устанавливается на вашу клавиатуру.")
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
        .deerCard()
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
            targetMode = "другой"
            shortcut = "см. инструкцию"
        }
        let currentMode = folder.contains("WIN") ? "Mac" : "Windows"
        return "Сейчас клавиатура в режиме \(currentMode), для него последняя версия — \(current.display). Чтобы обновить прошивку до \(sibling.version.display), переключите клавиатуру в режим \(targetMode) сочетанием \(shortcut) и снова нажмите «Проверить обновления»."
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
                Text("Не удалось проверить обновление на сайте")
                    .font(.headline)
                Text(model.firmware.errorMessage ?? "Неизвестная ошибка")
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Проверьте подключение к интернету и повторите. Приложение обращается только к официальному сайту DrunkDeer.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .deerCard()
    }

    private var caption: some View {
        Text("Прошивка выполняется только для совместимого образа с официального сайта и только по кнопке. Не отключайте клавиатуру во время обновления.")
            .font(.caption)
            .foregroundStyle(.tertiary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
