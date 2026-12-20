import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers
import DrunkDeerKit

private final class ProfilesUIState: ObservableObject {
    @Published var renameTargetID: UUID?
    @Published var renameText = ""
    @Published var showRenameAlert = false
    @Published var deleteTargetID: UUID?
    @Published var showDeleteAlert = false
}

struct ProfilesView: View {
    @EnvironmentObject var model: AppModel
    @StateObject private var ui = ProfilesUIState()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader("Профили", "Наборы настроек клавиатуры: точки срабатывания, раскладка, пары RDT/Last Win и подсветка. Хранятся локально в приложении.")

            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 10) {
                    Text("Конфигурации")
                        .font(.headline)
                    PillLabel(text: "активный: \(model.activeProfileName)", color: .deerAccent)
                    Spacer(minLength: 8)
                    Button {
                        model.createProfile()
                    } label: {
                        Label("Создать профиль", systemImage: "plus")
                    }
                    .buttonStyle(DeerGlassButtonStyle())
                    .controlSize(.small)
                    .disabled(model.isFlashing)

                    Button {
                        importProfile()
                    } label: {
                        Label("Импортировать…", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(DeerGlassButtonStyle())
                    .controlSize(.small)
                    .disabled(model.isFlashing)
                }

                ForEach(model.profiles) { profile in
                    profileRow(profile)
                }
            }
            .deerCard(padding: 14, cornerRadius: 20)

            VStack(alignment: .leading, spacing: 6) {
                Label("Как применить профиль", systemImage: "info.circle")
                    .font(.callout.weight(.semibold))
                Text("Переключение профиля сразу меняет настройки в приложении и применяет подсветку. Чтобы записать точки срабатывания, раскладку и пары RDT/Last Win в клавиатуру, откройте вкладку «Rapid Trigger» или «Клавиши» и нажмите «Применить».")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 4)
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .alert("Переименовать профиль", isPresented: $ui.showRenameAlert) {
            TextField("Название профиля", text: $ui.renameText)
            Button("Отмена", role: .cancel) {
                ui.renameTargetID = nil
            }
            Button("Переименовать") {
                if let id = ui.renameTargetID {
                    model.renameProfile(id, to: ui.renameText)
                }
                ui.renameTargetID = nil
            }
        } message: {
            Text("Введите новое название профиля (до 40 символов).")
        }
        .alert("Удалить профиль?", isPresented: $ui.showDeleteAlert) {
            Button("Отмена", role: .cancel) {
                ui.deleteTargetID = nil
            }
            Button("Удалить", role: .destructive) {
                if let id = ui.deleteTargetID {
                    model.deleteProfile(id)
                }
                ui.deleteTargetID = nil
            }
        } message: {
            if let id = ui.deleteTargetID, let profile = model.profiles.first(where: { $0.id == id }) {
                Text("Профиль «\(profile.name)» будет удалён из приложения. Это действие нельзя отменить.")
            } else {
                Text("Профиль будет удалён из приложения.")
            }
        }
    }

    private func profileRow(_ profile: ConfigurationProfile) -> some View {
        let active = profile.id == model.activeProfileID
        return HStack(alignment: .center, spacing: 10) {
            Button {
                model.switchProfile(profile.id)
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: active ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(active ? Color.deerAccent : Color.secondary.opacity(0.7))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(profile.name)
                            .font(.callout.weight(active ? .semibold : .regular))
                            .lineLimit(1)
                        Text(summary(for: profile))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(model.isFlashing || active)
            .help(active ? "Активный профиль" : "Переключиться на профиль «\(profile.name)»")
            .accessibilityLabel("Профиль \(profile.name)")
            .accessibilityValue(active ? "Активный" : "Не активный")

            HStack(spacing: 4) {
                iconButton("pencil", help: "Переименовать") {
                    ui.renameTargetID = profile.id
                    ui.renameText = profile.name
                    ui.showRenameAlert = true
                }
                iconButton("plus.square.on.square", help: "Создать копию") {
                    model.duplicateProfile(profile.id)
                }
                iconButton("square.and.arrow.up", help: "Экспортировать в JSON") {
                    exportProfile(profile)
                }
                iconButton("trash", help: "Удалить профиль") {
                    ui.deleteTargetID = profile.id
                    ui.showDeleteAlert = true
                }
                .disabled(model.profiles.count <= 1)
                .opacity(model.profiles.count <= 1 ? 0.4 : 1)
            }
            .disabled(model.isFlashing)
        }
        .padding(.horizontal, 4)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(active ? Color.deerAccent.opacity(0.16) : Color.primary.opacity(0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(active ? Color.deerAccent.opacity(0.55) : Color.primary.opacity(0.06), lineWidth: active ? 1 : 0.6)
        )
    }

    private func iconButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help(help)
        .accessibilityLabel(Text(help))
    }

    private func summary(for profile: ConfigurationProfile) -> String {
        var parts: [String] = []
        let remapCount = profile.remapOverrides.count + profile.fn1Overrides.count + profile.fn2Overrides.count
        parts.append(remapCount == 0 ? "раскладка по умолчанию" : "изменено клавиш: \(remapCount)")
        let rdtCount = profile.rdtGroups.filter(\.isComplete).count
        let lwCount = profile.lwGroups.filter(\.isComplete).count
        if rdtCount > 0 { parts.append("RDT: \(rdtCount)") }
        if lwCount > 0 { parts.append("Last Win: \(lwCount)") }
        if let effect = LightingCatalog.effect(code: profile.lighting.effect) {
            parts.append("подсветка: \(effect.title)")
        }
        return parts.joined(separator: " · ")
    }

    private func exportProfile(_ profile: ConfigurationProfile) {
        guard let data = model.exportProfileData(profile.id) else {
            model.showStatus("Не удалось подготовить профиль к экспорту", .error)
            return
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "\(profile.name).json"
        panel.title = "Экспорт профиля"
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try data.write(to: url, options: .atomic)
                model.showStatus("Профиль сохранён: \(url.lastPathComponent)", .success)
            } catch {
                model.showStatus("Не удалось сохранить файл: \(error.localizedDescription)", .error, autoClear: false)
            }
        }
    }

    private func importProfile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.title = "Импорт профиля"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let data = try Data(contentsOf: url)
                model.importProfileData(data)
            } catch {
                model.showStatus("Не удалось прочитать файл: \(error.localizedDescription)", .error, autoClear: false)
            }
        }
    }
}
