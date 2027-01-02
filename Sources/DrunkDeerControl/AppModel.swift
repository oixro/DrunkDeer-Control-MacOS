import AppKit
import Combine
import Foundation
import DrunkDeerKit

enum ConnectionState: Equatable {
    case searching
    case permissionDenied
    case unsupported(String)
    case ready
}

enum PanelTab: String, CaseIterable, Identifiable {
    case trigger
    case lighting
    case remap
    case profiles
    case firmware
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .trigger: return "Rapid Trigger"
        case .lighting: return L10n.t("Подсветка", "Lighting")
        case .remap: return L10n.t("Клавиши", "Keys")
        case .profiles: return L10n.t("Профили", "Profiles")
        case .firmware: return L10n.t("Прошивка", "Firmware")
        case .settings: return L10n.t("Настройки", "Settings")
        }
    }

    var symbol: String {
        switch self {
        case .trigger: return "waveform.path.ecg"
        case .lighting: return "light.max"
        case .remap: return "keyboard"
        case .profiles: return "square.stack.3d.up"
        case .firmware: return "arrow.down.circle"
        case .settings: return "gearshape"
        }
    }
}

/// Which RDT/Last Win pair slot the next keyboard-map click assigns.
enum RtpEditTarget: Equatable {
    case rdtMain(Int)
    case rdtTrigger(Int)
    case lwFirst(Int)
    case lwSecond(Int)
}

struct StatusMessage: Identifiable, Equatable {
    enum Style { case info, success, error }
    let id = UUID()
    let text: String
    let style: Style
}

struct FirmwareViewState: Equatable {
    enum Phase: Equatable { case idle, checking, result, failed }
    var phase: Phase = .idle
    var evaluation: FirmwareEvaluation?
    var outcome: FirmwareCheckOutcome?
    var errorMessage: String?
    var match: DeviceMatch?
}

@MainActor
final class AppModel: ObservableObject {
    @Published var connection: ConnectionState = .searching
    @Published var device: ConnectedDevice?
    @Published var selectedTab: PanelTab = .trigger
    @Published var status: StatusMessage?
    @Published var busyCount = 0
    @Published var rtEnabled = false
    @Published var rdtEnabled = false
    @Published var lwEnabled = false
    @Published var lwReplaceEnabled = false
    @Published var rdtGroups: [RDTGroup]
    @Published var lwGroups: [LWGroup]
    @Published var activeRtpTarget: RtpEditTarget?
    @Published var keySettings: [KeySetting]
    @Published var keyPointsDirty = false
    @Published var selectedTriggerSlot = 44
    @Published var selectedTriggerSlots: Set<Int> = [44]
    @Published var remapOverrides: [Int: RemapBinding]
    @Published var fn1Overrides: [Int: RemapBinding]
    @Published var fn2Overrides: [Int: RemapBinding]
    @Published var selectedRemapLayer: RemapLayer = .base
    @Published var selectedRemapSlot = 63
    @Published var remapDirty = false
    @Published var lighting: LightingState
    @Published var customLightingColors: [Int: String]
    @Published var hiddenLightingEffects: Set<UInt8>
    @Published var showHiddenLightingEffects = false
    @Published var fnKnobBrightnessEnabled: Bool
    @Published var lightingOSDEnabled: Bool
    @Published var analogPressLightingEnabled: Bool
    @Published var equalizerEnabled: Bool
    @Published var equalizerSource: EqualizerAudioSource
    @Published var equalizerMicrophoneUID: String?
    @Published var equalizerColorTheme: EqualizerColorTheme
    @Published var equalizerSolidColorHex: String
    @Published var availableMicrophones: [MicrophoneDevice] = []
    @Published var equalizerAwaitingPermission = false
    @Published var equalizerError: String?
    @Published var equalizerSilentHint = false
    /// True while the preview (with the equalizer off) is following real audio; false when the
    /// animated demo pattern is shown in silence. Drives the preview's Live/Demo label.
    @Published var equalizerPreviewLive = false
    /// Whether the equalizer keyboard preview is expanded in the Lighting tab. Starts collapsed
    /// on every launch; the preview itself is available whether the equalizer is on or off.
    @Published var equalizerPreviewExpanded = false
    @Published var scanThresholdPercent: Int
    @Published var autoCheckFirmware: Bool
    @Published var showDockIcon: Bool
    @Published var showStatusItem: Bool
    @Published var statusItemIcon: String
    @Published var launchAtLogin = false
    @Published var launchAtLoginDetail: String?
    @Published var fnKeyHeld = false
    @Published var knobMonitorUnavailable = false
    @Published var needsReapply: Bool
    @Published var liveDepthPercent: [Double] = Array(repeating: 0, count: PersistedState.keyCount)
    @Published var firmware = FirmwareViewState()
    @Published var isFlashing = false
    @Published var flashProgress: Double = 0
    @Published var flashPhase = ""
    @Published var showFlashConfirm = false
    @Published var profiles: [ConfigurationProfile]
    @Published var activeProfileID: UUID
    @Published var language: AppLanguage
    @Published var theme: AppTheme

