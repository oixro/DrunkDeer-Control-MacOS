import AppKit
import Combine
import SwiftUI
import DrunkDeerKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSPopoverDelegate {
    let model = AppModel()
    var window: NSWindow!
    var popover: NSPopover!
    var statusItem: NSStatusItem?
    private var lastPopoverClose = Date.distantPast
    private var cancellables = Set<AnyCancellable>()
    private var launchAppearanceOverride = false
    /// True when the shared colour panel was opened from the popover (its ColorPicker) while
    /// the popover was shown; only then does closing the popover hide the panel.
    private var popoverOwnsColorPanel = false
    private var colorPanelDidBecomeKeyObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMainMenu()
        if model.showStatusItem { setupStatusItem() }
        setupWindow()
        applyTheme(model.theme)
        setupPopover()
        bindAppearanceSettings()
        model.refreshLaunchAtLoginStatus()
        model.start()
        applyLaunchArguments()
        applyDockVisibility(model.showDockIcon)
        showMainWindow()
    }

    /// Developer hooks used for screenshot/UI verification: `--tab <rawValue>` and `--popover`.
    private func applyLaunchArguments() {
        let args = CommandLine.arguments
        if let index = args.firstIndex(of: "--tab"), index + 1 < args.count, let tab = PanelTab(rawValue: args[index + 1]) {
            model.selectTab(tab)
        }
        if args.contains("--light") {
            launchAppearanceOverride = true
            window.appearance = NSAppearance(named: .aqua)
        } else if args.contains("--dark") {
            launchAppearanceOverride = true
            window.appearance = NSAppearance(named: .darkAqua)
        }
        if CommandLine.arguments.contains("--popover") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                self?.togglePopover()
            }
        }
    }

    // MARK: Menu

    private func setupMainMenu() {
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu(title: "DrunkDeer Control")
        appItem.submenu = appMenu

        let openItem = NSMenuItem(title: L10n.t("Открыть DrunkDeer Control", "Open DrunkDeer Control"), action: #selector(openFromMenu), keyEquivalent: "0")
        openItem.target = self
        appMenu.addItem(openItem)
        appMenu.addItem(.separator())

        let aboutItem = NSMenuItem(title: L10n.t("О DrunkDeer Control", "About DrunkDeer Control"), action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        aboutItem.target = NSApp
        appMenu.addItem(aboutItem)
        appMenu.addItem(.separator())

        let hideItem = NSMenuItem(title: L10n.t("Скрыть DrunkDeer Control", "Hide DrunkDeer Control"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        hideItem.target = NSApp
        appMenu.addItem(hideItem)

        let quitItem = NSMenuItem(title: L10n.t("Завершить DrunkDeer Control", "Quit DrunkDeer Control"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quitItem.target = NSApp
        appMenu.addItem(quitItem)

        let windowItem = NSMenuItem()
        mainMenu.addItem(windowItem)
        let windowMenu = NSMenu(title: L10n.t("Окно", "Window"))
        windowItem.submenu = windowMenu
        let closeItem = NSMenuItem(title: L10n.t("Закрыть окно", "Close Window"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        closeItem.target = nil
        windowMenu.addItem(closeItem)
        let minimizeItem = NSMenuItem(title: L10n.t("Свернуть", "Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        minimizeItem.target = nil
        windowMenu.addItem(minimizeItem)
        let zoomItem = NSMenuItem(title: L10n.t("Масштабировать", "Zoom"), action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        zoomItem.target = nil
        windowMenu.addItem(zoomItem)
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = mainMenu
    }

    @objc private func openFromMenu() {
        hidePopover()
        showMainWindow()
    }

    // MARK: Window

    private func setupWindow() {
        let hosting = NSHostingController(rootView: MainWindowView().environmentObject(model))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 940, height: 680),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = hosting
        window.setContentSize(NSSize(width: 940, height: 700))
        window.title = "DrunkDeer Control"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width: 860, height: 620)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        self.window = window
    }

    func showMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        model.setWindowActive(true)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if model.isFlashing {
            model.showStatus(L10n.t("Дождитесь завершения прошивки", "Wait for the firmware update to finish"), .error, autoClear: false)
            return false
        }
        return true
    }

    func windowWillClose(_ notification: Notification) {
        model.setWindowActive(false)
    }

    func windowDidMiniaturize(_ notification: Notification) {
        model.setWindowActive(false)
    }

    func windowDidDeminiaturize(_ notification: Notification) {
        if window.isVisible { model.setWindowActive(true) }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        model.refreshMicrophones()
        model.retryEqualizerAudioIfNeeded()
    }

    func applicationDidHide(_ notification: Notification) {
        model.setWindowActive(false)
    }

    func applicationDidUnhide(_ notification: Notification) {
        if window.isVisible && !window.isMiniaturized { model.setWindowActive(true) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        model.isFlashing ? .terminateCancel : .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.restoreLightingBeforeTermination()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMainWindow()
        return false
    }

    // MARK: App behaviour settings

    private func bindAppearanceSettings() {
        model.$showDockIcon
            .dropFirst()
            .sink { [weak self] show in
                Task { @MainActor in self?.applyDockVisibility(show) }
            }
            .store(in: &cancellables)
        model.$showStatusItem
            .dropFirst()
            .sink { [weak self] show in
                Task { @MainActor in self?.applyStatusItemVisibility(show) }
            }
            .store(in: &cancellables)
        model.$statusItemIcon
            .dropFirst()
            .sink { [weak self] _ in
                Task { @MainActor in self?.applyStatusItemIcon() }
            }
            .store(in: &cancellables)
        model.$theme
            .dropFirst()
            .sink { [weak self] theme in
                Task { @MainActor in self?.applyTheme(theme) }
            }
            .store(in: &cancellables)
        model.$language
            .dropFirst()
            .sink { [weak self] _ in
                Task { @MainActor in self?.setupMainMenu() }
            }
            .store(in: &cancellables)
    }

    private func applyTheme(_ theme: AppTheme) {
        switch theme {
        case .system:
            NSApp.appearance = nil
        case .light:
            NSApp.appearance = NSAppearance(named: .aqua)
        case .dark:
            NSApp.appearance = NSAppearance(named: .darkAqua)
        }
        if !launchAppearanceOverride {
            window?.appearance = nil
        }
    }

    private func applyDockVisibility(_ show: Bool) {
        NSApp.setActivationPolicy(show ? .regular : .accessory)
    }

    // MARK: Status item

    private func setupStatusItem() {
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.toolTip = "DrunkDeer Control"
            button.setAccessibilityLabel("DrunkDeer Control")
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        statusItem = item
        applyStatusItemIcon()
    }

    private func applyStatusItemIcon() {
        guard let button = statusItem?.button else { return }
        if let image = StatusBarIconImage.image(for: model.statusItemIcon) {
            button.image = image
        } else {
            let fallback = NSImage(systemSymbolName: "keyboard", accessibilityDescription: "DrunkDeer Control")
            fallback?.isTemplate = true
            button.image = fallback
        }
    }

    private func applyStatusItemVisibility(_ show: Bool) {
        if show {
            if statusItem == nil { setupStatusItem() } else { applyStatusItemIcon() }
        } else {
            hidePopover()
            if let item = statusItem {
                NSStatusBar.system.removeStatusItem(item)
                statusItem = nil
            }
        }
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            let menu = NSMenu()
            let open = NSMenuItem(title: L10n.t("Открыть приложение", "Open app"), action: #selector(openFromMenu), keyEquivalent: "")
            open.target = self
            menu.addItem(open)
            menu.addItem(.separator())
            let quit = NSMenuItem(title: L10n.t("Завершить", "Quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
            quit.target = NSApp
            menu.addItem(quit)
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 4), in: sender)
            return
        }
        togglePopover()
    }

    // MARK: Popover

    private func setupPopover() {
        let popover = NSPopover()
        popover.behavior = .transient
        popover.delegate = self
        popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        popover.contentSize = StatusPopoverView.size
        let root = StatusPopoverView(
            model: model,
            onOpenWindow: { [weak self] in
                self?.hidePopover()
                self?.showMainWindow()
            },
            onRefresh: { [weak self] in
                self?.model.refreshConnection()
            },
            onOpenSettings: { [weak self] in
                self?.model.openInputMonitoringSettings()
            }
        )
        popover.contentViewController = NSHostingController(rootView: root)
        self.popover = popover
        colorPanelDidBecomeKeyObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification,
            object: NSColorPanel.shared,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.popover?.isShown == true else { return }
                self.popoverOwnsColorPanel = true
            }
        }
    }

    func popoverShouldClose(_ popover: NSPopover) -> Bool {
        let panel = NSColorPanel.shared
        guard panel.isVisible else { return true }
        // Keep the popover open only while the user interacts with the colour panel itself;
        // clicks elsewhere and programmatic close still dismiss it.
        return !panel.frame.contains(NSEvent.mouseLocation)
    }

    func popoverDidClose(_ notification: Notification) {
        lastPopoverClose = Date()
        if popoverOwnsColorPanel {
            NSColorPanel.shared.orderOut(nil)
            popoverOwnsColorPanel = false
        }
    }

    func hidePopover() {
        if popover?.isShown == true {
            popover.close()
        }
    }

    func togglePopover() {
        guard let popover else { return }
        if popover.isShown {
            popover.close()
            return
        }
        // A transient popover may close on mouse-down before the status item's mouse-up action
        // runs; treat that as the click that closed it instead of reopening immediately.
        if Date().timeIntervalSince(lastPopoverClose) < 0.25 { return }
        guard let statusItem, let button = statusItem.button else { return }
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }
}
