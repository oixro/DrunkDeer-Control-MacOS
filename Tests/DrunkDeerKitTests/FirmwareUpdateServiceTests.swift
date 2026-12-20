import Foundation
import Testing
@testable import DrunkDeerKit

@Suite struct FirmwareUpdateServiceTests {
    private func evaluation(name: String, version: UInt16, package: String?, online: Bool = false) -> FirmwareEvaluation {
        let data = Data([0x01, 0x02, 0x03])
        let image = FirmwareImage(
            folder: "A75_ANSI_MAC", version: FirmwareVersion(raw: version), fileName: "test.enc",
            data: data, sha256: FirmwareFixture.sha256Hex(data)
        )
        return FirmwareEvaluation(
            sourceName: name, sourcePath: nil, sourceIsOnline: online, packageVersion: package,
            compatible: image, siblings: []
        )
    }

    @Test func parseUpdaterURLsAndChooseBest() {
        let js = """
        const a="https://cdn.shopify.com/s/files/1/0671/4694/0719/files/DrunkdeerUpdaterV1.4.9.zip?v=1744874175";
        const b="https://cdn.shopify.com/s/files/1/0671/4694/0719/files/DrunkdeerUpdaterV2.3.1.zip?v=1761113068";
        const c="https://cdn.shopify.com/s/files/1/0671/4694/0719/files/DrunkdeerUpdaterV2.2.0.zip";
        const other="https://cdn.shopify.com/s/files/1/0671/4694/0719/files/unrelated.zip";
        """
        let urls = FirmwareUpdateService.parseUpdaterURLs(fromJS: js)
        #expect(urls.count == 3)
        #expect(urls.allSatisfy { $0.absoluteString.contains("DrunkdeerUpdaterV") })
        #expect(FirmwareUpdateService.bestUpdaterURL(fromJS: js)?.lastPathComponent == "DrunkdeerUpdaterV2.3.1.zip")
        #expect(FirmwareUpdateService.bestUpdaterURL(fromJS: "no updater here") == nil)

        let newer = js + "\nconst d=\"https://cdn.shopify.com/s/files/1/0671/4694/0719/files/DrunkdeerUpdaterV2.10.0.zip?v=9\";"
        #expect(FirmwareUpdateService.bestUpdaterURL(fromJS: newer)?.lastPathComponent == "DrunkdeerUpdaterV2.10.0.zip")
    }

    @Test func chooseBestPrefersNewestTargetThenPackageThenLocal() {
        let localTarget033 = evaluation(name: "local234.7z", version: 0x0021, package: "2.3.4")
        let onlineTarget033 = evaluation(name: "online231.zip", version: 0x0021, package: "2.3.1", online: true)
        let onlineTarget039 = evaluation(name: "online.7z", version: 0x0027, package: "2.2.0", online: true)

        #expect(FirmwareUpdateService.chooseBest(local: [localTarget033], online: onlineTarget033)?.sourceName == "local234.7z")
        #expect(FirmwareUpdateService.chooseBest(local: [localTarget033], online: onlineTarget039)?.sourceName == "online.7z")
        #expect(FirmwareUpdateService.chooseBest(local: [], online: onlineTarget033)?.sourceName == "online231.zip")
        #expect(FirmwareUpdateService.chooseBest(local: [], online: nil) == nil)
        #expect(FirmwareUpdateService.chooseBest(local: [onlineTarget033, localTarget033], online: nil)?.sourceName == "local234.7z")

        let localOld = evaluation(name: "local-old.zip", version: 0x0021, package: "2.2.1")
        let localNew = evaluation(name: "local-new.7z", version: 0x0021, package: "2.3.4")
        #expect(FirmwareUpdateService.chooseBest(local: [localOld, localNew], online: nil)?.sourceName == "local-new.7z")
    }

    @Test func shouldDownloadOnlineRules() {
        #expect(FirmwareUpdateService.shouldDownloadOnline(hasLocalEvaluation: false, localPackage: nil, remotePackage: "2.3.1") == true)
        #expect(FirmwareUpdateService.shouldDownloadOnline(hasLocalEvaluation: true, localPackage: "2.3.4", remotePackage: "2.3.1") == false)
        #expect(FirmwareUpdateService.shouldDownloadOnline(hasLocalEvaluation: true, localPackage: "2.3.1", remotePackage: "2.3.4") == true)
        #expect(FirmwareUpdateService.shouldDownloadOnline(hasLocalEvaluation: true, localPackage: nil, remotePackage: "2.3.1") == true)
        #expect(FirmwareUpdateService.shouldDownloadOnline(hasLocalEvaluation: true, localPackage: "2.3.4", remotePackage: nil) == true)
    }

    @Test func checkWithoutNetworkUsesLocalArchiveOnly() async throws {
        let folder = try FirmwareFixture.makeFolder()
        let downloads = FileManager.default.temporaryDirectory.appendingPathComponent("ddmenu-dl-\(UUID().uuidString)")
        let cache = FileManager.default.temporaryDirectory.appendingPathComponent("ddmenu-cache-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        defer { FirmwareFixture.cleanup(folder, downloads, cache) }

        let service = FirmwareUpdateService(downloadsDirectory: downloads, cacheDirectory: cache)
        let outcome = await service.check(match: FirmwareFixture.macMatch, selectedArchive: folder.path, includeOnline: false)
        #expect(outcome.evaluation?.compatible.folder == "A75_ANSI_MAC")
        #expect(outcome.evaluation?.compatible.version.raw == 0x0021)
        #expect(outcome.evaluation?.siblings.first?.version.raw == 0x0027)
        #expect(outcome.onlineChecked == false)
        #expect(outcome.onlineError == nil)
    }

    @Test func checkReportsErrorsWhenNothingMatches() async {
        let downloads = FileManager.default.temporaryDirectory.appendingPathComponent("ddmenu-empty-dl-\(UUID().uuidString)")
        let cache = FileManager.default.temporaryDirectory.appendingPathComponent("ddmenu-empty-cache-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        defer { FirmwareFixture.cleanup(downloads, cache) }

        let service = FirmwareUpdateService(downloadsDirectory: downloads, cacheDirectory: cache)
        let outcome = await service.check(match: FirmwareFixture.macMatch, selectedArchive: nil, includeOnline: false)
        #expect(outcome.evaluation == nil)
        #expect(outcome.onlineChecked == false)
        #expect(outcome.onlineError == nil)
    }
}
