import Foundation
import IOKit
import IOKit.hid

public struct HIDDeviceDescriptor: Equatable, Sendable {
    public let vendorID: Int
    public let productID: Int
    public let productName: String

    public init(vendorID: Int, productID: Int, productName: String) {
        self.vendorID = vendorID
        self.productID = productID
        self.productName = productName
    }
}

public struct ConnectedDevice: Equatable, Sendable {
    public let descriptor: HIDDeviceDescriptor
    public let specs: DeviceSpecs

    public init(descriptor: HIDDeviceDescriptor, specs: DeviceSpecs) {
        self.descriptor = descriptor
        self.specs = specs
    }
}

public enum HIDError: LocalizedError, Equatable {
    case permissionDenied
    case deviceNotFound
    case notOpen
    case disconnected
    case busy
    case notPermitted
    case timeout(String)
    case transport(String)

    public var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return KitL10n.t("Нет разрешения на доступ к HID-устройству (Мониторинг ввода)", "No permission to access the HID device (Input Monitoring)")
        case .deviceNotFound:
            return KitL10n.t("Клавиатура не найдена", "Keyboard not found")
        case .notOpen:
            return KitL10n.t("Клавиатура не открыта", "Keyboard is not open")
        case .disconnected:
            return KitL10n.t("Клавиатура отключена", "Keyboard disconnected")
        case .busy:
            return KitL10n.t("Предыдущая команда ещё выполняется", "Previous command is still running")
        case .notPermitted:
            return KitL10n.t("macOS не разрешила запись в клавиатуру (возможно, включён защищённый ввод)", "macOS did not permit writing to the keyboard (secure input may be active)")
        case .timeout(let what):
            return KitL10n.t("Клавиатура не ответила (\(what))", "Keyboard did not respond (\(what))")
        case .transport(let detail):
            return KitL10n.t("Ошибка HID-обмена: \(detail)", "HID exchange error: \(detail)")
        }
    }
}

extension HIDError {
    /// Maps an `IOHIDDeviceSetReport` result to the matching HID error: the kernel rejects
    /// keyboard writes with `kIOReturnNotPermitted` while Secure Event Input is active.
    static func setReportFailure(_ result: IOReturn) -> HIDError {
        result == kIOReturnNotPermitted ? .notPermitted : .transport("SetReport \(result)")
    }
}

private struct HIDPending {
    let id: UUID
    let expect: UInt8
    let continuation: CheckedContinuation<[UInt8], Error>
}

private func hidInputReportCallback(
    context: UnsafeMutableRawPointer?,
    result: IOReturn,
    sender: UnsafeMutableRawPointer?,
    type: IOHIDReportType,
    reportID: UInt32,
    report: UnsafeMutablePointer<UInt8>,
    length: CFIndex
) {
    guard let context else { return }
    let controller = Unmanaged<HIDController>.fromOpaque(context).takeUnretainedValue()
    let bytes = Array(UnsafeBufferPointer(start: report, count: length))
    MainActor.assumeIsolated {
        controller.handleInputReport(bytes)
    }
}

private func bootInputReportCallback(
    context: UnsafeMutableRawPointer?,
    result: IOReturn,
    sender: UnsafeMutableRawPointer?,
    type: IOHIDReportType,
    reportID: UInt32,
    report: UnsafeMutablePointer<UInt8>,
    length: CFIndex
) {
    guard let context else { return }
    let controller = Unmanaged<HIDController>.fromOpaque(context).takeUnretainedValue()
    let bytes = Array(UnsafeBufferPointer(start: report, count: length))
    MainActor.assumeIsolated {
        controller.handleBootloaderReport(bytes)
    }
}

/// Direct IOHID transport for DrunkDeer A75. All calls are main-actor isolated; the input
/// callback is scheduled on the main run loop and hops onto the main actor synchronously.
@MainActor
public final class HIDController {
    public var onOpened: (@MainActor (HIDDeviceDescriptor) -> Void)?
    public var onClosed: (@MainActor () -> Void)?
    public var onPermissionDenied: (@MainActor () -> Void)?
    public var onKeyTrackingChunk: (@MainActor (KeyTrackingChunk) -> Void)?

