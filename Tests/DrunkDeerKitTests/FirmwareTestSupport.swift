import Foundation
import CryptoKit
@testable import DrunkDeerKit

enum FirmwareFixture {
    static let macMatch = DeviceMatch(vendorID: 0x05AC, productID: 0x024F, identity: TypeTriple(0x0B, 0x04, 0x01))
    static let winMatch = DeviceMatch(vendorID: 0x352D, productID: 0x2383, identity: TypeTriple(0x0B, 0x04, 0x01))

    static func configINI(
        versionWin: UInt16 = 0x0027,
        versionMac: UInt16 = 0x0021,
        identity: String = "0x0b,0x04,0x01",
        includeMac: Bool = true,
        includeWin: Bool = true
    ) -> String {
        var lines: [String] = ["[LANGUAGE]", "Language=ENGLISH", ""]
        if includeWin {
            lines += [
                "[DEVICE0]", "VidAndPid=0x352d,0x2383", String(format: "Version=0x%04x", versionWin),
                "Identity=\(identity)", "Folder=A75_ANSI_WIN", "",
            ]
        }
        if includeMac {
            lines += [
                "[DEVICE1]", "VidAndPid=0x05ac,0x024f", String(format: "Version=0x%04x", versionMac),
                "Identity=\(identity)", "Folder=A75_ANSI_MAC", "",
            ]
        }
        return lines.joined(separator: "\n")
    }

    static func updateConfigINI(fileName: String = "test.enc") -> String {
        """
        [BOOTDEVICE_INFO]
        bootdev_info=vid_352d&pid_1101

        [APPDEVICE_INFO]
        appdev_info=vid_05AC&pid_024F&MI_01&Col03
        appdev_type=1\t;0:mouse,1:keyboard,2:other
        appdev_report_id=4

        [PROGRAM_TYPE]
        program_type=USB

        [ENCRY_EN]
        encryption_en=1

        [BIN_FILE]
        upgrade_file=\(fileName)
        """
    }

    /// Creates an extracted-updater-shaped directory and returns its root.
    static func makeFolder(
        versionWin: UInt16 = 0x0027,
        versionMac: UInt16 = 0x0021,
        includeMac: Bool = true,
        includeWin: Bool = true,
        macFile: Bool = true,
        winFile: Bool = true
    ) throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ddmenu-fw-\(UUID().uuidString)", isDirectory: true)
        let fm = FileManager.default
        try fm.createDirectory(at: root.appendingPathComponent("config"), withIntermediateDirectories: true)
        try configINI(versionWin: versionWin, versionMac: versionMac, includeMac: includeMac, includeWin: includeWin)
            .write(to: root.appendingPathComponent("config/config.ini"), atomically: true, encoding: .utf8)
        for (folder, fileOK, bytes) in [("A75_ANSI_MAC", macFile, UInt8(0x11)), ("A75_ANSI_WIN", winFile, UInt8(0x22))] {
            let dir = root.appendingPathComponent(folder)
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            try updateConfigINI().write(to: dir.appendingPathComponent("update_config.ini"), atomically: true, encoding: .utf8)
            if fileOK {
                try Data(repeating: bytes, count: folder == "A75_ANSI_MAC" ? 64 : 32)
                    .write(to: dir.appendingPathComponent("test.enc"))
            }
        }
        return root
    }

    static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func makeZip(from folder: URL) throws -> URL {
        let zipURL = folder.deletingLastPathComponent().appendingPathComponent("\(folder.lastPathComponent).zip")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        process.arguments = ["-qr", zipURL.path, "."]
        process.currentDirectoryURL = folder
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw NSError(domain: "FirmwareFixture", code: Int(process.terminationStatus))
        }
        return zipURL
    }

    static func cleanup(_ urls: URL...) {
        for url in urls { try? FileManager.default.removeItem(at: url) }
    }
}
