// The real engine: scans this Mac and removes what the user picks. Port of server.py + platforms/macos.py.
import Foundation

public actor LiveEngine: CleaningEngine {
    public nonisolated let environment: EngineEnvironment
    public nonisolated let safety: Safety
    /// Items from the latest scan of each group; only these can be removed.
    private var seen: [String: CleanItem] = [:]
    private var removing: Set<String> = []

    /// `LiveEngine()` is the real Mac. Tests pass an environment of temp folders and a fake runner.
    public init(environment: EngineEnvironment = .live()) {
        self.environment = environment
        self.safety = Safety(home: environment.home)
    }

    private var store: SettingsStore { SettingsStore(env: environment) }

    public func scan(_ group: GroupKey) async -> [CleanItem] {
        let settings = store.load()
        let scanner = Scanner(env: environment, settings: settings)
        let items = await background { scanner.scan(group) }.filter { settings.hidden[$0.id] == nil }
        seen = seen.filter { $0.value.group != group }
        for i in items { seen[i.id] = i }
        return items
    }

    public func remove(_ id: CleanItem.ID) async -> RemovalResult {
        guard let item = seen[id] else { return RemovalResult(ok: false, log: "Not found. Refresh and try again.", freedBytes: 0) }
        guard !removing.contains(id) else { return RemovalResult(ok: false, log: "Already being removed.", freedBytes: 0) }
        removing.insert(id)
        defer { removing.remove(id) }
        let worker = Removal(environment: environment, safety: safety)
        let (ok, log) = await background { worker.remove(item) }
        if ok { seen[id] = nil }
        return RemovalResult(ok: ok, log: log, freedBytes: ok ? item.size : 0)
    }

    public func loadSettings() async -> Settings { store.load() }

    public func saveSettings(_ settings: Settings) async throws -> Settings { try store.save(settings) }

    public func projectNames() async -> [String] {
        let scanner = Scanner(env: environment, settings: store.load())
        return await background { scanner.allProjects().map(FS.name) }
    }

    /// Whether a path may be removed (see `Safety.isSafe`).
    public nonisolated func isSafe(_ path: String) -> Bool { safety.isSafe(path) }

    /// Whether the latest scan listed this id.
    public func isListed(_ id: CleanItem.ID) -> Bool { seen[id] != nil }
}

/// Runs blocking work (processes, disk walks) off the Swift concurrency pool.
func background<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
    await withCheckedContinuation { continuation in
        DispatchQueue.global(qos: .userInitiated).async { continuation.resume(returning: work()) }
    }
}

/// Removing one item: the port of server.remove.
struct Removal: Sendable {
    let environment: EngineEnvironment
    let safety: Safety
    var runner: any ToolRunner { environment.runner }

    /// A reason the item can't be removed right now, or nil.
    func blocked(_ id: String) -> String? {
        if id == "android-emulator" && runner.run(["pgrep", "-f", "qemu-system"], cwd: nil, timeout: 20).code == 0 {
            return "An Android emulator is running. Close it and try again."
        }
        return nil
    }

    func remove(_ item: CleanItem) -> (Bool, String) {
        if let reason = blocked(item.id) { return (false, reason) }
        var log: [String] = [], ok = true
        for c in item.preCommands { _ = runner.run(c.argv, cwd: c.cwd) }  // best effort, like stopping daemons
        for c in item.commands {
            let r = runner.run(c.argv, cwd: c.cwd)
            ok = ok && r.code == 0
            let output = String((r.stdout + r.stderr).trimmingCharacters(in: .whitespacesAndNewlines).suffix(1500))
            log.append("$ \(c.display)\n\(output)".trimmingCharacters(in: .whitespacesAndNewlines))
        }
        let paths = item.paths.filter(FS.lexists)
        if !paths.isEmpty {
            let remover = Remover(safety: safety, trashDirectory: environment.trashDirectory, runner: runner)
            let errors = item.method == .trash ? remover.trash(paths) : remover.delete(paths)
            log.append("\(item.method == .trash ? "Moved to Trash" : "Deleted"): \(paths.count - errors.count) of \(paths.count)")
            if !errors.isEmpty {
                ok = false
                log.append("Couldn't remove:\n" + errors.joined(separator: "\n"))
            }
        }
        return (ok, log.joined(separator: "\n\n"))
    }
}
