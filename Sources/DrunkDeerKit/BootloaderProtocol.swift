import Foundation

public enum BootloaderFlashError: LocalizedError, Equatable {
    case invalidImage(String)
    case checksumMismatch(expected: UInt32, actual: UInt32)
    case getvInvalid(String)
    case flashGuard(String)
    case badAck(opcode: UInt8, got: [UInt8])

    public var errorDescription: String? {
        switch self {
        case .invalidImage(let reason):
            return KitL10n.t("Некорректный образ прошивки: \(reason)", "Invalid firmware image: \(reason)")
        case .checksumMismatch(let expected, let actual):
            return String(format: KitL10n.t("Контрольная сумма образа не совпадает с именем файла (0x%08X ≠ 0x%08X)", "Image checksum does not match the file name (0x%08X ≠ 0x%08X)"), actual, expected)
        case .getvInvalid(let reason):
            return KitL10n.t("Загрузчик не прошёл проверку getv: \(reason)", "Bootloader getv check failed: \(reason)")
        case .flashGuard(let reason):
            return KitL10n.t("Прошивка отклонена загрузчиком: \(reason)", "Firmware rejected by bootloader: \(reason)")
        case .badAck(let opcode, let got):
            let hex = got.prefix(12).map { String(format: "%02x", $0) }.joined(separator: " ")
            return String(format: KitL10n.t("Загрузчик отклонил команду 0x%02X (ответ: %@)", "Bootloader rejected command 0x%02X (reply: %@)"), opcode, hex.isEmpty ? KitL10n.t("нет", "none") : hex)
        }
    }
}

public struct BootloaderInfo: Equatable, Sendable {
    public let kind: UInt16
    public let chipLo: UInt16
    public let chipHi: UInt16
    /// 0 → opcodes 0x31/0x32/0x33 with ack 0x34; 1 → 0x01/0x02/0x03 with ack 0x04.
    public let flag: Int
    public let uid: [UInt8]

    public var chip: UInt32 { (UInt32(chipHi) << 16) | UInt32(chipLo) }
}

/// Byte-exact reimplementation of the official Windows updater's RYMicro bootloader path
/// (`DrunkdeerUpdaterV2.3.4/UsbHid_v1.2.7.dll`), matching the reverse-engineered protocol:
/// enter bootloader (A5 01 on report id 4) → bootloader 352D:1101 → getv → erase 0x31 →
/// 232 × 512-byte writes 0x32 → final 0x33 (checksum of data[0x20:] + local timestamp).
public enum BootloaderProtocol {
    public static let appVendorID = 0x352D
    public static let appProductID = 0x2383
    public static let macVendorID = 0x05AC
    public static let macProductID = 0x024F
    public static let bootVendorID = 0x352D
    public static let bootProductID = 0x1101

    public static let eraseChunkSize = 0x20
    public static let writeChunkSize = 0x200
    public static let eraseOpcode: UInt8 = 0x31
    public static let writeOpcode: UInt8 = 0x32
    public static let finalOpcode: UInt8 = 0x33
    public static let eraseOpcodeAlt: UInt8 = 0x01
    public static let writeOpcodeAlt: UInt8 = 0x02
    public static let finalOpcodeAlt: UInt8 = 0x03
    public static let ackOK: UInt8 = 0x34
    public static let ackOKAlt: UInt8 = 0x04
    public static let appStartDefault: UInt8 = 0xFF
    public static let appdevType: UInt8 = 1
    public static let settleDelay: TimeInterval = 1.0
    public static let ackTimeout: TimeInterval = 1.0
    public static let bootTimeout: TimeInterval = 30.0

    // MARK: Application-side packets

    /// 64-byte application-interface report: report ID 4, `A5 <appdev_type>`, rest 0xFF.
    /// The official DLL (`0x10002f90`) pads application writes with 0xFF; zero padding is
    /// ignored by A75 0.039 and the keyboard never enters the bootloader.
    public static func enterBootloaderReport() -> [UInt8] {
        var report = [UInt8](repeating: 0xFF, count: 64)
        report[0] = Packets.reportID
        report[1] = 0xA5
        report[2] = appdevType
        return report
    }

