import Foundation

public enum DeviceSessionError: LocalizedError, Equatable {
    case notConnected
    case unsupportedModel(String)

    public var errorDescription: String? {
        switch self {
        case .notConnected:
            return "Клавиатура не подключена"
        case .unsupportedModel(let name):
            return "Модель \(name) не поддерживается (нужна DrunkDeer A75 ANSI)"
        }
    }
}

/// Serializes HID writes and wraps the verified command sequences. All calls are main-actor
/// isolated; the internal async mutex makes overlapping UI operations queue up in FIFO order.
@MainActor
public final class DeviceSession {
    private let hid: HIDController
    private var busy = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    public init(hid: HIDController) {
        self.hid = hid
    }

    private func acquire() async {
        if !busy {
            busy = true
            return
        }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            waiters.append(continuation)
        }
    }

    private func release() {
        if waiters.isEmpty {
            busy = false
        } else {
            let next = waiters.removeFirst()
            next.resume()
        }
    }

    private func withDevice<T>(_ body: () async throws -> T) async throws -> T {
        await acquire()
        defer { release() }
        hid.suspendKeyTracking()
        defer { hid.resumeKeyTracking() }
        return try await body()
    }

    /// Live depth display is input-only; configuration writes temporarily suspend it.
    public func setKeyTrackingEnabled(_ enabled: Bool) {
        hid.setKeyTrackingEnabled(enabled)
    }

    private func freshSupported() async throws -> DeviceSpecs {
        guard hid.isConnected else { throw DeviceSessionError.notConnected }
        let fresh = try await hid.identify()
        guard fresh.isSupported else { throw DeviceSessionError.unsupportedModel(fresh.modelName) }
        return fresh
    }

    public func identify() async throws -> DeviceSpecs {
        try await withDevice { try await hid.identify() }
    }

    public func applyKeyPoints(settings: [KeySetting], rtEnabled: Bool) async throws {
        try await withDevice {
            let fresh = try await freshSupported()
            let packets = Packets.keyPointApplySequence(
                settings: settings, precision: fresh.precision, rt: rtEnabled, device: fresh
            )
            for (index, packet) in packets.enumerated() {
                let expect: UInt8 = index == packets.count - 1 ? 0xB5 : 0xB6
                _ = try await hid.request(packet, expect: expect, timeout: 0.8)
            }
        }
    }

    public func setRapidTrigger(enabled: Bool, keySettings: [KeySetting]) async throws {
        try await withDevice {
            let fresh = try await freshSupported()
            if enabled {
                let packets = Packets.keyPointApplySequence(
                    settings: keySettings, precision: fresh.precision, rt: true, device: fresh
                )
                for (index, packet) in packets.enumerated() {
                    let expect: UInt8 = index == packets.count - 1 ? 0xB5 : 0xB6
                    _ = try await hid.request(packet, expect: expect, timeout: 0.8)
                }
            } else {
                let state = fresh.switchState(rapidTrigger: false, lastWin: fresh.lastWin, rdt: fresh.rdt)
                _ = try await hid.request(Packets.commonSwitch(state), expect: 0xB5, timeout: 0.8)
            }
        }
    }

    public func applyRemap(
        overrides: [Int: RemapBinding],
        fn1Overrides: [Int: RemapBinding] = [:],
        fn2Overrides: [Int: RemapBinding] = [:],
        rtEnabled: Bool
    ) async throws {
        try await withDevice {
            let fresh = try await freshSupported()
            let sequence = Packets.remapSequence(
                baseOverrides: overrides,
                fn1Overrides: fn1Overrides,
                fn2Overrides: fn2Overrides,
                rt: rtEnabled,
                device: fresh
            )
            try hid.sendNoAck(sequence.preQuiesce)
            try? await Task.sleep(nanoseconds: 15_000_000)
            do {
                for packet in sequence.remap {
                    _ = try await hid.request(packet, expect: 0xA0, timeout: 0.8)
                }
                if let sentinel = sequence.clearRtpUpper {
                    try hid.sendNoAck(sentinel)
                    try? await Task.sleep(nanoseconds: 15_000_000)
                }
                for packet in sequence.authority {
                    _ = try await hid.request(packet, expect: packet[0], timeout: 0.8)
                }
                _ = try await hid.request(sequence.commonSwitch, expect: 0xB5, timeout: 0.8)
                for packet in sequence.fireAndForget {
                    try hid.sendNoAck(packet)
                }
            } catch {
                // PreQuiesce turned LW/RDT off. If any remap/authority packet failed, restore the
                // device's previous LW/RDT flags best-effort so the keyboard is not left quiesced.
                try? hid.sendNoAck(sequence.commonSwitch)
                throw error
            }
        }
    }

    public func applyLighting(_ lighting: LightingState) async throws {
        try await withDevice {
            guard hid.isConnected else { throw DeviceSessionError.notConnected }
            try hid.sendNoAck(Packets.ledMode(lighting))
        }
    }

    public func flash(image: FirmwareImage, progress: @escaping @MainActor (Double) -> Void) async throws {
        try await withDevice {
            guard hid.isConnected else { throw DeviceSessionError.notConnected }
            try await hid.flash(image: image.data, fileName: image.fileName, progress: progress)
        }
    }
}
