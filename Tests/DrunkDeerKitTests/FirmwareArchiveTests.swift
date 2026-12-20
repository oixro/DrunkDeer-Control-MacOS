import Foundation
import Testing
@testable import DrunkDeerKit

@Suite struct FirmwareArchiveTests {
    @Test func parseINIHandlesBOMCRLFCommentsAndWhitespace() {
        let text = "\u{FEFF}[LANGUAGE]\r\nLanguage=ENGLISH ; comment\r\n\r\n[DEVICE1]\r\nVidAndPid=0x05ac,0x024f\r\n Version = 0x0021\t; note\r\nIdentity=0x0b,0x04,0x01\r\n"
        let parsed = FirmwareArchive.parseINI(text)
        #expect(parsed["LANGUAGE"]?["Language"] == "ENGLISH")
        #expect(parsed["DEVICE1"]?["VidAndPid"] == "0x05ac,0x024f")
        #expect(parsed["DEVICE1"]?["Version"] == "0x0021")
        #expect(parsed["DEVICE1"]?["Identity"] == "0x0b,0x04,0x01")
    }

    @Test func evaluatesMacEntryAndReportsWindowsSibling() throws {
        let root = try FirmwareFixture.makeFolder()
        defer { FirmwareFixture.cleanup(root) }

        let evaluation = try FirmwareArchive.evaluateLocal(sourceURL: root, match: FirmwareFixture.macMatch)
        #expect(evaluation.compatible.folder == "A75_ANSI_MAC")
        #expect(evaluation.compatible.version.raw == 0x0021)
        #expect(evaluation.compatible.fileName == "test.enc")
        #expect(evaluation.compatible.data == Data(repeating: 0x11, count: 64))
        #expect(evaluation.compatible.sha256 == FirmwareFixture.sha256Hex(evaluation.compatible.data))
        #expect(evaluation.compatible.sha256.count == 64)
        #expect(evaluation.siblings.count == 1)
        #expect(evaluation.siblings.first?.folder == "A75_ANSI_WIN")
        #expect(evaluation.siblings.first?.version.raw == 0x0027)
        #expect(evaluation.sourceIsOnline == false)
        #expect(evaluation.packageVersion == nil)
    }

    @Test func evaluatesWindowsEntryAndReportsMacSibling() throws {
        let root = try FirmwareFixture.makeFolder()
        defer { FirmwareFixture.cleanup(root) }

        let evaluation = try FirmwareArchive.evaluateLocal(sourceURL: root, match: FirmwareFixture.winMatch)
        #expect(evaluation.compatible.folder == "A75_ANSI_WIN")
        #expect(evaluation.compatible.version.raw == 0x0027)
        #expect(evaluation.compatible.data == Data(repeating: 0x22, count: 32))
        #expect(evaluation.siblings.map(\.folder) == ["A75_ANSI_MAC"])
        #expect(evaluation.siblings.first?.version.raw == 0x0021)
    }