    public static func isBootloader(vendorID: Int, productID: Int) -> Bool {
        vendorID == bootVendorID && productID == bootProductID
    }

    // MARK: Bootloader packets

    /// 12-byte `getv` command sent as a 65-byte report-id-0 frame.
    public static func getvCommand(programTypeUSB: Bool = true, appdevType: UInt8 = Self.appdevType) -> [UInt8] {
        [
            programTypeUSB ? 0x00 : 0x30, 0x00, 0x00, 0x00, 0x04, 0x00,
            (appdevType & 0x0F) << 4, 0x00,
            0x67, 0x65, 0x74, 0x76, // "getv"
        ]
    }

    /// Splits a bootloader command into 65-byte frames `[0x00] + 64 payload bytes`.
    public static func bootFrames(for command: [UInt8]) -> [[UInt8]] {
        guard !command.isEmpty else { return [] }
        var frames: [[UInt8]] = []
        var offset = 0
        while offset < command.count {
            let end = min(offset + 64, command.count)
            var frame = [UInt8](repeating: 0, count: 65)
            frame[0] = 0x00
            for (index, byte) in command[offset..<end].enumerated() {
                frame[1 + index] = byte
            }
            frames.append(frame)
            offset = end
        }
        return frames
    }

    /// Normalizes an inbound bootloader report to the 64-byte payload (report id stripped).
    public static func normalizeResponse(_ raw: [UInt8]) -> [UInt8] {
        var bytes = raw
        if bytes.count == 65, bytes.first == 0x00 { bytes.removeFirst() }
        if bytes.count > 64 { bytes = Array(bytes.prefix(64)) }
        return bytes
    }

    public static func parseGetv(_ raw: [UInt8]) throws -> BootloaderInfo {
        let resp = normalizeResponse(raw)
        guard resp.count >= 0x18 else {
            throw BootloaderFlashError.getvInvalid(KitL10n.t("короткий ответ (\(resp.count) байт)", "short response (\(resp.count) bytes)"))
        }
        guard (resp[0] | 0x30) == 0x30 else {
            throw BootloaderFlashError.getvInvalid(String(format: KitL10n.t("статус 0x%02X", "status 0x%02X"), resp[0]))
        }
        let kind = UInt16(resp[4]) | (UInt16(resp[5]) << 8)
        guard kind == 0x10 || kind == 0x20 else {
            throw BootloaderFlashError.getvInvalid(String(format: KitL10n.t("тип 0x%04X", "type 0x%04X"), kind))
        }
        let chipLo = (UInt16(resp[0x10]) << 8) | UInt16(resp[0x11])
        let chipHi = (UInt16(resp[0x14]) << 8) | UInt16(resp[0x15])
        let low12 = chipLo & 0x0FFF
        if kind == 0x20, low12 <= 0x123 {
            throw BootloaderFlashError.getvInvalid(String(format: KitL10n.t("тип 0x20 при chip_lo 0x%04X", "type 0x20 with chip_lo 0x%04X"), chipLo))
        }
        if kind == 0x10, low12 > 0x123 {
            throw BootloaderFlashError.getvInvalid(String(format: KitL10n.t("тип 0x10 при chip_lo 0x%04X", "type 0x10 with chip_lo 0x%04X"), chipLo))
        }
        let flag = (resp[0] == 0x30 && low12 > 0x107) ? 0 : 1
        let uid = Array(resp[0x18..<0x28])
        return BootloaderInfo(kind: kind, chipLo: chipLo, chipHi: chipHi, flag: flag, uid: uid)
    }

    public static func validateAck(_ raw: [UInt8], opcode: UInt8, flag: Int) -> Bool {
        let resp = normalizeResponse(raw)
        let expected: UInt8 = flag == 0 ? ackOK : ackOKAlt
        return resp.count >= 9 && resp[0] == opcode && resp[8] == expected
    }

    // MARK: Image validation

