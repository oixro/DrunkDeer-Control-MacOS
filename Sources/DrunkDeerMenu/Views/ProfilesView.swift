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
            SectionHeader(L10n.t("Профили", "Profiles"), L10n.t("Наборы настроек клавиатуры: точки срабатывания, раскладка, пары RDT/Last Win и подсветка. Хранятся локально в приложении.", "Keyboard configuration sets: key points, keymap, RDT/Last Win pairs and lighting. Stored locally in the app."))

            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 10) {
                    Text(L10n.t("Конфигурации", "Configurations"))
                        .font(.headline)
                    PillLabel(text: L10n.t("активный: \(model.activeProfileName)", "active: \(model.activeProfileName)"), color: .deerAccent)
                    Spacer(minLength: 8)
                    Button {
                        model.createProfile()
                    } label: {
                        Label(L10n.t("Создать профиль", "Create profile"), systemImage: "plus")
                    }
                    .buttonStyle(DeerGlassButtonStyle())
                    .controlSize(.small)
                    .disabled(model.isFlashing)

                    Button {
                        importProfile()
                    } label: {
                        Label(L10n.t("Импортировать…", "Import…"), systemImage: "square.and.arrow.down")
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
                Label(L10n.t("Как применить профиль", "How to apply a profile"), systemImage: "info.circle")
                    .font(.callout.weight(.semibold))
                Text(L10n.t("Переключение профиля сразу меняет настройки в приложении и применяет подсветку. Чтобы записать точки срабатывания, раскладку и пары RDT/Last Win в клавиатуру, откройте вкладку «Rapid Trigger» или «Клавиши» и нажмите «Применить».", "Switching a profile immediately changes the settings in the app and applies lighting. To write key points, the keymap and RDT/Last Win pairs to the keyboard, open the Rapid Trigger or Keys tab and press Apply."))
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
        .alert(L10n.t("Переименовать профиль", "Rename profile"), isPresented: $ui.showRenameAlert) {
            TextField(L10n.t("Название профиля", "Profile name"), text: $ui.renameText)
            Button(L10n.t("Отмена", "Cancel"), role: .cancel) {
                ui.renameTargetID = nil
            }
            Button(L10n.t("Переименовать", "Rename")) {
                if let id = ui.renameTargetID {
                    model.renameProfile(id, to: ui.renameText)
                }
                ui.renameTargetID = nil
            }
        } message: {
            Text(L10n.t("Введите новое название профиля (до 40 символов).", "Enter a new profile name (up to 40 characters)."))
        }
        .alert(L10n.t("Удалить профиль?", "Delete profile?"), isPresented: $ui.showDeleteAlert) {
            Button(L10n.t("Отмена", "Cancel"), role: .cancel) {
                ui.deleteTargetID = nil
            }
            Button(L10n.t("Удалить", "Delete"), role: .destructive) {
                if let id = ui.deleteTargetID {
                    model.deleteProfile(id)
                }
                ui.deleteTargetID = nil
            }
        } message: {
            if let id = ui.deleteTargetID, let profile = model.profiles.first(where: { $0.id == id }) {
                Text(L10n.t("Профиль «\(L10n.profileName(profile.name))» будет удалён из приложения. Это действие нельзя отменить.", "Profile “\(L10n.profileName(profile.name))” will be deleted from the app. This cannot be undone."))
            } else {
                Text(L10n.t("Профиль будет удалён из приложения.", "The profile will be deleted from the app."))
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
                        Text(L10n.profileName(profile.name))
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
            .help(active ? L10n.t("Активный профиль", "Active profile") : L10n.t("Переключиться на профиль «\(L10n.profileName(profile.name))»", "Switch to profile “\(L10n.profileName(profile.name))”"))
            .accessibilityLabel(L10n.t("Профиль \(L10n.profileName(profile.name))", "Profile \(L10n.profileName(profile.name))"))
            .accessibilityValue(active ? L10n.t("Активный", "Active") : L10n.t("Не активный", "Inactive"))

            HStack(spacing: 4) {
                iconButton("pencil", help: L10n.t("Переименовать", "Rename")) {
                    ui.renameTargetID = profile.id
                    ui.renameText = profile.name
                    ui.showRenameAlert = true
                }
                iconButton("plus.square.on.square", help: L10n.t("Создать копию", "Duplicate")) {
                    model.duplicateProfile(profile.id)
                }
                iconButton("square.and.arrow.up", help: L10n.t("Экспортировать в JSON", "Export as JSON")) {
                    exportProfile(profile)
                }
                iconButton("trash", help: L10n.t("Удалить профиль", "Delete profile")) {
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
        parts.append(remapCount == 0 ? L10n.t("раскладка по умолчанию", "default keymap") : L10n.t("изменено клавиш: \(remapCount)", "changed keys: \(remapCount)"))
        let rdtCount = profile.rdtGroups.filter(\.isComplete).count
        let lwCount = profile.lwGroups.filter(\.isComplete).count
        if rdtCount > 0 { parts.append("RDT: \(rdtCount)") }
        if lwCount > 0 { parts.append("Last Win: \(lwCount)") }
        if let effect = LightingCatalog.effect(code: profile.lighting.effect) {
            parts.append(L10n.t("подсветка: \(L10n.catalog(effect.title))", "lighting: \(L10n.catalog(effect.title))"))
        }
        return parts.joined(separator: " · ")
    }

    private func exportProfile(_ profile: ConfigurationProfile) {
        guard let data = model.exportProfileData(profile.id) else {
            model.showStatus(L10n.t("Не удалось подготовить профиль к экспорту", "Failed to prepare the profile for export"), .error)
            return
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "\(L10n.profileName(profile.name)).json"
        panel.title = L10n.t("Экспорт профиля", "Export profile")
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try data.write(to: url, options: .atomic)
                model.showStatus(L10n.t("Профиль сохранён: \(url.lastPathComponent)", "Profile saved: \(url.lastPathComponent)"), .success)
            } catch {
                model.showStatus(L10n.t("Не удалось сохранить файл: \(error.localizedDescription)", "Failed to save the file: \(error.localizedDescription)"), .error, autoClear: false)
            }
        }
    }

    private func importProfile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.title = L10n.t("Импорт профиля", "Import profile")
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let data = try Data(contentsOf: url)
                model.importProfileData(data)
            } catch {
                model.showStatus(L10n.t("Не удалось прочитать файл: \(error.localizedDescription)", "Failed to read the file: \(error.localizedDescription)"), .error, autoClear: false)
            }
        }
    }
}
