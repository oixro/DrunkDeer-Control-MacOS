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
            showStatus("Нельзя скрыть и Dock, и строку меню — приложение станет недоступно", .error, autoClear: false)
            return
        }
        showDockIcon = show
        persist()
    }

    func setShowStatusItem(_ show: Bool) {
        guard showStatusItem != show else { return }
        guard show || showDockIcon else {
            showStatus("Нельзя скрыть и Dock, и строку меню — приложение станет недоступно", .error, autoClear: false)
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
            launchAtLoginDetail = "Разрешите DrunkDeer Menu в «Системные настройки → Основные → Элементы входа»."
        case .notFound:
            launchAtLoginDetail = "Автозапуск доступен, когда приложение лежит в папке «Программы» (Applications)."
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
            showStatus("Не удалось изменить автозапуск: \(error.localizedDescription)", .error, autoClear: false)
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
                self.showStatus("Доступно обновление прошивки \(evaluation.compatible.version.display)", .info, autoClear: false)
            } else if let sibling = evaluation.siblings.first(where: { $0.version > current }) {
                let folder = sibling.folder.uppercased()
                let targetMode = folder.contains("WIN") ? "Windows" : "Mac"
                let shortcut = folder.contains("WIN") ? "Fn2 + W" : "Fn2 + M"
                self.showStatus("Новее \(sibling.version.display) — переключите клавиатуру в режим \(targetMode) (\(shortcut))", .info, autoClear: false)
            }
        }
    }
}