    public static func wholeFileChecksum(_ data: Data) -> UInt32 {
        var checksum: UInt32 = 0
        let bytes = [UInt8](data)
        var index = 0
        while index + 4 <= bytes.count {
            checksum ^= UInt32(bytes[index])
                | (UInt32(bytes[index + 1]) << 8)
                | (UInt32(bytes[index + 2]) << 16)
                | (UInt32(bytes[index + 3]) << 24)
            index += 4
        }
        return checksum
    }

    /// Checksum sent in the final command: XOR of LE32 words starting at byte 0x20
    /// (the first 32 bytes travel inside the erase command and are not included).
    public static func deviceChecksum(_ data: Data) -> UInt32 {
        let bytes = [UInt8](data)
        guard bytes.count > eraseChunkSize else { return 0 }
        var checksum: UInt32 = 0
        var index = eraseChunkSize
        while index + 4 <= bytes.count {
            checksum ^= UInt32(bytes[index])
                | (UInt32(bytes[index + 1]) << 8)
                | (UInt32(bytes[index + 2]) << 16)
                | (UInt32(bytes[index + 3]) << 24)
            index += 4
        }
        return checksum
    }

    /// The 8-hex tag before `.enc` in e.g. `usb_hid_app_v1.0.0_E714D38E.enc`.
    public static func imageTag(fromFileName name: String) -> UInt32? {
        let base = (name as NSString).lastPathComponent
        let stem = base.lowercased().hasSuffix(".enc") || base.lowercased().hasSuffix(".bin")
            ? String(base.dropLast(4)) : base
        guard let underscore = stem.lastIndex(of: "_") else { return nil }
        let tag = String(stem[stem.index(after: underscore)...])
        guard tag.count == 8 else { return nil }
        return UInt32(tag, radix: 16)
    }

    /// Chip id from the image filename: `v1.0.0` → `A100` → 0xA100.
    public static func chipID(fromFileName name: String) -> UInt16? {
        let base = (name as NSString).lastPathComponent
        guard base.count >= 19 else { return nil }
        let tail = String(base.suffix(19))
        let version = String(tail.prefix(6))
        guard let first = version.first, first == "v" || first == "V" else { return nil }
        let key = "A" + version.dropFirst().replacingOccurrences(of: ".", with: "")
        return UInt16(key, radix: 16)
    }

    public static func validateImage(_ data: Data, fileName: String) throws -> (tag: UInt32, chipID: UInt16) {
        guard !data.isEmpty else { throw BootloaderFlashError.invalidImage(KitL10n.t("пустой файл", "empty file")) }
        guard let chipID = chipID(fromFileName: fileName) else {
            throw BootloaderFlashError.invalidImage(KitL10n.t("не удалось определить chip id из имени \(fileName)", "could not determine chip id from file name \(fileName)"))
        }
        guard let tag = imageTag(fromFileName: fileName) else {
            throw BootloaderFlashError.invalidImage(KitL10n.t("в имени \(fileName) нет 8-hex контрольной суммы", "file name \(fileName) has no 8-hex checksum"))
        }
        let actual = wholeFileChecksum(data)
        guard actual == tag else {
            throw BootloaderFlashError.checksumMismatch(expected: tag, actual: actual)
        }
        return (tag, chipID)
    }

    public static func checkFlashGuard(info: BootloaderInfo, chipID: UInt16) throws {
        if (chipID & 0x0FFF) > (info.chipHi & 0x0FFF) {
            throw BootloaderFlashError.flashGuard(String(
                format: KitL10n.t("chip id образа 0x%04X новее загрузчика 0x%04X", "image chip id 0x%04X is newer than bootloader 0x%04X"), chipID, info.chipHi
            ))
        }
        let high = info.chipLo & 0xF000
        if high == 0xF000 || high < 0x1000 {
            throw BootloaderFlashError.flashGuard(String(
                format: KitL10n.t("недопустимый chip_lo загрузчика 0x%04X", "invalid bootloader chip_lo 0x%04X"), info.chipLo
            ))
        }
    }

    // MARK: Commands

