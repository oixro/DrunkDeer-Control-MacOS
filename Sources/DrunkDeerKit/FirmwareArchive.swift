import Foundation
import CryptoKit

public enum FirmwareError: LocalizedError, Equatable {
    case extractionFailed(String)
    case configMissing
    case noMatchingImage(String)
    case imageMissing(String)

    public var errorDescription: String? {
        switch self {
        case .extractionFailed(let reason):
            return "Не удалось распаковать архив: \(reason)"
        case .configMissing:
            return "В архиве не найден config/config.ini"
        case .noMatchingImage(let detail):
            return detail.isEmpty ? "В архиве нет совместимого образа прошивки" : "В архиве нет совместимого образа: \(detail)"
        case .imageMissing(let name):
            return "Не найден файл образа: \(name)"
        }
    }
}

public struct DeviceMatch: Equatable, Sendable {
    public let vendorID: Int
    public let productID: Int
    public let identity: TypeTriple

    public init(vendorID: Int, productID: Int, identity: TypeTriple) {
        self.vendorID = vendorID
        self.productID = productID
        self.identity = identity
    }
}

public struct FirmwareImage: Equatable, Sendable {
    public let folder: String
    public let version: FirmwareVersion
    public let fileName: String
    public let data: Data
    public let sha256: String

    public init(folder: String, version: FirmwareVersion, fileName: String, data: Data, sha256: String) {
        self.folder = folder
        self.version = version
        self.fileName = fileName
        self.data = data
        self.sha256 = sha256
    }
}

public struct FirmwareEvaluation: Equatable, Sendable {
    public let sourceName: String
    public let sourcePath: String?
    public let sourceIsOnline: Bool
    public let packageVersion: String?
    public let compatible: FirmwareImage
    public let siblings: [FirmwareImage]

    public init(
        sourceName: String,
        sourcePath: String?,
        sourceIsOnline: Bool,
        packageVersion: String?,
        compatible: FirmwareImage,
        siblings: [FirmwareImage]
    ) {
        self.sourceName = sourceName
        self.sourcePath = sourcePath
        self.sourceIsOnline = sourceIsOnline
        self.packageVersion = packageVersion
        self.compatible = compatible
        self.siblings = siblings
    }
}

public enum FirmwareArchive {
    // MARK: INI

