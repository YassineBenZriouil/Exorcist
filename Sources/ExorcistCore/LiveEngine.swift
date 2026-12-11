// Placeholder: the engine agent replaces this with the real port of the Python engine.
import Foundation

public actor LiveEngine: CleaningEngine {
    public init() {}
    public func scan(_ group: GroupKey) async -> [CleanItem] { [] }
    public func remove(_ id: CleanItem.ID) async -> RemovalResult { RemovalResult(ok: false, log: "Not implemented", freedBytes: 0) }
    public func loadSettings() async -> Settings { Settings() }
    public func saveSettings(_ settings: Settings) async throws -> Settings { settings }
    public func projectNames() async -> [String] { [] }
}