    let hid: HIDController
    let session: DeviceSession
    let queue = SerialTaskQueue()
    let firmwareService: FirmwareUpdateService
    let knobMonitor = KnobBrightnessMonitor()
    let audioCapture = EqualizerAudioCapture()
    let equalizerPreview = EqualizerPreviewModel()
    private let store: StateStore
    private var statusClearTask: Task<Void, Never>?
    var lastAutoUpdateCheck: Date?
    var autoUpdateCheckInFlight = false
    var lightingDebounceTask: Task<Void, Never>?
    var lightingRetryScheduled = false
    var lightingRecoveryTask: Task<Void, Never>?
    var lightingRecoveryGeneration = 0
    /// True after a failed baseline push / host-driven frame: the keyboard's lighting is not
    /// known to match the desired state and must be re-pushed until it succeeds.
    var lightingRecoveryPending = false
    /// Id of the "Не удалось применить подсветку…" status shown by `pushLighting`, so a later
    /// quiet recovery can clear exactly that message.
    var lightingErrorStatusID: UUID?
    var osdKind: LightingOSD.Kind?
    var osdActive = false
    var osdHideTask: Task<Void, Never>?
    var osdRefreshTask: Task<Void, Never>?
    var osdRenderedLevel: Double = -1
    /// Per-key colours currently shown on the keyboard by the OSD; nil when the keyboard shows
    /// the saved lighting. Level steps send only the difference to this snapshot.
    var osdShownColors: [Int: String]?
    /// Per-key colours currently shown on the keyboard by the analog press lighting; nil when
    /// the keyboard does not show an analog frame.
    var analogShownColors: [Int: String]?
    var analogUpdateTask: Task<Void, Never>?
    var analogDirty = false
    /// Per-key colours currently shown on the keyboard by the equalizer; nil when the keyboard
    /// does not show an equalizer frame.
    var equalizerShownColors: [Int: String]?
    var equalizerUpdateTask: Task<Void, Never>?
    var equalizerDirty = false
    /// Latest smoothed band levels from the audio analyser (~30 Hz) — the target the display
    /// smoother follows.
    var equalizerLevels: [Double] = Array(repeating: 0, count: EqualizerLayout.bandCount)
    /// Display-interpolated levels (~60 Hz) that are actually rendered to the keyboard and the
    /// in-app preview while the equalizer is on.
    var equalizerDisplayLevels: [Double] = Array(repeating: 0, count: EqualizerLayout.bandCount)
    var equalizerDisplaySmoother = EqualizerDisplaySmoother()
    var equalizerDisplayTask: Task<Void, Never>?
    var equalizerKeyboardTask: Task<Void, Never>?
    var equalizerDisplayGeneration = 0
    var equalizerNonZeroSeen = false
    var equalizerStartedAt: Date?
    var equalizerAudioGeneration = 0
    var equalizerPermissionTask: Task<Void, Never>?
    var equalizerPendingSource: EqualizerAudioSource?
    /// While the equalizer is off and the preview is expanded, real audio keeps the preview live
    /// until this moment; after that the demo animation takes over.
    var equalizerPreviewLiveUntil: Date?
    var equalizerPreviewTask: Task<Void, Never>?
    var equalizerPreviewGeneration = 0
    var firmwareCheckGeneration = 0
    var keySettingsRevision = 0
    var remapRevision = 0
    private var windowActive = false
    private var trackingWanted = false
    private var trackingRaw = [UInt8](repeating: 0, count: PersistedState.keyCount)