    public private(set) var isConnected = false
    public private(set) var isFlashing = false
    public private(set) var descriptor: HIDDeviceDescriptor?

    private let pollInterval: TimeInterval
    private var manager: IOHIDManager?
    private var managerOpened = false
    private var device: IOHIDDevice?
    private var reportBuffer: UnsafeMutablePointer<UInt8>?
    private var timer: Timer?
    private var pending: HIDPending?
    private var didRequestPermission = false
    private var permissionDeniedNotified = false
    private var trackingWanted = false
    private var trackingRunning = false
    private var trackingWatchdogTask: Task<Void, Never>?
    private var trackingCycleCount = 0
    private var trackingOperationDepth = 0
    private var trackingRearmTask: Task<Void, Never>?
    private var trackingGeneration = 0
    private var trackingRetryDelay: UInt64 = 150_000_000
    private var bootManager: IOHIDManager?
    private var bootDevice: IOHIDDevice?
    private var bootBuffer: UnsafeMutablePointer<UInt8>?
    private var bootResponse: [UInt8]?

    public init(pollInterval: TimeInterval = 1.0) {
        self.pollInterval = pollInterval
    }

    public static var hasListenPermission: Bool {
        IOHIDCheckAccess(kIOHIDRequestTypeListenEvent).rawValue == 0
    }

    // MARK: Lifecycle

    public func start() {
        permissionDeniedNotified = false
        if timer == nil {
            let timer = Timer(timeInterval: pollInterval, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in self?.refresh() }
            }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
        refresh()
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
        closeBootloader()
        closeCurrentDevice(notify: true)
        if let manager, managerOpened {
            IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
            IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        manager = nil
        managerOpened = false
    }

    /// Drops a stale device handle after a transport failure and lets the poll timer reopen
    /// the keyboard from scratch (used by the lighting retry path).
    public func recoverConnection() {
        guard !isFlashing else { return }
        closeCurrentDevice(notify: true)
        refreshNow()
    }

    public func refreshNow() {
        refresh()
    }

    private func ensureManager() -> IOHIDManager {
        if let manager { return manager }
        let created = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(created, nil)
        manager = created
        return created
    }

    private func refresh() {
        guard !isFlashing else { return }

        if !Self.hasListenPermission {
            if !didRequestPermission, IOHIDCheckAccess(kIOHIDRequestTypeListenEvent).rawValue != 0 {
                didRequestPermission = true
                _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
            }
            if !Self.hasListenPermission {
                if device != nil { closeCurrentDevice(notify: true) }
                notifyPermissionDenied()
                return
            }
        }
        permissionDeniedNotified = false

        let manager = ensureManager()
        if !managerOpened {
            let openResult = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
            guard openResult == kIOReturnSuccess else {
                if openResult == kIOReturnNotPermitted {
                    if device != nil { closeCurrentDevice(notify: true) }
                    notifyPermissionDenied()
                }
                return
            }
            IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
            managerOpened = true
        }

        guard let set = IOHIDManagerCopyDevices(manager) else { return }
        let devices = (set as NSSet).allObjects as! [IOHIDDevice]

        if let current = device {
            let stillPresent = devices.contains { candidate in
                (candidate as AnyObject) === (current as AnyObject)
            }
            if !stillPresent {
                closeCurrentDevice(notify: true)
            }
            return
        }

        guard let candidate = pickDevice(from: devices) else { return }
        open(candidate)
    }

    private func pickDevice(from devices: [IOHIDDevice]) -> IOHIDDevice? {
        let candidates = devices.filter { device in
            let maxIn = propertyInt(device, kIOHIDMaxInputReportSizeKey)
            let maxOut = propertyInt(device, kIOHIDMaxOutputReportSizeKey)
            let vid = propertyInt(device, kIOHIDVendorIDKey)
            let pid = propertyInt(device, kIOHIDProductIDKey)
            let matchedVIDPID = (vid == 0x05AC && pid == 0x024F) || (vid == 0x352D && pid == 0x2383)
            return matchedVIDPID && maxIn >= 64 && maxOut >= 64
        }
        return candidates.sorted { propertyInt($0, kIOHIDLocationIDKey) < propertyInt($1, kIOHIDLocationIDKey) }.first
    }

    private func open(_ candidate: IOHIDDevice) {
        let result = IOHIDDeviceOpen(candidate, IOOptionBits(kIOHIDOptionsTypeNone))
        guard result == kIOReturnSuccess else {
            if result == kIOReturnNotPermitted {
                notifyPermissionDenied()
            }
            return
        }
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 256)
        buffer.initialize(repeating: 0, count: 256)
        IOHIDDeviceRegisterInputReportCallback(
            candidate, buffer, 256, hidInputReportCallback, Unmanaged.passUnretained(self).toOpaque()
        )
        IOHIDDeviceScheduleWithRunLoop(candidate, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)

        device = candidate
        reportBuffer = buffer
        isConnected = true
        let desc = HIDDeviceDescriptor(
            vendorID: propertyInt(candidate, kIOHIDVendorIDKey),
            productID: propertyInt(candidate, kIOHIDProductIDKey),
            productName: propertyString(candidate, kIOHIDProductKey)
        )
        descriptor = desc
        print("[HID] opened \(desc.productName) \(String(format: "%04X:%04X", desc.vendorID, desc.productID))")
        onOpened?(desc)
    }

