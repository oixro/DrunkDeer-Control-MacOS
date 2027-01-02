import Foundation

public enum DeviceSessionError: LocalizedError, Equatable {
    case notConnected
    case unsupportedModel(String)

    public var errorDescription: String? {
        switch self {
        case .notConnected:
            return KitL10n.t("Клавиатура не подключена", "Keyboard is not connected")
        case .unsupportedModel(let name):
            return KitL10n.t("Модель \(name) не поддерживается (нужна DrunkDeer A75 ANSI)", "Model \(name) is not supported (DrunkDeer A75 ANSI required)")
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

    private func withDevice<T>(suspendTracking: Bool = true, _ body: () async throws -> T) async throws -> T {
        await acquire()
        defer { release() }
        try Task.checkCancellation()
        if suspendTracking { hid.suspendKeyTracking() }
        defer { if suspendTracking { hid.resumeKeyTracking() } }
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

    /// Unified save used by both the Rapid Trigger and Keys tabs: key points + common switch +
    /// all three remap layers (with RDT/Last Win type-4 pair entries and their RTP authority
    /// pairs) + outlier toggles. Mirrors the official web driver's combined save for A75.
    public func applyConfiguration(
        keySettings: [KeySetting],
        rt: Bool,
        rdt: Bool,
        lw: Bool,
        lwReplace: Bool,
        rdtGroups: [RDTGroup],
        lwGroups: [LWGroup],
        baseOverrides: [Int: RemapBinding],
        fn1Overrides: [Int: RemapBinding],
        fn2Overrides: [Int: RemapBinding]
    ) async throws {
        try await withDevice {
            let fresh = try await freshSupported()
            let effectiveRdt = rt && rdt
            let effectiveLw = rt && lw

            let points = Packets.keyPointPackets(settings: keySettings, precision: fresh.precision)
            for packet in points {
                _ = try await hid.request(packet, expect: 0xB6, timeout: 0.8)
            }
            let target = SwitchState(
                rapidTrigger: rt,
                turbo: (effectiveRdt || effectiveLw) ? false : fresh.turbo,
                lastWin: effectiveLw,
                rdt: effectiveRdt,
                rtMatch: fresh.rtMatch
            )
            let sequence = Packets.remapSequence(
                baseOverrides: baseOverrides,
                fn1Overrides: fn1Overrides,
                fn2Overrides: fn2Overrides,
                rt: rt,
                device: fresh,
                rdtGroups: rdtGroups,
                lwGroups: lwGroups,
                rdtEnabled: effectiveRdt,
                lwEnabled: effectiveLw,
                lwReplace: lwReplace,
                turboEnabled: target.turbo
            )
            let needsQuiesce = fresh.lastWin || fresh.rdt
            if needsQuiesce {
                // RDT/Last Win pairs are active: turn them off before rewriting the type-4
                // entries, then re-enable them with the final common switch.
                try hid.sendNoAck(sequence.preQuiesce)
                try? await Task.sleep(nanoseconds: 30_000_000)
            }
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
                // Restore the target state best-effort so the keyboard is not left quiesced.
                try? hid.sendNoAck(sequence.commonSwitch)
                throw error
            }
        }
    }

    /// Sends only the Last Win «Replace full action» outlier toggle (write-only, no ACK).
    public func setLwReplace(_ enabled: Bool) async throws {
        try await withDevice {
            guard hid.isConnected else { throw DeviceSessionError.notConnected }
            try hid.sendNoAck(Packets.lastWinReplace(enabled))
        }
    }

    /// Legacy helper used by `ddctl live-selftest`: apply key points and RT, preserving the
    /// device's current LW/RDT flags.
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

    /// Legacy helper used by `ddctl live-selftest`.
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
                let state = SwitchState(rapidTrigger: false, turbo: fresh.turbo, lastWin: false, rdt: false, rtMatch: fresh.rtMatch)
                _ = try await hid.request(Packets.commonSwitch(state), expect: 0xB5, timeout: 0.8)
            }
        }
    }

    /// Legacy helper used by `ddctl live-selftest`.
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
            if fresh.lastWin || fresh.rdt {
                try hid.sendNoAck(sequence.preQuiesce)
                try? await Task.sleep(nanoseconds: 30_000_000)
            }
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

    public func applyLighting(_ lighting: LightingState, customColors: [Int: String] = [:]) async throws {
        try await withDevice {
            guard hid.isConnected else { throw DeviceSessionError.notConnected }
            let packets: [[UInt8]]
            if lighting.effect == LightingCatalog.customLightingCode {
                // Select custom lighting as the keyboard's mode first, then send the 82 key
                // colours. Without the mode-select packet the keyboard keeps its previously
                // saved preset mode and briefly shows it over the custom frames (the
                // orange/red whole-keyboard flash while the equalizer is running).
                packets = [Packets.customLightingModeSelect(brightness: lighting.brightness)]
                    + Packets.customLightingPackets(colors: customColors, brightness: lighting.brightness)
            } else {
                packets = [Packets.ledMode(lighting)]
            }
            // The keyboard acknowledges every 0xAE lighting report; waiting for the ACK paces
            // the 7 custom-light packets exactly like the official web queue and prevents the
            // device from being flooded (which caused dropped chunks / SetReport errors).
            for packet in packets {
                do {
                    _ = try await hid.request(packet, expect: 0xAE, timeout: 0.5)
                } catch HIDError.timeout {
                    // No ACK — the report was already written; continue with the next packet.
                    continue
                }
            }
        }
    }

    /// Incremental «Своя подсветка» update: only the listed keys change. Each packet is
    /// ACK-paced like `applyLighting`; ACK timeouts are ignored, transport errors propagate.
    /// The live key-tracking stream is suspended around the write and resumed afterwards:
    /// the A75 firmware stops streaming `0xB7` chunks (and may drop the first lighting report)
    /// when lighting packets arrive while tracking is active, so writing with tracking left on
    /// permanently starved live depths and broke Fn + knob brightness detection.
    public func applyCustomLightingChanges(_ changes: [Int: String], brightness: UInt8) async throws {
        try await withDevice {
            guard hid.isConnected else { throw DeviceSessionError.notConnected }
            let packets = Packets.customLightingChangePackets(changes: changes, brightness: brightness)
            for packet in packets {
                do {
                    _ = try await hid.request(packet, expect: 0xAE, timeout: 0.5)
                } catch HIDError.timeout {
                    continue
                }
            }
        }
    }

    public func flash(image: FirmwareImage, progress: @escaping @MainActor (Double) -> Void) async throws {
        try await withDevice {
            guard hid.isConnected else { throw DeviceSessionError.notConnected }
            try await hid.flash(image: image.data, fileName: image.fileName, progress: progress)
        }
    }
}