    init(store: StateStore = StateStore()) {
        self.store = store
        let loadResult = store.loadResult()
        let loaded = loadResult.state
        L10n.language = loaded.language
        KitL10n.language = loaded.language
        self.language = loaded.language
        self.theme = loaded.theme
        self.keySettings = loaded.keySettings
        self.remapOverrides = loaded.remapOverrides
        self.fn1Overrides = loaded.fn1Overrides
        self.fn2Overrides = loaded.fn2Overrides
        self.rdtGroups = loaded.rdtGroups
        self.lwGroups = loaded.lwGroups
        self.lwReplaceEnabled = loaded.lwReplace
        self.lighting = loaded.lighting
        self.customLightingColors = loaded.customLightingColors
        self.profiles = loaded.profiles
        self.activeProfileID = loaded.activeProfileID
        self.hiddenLightingEffects = loaded.hiddenLightingEffects
        self.fnKnobBrightnessEnabled = loaded.fnKnobBrightnessEnabled
        self.lightingOSDEnabled = loaded.lightingOSDEnabled
        self.analogPressLightingEnabled = loaded.analogPressLightingEnabled
        self.equalizerEnabled = loaded.equalizerEnabled
        self.equalizerSource = loaded.equalizerSource
        self.equalizerMicrophoneUID = loaded.equalizerMicrophoneUID
        self.equalizerColorTheme = loaded.equalizerColorTheme
        self.equalizerSolidColorHex = loaded.equalizerSolidColorHex
        self.scanThresholdPercent = loaded.scanThresholdPercent
        self.autoCheckFirmware = loaded.autoCheckFirmware
        self.showDockIcon = loaded.showDockIcon
        self.showStatusItem = loaded.showStatusItem
        self.statusItemIcon = loaded.statusItemIcon
        self.needsReapply = loaded.needsReapply

        let hid = HIDController()
        self.hid = hid
        self.session = DeviceSession(hid: hid)
        self.firmwareService = FirmwareUpdateService()

        hid.onOpened = { [weak self] descriptor in
            guard let self else { return }
            self.queue.enqueue { [weak self] in
                guard let self else { return }
                await self.identifyAndAttach(descriptor)
            }
        }
        hid.onClosed = { [weak self] in
            self?.deviceClosed()
        }
        hid.onPermissionDenied = { [weak self] in
            guard let self else { return }
            self.device = nil
            self.rtEnabled = false
            self.rdtEnabled = false
            self.lwEnabled = false
            self.lwReplaceEnabled = false
            self.activeRtpTarget = nil
            self.connection = .permissionDenied
            self.cancelLightingRecovery()
            self.updateLiveTracking()
        }
        hid.onKeyTrackingChunk = { [weak self] chunk in
            self?.handleKeyTrackingChunk(chunk)
        }
        knobMonitor.onKeyDown = { [weak self] keyType in
            self?.handleKnobKey(keyType)
        }
        audioCapture.onLevels = { [weak self] levels in
            Task { @MainActor in
                self?.handleEqualizerLevels(levels)
            }
        }
        if loadResult.recoveredFromCorruption {
            self.status = StatusMessage(
                text: L10n.t("Файл настроек повреждён — загружены значения по умолчанию", "Settings file is corrupted — defaults loaded"),
                style: .error
            )
        }
    }

    // MARK: Derived state

    var isReady: Bool {
        connection == .ready && device?.specs.isSupported == true
    }

    var selectedTriggerKey: KeyboardLayout.LayoutKey {
        KeyboardLayout.key(slot: selectedTriggerSlot) ?? KeyboardLayout.flat[0]
    }

    var connectionSubtitle: String {
        switch connection {
        case .ready:
            if let device { return L10n.t("\(device.specs.firmware.display) · подключена", "\(device.specs.firmware.display) · connected") }
            return L10n.t("Подключена", "Connected")
        case .searching:
            return L10n.t("Поиск клавиатуры…", "Searching for keyboard…")
        case .permissionDenied:
            return L10n.t("Нужен доступ к HID", "HID access required")
        case .unsupported:
            return L10n.t("Не поддерживается", "Not supported")
        }
    }

    /// The A75 exposes different USB IDs depending on its OS mode: Mac mode uses Apple's
    /// 05AC:024F, Windows mode uses DrunkDeer's 352D:2383.
    var connectionModeLabel: String? {
        guard connection == .ready, let desc = device?.descriptor else { return nil }
        if desc.vendorID == 0x05AC && desc.productID == 0x024F { return "Mac" }
        if desc.vendorID == 0x352D && desc.productID == 0x2383 { return "Windows" }
        return nil
    }

