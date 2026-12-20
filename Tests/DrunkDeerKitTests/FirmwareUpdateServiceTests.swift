import Foundation
import Testing
@testable import DrunkDeerKit

@Suite struct FirmwareUpdateServiceTests {
    @Test func officialSiteConstantsPointToDrunkdeerAntler() {
        #expect(FirmwareUpdateService.antlerBaseURL.absoluteString == "https://drunkdeer-antler.com/")
        #expect(FirmwareUpdateService.legacyDriverURL.absoluteString == "https://drunkdeer-antler.com/drunk/index.html")
        #expect(FirmwareUpdateService.pinnedArchiveURL.isFileURL == false)
        #expect(FirmwareUpdateService.pinnedArchiveURL.host == "cdn.shopify.com")
    }

    @Test func parseUpdaterURLsFindsZipAnd7zAndChoosesNewest() {
        let js = """
        const oldUrl="https://cdn.shopify.com/s/files/1/0671/4694/0719/files/DrunkdeerUpdaterV1.4.9.zip?v=1744874175";
        const a="https://cdn.shopify.com/s/files/1/0671/4694/0719/files/DrunkdeerUpdaterV2.3.1.zip?v=1761113068";
        const b="https://cdn.shopify.com/s/files/1/0671/4694/0719/files/DrunkdeerUpdaterV2.3.4.7z?v=1772505743";
        const c="https://cdn.shopify.com/s/files/1/0671/4694/0719/files/DrunkdeerUpdaterV2.2.0.zip";
        const other="https://cdn.shopify.com/s/files/1/0671/4694/0719/files/unrelated.zip";
        """
        let urls = FirmwareUpdateService.parseUpdaterURLs(fromJS: js)
        #expect(urls.count == 4)
        #expect(urls.allSatisfy { $0.absoluteString.contains("DrunkdeerUpdaterV") })
        let best = FirmwareUpdateService.bestUpdaterURL(fromJS: js)
        #expect(best?.lastPathComponent == "DrunkdeerUpdaterV2.3.4.7z")
        #expect(best?.query == "v=1772505743")
        #expect(FirmwareUpdateService.bestUpdaterURL(fromJS: "no updater here") == nil)

        let newer = js + "\nconst d=\"https://cdn.shopify.com/s/files/1/0671/4694/0719/files/DrunkdeerUpdaterV2.10.0.zip?v=9\";"
        #expect(FirmwareUpdateService.bestUpdaterURL(fromJS: newer)?.lastPathComponent == "DrunkdeerUpdaterV2.10.0.zip")
    }

    @Test func scriptURLsPrefersIndexBundleAndResolvesRelativePaths() {
        let html = """
        <link rel="modulepreload" href="./js/vendor.CQzYxF6f.js">
        <script type="module" src="./js/index.QC8Mvgui.js"></script>
        <script src="https://cdn.example.com/other.js"></script>
        """
        let base = URL(string: "https://drunkdeer-antler.com/drunk/index.html")!
        let urls = FirmwareUpdateService.scriptURLs(inHTML: html, baseURL: base)
        #expect(urls.count == 3)
        #expect(urls.first?.absoluteString == "https://drunkdeer-antler.com/drunk/js/index.QC8Mvgui.js")
        #expect(urls.contains(URL(string: "https://cdn.example.com/other.js")!))
    }

    @Test func versionParserHandlesOfficial7zArchive() {
        #expect(FirmwareArchive.packageVersion(fromName: "DrunkdeerUpdaterV2.3.4.7z") == "2.3.4")
        #expect(FirmwareArchive.packageVersion(fromName: "DrunkdeerUpdaterV2.3.1.zip?v=1761113068") == "2.3.1")
    }
}
