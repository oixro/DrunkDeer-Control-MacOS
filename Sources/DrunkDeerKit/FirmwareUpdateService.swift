import Foundation

public struct FirmwareCheckOutcome: Equatable, Sendable {
    public let evaluation: FirmwareEvaluation?
    public let onlineChecked: Bool
    public let onlineError: String?
    public let localErrors: [String]

    public init(evaluation: FirmwareEvaluation?, onlineChecked: Bool, onlineError: String?, localErrors: [String]) {
        self.evaluation = evaluation
        self.onlineChecked = onlineChecked
        self.onlineError = onlineError
        self.localErrors = localErrors
    }
}

public final class FirmwareUpdateService {
    public static let antlerBaseURL = URL(string: "https://beta.drunkdeer-antler.com/")!
    public static let pinnedArchiveURL = URL(string: "https://cdn.shopify.com/s/files/1/0671/4694/0719/files/DrunkdeerUpdaterV2.3.1.zip?v=1761113068")!

    private let downloadsDirectory: URL
    private let cacheDirectory: URL
    private let session: URLSession

    public init(downloadsDirectory: URL? = nil, cacheDirectory: URL? = nil, session: URLSession? = nil) {
        let fm = FileManager.default
        self.downloadsDirectory = downloadsDirectory ?? fm.homeDirectoryForCurrentUser.appendingPathComponent("Downloads", isDirectory: true)
        if let cacheDirectory {
            self.cacheDirectory = cacheDirectory
        } else {
            let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first ?? fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches", isDirectory: true)
            self.cacheDirectory = caches.appendingPathComponent("DrunkdeerMenu", isDirectory: true)
        }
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
        let pattern = "https://cdn\\.shopify\\.com/[^\"'\\\\\\s]+?DrunkdeerUpdaterV\\d+(?:\\.\\d+)*\\.zip(?:\\?v=\\d+)?"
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
        parseUpdaterURLs(fromJS: js).max { lhs, rhs in
            let lv = FirmwareArchive.packageVersion(fromName: lhs.lastPathComponent) ?? "0"
            let rv = FirmwareArchive.packageVersion(fromName: rhs.lastPathComponent) ?? "0"
            return FirmwareArchive.comparePackageVersions(lv, rv) == .orderedAscending
        }
    }

    /// Decides whether the official zip must be downloaded/evaluated: always when there is no
    /// usable local evaluation or either package version is unknown; otherwise only when the
    /// official package is newer than the best local updater package.
    public static func shouldDownloadOnline(hasLocalEvaluation: Bool, localPackage: String?, remotePackage: String?) -> Bool {
        guard hasLocalEvaluation else { return true }
        guard let remotePackage, let localPackage else { return true }
        return FirmwareArchive.comparePackageVersions(remotePackage, localPackage) == .orderedDescending
    }

    /// Higher target firmware wins; on equal target, higher updater package version wins; ties prefer local.
    public static func chooseBest(local: [FirmwareEvaluation], online: FirmwareEvaluation?) -> FirmwareEvaluation? {
        var candidates = local
        if let online { candidates.append(online) }
        return candidates.max { lhs, rhs in
            if lhs.compatible.version.raw != rhs.compatible.version.raw {
                return lhs.compatible.version.raw < rhs.compatible.version.raw
            }
            let lp = lhs.packageVersion ?? "0"
            let rp = rhs.packageVersion ?? "0"
            let cmp = FirmwareArchive.comparePackageVersions(lp, rp)
            if cmp != .orderedSame { return cmp == .orderedAscending }
            // Equal versions: local wins over online.
            if lhs.sourceIsOnline != rhs.sourceIsOnline { return lhs.sourceIsOnline && !rhs.sourceIsOnline }
            return false
        }
    }

    // MARK: Check flow

    public func check(match: DeviceMatch, selectedArchive: String?, includeOnline: Bool = true) async -> FirmwareCheckOutcome {
        let localURLs = FirmwareArchive.archiveCandidates(downloadsDir: downloadsDirectory, selectedArchive: selectedArchive)
        var localEvaluations: [FirmwareEvaluation] = []
        var localErrors: [String] = []
        for url in localURLs {
            do {
                localEvaluations.append(try FirmwareArchive.evaluateLocal(sourceURL: url, match: match))
            } catch {
                localErrors.append("\(url.lastPathComponent): \(error.localizedDescription)")
            }
        }

        let bestLocal = Self.chooseBest(local: localEvaluations, online: nil)
        var onlineEvaluation: FirmwareEvaluation?
        var onlineError: String?
        var onlineChecked = false

        if includeOnline {
            onlineChecked = true
            do {
                let remoteURL = await discoverOnlineUpdaterURL()
                let remotePackage = FirmwareArchive.packageVersion(fromName: remoteURL.lastPathComponent)
                let shouldDownload = Self.shouldDownloadOnline(
                    hasLocalEvaluation: bestLocal != nil,
                    localPackage: bestLocal?.packageVersion,
                    remotePackage: remotePackage
                )

                if shouldDownload {
                    let cached = try await download(remoteURL)
                    let evaluation = try FirmwareArchive.evaluateLocal(sourceURL: cached, match: match)
                    onlineEvaluation = FirmwareEvaluation(
                        sourceName: evaluation.sourceName,
                        sourcePath: remoteURL.absoluteString,
                        sourceIsOnline: true,
                        packageVersion: evaluation.packageVersion ?? remotePackage,
                        compatible: evaluation.compatible,
                        siblings: evaluation.siblings
                    )
                }
            } catch {
                onlineError = error.localizedDescription
            }
        }

        return FirmwareCheckOutcome(
            evaluation: Self.chooseBest(local: localEvaluations, online: onlineEvaluation),
            onlineChecked: onlineChecked,
            onlineError: onlineError,
            localErrors: localErrors
        )
    }

    private func discoverOnlineUpdaterURL() async -> URL {
        do {
            let html = try await fetchString(Self.antlerBaseURL)
            let pattern = "js/index\\.[A-Za-z0-9]+\\.js"
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
                  let range = Range(match.range, in: html) else {
                return Self.pinnedArchiveURL
            }
            let relative = String(html[range])
            guard let bundleURL = URL(string: relative, relativeTo: Self.antlerBaseURL)?.absoluteURL else {
                return Self.pinnedArchiveURL
            }
            let js = try await fetchString(bundleURL)
            return Self.bestUpdaterURL(fromJS: js) ?? Self.pinnedArchiveURL
        } catch {
            return Self.pinnedArchiveURL
        }
    }

    private func fetchString(_ url: URL) async throws -> String {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw FirmwareError.extractionFailed("HTTP \(http.statusCode) для \(url.host ?? url.absoluteString)")
        }
        return String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
    }

    private func download(_ remoteURL: URL) async throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        let fileName = remoteURL.lastPathComponent.isEmpty ? "DrunkdeerUpdater.zip" : remoteURL.lastPathComponent
        let destination = cacheDirectory.appendingPathComponent(fileName)
        if fm.fileExists(atPath: destination.path) {
            return destination
        }
        var request = URLRequest(url: remoteURL)
        request.timeoutInterval = 60
        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw FirmwareError.extractionFailed("HTTP \(http.statusCode) при загрузке обновлятора")
        }
        guard !data.isEmpty else {
            throw FirmwareError.extractionFailed("официальный сервер вернул пустой архив")
        }
        try data.write(to: destination, options: .atomic)
        return destination
    }
}