    /// Compact status for the narrow sidebar: firmware version plus the mode badge next to it.
    var sidebarConnectionSubtitle: String {
        switch connection {
        case .ready:
            if let device { return device.specs.firmware.display }
            return L10n.t("Подключена", "Connected")
        case .searching:
            return L10n.t("Поиск…", "Searching…")
        case .permissionDenied:
            return L10n.t("Нужен доступ", "Access needed")
        case .unsupported:
            return L10n.t("Не поддерживается", "Not supported")
        }
    }

    var connectionTitle: String {
        switch connection {
        case .ready:
            return "DrunkDeer A75"
        case .searching:
            return L10n.t("Поиск клавиатуры", "Searching for keyboard")
        case .permissionDenied:
            return L10n.t("Нужен доступ", "Access needed")
        case .unsupported(let name):
            return name
        }
    }

    // MARK: Lifecycle

    func start() {
        refreshMicrophones()
        hid.start()
    }

    func refreshConnection() {
        guard !isFlashing else { return }
        if case .permissionDenied = connection {
            retryPermission()
            return
        }
        // Re-enumerate from scratch: if the device is already open, HIDController.refreshNow()
        // would keep it and never fire onOpened again, leaving the UI stuck in `.searching`.
        retryPermission()
    }

    func retryPermission() {
        guard !isFlashing else { return }
        connection = .searching
        hid.stop()
        hid.start()
    }

    func openInputMonitoringSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    func selectTab(_ tab: PanelTab) {
        selectedTab = tab
        updateLiveTracking()
        if tab == .firmware, isReady, !isFlashing {
            Task { await self.checkFirmware() }
        }
    }

    func setWindowActive(_ active: Bool) {
        guard windowActive != active else { return }
        windowActive = active
        updateLiveTracking()
    }

    // MARK: Live key depths

    func updateLiveTracking() {
        let triggerLive = windowActive && selectedTab == .trigger
        // The analog press lighting is driven by the live depth stream, so tracking must stay
        // on while it is selected (even if the Fn-knob modifier and the Trigger tab are off).
        let analogNeedsTracking = isAnalogPressLightingSelected && isReady && !isFlashing
        // While the audio equalizer is on it gets the keyboard's HID channel to itself: live
        // tracking and the knob event tap are paused so lighting frames are not starved.
        let shouldTrack = !equalizerEnabled && isReady && !isFlashing && (triggerLive || fnKnobBrightnessEnabled || analogNeedsTracking)
        syncKnobMonitor()
        guard shouldTrack != trackingWanted else { return }
        trackingWanted = shouldTrack
        session.setKeyTrackingEnabled(shouldTrack)
        if !shouldTrack { clearLiveDepths() }
    }

    /// Keeps the volume/brightness event tap in sync with the modifier/OSD toggles and connection.
    private func syncKnobMonitor() {
        let shouldRun = !equalizerEnabled && (fnKnobBrightnessEnabled || lightingOSDEnabled) && isReady && !isFlashing
        if shouldRun {
            if !knobMonitor.isRunning {
                let started = knobMonitor.start()
                knobMonitorUnavailable = !started
            } else {
                knobMonitorUnavailable = false
            }
        } else {
            knobMonitor.stop()
            knobMonitorUnavailable = false
            knobMonitor.setFnHeld(false)
            if fnKeyHeld { fnKeyHeld = false }
        }
    }

    func setKnobBrightnessEnabled(_ enabled: Bool) {
        guard fnKnobBrightnessEnabled != enabled else { return }
        fnKnobBrightnessEnabled = enabled
        persist()
        updateLiveTracking()
        if enabled, knobMonitorUnavailable, !equalizerEnabled {
            KnobBrightnessMonitor.requestAccessibility()
            knobMonitorUnavailable = !knobMonitor.start()
        }
    }

    func retryKnobMonitor() {
        knobMonitor.stop()
        updateLiveTracking()
        if !equalizerEnabled, (fnKnobBrightnessEnabled || lightingOSDEnabled), isReady, !isFlashing, !knobMonitor.isRunning {
            knobMonitorUnavailable = true
        }
    }