    /// ARM flash-programming stub from the official Windows DLL (`.data` 0x1aac50 / 0x1aadf0).
    private static let stub19C = Data(hexString:
        "10b5002400f0caf85d490a6901231a430a611a0504e0641c944201d9032010bd" +
        "0b699b07f7d400f0bff8002010bd70b54109c206d20eff2801d9022070bd514b" +
        "8900cb181b6901249440234201d1042070bd4b4a80328d182c65c10148484160" +
        "0221016000f0a6f8296da143296570bdf8b50d464109c306db0eff280fd8002d" +
        "0dd0404a89008a18146901269e40344201d10420f8bdab0703d00120f8bd0220" +
        "f8bd374b8033cf183e650024c001009033482968816000992143416001210160" +
        "00f078f8002803d12d1d641c802cefd3396db1433965f8bd10b529482a494160" +
        "0221016000f066f810bdf8b50546a80701d00120f8bd0024214e01272868b060" +
        "214820437060376000f054f80028f1d12d1d641c802cf1d3f8bd70b51b4900f0" +
        "4ff80546164c00202061194860610b20a06140202062ff2038306062ff212846" +
        "45314843302100f03bf8a062ff2005302063ff201530a0630e49284648433021" +
        "00f02ef8e0630c4928464843302100f027f80349403108600620c860002070bd" +
        "00300140000400108001010040420f0007020000c04b030000f91500"
    )
    private static let stub1B8 = Data(hexString:
        "002067490a6901231a430a611a0504e0401c904201d9032070470b699b07f7d4" +
        "00207047f8b504466609e506ed0eff2c01d90220f8bd00f0bff807460120a840" +
        "5749b20080315618054630655448e10141600221016000f0b5f80446306da843" +
        "3065384600f0b4f82046f8bdfeb507460d467909fa06d20eff2f05d8002d03d0" +
        "a80703d00120febd0220febd012090408a004349029080315618306500f08cf8" +
        "00900024ff013e48296881603946214341600121016000f085f80190002803d1" +
        "2d1d641c802ceed3316d029881433165009800f07df80198febd70b500f06cf8" +
        "04462f482f4941600221016000f06af80546204600f06cf8284670bdf8b50546" +
        "a80701d00120f8bd00f056f800900024234e2868b06023482043706001203060" +
        "00f050f8071e03d12d1d641c802cf0d3009800f04df83846f8bd70b51a4900f0" +
        "4df80546164c00202061184860610b20a06140202062ff2038306062ff212846" +
        "45314843302100f039f8a062ff2005302063ff201530a0630d49284648433021" +
        "00f02cf8e0630b4928464843302100f025f80349403108600620c860002070bd" +
        "003001408001010040420f0007020000c04b030000f91500"
    )

    /// Builds the optional ARM stub exactly like the DLL: size LE32 + table + XOR of table words.
    public static func buildStub(chipLo: UInt16) -> [UInt8]? {
        let low = chipLo & 0x0FFF
        let table: Data
        let size: Int
        if low >= 0x122 {
            table = stub19C
            size = 0x19C
        } else if low >= 0x105 {
            table = stub1B8
            size = 0x1B8
        } else {
            return nil
        }
        guard table.count >= size else { return nil }
        var body = Data()
        appendLE32(UInt32(size), to: &body)
        body.append(table.prefix(size))
        let checksum = xorLE32Words(table.prefix(size))
        appendLE32(checksum, to: &body)
        return [UInt8](body)
    }

    private static func xorLE32Words(_ data: Data) -> UInt32 {
        let bytes = [UInt8](data)
        var checksum: UInt32 = 0
        var index = 0
        while index + 4 <= bytes.count {
            checksum ^= UInt32(bytes[index])
                | (UInt32(bytes[index + 1]) << 8)
                | (UInt32(bytes[index + 2]) << 16)
                | (UInt32(bytes[index + 3]) << 24)
            index += 4
        }
        return checksum
    }

