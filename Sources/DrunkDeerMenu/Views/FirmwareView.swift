import SwiftUI
import UniformTypeIdentifiers
import DrunkDeerKit

struct FirmwareView: View {
    @EnvironmentObject var model: AppModel

    private var device: ConnectedDevice? { model.device }
    private var currentVersion: FirmwareVersion? { device?.specs.firmware }
    private var evaluation: FirmwareEvaluation? { model.firmware.evaluation }
    private var target: FirmwareVersion? { evaluation?.compatible.version }
    private var updateAvailable: Bool {
        guard let target, let current = currentVersion else { return false }
        return target > current
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader("Прошивка", "Текущая версия, проверка официального обновлятора и обновление по USB.")

            currentCard
            sourceCard
            resultSection
            caption
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fileImporter(
            isPresented: $model.showArchiveImporter,
            allowedContentTypes: [.data, .folder],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                model.setSelectedArchive(url)
            }
        }
        .onAppear {
            if model.firmware.phase == .idle {
                Task { await model.checkFirmware() }
            }
        }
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
                Image(systemName: "shippingbox")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(.secondary)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(sourceName)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let version = evaluation?.packageVersion ?? archiveVersionHint {
                        Text("Пакет обновлятора \(version)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                Button("Проверить обновления") {
                    Task { await model.checkFirmware() }
                }
                .buttonStyle(DeerGlassButtonStyle())
                .controlSize(.small)
                .disabled(model.firmware.phase == .checking || !model.isReady)

                Button("Выбрать архив…") {
                    model.showArchiveImporter = true
                }
                .buttonStyle(DeerGlassButtonStyle())
                .controlSize(.small)
                .disabled(model.firmware.phase == .checking || model.isFlashing)
            }

            if model.firmware.phase == .checking {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Проверяю локальные архивы и официальный сайт…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .deerCard()
    }

    private var sourceName: String {
        if let name = evaluation?.sourceName { return name }
        if let path = model.selectedArchive, !path.isEmpty {
            return URL(fileURLWithPath: path).lastPathComponent
        }
        return "Архив не выбран"
    }

    private var archiveVersionHint: String? {
        guard let path = model.selectedArchive else { return nil }
        return FirmwareArchive.packageVersion(fromName: path)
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
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: available ? "arrow.down.circle.fill" : "checkmark.seal.fill")
                    .font(.system(size: 26, weight: .regular))
                    .foregroundStyle(available ? Color.deerAccent : Color.green)
                VStack(alignment: .leading, spacing: 4) {
                    Text(available ? "Доступно обновление \(target.display)" : "Установлена последняя версия")
                        .font(.headline)
                    if available {
                        Text("Совместимый образ: \(evaluation.compatible.folder) · \(target.display) → установка с \(current.display)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button("Обновить прошивку…") {
                            model.showFlashConfirm = true
                        }
                        .buttonStyle(DeerGlassButtonStyle(prominent: true))
                        .controlSize(.large)
                        .padding(.top, 4)
                    } else {
                        Text("Совместимый образ \(evaluation.compatible.folder) имеет версию \(evaluation.compatible.version.display) — она уже установлена.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }

            ForEach(otherImages(evaluation), id: \.folder) { sibling in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "info.circle")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Text(siblingNote(sibling, compatible: evaluation.compatible))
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

            if model.firmware.outcome?.onlineError != nil {
                Text("Онлайн-проверка недоступна: используется локальный архив.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .deerCard()
    }

    private func otherImages(_ evaluation: FirmwareEvaluation) -> [FirmwareImage] {
        evaluation.siblings.filter { $0.folder != evaluation.compatible.folder }
    }

    private func siblingNote(_ sibling: FirmwareImage, compatible: FirmwareImage) -> String {
        var text = "В архиве также есть образ \(sibling.folder) версии \(sibling.version.display)"
        if sibling.version == compatible.version {
            text += " — это та же версия для другого подключения (VID/PID)."
        } else {
            text += " — он предназначен для другого подключения (VID/PID) и не устанавливается на вашу клавиатуру."
        }
        return text
    }

    private var failedCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 24, weight: .regular))
                    .foregroundStyle(.red)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Не удалось проверить обновление")
                        .font(.headline)
                    Text(model.firmware.errorMessage ?? "Неизвестная ошибка")
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Поместите DrunkdeerUpdaterV*.7z или .zip в ~/Downloads либо выберите архив или папку обновлятора.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
        .deerCard()
    }

    private var caption: some View {
        Text("Прошивка выполняется только для совместимого образа и только по кнопке. Не отключайте клавиатуру во время обновления.")
            .font(.caption)
            .foregroundStyle(.tertiary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
