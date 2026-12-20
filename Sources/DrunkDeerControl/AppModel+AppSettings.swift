import AppKit
import Foundation
import ServiceManagement
import DrunkDeerKit

@MainActor
extension AppModel {
    // MARK: App behaviour settings

    func setAutoCheckFirmware(_ enabled: Bool) {
        guard autoCheckFirmware != enabled else { return }
        autoCheckFirmware = enabled
        persist()
        if enabled { runAutoUpdateCheckIfNeeded(force: true) }
    }

    func setShowDockIcon(_ show: Bool) {
        guard showDockIcon != show else { return }
        guard show || showStatusItem else {
            showStatus(L10n.t("Нельзя скрыть и Dock, и строку меню — приложение станет недоступно", "You cannot hide both the Dock and the menu bar icon — the app would become unreachable"), .error, autoClear: false)
            return
        }
        showDockIcon = show
        persist()
    }

    func setShowStatusItem(_ show: Bool) {
        guard showStatusItem != show else { return }
        guard show || showDockIcon else {
            showStatus(L10n.t("Нельзя скрыть и Dock, и строку меню — приложение станет недоступно", "You cannot hide both the Dock and the menu bar icon — the app would become unreachable"), .error, autoClear: false)
            return
        }
        showStatusItem = show
        persist()
    }

    func setStatusItemIcon(_ symbol: String) {
        let normalized = StatusBarIconCatalog.normalized(symbol)
        guard statusItemIcon != normalized else { return }
        statusItemIcon = normalized
        persist()
    }

    // MARK: Launch at login

    func refreshLaunchAtLoginStatus() {
        let status = SMAppService.mainApp.status
        launchAtLogin = status == .enabled
        switch status {
        case .requiresApproval:
            launchAtLoginDetail = L10n.t("Разрешите DrunkDeer Control в «Системные настройки → Основные → Элементы входа».", "Allow DrunkDeer Control in System Settings → General → Login Items.")
        case .notFound:
            launchAtLoginDetail = L10n.t("Автозапуск доступен, когда приложение лежит в папке «Программы» (Applications).", "Launch at login is available when the app is located in the Applications folder.")
        default:
            launchAtLoginDetail = nil
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            showStatus(L10n.t("Не удалось изменить автозапуск: \(error.localizedDescription)", "Failed to change launch at login: \(error.localizedDescription)"), .error, autoClear: false)
        }
        refreshLaunchAtLoginStatus()
    }

    // MARK: Automatic firmware update check

    /// Checks the official DrunkDeer site at most once every 6 hours while the app runs and a
    /// supported keyboard is connected. Never checks while flashing or without a device.
    func runAutoUpdateCheckIfNeeded(force: Bool = false) {
        guard autoCheckFirmware, isReady, !isFlashing, !autoUpdateCheckInFlight else { return }
        if !force, let last = lastAutoUpdateCheck, Date().timeIntervalSince(last) < 6 * 3600 { return }
        autoUpdateCheckInFlight = true
        lastAutoUpdateCheck = Date()
        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.checkFirmware()
            self.autoUpdateCheckInFlight = false
            guard self.autoCheckFirmware, self.isReady, self.firmware.phase == .result,
                  let current = self.device?.specs.firmware,
                  let evaluation = self.firmware.evaluation else { return }
            if evaluation.compatible.version > current {
                self.showStatus(L10n.t("Доступно обновление прошивки \(evaluation.compatible.version.display)", "Firmware update available: \(evaluation.compatible.version.display)"), .info, autoClear: false)
            } else if let sibling = evaluation.siblings.first(where: { $0.version > current }) {
                let folder = sibling.folder.uppercased()
                let targetMode = folder.contains("WIN") ? "Windows" : "Mac"
                let shortcut = folder.contains("WIN") ? "Fn2 + W" : "Fn2 + M"
                self.showStatus(L10n.t("Новее \(sibling.version.display) — переключите клавиатуру в режим \(targetMode) (\(shortcut))", "Newer \(sibling.version.display) is available — switch the keyboard to \(targetMode) mode (\(shortcut))"), .info, autoClear: false)
            }
        }
    }
}
