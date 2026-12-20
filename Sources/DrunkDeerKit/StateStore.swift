import Foundation

public struct StateLoadResult: Equatable, Sendable {
    public let state: PersistedState
    public let recoveredFromCorruption: Bool

    public init(state: PersistedState, recoveredFromCorruption: Bool) {
        self.state = state
        self.recoveredFromCorruption = recoveredFromCorruption
    }
}

public final class StateStore {
    public let fileURL: URL
    private let fileManager: FileManager

    public init(directory: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        let dir = directory ?? Self.defaultDirectory(fileManager: fileManager)
        self.fileURL = dir.appendingPathComponent("state.json", isDirectory: false)
    }

    public static func defaultDirectory(fileManager: FileManager = .default) -> URL {
        let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return support.appendingPathComponent("DrunkDeerMenu", isDirectory: true)
    }

    /// Missing file is a normal first run; unreadable/corrupt JSON is reported separately so the
    /// UI can warn the user while leaving the original file untouched.
    public func loadResult() -> StateLoadResult {
        guard fileManager.fileExists(atPath: fileURL.path) else {
            return StateLoadResult(state: .default(), recoveredFromCorruption: false)
        }
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode(PersistedState.self, from: data) else {
            return StateLoadResult(state: .default(), recoveredFromCorruption: true)
        }
        return StateLoadResult(state: decoded.normalized(), recoveredFromCorruption: false)
    }

    public func load() -> PersistedState {
        loadResult().state
    }

    public func save(_ state: PersistedState) throws {
        let dir = fileURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(state.normalized())
        try data.write(to: fileURL, options: .atomic)
    }
}
