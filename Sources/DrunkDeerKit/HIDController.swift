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
    case timeout(String)
    case transport(String)

    public var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Нет разрешения на доступ к HID-устройству (Мониторинг ввода)"
        case .deviceNotFound:
            return "Клавиатура не найдена"
        case .notOpen:
            return "Клавиатура не открыта"
        case .disconnected:
            return "Клавиатура отключена"
        case .busy:
            return "Предыдущая команда ещё выполняется"
        case .timeout(let what):
            return "Клавиатура не ответила (\(what))"
        case .transport(let detail):
            return "Ошибка HID-обмена: \(detail)"
        }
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
    private var trackingOperationDepth = 0
    private var trackingRearmTask: Task<Void, Never>?
    private var trackingGeneration = 0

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
        closeCurrentDevice(notify: true)
        if let manager, managerOpened {
            IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        managerOpened = false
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

    // MARK: Live key tracking

    /// Starts/stops the live key-depth stream (`0xB6 03 01` / `0xB6 03 00`). The firmware emits
    /// one 3-report cycle per enable, so each finished cycle re-arms the stream after ~20 ms.
    public func setKeyTrackingEnabled(_ enabled: Bool) {
        if enabled {
            guard device != nil else { return }
            trackingWanted = true
            if trackingOperationDepth == 0 { startTrackingStream() }
        } else {
            guard trackingWanted || trackingRunning || trackingRearmTask != nil else { return }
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
        do {
            try rawSend(Packets.trackingStart())
            trackingRunning = true
        } catch {
            trackingRunning = false
        }
    }

    private func stopTrackingStream(sendStop: Bool) {
        trackingGeneration &+= 1
        trackingRearmTask?.cancel()
        trackingRearmTask = nil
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
            scheduleTrackingRearm()
        }
    }

    private func scheduleTrackingRearm() {
        trackingRearmTask?.cancel()
        let generation = trackingGeneration
        trackingRearmTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 20_000_000)
            guard !Task.isCancelled, let self,
                  self.trackingWanted, self.trackingRunning,
                  self.trackingOperationDepth == 0,
                  self.trackingGeneration == generation,
                  self.device != nil, !self.isFlashing else { return }
            try? self.rawSend(Packets.trackingStart())
        }
    }

    // MARK: Requests

    public func identify() async throws -> DeviceSpecs {
        guard device != nil else { throw HIDError.notOpen }
        let response = try await request(Packets.identityRequest(), expect: 0xA0, timeout: 2.0)
        guard let specs = DeviceSpecs(report: response) else {
            throw HIDError.transport("некорректный ответ identity")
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
            throw HIDError.transport("SetReport \(result)")
        }
    }

    // MARK: Firmware flash stream

    public func flash(image: Data, progress: @escaping @MainActor (Double) -> Void) async throws {
        guard device != nil else { throw HIDError.notOpen }
        guard pending == nil else { throw HIDError.busy }
        let plan = FlashPlan(image: image)
        isFlashing = true
        do {
            try sendNoAck(plan.start)
            try await Task.sleep(nanoseconds: 200_000_000)
            let total = Double(max(1, plan.chunkCount))
            for (index, packet) in plan.dataPackets.enumerated() {
                try Task.checkCancellation()
                try sendNoAck(packet)
                await progress(Double(index + 1) / total)
                try await Task.sleep(nanoseconds: 50_000_000)
            }
            try sendNoAck(plan.end)
            try await Task.sleep(nanoseconds: 2_000_000_000)
            await progress(1.0)
            closeCurrentDevice(notify: true)
            isFlashing = false
        } catch {
            closeCurrentDevice(notify: true)
            isFlashing = false
            throw error
        }
    }

    // MARK: Properties

    private func notifyPermissionDenied() {
        guard !permissionDeniedNotified else { return }
        permissionDeniedNotified = true
        onPermissionDenied?()
    }

    private func propertyInt(_ device: IOHIDDevice, _ key: String) -> Int {
        (IOHIDDeviceGetProperty(device, key as CFString) as? NSNumber)?.intValue ?? -1
    }

    private func propertyString(_ device: IOHIDDevice, _ key: String) -> String {
        (IOHIDDeviceGetProperty(device, key as CFString) as? String) ?? "DrunkDeer"
    }
}