    public func closeCurrentDevice(notify: Bool = true) {
        if let pending {
            self.pending = nil
            pending.continuation.resume(throwing: HIDError.disconnected)
        }
        trackingGeneration &+= 1
        trackingRearmTask?.cancel()
        trackingRearmTask = nil
        trackingRunning = false
        trackingWanted = false
        let hadDevice = device != nil
        if let device {
            IOHIDDeviceUnscheduleFromRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
            IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        device = nil
        reportBuffer?.deallocate()
        reportBuffer = nil
        isConnected = false
        descriptor = nil
        if hadDevice && notify {
            print("[HID] closed")
            onClosed?()
        }
    }

    // MARK: Input reports

    fileprivate func handleInputReport(_ raw: [UInt8]) {
        var bytes = raw
        if bytes.first == Packets.reportID { bytes.removeFirst() }
        if let chunk = KeyTracking.parse(bytes) {
            handleKeyTrackingChunk(chunk)
            return
        }
        guard let pending, bytes.first == pending.expect else { return }
        self.pending = nil
        pending.continuation.resume(returning: bytes)
    }

    fileprivate func handleBootloaderReport(_ raw: [UInt8]) {
        bootResponse = BootloaderProtocol.normalizeResponse(raw)
    }

    // MARK: Live key tracking

    /// Starts/stops the live key-depth stream (`0xB6 03 01` / `0xB6 03 00`). The firmware emits
    /// one 3-report cycle per enable, so each finished cycle re-arms the stream after ~20 ms.
    public func setKeyTrackingEnabled(_ enabled: Bool) {
        if enabled {
            guard device != nil else { return }
            trackingWanted = true
            if trackingOperationDepth == 0 { startTrackingStream() }
        } else {
            guard trackingWanted || trackingRunning || trackingRearmTask != nil || trackingWatchdogTask != nil else { return }
            trackingWanted = false
            stopTrackingStream(sendStop: true)
        }
    }

    /// Called by `DeviceSession` around every request so tracking re-arm packets or inbound
    /// reports can never be mistaken for an ACK of an active configuration request.
    func suspendKeyTracking() {
        trackingOperationDepth += 1
        if trackingOperationDepth == 1 { stopTrackingStream(sendStop: true) }
    }

    func resumeKeyTracking() {
        trackingOperationDepth = max(0, trackingOperationDepth - 1)
        if trackingOperationDepth == 0, trackingWanted, device != nil, !isFlashing {
            startTrackingStream()
        }
    }

    private func startTrackingStream() {
        guard device != nil, !isFlashing, !trackingRunning else { return }
        trackingGeneration &+= 1
        trackingRetryDelay = 150_000_000
        sendTrackingStart()
    }

    /// Sends `0xB6 03 01` and arms a watchdog: if a lighting/configuration packet interrupts
    /// the 3-report cycle before chunk 2 arrives, the stream would otherwise stay dead because
    /// the firmware only sends a cycle per explicit start. The watchdog re-sends the start
    /// packet until a full cycle completes, and `scheduleTrackingRearm` takes over after it.
    private func sendTrackingStart() {
        guard device != nil, !isFlashing else { return }
        do {
            try rawSend(Packets.trackingStart())
            trackingRunning = true
            trackingRetryDelay = 150_000_000
            scheduleTrackingWatchdog()
        } catch {
            trackingRunning = false
            scheduleTrackingRetry()
        }
    }

    /// Retries `0xB6 03 01` after a transient failure (e.g. `kIOReturnNotPermitted` while Secure
    /// Event Input is active) until the stream starts, tracking is stopped or the device closes.
    /// The delay backs off exponentially (150 ms → 300 → 600 → 1000 ms) to keep kernel-log noise
    /// low while the refusal lasts.
    private func scheduleTrackingRetry() {
        trackingWatchdogTask?.cancel()
        let generation = trackingGeneration
        let delay = trackingRetryDelay
        trackingRetryDelay = min(delay * 2, 1_000_000_000)
        trackingWatchdogTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: delay)
            guard !Task.isCancelled, let self,
                  self.trackingWanted, !self.trackingRunning,
                  self.trackingOperationDepth == 0,
                  self.trackingGeneration == generation,
                  self.device != nil, !self.isFlashing else { return }
            self.sendTrackingStart()
        }
    }

    private func scheduleTrackingWatchdog() {
        trackingWatchdogTask?.cancel()
        let generation = trackingGeneration
        let cycle = trackingCycleCount
        trackingWatchdogTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 35_000_000)
            guard !Task.isCancelled, let self,
                  self.trackingWanted, self.trackingRunning,
                  self.trackingOperationDepth == 0,
                  self.trackingGeneration == generation,
                  self.device != nil, !self.isFlashing else { return }
            if self.trackingCycleCount == cycle {
                self.sendTrackingStart()
            }
        }
    }

    private func stopTrackingStream(sendStop: Bool) {
        trackingGeneration &+= 1
        trackingRearmTask?.cancel()
        trackingRearmTask = nil
        trackingWatchdogTask?.cancel()
        trackingWatchdogTask = nil
        let wasRunning = trackingRunning
        trackingRunning = false
        if sendStop, wasRunning, device != nil {
            try? rawSend(Packets.trackingStop())
        }
    }

    private func handleKeyTrackingChunk(_ chunk: KeyTrackingChunk) {
        guard trackingRunning else { return }
        onKeyTrackingChunk?(chunk)
        if chunk.chunkIndex == KeyTracking.lastChunkIndex {
            trackingCycleCount &+= 1
            scheduleTrackingRearm()
        }
    }

    private func scheduleTrackingRearm() {
        trackingRearmTask?.cancel()
        trackingWatchdogTask?.cancel()
        let generation = trackingGeneration
        trackingRearmTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 20_000_000)
            guard !Task.isCancelled, let self,
                  self.trackingWanted, self.trackingRunning,
                  self.trackingOperationDepth == 0,
                  self.trackingGeneration == generation,
                  self.device != nil, !self.isFlashing else { return }
            self.sendTrackingStart()
        }
    }

    // MARK: Requests

    public func identify() async throws -> DeviceSpecs {
        guard device != nil else { throw HIDError.notOpen }
        let response = try await request(Packets.identityRequest(), expect: 0xA0, timeout: 2.0)
        guard let specs = DeviceSpecs(report: response) else {
            throw HIDError.transport(KitL10n.t("некорректный ответ identity", "invalid identity response"))
        }
        return specs
    }

    public func request(_ packet: [UInt8], expect: UInt8, timeout: TimeInterval = 0.8) async throws -> [UInt8] {
        guard device != nil else { throw HIDError.notOpen }
        guard pending == nil else { throw HIDError.busy }
        let id = UUID()
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[UInt8], Error>) in
            pending = HIDPending(id: id, expect: expect, continuation: continuation)
            do {
                try rawSend(packet)
            } catch {
                pending = nil
                continuation.resume(throwing: error)
                return
            }
            Task { @MainActor [weak self] in
                let nanos = UInt64((max(0.01, timeout) * 1_000_000_000).rounded())
                try? await Task.sleep(nanoseconds: nanos)
                guard let self, let current = self.pending, current.id == id else { return }
                self.pending = nil
                current.continuation.resume(throwing: HIDError.timeout(String(format: "0x%02X", expect)))
            }
        }
    }

    public func sendNoAck(_ packet: [UInt8]) throws {
        guard device != nil else { throw HIDError.notOpen }
        try rawSend(packet)
    }

    private func rawSend(_ packet: [UInt8]) throws {
        guard let device else { throw HIDError.notOpen }
        var report = [UInt8](repeating: 0, count: 64)
        report[0] = Packets.reportID
        for (index, byte) in packet.prefix(63).enumerated() {
            report[index + 1] = byte
        }
        // The A75 vendor output report is 64 bytes including the leading report ID on macOS.
        let result = IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(Packets.reportID), report, report.count)
        guard result == kIOReturnSuccess else {
            throw HIDError.setReportFailure(result)
        }
    }

    // MARK: Firmware flash stream

    /// Official Windows-updater flow: A5 01 enter bootloader → 352D:1101 RYMicro bootloader →
    /// getv (×2) → erase 0x31 (+ ARM stub) → 232 × 512-byte writes 0x32 → final 0x33.
    public func flash(image: Data, fileName: String, progress: @escaping @MainActor (Double) -> Void) async throws {
        guard device != nil else { throw HIDError.notOpen }
        guard pending == nil else { throw HIDError.busy }
        let validated = try BootloaderProtocol.validateImage(image, fileName: fileName)
        debugLog("start image=\(fileName) bytes=\(image.count) chipID=0x\(String(format: "%04X", validated.chipID)) tag=0x\(String(format: "%08X", validated.tag))")
        isFlashing = true
        do {
            try await sendEnterBootloader()
            debugLog("sent A5 01 (0xFF padding), closing app interface")
            closeCurrentDevice(notify: true)
            let boot = try await waitForBootloader(timeout: BootloaderProtocol.bootTimeout)
            debugLog("bootloader found vid=\(propertyInt(boot, kIOHIDVendorIDKey)) pid=\(propertyInt(boot, kIOHIDProductIDKey)) name=\(propertyString(boot, kIOHIDProductKey))")
            try await runBootloaderFlash(image: image, validated: validated, boot: boot, progress: progress)
            closeBootloader()
            isFlashing = false
            await progress(1.0)
        } catch {
            debugLog("flash error: \(error.localizedDescription)")
            closeBootloader()
            isFlashing = false
            throw error
        }
    }

    /// Recovery path when the keyboard is already in its RYMicro bootloader (352D:1101).
    public func recoverFlash(image: Data, fileName: String, progress: @escaping @MainActor (Double) -> Void) async throws {
        let validated = try BootloaderProtocol.validateImage(image, fileName: fileName)
        debugLog("recover image=\(fileName) bytes=\(image.count) chipID=0x\(String(format: "%04X", validated.chipID))")
        isFlashing = true
        do {
            let boot = try await waitForBootloader(timeout: 5)
            debugLog("bootloader present vid=\(propertyInt(boot, kIOHIDVendorIDKey)) pid=\(propertyInt(boot, kIOHIDProductIDKey)) name=\(propertyString(boot, kIOHIDProductKey))")
            try await runBootloaderFlash(image: image, validated: validated, boot: boot, progress: progress)
            closeBootloader()
            isFlashing = false
            await progress(1.0)
        } catch {
            debugLog("recover error: \(error.localizedDescription)")
            closeBootloader()
            isFlashing = false
            throw error
        }
    }

    private func runBootloaderFlash(
        image: Data,
        validated: (tag: UInt32, chipID: UInt16),
        boot: IOHIDDevice,
        progress: @escaping @MainActor (Double) -> Void
    ) async throws {
        // Official updater settles for 1000 ms after the boot device appears (USB).
        try await Task.sleep(nanoseconds: UInt64(BootloaderProtocol.settleDelay * 1_000_000_000))
        try openBootloader(boot)
        debugLog("bootloader opened")
        // getv twice, like the DLL; the second reply drives the flash.
        var info: BootloaderInfo?
        for _ in 0..<2 {
            bootResponse = nil
            try sendBootCommand(BootloaderProtocol.getvCommand())
            guard let response = await readBootResponse(timeout: BootloaderProtocol.ackTimeout) else {
                throw HIDError.timeout("bootloader getv")
            }
            info = try BootloaderProtocol.parseGetv(response)
            debugLog("getv response=\(response.prefix(32).map { String(format: "%02x", $0) }.joined(separator: " ")) chipLo=0x\(String(format: "%04X", info!.chipLo)) chipHi=0x\(String(format: "%04X", info!.chipHi)) flag=\(info!.flag)")
        }
        guard let info else { throw BootloaderFlashError.getvInvalid(KitL10n.t("нет ответа", "no response")) }
        try BootloaderProtocol.checkFlashGuard(info: info, chipID: validated.chipID)
        let flag = info.flag
        let appStart = BootloaderProtocol.appStartDefault
        let ackTimeout = BootloaderProtocol.ackTimeout

        await progress(0.01)
        let erase = BootloaderProtocol.eraseCommand(
            data: image, chipID: validated.chipID, chipLo: info.chipLo, flag: flag, appStart: appStart
        )
        try await sendBootCommandWithAck(erase, flag: flag, timeout: ackTimeout)
        debugLog("erase acked")

        let writes = BootloaderProtocol.writeCommands(data: image, flag: flag, appStart: appStart)
        let totalSteps = Double(max(1, writes.count + 1))
        for (index, command) in writes.enumerated() {
            try Task.checkCancellation()
            try await sendBootCommandWithAck(command, flag: flag, timeout: ackTimeout)
            if index == 0 || index == writes.count - 1 || (index + 1) % 50 == 0 {
                debugLog("write chunk \(index + 1)/\(writes.count) acked")
            }
            await progress(0.01 + 0.97 * Double(index + 1) / totalSteps)
        }

        let final = BootloaderProtocol.finalCommand(
            data: image, chunkIndex: writes.count + 1, flag: flag, appStart: appStart
        )
        try await sendBootCommandWithAck(final, flag: flag, timeout: ackTimeout)
        debugLog("final acked, bootloader rebooting")
    }

    private func sendEnterBootloader() async throws {
        guard let device else { throw HIDError.notOpen }
        // The official DLL pads application-interface writes with 0xFF (0x10002f90).
        let report = BootloaderProtocol.enterBootloaderReport()
        var lastError: Error?
        for attempt in 0..<3 {
            let result = report.withUnsafeBufferPointer { pointer in
                IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(Packets.reportID), pointer.baseAddress!, report.count)
            }
            debugLog("A5 attempt \(attempt + 1) result=\(result)")
            if result == kIOReturnSuccess {
                lastError = nil
                break
            }
            lastError = HIDError.transport("A5 SetReport \(result)")
            if attempt < 2 { try? await Task.sleep(nanoseconds: 100_000_000) }
        }
        if let lastError { throw lastError }
        // Give the firmware a moment to emit the USB disconnect before we close the handle.
        try? await Task.sleep(nanoseconds: 100_000_000)
    }

    private func waitForBootloader(timeout: TimeInterval) async throws -> IOHIDDevice {
        // A dedicated, scheduled manager is required: the main HIDController manager only
        // enumerates application devices and is not scheduled for hot-plug updates.
        if bootManager == nil {
            let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
            let matching: [String: Any] = [
                kIOHIDVendorIDKey as String: BootloaderProtocol.bootVendorID,
                kIOHIDProductIDKey as String: BootloaderProtocol.bootProductID,
            ]
            IOHIDManagerSetDeviceMatching(mgr, matching as CFDictionary)
            let openResult = IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
            guard openResult == kIOReturnSuccess else {
                throw HIDError.transport(KitL10n.t("не удалось открыть менеджер загрузчика (\(openResult))", "failed to open bootloader manager (\(openResult))"))
            }
            IOHIDManagerScheduleWithRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
            bootManager = mgr
        }
        let deadline = Date().addingTimeInterval(timeout)
        var lastLog = Date.distantPast
        while Date() < deadline {
            if let mgr = bootManager, let set = IOHIDManagerCopyDevices(mgr) {
                let devices = (set as NSSet).allObjects as! [IOHIDDevice]
                if let boot = devices.first(where: { candidate in
                    let vid = propertyInt(candidate, kIOHIDVendorIDKey)
                    let pid = propertyInt(candidate, kIOHIDProductIDKey)
                    return BootloaderProtocol.isBootloader(vendorID: vid, productID: pid)
                }) {
                    return boot
                }
            }
            if Date().timeIntervalSince(lastLog) > 1.5 {
                lastLog = Date()
                debugLog("waiting for bootloader 352D:1101...")
            }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        throw HIDError.timeout(KitL10n.t("загрузчик 352D:1101 не появился", "bootloader 352D:1101 did not appear"))
    }

    private func openBootloader(_ candidate: IOHIDDevice) throws {
        let result = IOHIDDeviceOpen(candidate, IOOptionBits(kIOHIDOptionsTypeNone))
        guard result == kIOReturnSuccess else {
            throw HIDError.transport(KitL10n.t("не удалось открыть загрузчик (\(result))", "failed to open bootloader (\(result))"))
        }
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 256)
        buffer.initialize(repeating: 0, count: 256)
        IOHIDDeviceRegisterInputReportCallback(
            candidate, buffer, 256, bootInputReportCallback, Unmanaged.passUnretained(self).toOpaque()
        )
        IOHIDDeviceScheduleWithRunLoop(candidate, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        bootDevice = candidate
        bootBuffer = buffer
        bootResponse = nil
    }

    private func closeBootloader() {
        if let bootDevice {
            IOHIDDeviceUnscheduleFromRunLoop(bootDevice, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
            IOHIDDeviceClose(bootDevice, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        bootDevice = nil
        bootBuffer?.deallocate()
        bootBuffer = nil
        bootResponse = nil
        if let bootManager {
            IOHIDManagerUnscheduleFromRunLoop(bootManager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
            IOHIDManagerClose(bootManager, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        bootManager = nil
    }

    private func sendBootCommand(_ command: [UInt8]) throws {
        guard let bootDevice else { throw HIDError.notOpen }
        for frame in BootloaderProtocol.bootFrames(for: command) {
            // The bootloader has a single 64-byte report with report ID 0: macOS expects the
            // 64 payload bytes without the leading report-ID byte used by Windows HidD.
            let payload = Array(frame.dropFirst())
            let result = payload.withUnsafeBufferPointer { pointer in
                IOHIDDeviceSetReport(bootDevice, kIOHIDReportTypeOutput, 0, pointer.baseAddress!, payload.count)
            }
            guard result == kIOReturnSuccess else {
                throw HIDError.transport(KitL10n.t("ошибка записи в загрузчик (\(result))", "bootloader write error (\(result))"))
            }
        }
    }

    private func readBootResponse(timeout: TimeInterval) async -> [UInt8]? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let response = bootResponse {
                bootResponse = nil
                return response
            }
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
        if let response = bootResponse {
            bootResponse = nil
            return response
        }
        return nil
    }

    private func sendBootCommandWithAck(_ command: [UInt8], flag: Int, timeout: TimeInterval) async throws {
        guard let opcode = command.first else { throw HIDError.transport(KitL10n.t("пустая команда загрузчику", "empty bootloader command")) }
        for attempt in 0..<3 {
            bootResponse = nil
            try sendBootCommand(command)
            if let response = await readBootResponse(timeout: timeout) {
                if BootloaderProtocol.validateAck(response, opcode: opcode, flag: flag) { return }
                throw BootloaderFlashError.badAck(opcode: opcode, got: Array(response.prefix(12)))
            }
            if attempt < 2 { continue }
        }
        throw HIDError.timeout(String(format: KitL10n.t("ответ загрузчика 0x%02X", "bootloader response 0x%02X"), opcode))
    }

    // MARK: Properties

    private func notifyPermissionDenied() {
        guard !permissionDeniedNotified else { return }
        permissionDeniedNotified = true
        onPermissionDenied?()
    }

    private func debugLog(_ text: String) {
        if let data = "[FLASH] \(text)\n".data(using: .utf8) {
            FileHandle.standardError.write(data)
        }
    }

    private func propertyInt(_ device: IOHIDDevice, _ key: String) -> Int {
        (IOHIDDeviceGetProperty(device, key as CFString) as? NSNumber)?.intValue ?? -1
    }

    private func propertyString(_ device: IOHIDDevice, _ key: String) -> String {
        (IOHIDDeviceGetProperty(device, key as CFString) as? String) ?? "DrunkDeer"
    }
}
