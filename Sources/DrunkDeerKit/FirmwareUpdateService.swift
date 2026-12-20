import Foundation

public struct FirmwareCheckOutcome: Equatable, Sendable {
    public let evaluation: FirmwareEvaluation?
    public let errorMessage: String?

    public init(evaluation: FirmwareEvaluation?, errorMessage: String?) {
        self.evaluation = evaluation
        self.errorMessage = errorMessage
    }
}

/// Checks firmware strictly against the official DrunkDeer website (`drunkdeer-antler.com`):
/// legacy driver page `/drunk/index.html` → its JS bundle → official updater archive URL →
/// fresh archive download → compatibility check. No local archive discovery or local file is used.
public final class FirmwareUpdateService {
    public static let antlerBaseURL = URL(string: "https://drunkdeer-antler.com/")!
    /// Official Keyboard 1.0 (A75/A75 Pro/G60/G65/G75) web driver hosted on the same site.
    public static let legacyDriverURL = URL(string: "https://drunkdeer-antler.com/drunk/index.html")!
    /// Fallback only if the official driver page/bundle cannot be fetched or parsed; still an
    /// official DrunkDeer CDN archive URL, never a local file.
    public static let pinnedArchiveURL = URL(string: "https://cdn.shopify.com/s/files/1/0671/4694/0719/files/DrunkdeerUpdaterV2.3.4.7z?v=1772505743")!

    private let session: URLSession

    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 15
            config.timeoutIntervalForResource = 90
            config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
            self.session = URLSession(configuration: config)
        }
    }

    // MARK: Updater URL parsing

    public static func parseUpdaterURLs(fromJS js: String) -> [URL] {
        let pattern = "https://cdn\\.shopify\\.com/[^\"'\\\\\\s]+?DrunkdeerUpdaterV\\d+(?:\\.\\d+)*\\.(?:zip|7z)(?:\\?v=\\d+)?"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let range = NSRange(js.startIndex..., in: js)
        var seen = Set<String>()
        var urls: [URL] = []
        for match in regex.matches(in: js, range: range) {
            guard let swiftRange = Range(match.range, in: js) else { continue }
            let string = String(js[swiftRange])
            if seen.insert(string).inserted, let url = URL(string: string) {
                urls.append(url)
            }
        }
        return urls
    }

    public static func bestUpdaterURL(fromJS js: String) -> URL? {
        bestUpdaterURL(from: parseUpdaterURLs(fromJS: js))
    }

    public static func bestUpdaterURL(from urls: [URL]) -> URL? {
        urls.max { lhs, rhs in
            let lv = FirmwareArchive.packageVersion(fromName: lhs.lastPathComponent) ?? "0"
            let rv = FirmwareArchive.packageVersion(fromName: rhs.lastPathComponent) ?? "0"
            return FirmwareArchive.comparePackageVersions(lv, rv) == .orderedAscending
        }
    }

    /// Extracts local JS bundle URLs from the official driver HTML, preferring the entry bundle.
    public static func scriptURLs(inHTML html: String, baseURL: URL) -> [URL] {
        let pattern = "(?:src|href)=\"([^\"]+\\.js[^\"]*)\""
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let range = NSRange(html.startIndex..., in: html)
        var seen = Set<String>()
        var urls: [URL] = []
        for match in regex.matches(in: html, range: range) {
            guard match.numberOfRanges > 1, let r = Range(match.range(at: 1), in: html) else { continue }
            let raw = String(html[r])
            guard let resolved = URL(string: raw, relativeTo: baseURL)?.absoluteURL else { continue }
            if seen.insert(resolved.absoluteString).inserted { urls.append(resolved) }
        }
        return urls.sorted { lhs, rhs in
            let l = lhs.lastPathComponent.hasPrefix("index.")
            let r = rhs.lastPathComponent.hasPrefix("index.")
            if l != r { return l && !r }
            return lhs.lastPathComponent < rhs.lastPathComponent
        }
    }

    // MARK: Check flow

    public func check(match: DeviceMatch) async -> FirmwareCheckOutcome {
        do {
            let remoteURL = await discoverOnlineUpdaterURL()
            let (fileURL, folderURL) = try await downloadToTemporaryFile(remoteURL)
            defer { try? FileManager.default.removeItem(at: folderURL) }

            let local = try FirmwareArchive.evaluateLocal(sourceURL: fileURL, match: match)
            let evaluation = FirmwareEvaluation(
                sourceName: remoteURL.lastPathComponent,
                sourcePath: remoteURL.absoluteString,
                sourceIsOnline: true,
                packageVersion: local.packageVersion ?? FirmwareArchive.packageVersion(fromName: remoteURL.lastPathComponent),
                compatible: local.compatible,
                siblings: local.siblings
            )
            return FirmwareCheckOutcome(evaluation: evaluation, errorMessage: nil)
        } catch {
            return FirmwareCheckOutcome(evaluation: nil, errorMessage: error.localizedDescription)
        }
    }

    /// Resolves the official updater archive from the current `drunkdeer-antler.com` site.
    /// The Keyboard 1.0 driver (used by A75/A75 Pro/G60/G65/G75) lives at `/drunk/index.html`;
    /// its bundle contains the current `cdn.shopify.com/.../DrunkdeerUpdaterV*.{zip,7z}` link.
    private func discoverOnlineUpdaterURL() async -> URL {
        do {
            let html = try await fetchString(Self.legacyDriverURL)
            for scriptURL in Self.scriptURLs(inHTML: html, baseURL: Self.legacyDriverURL) {
                guard let js = try? await fetchString(scriptURL) else { continue }
                if let best = Self.bestUpdaterURL(fromJS: js) { return best }
            }
        } catch {
            // Page unavailable — try the pinned official CDN archive below; the download itself
            // still has to succeed for the check to return a result.
        }
        return Self.pinnedArchiveURL
    }

    private func fetchString(_ url: URL) async throws -> String {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw FirmwareError.extractionFailed(KitL10n.t("HTTP \(http.statusCode) для \(url.host ?? url.absoluteString)", "HTTP \(http.statusCode) for \(url.host ?? url.absoluteString)"))
        }
        return String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
    }

    /// Downloads a fresh copy of the archive on every check so a changed online version is never
    /// hidden by a stale cache. The temporary folder is removed by the caller after evaluation.
    private func downloadToTemporaryFile(_ remoteURL: URL) async throws -> (file: URL, folder: URL) {
        var request = URLRequest(url: remoteURL)
        request.timeoutInterval = 60
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw FirmwareError.extractionFailed(KitL10n.t("HTTP \(http.statusCode) при загрузке обновлятора", "HTTP \(http.statusCode) while downloading updater"))
        }
        guard !data.isEmpty else {
            throw FirmwareError.extractionFailed(KitL10n.t("официальный сервер вернул пустой архив", "official server returned an empty archive"))
        }
        let fm = FileManager.default
        let folder = fm.temporaryDirectory.appendingPathComponent("DrunkDeerControl-download-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = remoteURL.lastPathComponent.isEmpty ? "DrunkdeerUpdater.zip" : remoteURL.lastPathComponent
        let file = folder.appendingPathComponent(name)
        do {
            try data.write(to: file, options: .atomic)
        } catch {
            try? fm.removeItem(at: folder)
            throw error
        }
        return (file, folder)
    }
}