    private static func appendLE32(_ value: UInt32, to data: inout Data) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
        data.append(UInt8((value >> 16) & 0xFF))
        data.append(UInt8((value >> 24) & 0xFF))
    }

    /// 8-byte header + payload: opcode, chunk index, total>>2 LE16, payload length LE16, 1, app_start.
    public static func command(opcode: UInt8, chunkIndex: Int, total: Int, payload: [UInt8], appStart: UInt8 = appStartDefault) -> [UInt8] {
        let shifted = UInt16(truncatingIfNeeded: total >> 2)
        let length = UInt16(truncatingIfNeeded: payload.count)
        var command: [UInt8] = [
            opcode,
            UInt8(truncatingIfNeeded: chunkIndex),
            UInt8(shifted & 0xFF),
            UInt8((shifted >> 8) & 0xFF),
            UInt8(length & 0xFF),
            UInt8((length >> 8) & 0xFF),
            0x01,
            appStart,
        ]
        command.append(contentsOf: payload)
        return command
    }

    public static func eraseCommand(data: Data, chipID: UInt16, chipLo: UInt16, flag: Int, appStart: UInt8 = appStartDefault) -> [UInt8] {
        var payload = le32Bytes(UInt32(data.count)) + le32Bytes(UInt32(chipID))
        let bytes = [UInt8](data)
        var first = Array(bytes.prefix(eraseChunkSize))
        if first.count < eraseChunkSize {
            first.append(contentsOf: [UInt8](repeating: 0, count: eraseChunkSize - first.count))
        }
        payload.append(contentsOf: first)
        if let stub = buildStub(chipLo: chipLo) { payload.append(contentsOf: stub) }
        return command(opcode: flag == 0 ? eraseOpcode : eraseOpcodeAlt, chunkIndex: 0, total: data.count, payload: payload, appStart: appStart)
    }

    private static func le32Bytes(_ value: UInt32) -> [UInt8] {
        [
            UInt8(value & 0xFF),
            UInt8((value >> 8) & 0xFF),
            UInt8((value >> 16) & 0xFF),
            UInt8((value >> 24) & 0xFF),
        ]
    }

    public static func writeCommands(data: Data, flag: Int, appStart: UInt8 = appStartDefault) -> [[UInt8]] {
        let bytes = [UInt8](data)
        var commands: [[UInt8]] = []
        var offset = eraseChunkSize
        var chunkIndex = 1
        while offset < bytes.count {
            let end = min(offset + writeChunkSize, bytes.count)
            let chunk = Array(bytes[offset..<end])
            commands.append(command(
                opcode: flag == 0 ? writeOpcode : writeOpcodeAlt,
                chunkIndex: chunkIndex,
                total: bytes.count,
                payload: chunk,
                appStart: appStart
            ))
            offset = end
            chunkIndex += 1
        }
        return commands
    }

    public static func finalCommand(
        data: Data,
        chunkIndex: Int,
        flag: Int,
        appStart: UInt8 = appStartDefault,
        date: Date = Date(),
        calendar: Calendar = .current
    ) -> [UInt8] {
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let year = UInt16(parts.year ?? 2026)
        let hour = UInt16(parts.hour ?? 0)
        var payload: [UInt8] = []
        var checksumData = Data()
        appendLE32(deviceChecksum(data), to: &checksumData)
        payload.append(contentsOf: checksumData)
        payload.append(UInt8(truncatingIfNeeded: parts.day ?? 1))
        payload.append(UInt8(truncatingIfNeeded: parts.month ?? 1))
        payload.append(UInt8(year & 0xFF))
        payload.append(UInt8((year >> 8) & 0xFF))
        payload.append(UInt8(truncatingIfNeeded: parts.second ?? 0))
        payload.append(UInt8(truncatingIfNeeded: parts.minute ?? 0))
        payload.append(UInt8(hour & 0xFF))
        payload.append(UInt8((hour >> 8) & 0xFF))
        return command(
            opcode: flag == 0 ? finalOpcode : finalOpcodeAlt,
            chunkIndex: chunkIndex,
            total: data.count,
            payload: payload,
            appStart: appStart
        )
    }
}

private extension Data {
    init(hexString: String) {
        var bytes: [UInt8] = []
        var index = hexString.startIndex
        while index < hexString.endIndex {
            let next = hexString.index(index, offsetBy: 2, limitedBy: hexString.endIndex) ?? hexString.endIndex
            if let byte = UInt8(hexString[index..<next], radix: 16) { bytes.append(byte) }
            index = next
        }
        self.init(bytes)
    }
}