    /// Keyboard volume/brightness indicator (host-driven OSD frames while the knob turns).
    func setLightingOSDEnabled(_ enabled: Bool) {
        guard lightingOSDEnabled != enabled else { return }
        lightingOSDEnabled = enabled
        persist()
        if !enabled {
            cancelLightingOSD(restore: true)
        }
        updateLiveTracking()
        if enabled, knobMonitorUnavailable, !equalizerEnabled {
            KnobBrightnessMonitor.requestAccessibility()
            updateLiveTracking()
        }
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private func handleKeyTrackingChunk(_ chunk: KeyTrackingChunk) {
        guard isReady, let device, device.specs.isSupported else { return }
        for (offset, raw) in chunk.rawDepths.enumerated() {
            let slot = chunk.startSlot + offset
            guard slot >= 0, slot < PersistedState.keyCount else { break }
            trackingRaw[slot] = raw
        }
        // Slot 116 (Fn) arrives in chunk 1, so update the Fn modifier from every chunk: even
        // a cycle interrupted before chunk 2 still refreshes the held-Fn state in time.
        let currentPrecision = precision
        let fnHeld = KnobModifier.isFnHeld(rawDepth: trackingRaw[116], precision: currentPrecision)
        knobMonitor.setFnHeld(fnHeld)
        if fnKeyHeld != fnHeld { fnKeyHeld = fnHeld }
        guard chunk.chunkIndex == KeyTracking.lastChunkIndex else { return }
        recomputeLiveDepths(precision: currentPrecision)
        scheduleAnalogLightingUpdate()
    }

    private func recomputeLiveDepths(precision: WirePrecision? = nil) {
        let currentPrecision = precision ?? self.precision
        let threshold = Double(scanThresholdPercent)
        let next = trackingRaw.map {
            KeyTracking.filteredPercent(raw: $0, precision: currentPrecision, thresholdPercent: threshold)
        }
        if next != liveDepthPercent { liveDepthPercent = next }
    }

    /// Display-only «Порог сканирования»: hides depths below the threshold in the live map and
    /// badge. Persisted locally; nothing is written to the keyboard.
    func setScanThresholdPercent(_ percent: Double) {
        let clamped = min(max(Int(percent.rounded()), 0), PersistedState.maxScanThresholdPercent)
        guard scanThresholdPercent != clamped else { return }
        scanThresholdPercent = clamped
        persist()
        recomputeLiveDepths()
    }

    private func clearLiveDepths() {
        for index in trackingRaw.indices { trackingRaw[index] = 0 }
        knobMonitor.setFnHeld(false)
        if fnKeyHeld { fnKeyHeld = false }
        if liveDepthPercent.contains(where: { $0 != 0 }) {
            liveDepthPercent = Array(repeating: 0, count: PersistedState.keyCount)
        }
    }

    func dismissReapply() {
        needsReapply = false
        persist()
    }

    private func identifyAndAttach(_ descriptor: HIDDeviceDescriptor) async {
        do {
            let specs = try await session.identify()
            device = ConnectedDevice(descriptor: descriptor, specs: specs)
            rtEnabled = specs.rapidTrigger
            rdtEnabled = specs.rdt
            lwEnabled = specs.lastWin
            lwReplaceEnabled = specs.lwReplace
            if specs.isSupported {
                connection = .ready
                showStatus(L10n.t("Клавиатура подключена", "Keyboard connected"), .success)
                updateLiveTracking()
                // Keep the keyboard in sync with the lighting shown in the app (the keyboard
                // does not report its current lighting in the identity response, so after a
                // restart/reconnect the saved effect must be pushed explicitly).
                scheduleLightingPush()
                syncEqualizerPreviewAudio()
                if selectedTab == .firmware, firmware.phase != .checking {
                    Task { await self.checkFirmware() }
                } else if autoCheckFirmware {
                    runAutoUpdateCheckIfNeeded()
                }
            } else {
                connection = .unsupported(specs.modelName)
                updateLiveTracking()
                showStatus(L10n.t("Модель \(specs.modelName) не поддерживается", "Model \(specs.modelName) is not supported"), .error, autoClear: false)
            }
        } catch {
            hid.closeCurrentDevice()
            connection = .searching
            device = nil
            updateLiveTracking()
            showStatus(L10n.t("Клавиатура не ответила. Повторяю…", "Keyboard did not respond. Retrying…"), .error)
        }
    }

    private func deviceClosed() {
        cancelLightingOSD(restore: false)
        cancelAnalogLighting()
        cancelEqualizerLighting()
        cancelLightingRecovery()
        // Audio capture is tied to the equalizer / preview intent, not to the keyboard connection.
        let wasPermissionDenied: Bool
        if case .permissionDenied = connection { wasPermissionDenied = true } else { wasPermissionDenied = false }
        device = nil
        rtEnabled = false
        rdtEnabled = false
        lwEnabled = false
        lwReplaceEnabled = false
        activeRtpTarget = nil
        if !wasPermissionDenied { connection = .searching }
        updateLiveTracking()
    }

    // MARK: Status

    func showStatus(_ text: String, _ style: StatusMessage.Style, autoClear: Bool = true) {
        status = StatusMessage(text: text, style: style)
        statusClearTask?.cancel()
        guard autoClear, style != .error else { return }
        statusClearTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard !Task.isCancelled else { return }
            self?.status = nil
        }
    }

