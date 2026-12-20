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
        if directory == nil {
            Self.migrateLegacyStateIfNeeded(
                to: dir,
                legacyDirectory: Self.legacyDirectory(fileManager: fileManager),
                fileManager: fileManager
            )
        }
        self.fileURL = dir.appendingPathComponent("state.json", isDirectory: false)
    }

    public static func defaultDirectory(fileManager: FileManager = .default) -> URL {
        let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return support.appendingPathComponent("DrunkDeerControl", isDirectory: true)
    }

    /// Pre-rename state directory (the app was called DrunkDeer Menu). Kept only as a migration
    /// source: on the first launch after the rename its `state.json` is copied to the new folder.
    static func legacyDirectory(fileManager: FileManager = .default) -> URL {
        let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return support.appendingPathComponent("DrunkDeerMenu", isDirectory: true)
    }

    /// Copies the old `state.json` into the renamed Application Support directory when the new
    /// file does not exist yet. The legacy file is left untouched as a backup.
    static func migrateLegacyStateIfNeeded(to dir: URL, legacyDirectory: URL, fileManager: FileManager = .default) {
        let newFile = dir.appendingPathComponent("state.json", isDirectory: false)
        guard !fileManager.fileExists(atPath: newFile.path) else { return }
        let legacyFile = legacyDirectory.appendingPathComponent("state.json", isDirectory: false)
        guard fileManager.fileExists(atPath: legacyFile.path) else { return }
        do {
            try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
            try fileManager.copyItem(at: legacyFile, to: newFile)
        } catch {
            // Best-effort: a failed migration behaves like a first launch with default state.
        }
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