    @Test func rejectsMismatchedIdentityAndMissingPieces() throws {
        let root = try FirmwareFixture.makeFolder()
        defer { FirmwareFixture.cleanup(root) }

        let otherIdentity = DeviceMatch(vendorID: 0x05AC, productID: 0x024F, identity: TypeTriple(0x0B, 0x04, 0x02))
        #expect(throws: FirmwareError.self) {
            _ = try FirmwareArchive.evaluateLocal(sourceURL: root, match: otherIdentity)
        }
        let otherPID = DeviceMatch(vendorID: 0x1234, productID: 0x5678, identity: TypeTriple(0x0B, 0x04, 0x01))
        #expect(throws: FirmwareError.self) {
            _ = try FirmwareArchive.evaluateLocal(sourceURL: root, match: otherPID)
        }

        let noConfig = FileManager.default.temporaryDirectory.appendingPathComponent("ddmenu-empty-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: noConfig, withIntermediateDirectories: true)
        defer { FirmwareFixture.cleanup(noConfig) }
        #expect(throws: FirmwareError.self) {
            _ = try FirmwareArchive.evaluateLocal(sourceURL: noConfig, match: FirmwareFixture.macMatch)
        }

        let missingImage = try FirmwareFixture.makeFolder(macFile: false)
        defer { FirmwareFixture.cleanup(missingImage) }
        do {
            _ = try FirmwareArchive.evaluateLocal(sourceURL: missingImage, match: FirmwareFixture.macMatch)
            Issue.record("expected imageMissing")
        } catch let error as FirmwareError {
            #expect(error == .imageMissing("A75_ANSI_MAC/test.enc"))
        }

        let nonexistent = FileManager.default.temporaryDirectory.appendingPathComponent("ddmenu-nope-\(UUID().uuidString)")
        #expect(throws: FirmwareError.self) {
            _ = try FirmwareArchive.evaluateLocal(sourceURL: nonexistent, match: FirmwareFixture.macMatch)
        }
    }

    @Test func evaluatesZipArchiveAndFindsNestedRoot() throws {
        let root = try FirmwareFixture.makeFolder()
        let zip = try FirmwareFixture.makeZip(from: root)
        defer { FirmwareFixture.cleanup(root, zip) }

        let evaluation = try FirmwareArchive.evaluateLocal(sourceURL: zip, match: FirmwareFixture.macMatch)
        #expect(evaluation.compatible.folder == "A75_ANSI_MAC")
        #expect(evaluation.compatible.version.raw == 0x0021)
        #expect(evaluation.sourceName == zip.lastPathComponent)
        #expect(evaluation.packageVersion == nil)

        // Parent folder that contains the real updater root one level down.
        let wrapper = root.deletingLastPathComponent().appendingPathComponent("wrapper-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: wrapper, withIntermediateDirectories: true)
        let nested = wrapper.appendingPathComponent("DrunkdeerUpdaterV2.3.4")
        try FileManager.default.copyItem(at: root, to: nested)
        defer { FirmwareFixture.cleanup(wrapper) }
        let nestedEval = try FirmwareArchive.evaluateLocal(sourceURL: wrapper, match: FirmwareFixture.macMatch)
        #expect(nestedEval.compatible.folder == "A75_ANSI_MAC")
        #expect(nestedEval.packageVersion == "2.3.4")
    }

    @Test func packageVersionParsingAndComparison() {
        #expect(FirmwareArchive.packageVersion(fromName: "DrunkdeerUpdaterV2.3.4.7z") == "2.3.4")
        #expect(FirmwareArchive.packageVersion(fromName: "drunkdeerupdaterv2.10.0.ZIP") == "2.10.0")
        #expect(FirmwareArchive.packageVersion(fromName: "DrunkdeerUpdaterV2.3.1.zip?v=1") == "2.3.1")
        #expect(FirmwareArchive.packageVersion(fromName: "notes.zip") == nil)

        #expect(FirmwareArchive.comparePackageVersions("2.3.4", "2.3.1") == .orderedDescending)
        #expect(FirmwareArchive.comparePackageVersions("2.10.0", "2.9.9") == .orderedDescending)
        #expect(FirmwareArchive.comparePackageVersions("2.3.4", "2.3.4") == .orderedSame)
        #expect(FirmwareArchive.comparePackageVersions("2.3.1", "2.3.4") == .orderedAscending)
    }

    @Test func archiveCandidatesOrdersSelectedThenNewestPackage() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ddmenu-dl-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { FirmwareFixture.cleanup(dir) }
        for name in ["DrunkdeerUpdaterV2.3.1.zip", "DrunkdeerUpdaterV2.3.4.7z", "drunkdeerupdaterv2.2.0.7z", "notes.txt"] {
            try Data([1]).write(to: dir.appendingPathComponent(name))
        }
        let auto = FirmwareArchive.archiveCandidates(downloadsDir: dir, selectedArchive: nil)
        #expect(auto.map(\.lastPathComponent) == ["DrunkdeerUpdaterV2.3.4.7z", "DrunkdeerUpdaterV2.3.1.zip", "drunkdeerupdaterv2.2.0.7z"])

        let selected = dir.appendingPathComponent("DrunkdeerUpdaterV2.3.1.zip").path
        let withSelected = FirmwareArchive.archiveCandidates(downloadsDir: dir, selectedArchive: selected)
        #expect(withSelected.map(\.lastPathComponent) == ["DrunkdeerUpdaterV2.3.1.zip", "DrunkdeerUpdaterV2.3.4.7z", "drunkdeerupdaterv2.2.0.7z"])
    }
}