    func enqueue(_ operation: @escaping @MainActor () async -> Void) {
        busyCount += 1
        queue.enqueue { [weak self] in
            await operation()
            guard let self else { return }
            self.busyCount = max(0, self.busyCount - 1)
        }
    }

    func setLanguage(_ newLanguage: AppLanguage) {
        guard language != newLanguage else { return }
        L10n.language = newLanguage
        KitL10n.language = newLanguage
        language = newLanguage
        status = nil
        refreshLaunchAtLoginStatus()
        persist()
    }

    func setTheme(_ newTheme: AppTheme) {
        guard theme != newTheme else { return }
        theme = newTheme
        persist()
    }

    func persist() {
        // Keep the active profile snapshot in sync with the live fields.
        var updatedProfiles = profiles
        let activeIndex = updatedProfiles.firstIndex { $0.id == activeProfileID }
        if let activeIndex {
            let name = updatedProfiles[activeIndex].name
            updatedProfiles[activeIndex] = makeProfileSnapshot(id: activeProfileID, name: name)
        } else {
            let created = makeProfileSnapshot(id: activeProfileID, name: L10n.t("Профиль 1", "Profile 1"))
            updatedProfiles.append(created)
        }
        profiles = updatedProfiles
        let state = PersistedState(
            keySettings: keySettings,
            remapOverrides: remapOverrides,
            fn1Overrides: fn1Overrides,
            fn2Overrides: fn2Overrides,
            rdtGroups: rdtGroups,
            lwGroups: lwGroups,
            lwReplace: lwReplaceEnabled,
            lighting: lighting,
            customLightingColors: customLightingColors,
            hiddenLightingEffects: hiddenLightingEffects,
            fnKnobBrightnessEnabled: fnKnobBrightnessEnabled,
            lightingOSDEnabled: lightingOSDEnabled,
            analogPressLightingEnabled: analogPressLightingEnabled,
            equalizerEnabled: equalizerEnabled,
            equalizerSource: equalizerSource,
            equalizerMicrophoneUID: equalizerMicrophoneUID,
            equalizerColorTheme: equalizerColorTheme,
            equalizerSolidColorHex: equalizerSolidColorHex,
            scanThresholdPercent: scanThresholdPercent,
            autoCheckFirmware: autoCheckFirmware,
            showDockIcon: showDockIcon,
            showStatusItem: showStatusItem,
            statusItemIcon: statusItemIcon,
            needsReapply: needsReapply,
            language: language,
            theme: theme,
            profiles: updatedProfiles,
            activeProfileID: activeProfileID
        )
        do {
            try store.save(state)
        } catch {
            showStatus(L10n.t("Не удалось сохранить настройки: \(error.localizedDescription)", "Failed to save settings: \(error.localizedDescription)"), .error, autoClear: false)
        }
    }

    func makeProfileSnapshot(id: UUID, name: String) -> ConfigurationProfile {
        ConfigurationProfile(
            id: id,
            name: name,
            keySettings: keySettings,
            remapOverrides: remapOverrides,
            fn1Overrides: fn1Overrides,
            fn2Overrides: fn2Overrides,
            rdtGroups: rdtGroups,
            lwGroups: lwGroups,
            lwReplace: lwReplaceEnabled,
            lighting: lighting,
            customLightingColors: customLightingColors
        )
    }
}
