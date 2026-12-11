// Settings in the same files and JSON keys as the Python app, so existing settings carry over.
import Foundation

struct SettingsStore: Sendable {
    let env: EngineEnvironment

    /// Refused as a projects folder.
    var tooBroad: Set<String> {
        Set(["/", env.home, "/Users", "/Applications", "/System", "/Library", NSHomeDirectory()].map(Safety.key))
    }

    func isTooBroad(_ resolved: String) -> Bool { tooBroad.contains(Safety.key(resolved)) }

    func load() -> Settings {
        let defaults = Settings()
        var s = defaults
        if let data = FileManager.default.contents(atPath: env.settingsFile),
           let saved = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            if let never = saved["never_touch"] as? [Any] { s.neverTouch = never.map { "\($0)" } }
            // JSON 0 and 1 bridge as Bool too, so tell real booleans apart by their CF type.
            if let n = saved["leftover_min_mb"] as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() {
                s.leftoverMinimumMB = SettingsStore.clamp(n.doubleValue)
            }
            if let hidden = saved["hidden"] as? [String: Any] { s.hidden = hidden.mapValues { "\($0)" } }
        }
        if let text = try? String(contentsOfFile: env.projectsConfig, encoding: .utf8) {
            s.projectsDirectory = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return s
    }

    static func clamp(_ mb: Double) -> Int { mb.isFinite ? Int(max(0, min(100_000, mb))) : 1 }

    /// Validates and writes. The projects folder is only checked and written when it changed, so
    /// hiding an item still works after the folder was moved. Clearing a saved folder is refused:
    /// ~/.cleanpc_config is shared with the old clean script, which needs a folder.
    func save(_ new: Settings) throws -> Settings {
        let current = load()
        let folder = new.projectsDirectory.trimmingCharacters(in: .whitespacesAndNewlines)
        if folder.isEmpty && !current.projectsDirectory.isEmpty { throw SettingsError.folderRequired }
        if !folder.isEmpty && folder != current.projectsDirectory {
            var path = folder
            if path == "~" { path = env.home } else if path.hasPrefix("~/") { path = FS.join(env.home, String(path.dropFirst(2))) }
            if !path.hasPrefix("/") { path = FS.join(env.home, path) }
            guard FS.isDir(path), let resolved = FS.realpath(path) else { throw SettingsError.folderMissing }
            if isTooBroad(resolved) { throw SettingsError.folderTooBroad }
            try Data("\(resolved)\n".utf8).write(to: URL(fileURLWithPath: env.projectsConfig), options: .atomic)
        }
        let json: [String: Any] = ["never_touch": new.neverTouch,
                                   "leftover_min_mb": SettingsStore.clamp(Double(new.leftoverMinimumMB)),
                                   "hidden": new.hidden]
        let dir = FS.parent(env.settingsFile)
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let data = try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: URL(fileURLWithPath: env.settingsFile), options: .atomic)
        return load()
    }
}