    public static func parseINI(_ text: String) -> [String: [String: String]] {
        var result: [String: [String: String]] = [:]
        var section: String?
        let cleaned = text.replacingOccurrences(of: "\u{FEFF}", with: "")
        for rawLine in cleaned.components(separatedBy: .newlines) {
            var line = rawLine
            if let semicolon = line.firstIndex(of: ";") {
                line = String(line[..<semicolon])
            }
            line = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty { continue }
            if line.hasPrefix("["), line.hasSuffix("]") {
                section = String(line.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
                continue
            }
            guard let section, let equals = line.firstIndex(of: "=") else { continue }
            let key = line[..<equals].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: equals)...].trimmingCharacters(in: .whitespaces)
            if key.isEmpty { continue }
            result[section, default: [:]][key] = value
        }
        return result
    }

    // MARK: Version strings

    public static func packageVersion(fromName name: String) -> String? {
        var base = (name as NSString).lastPathComponent
        if let query = base.firstIndex(of: "?") { base = String(base[..<query]) }
        let lower = base.lowercased()
        if lower.hasSuffix(".zip") {
            base = String(base.dropLast(4))
        } else if lower.hasSuffix(".7z") {
            base = String(base.dropLast(3))
        }
        let pattern = "(?i)DrunkdeerUpdaterV(\\d+(?:\\.\\d+)+)"
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: base, range: NSRange(base.startIndex..., in: base)),
              let range = Range(match.range(at: 1), in: base) else { return nil }
        return String(base[range])
    }

    public static func comparePackageVersions(_ lhs: String, _ rhs: String) -> ComparisonResult {
        let a = lhs.split(separator: ".").map { Int($0) ?? 0 }
        let b = rhs.split(separator: ".").map { Int($0) ?? 0 }
        for index in 0..<max(a.count, b.count) {
            let x = index < a.count ? a[index] : 0
            let y = index < b.count ? b[index] : 0
            if x < y { return .orderedAscending }
            if x > y { return .orderedDescending }
        }
        return .orderedSame
    }

    // MARK: Candidate discovery

    public static func archiveCandidates(downloadsDir: URL, selectedArchive: String?) -> [URL] {
        let fm = FileManager.default
        var result: [URL] = []
        if let selectedArchive {
            let expanded = (selectedArchive as NSString).expandingTildeInPath
            let url = URL(fileURLWithPath: expanded).standardizedFileURL
            if fm.fileExists(atPath: url.path) {
                result.append(url)
            }
        }
        let selectedPath = result.first?.path
        let keys: [URLResourceKey] = [.isRegularFileKey, .contentModificationDateKey]
        let contents = (try? fm.contentsOfDirectory(at: downloadsDir, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
        let pattern = "(?i)^drunkdeerupdaterv\\d+(?:\\.\\d+)*\\.(7z|zip)$"
        let regex = try? NSRegularExpression(pattern: pattern)
        let found = contents.filter { url in
            let name = url.lastPathComponent
            let full = NSRange(name.startIndex..., in: name)
            guard regex?.firstMatch(in: name, range: full) != nil else { return false }
            let isFile = (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) ?? false
            return isFile && url.standardizedFileURL.path != selectedPath
        }
        let sorted = found.sorted { lhs, rhs in
            let lv = packageVersion(fromName: lhs.lastPathComponent)
            let rv = packageVersion(fromName: rhs.lastPathComponent)
            switch (lv, rv) {
            case let (l?, r?):
                let cmp = comparePackageVersions(l, r)
                if cmp != .orderedSame { return cmp == .orderedDescending }
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            default:
                break
            }
            let ld = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let rd = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            if ld != rd { return ld > rd }
            return lhs.lastPathComponent.localizedStandardCompare(rhs.lastPathComponent) == .orderedAscending
        }
        return result + sorted
    }

    // MARK: Evaluation

    public static func evaluateLocal(sourceURL: URL, match: DeviceMatch) throws -> FirmwareEvaluation {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: sourceURL.path, isDirectory: &isDir) else {
            throw FirmwareError.extractionFailed("источник не найден: \(sourceURL.path)")
        }
        let sourceName = sourceURL.lastPathComponent
        if isDir.boolValue {
            guard let root = findConfigRoot(in: sourceURL) else { throw FirmwareError.configMissing }
            let pkg = packageVersion(fromName: sourceName) ?? packageVersion(fromName: root.lastPathComponent)
            return try evaluateFolder(root: root, match: match, sourceName: sourceName, sourcePath: sourceURL.path, sourceIsOnline: false, packageVersion: pkg)
        }

        let temp = fm.temporaryDirectory.appendingPathComponent("DrunkDeerMenu-extract-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }
        try extract(archive: sourceURL, to: temp)
        guard let root = findConfigRoot(in: temp) else { throw FirmwareError.configMissing }
        return try evaluateFolder(
            root: root, match: match, sourceName: sourceName, sourcePath: sourceURL.path,
            sourceIsOnline: false, packageVersion: packageVersion(fromName: sourceName)
        )
    }

    public static func evaluateArchive(archiveURL: URL, match: DeviceMatch) throws -> FirmwareEvaluation {
        let fm = FileManager.default
        guard fm.fileExists(atPath: archiveURL.path) else {
            throw FirmwareError.extractionFailed("архив не найден: \(archiveURL.path)")
        }
        let temp = fm.temporaryDirectory.appendingPathComponent("DrunkDeerMenu-extract-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }
        try extract(archive: archiveURL, to: temp)
        guard let root = findConfigRoot(in: temp) else { throw FirmwareError.configMissing }
        return try evaluateFolder(
            root: root, match: match, sourceName: archiveURL.lastPathComponent, sourcePath: archiveURL.path,
            sourceIsOnline: false, packageVersion: packageVersion(fromName: archiveURL.lastPathComponent)
        )
    }

    private static func extract(archive: URL, to destination: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        process.arguments = ["-xf", archive.path, "-C", destination.path]
        let errPipe = Pipe()
        process.standardError = errPipe
        process.standardOutput = Pipe()
        do {
            try process.run()
        } catch {
            throw FirmwareError.extractionFailed(error.localizedDescription)
        }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let data = errPipe.fileHandleForReading.readDataToEndOfFile()
            let message = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw FirmwareError.extractionFailed(message.isEmpty ? "tar завершился с кодом \(process.terminationStatus)" : message)
        }
    }

    private static func findConfigRoot(in directory: URL) -> URL? {
        let fm = FileManager.default
        let direct = directory.appendingPathComponent("config/config.ini")
        if fm.fileExists(atPath: direct.path) { return directory }
        let children = (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
        let dirs = children.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false }
        for child in dirs.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            if fm.fileExists(atPath: child.appendingPathComponent("config/config.ini").path) { return child }
        }
        for child in dirs.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            let grandChildren = (try? fm.contentsOfDirectory(at: child, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
            for grand in grandChildren where (try? grand.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false {
                if fm.fileExists(atPath: grand.appendingPathComponent("config/config.ini").path) { return grand }
            }
        }
        return nil
    }

    private static func evaluateFolder(
        root: URL, match: DeviceMatch, sourceName: String, sourcePath: String?,
        sourceIsOnline: Bool, packageVersion: String?
    ) throws -> FirmwareEvaluation {
        let configURL = root.appendingPathComponent("config/config.ini")
        guard let text = try? String(contentsOf: configURL, encoding: .utf8) else { throw FirmwareError.configMissing }
        let parsed = parseINI(text)

        struct Entry {
            let section: String
            let sortKey: (Int, String)
            let vendorID: Int
            let productID: Int
            let version: UInt16
            let identity: TypeTriple
            let folder: String
        }

        var entries: [Entry] = []
        for (section, values) in parsed where section.uppercased().hasPrefix("DEVICE") {
            guard let vidpid = values["VidAndPid"],
                  let versionText = values["Version"],
                  let identityText = values["Identity"],
                  let folder = values["Folder"],
                  let ids = parseHexList(vidpid), ids.count == 2,
                  let version = parseHexUInt16(versionText),
                  let ident = parseHexList(identityText), ident.count == 3 else { continue }
            let suffix = Int(section.dropFirst("DEVICE".count)) ?? Int.max
            entries.append(Entry(
                section: section, sortKey: (suffix, section),
                vendorID: Int(ids[0]), productID: Int(ids[1]), version: version,
                identity: TypeTriple(UInt8(ident[0] & 0xFF), UInt8(ident[1] & 0xFF), UInt8(ident[2] & 0xFF)),
                folder: folder
            ))
        }
        entries.sort { $0.sortKey < $1.sortKey }

        var compatible: FirmwareImage?
        var siblings: [FirmwareImage] = []
        for entry in entries where entry.identity == match.identity {
            let isExact = entry.vendorID == match.vendorID && entry.productID == match.productID
            if isExact {
                do {
                    compatible = try loadImage(root: root, folder: entry.folder, version: entry.version)
                } catch {
                    throw error
                }
            } else if let image = try? loadImage(root: root, folder: entry.folder, version: entry.version) {
                siblings.append(image)
            }
        }
        guard let compatible else {
            throw FirmwareError.noMatchingImage(String(format: "нет записи для %04X:%04X / %02X %02X %02X", match.vendorID, match.productID, match.identity.b4, match.identity.b5, match.identity.b6))
        }
        return FirmwareEvaluation(
            sourceName: sourceName, sourcePath: sourcePath, sourceIsOnline: sourceIsOnline,
            packageVersion: packageVersion, compatible: compatible, siblings: siblings
        )
    }

    private static func loadImage(root: URL, folder: String, version: UInt16) throws -> FirmwareImage {
        let dir = root.appendingPathComponent(folder, isDirectory: true)
        let configURL = dir.appendingPathComponent("update_config.ini")
        guard let text = try? String(contentsOf: configURL, encoding: .utf8) else {
            throw FirmwareError.imageMissing("\(folder)/update_config.ini")
        }
        let parsed = parseINI(text)
        guard let fileName = parsed["BIN_FILE"]?["upgrade_file"], !fileName.isEmpty else {
            throw FirmwareError.imageMissing("\(folder)/upgrade_file")
        }
        let fileURL = dir.appendingPathComponent(fileName)
        guard let data = try? Data(contentsOf: fileURL) else {
            throw FirmwareError.imageMissing("\(folder)/\(fileName)")
        }
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        return FirmwareImage(folder: folder, version: FirmwareVersion(raw: version), fileName: fileName, data: data, sha256: digest)
    }

    private static func parseHexList(_ text: String) -> [UInt32]? {
        var values: [UInt32] = []
        for part in text.split(separator: ",") {
            let trimmed = part.trimmingCharacters(in: .whitespaces)
            let digits = trimmed.lowercased().hasPrefix("0x") ? String(trimmed.dropFirst(2)) : trimmed
            guard let value = UInt32(digits, radix: 16) else { return nil }
            values.append(value)
        }
        return values.isEmpty ? nil : values
    }

    private static func parseHexUInt16(_ text: String) -> UInt16? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let digits = trimmed.lowercased().hasPrefix("0x") ? String(trimmed.dropFirst(2)) : trimmed
        return UInt16(digits, radix: 16)
    }
}
