import Foundation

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

    public func load() -> PersistedState {
        guard let data = try? Data(contentsOf: fileURL) else {
            return .default()
        }
        guard let decoded = try? JSONDecoder().decode(PersistedState.self, from: data) else {
            return .default()
        }
        return decoded.normalized()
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
