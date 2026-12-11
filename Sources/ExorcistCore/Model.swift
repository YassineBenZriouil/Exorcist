// The contract between the engine (ExorcistCore) and the app. Additive changes only; anything
// else is agreed first, because the app and the engine are written against it at the same time.
import Foundation

/// The scan groups, shown in this order. Each is scanned on its own, so the list fills in as they finish.
public enum GroupKey: String, CaseIterable, Codable, Sendable, Identifiable {
    case installed, caches, leftovers, projects, images
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .installed: "Installed apps & tools"
        case .caches: "Caches"
        case .leftovers: "Leftovers"
        case .projects: "Project builds"
        case .images: "Unused images"
        }
    }
}

/// Where an item comes from; the app's filter chips.
public enum Source: String, CaseIterable, Codable, Sendable {
    case homebrew, homebrewCask, npmGlobal, appStore, manualInstall
    case projectBuilds, devCaches, systemCaches, heavyCleanup, leftovers, unusedImages
    public var label: String {
        switch self {
        case .homebrew: "Homebrew"
        case .homebrewCask: "Homebrew Cask"
        case .npmGlobal: "npm (global)"
        case .appStore: "App Store"
        case .manualInstall: "Manual install"
        case .projectBuilds: "Project builds"
        case .devCaches: "Dev caches"
        case .systemCaches: "System caches"
        case .heavyCleanup: "Heavy cleanup"
        case .leftovers: "Leftovers"
        case .unusedImages: "Unused images"
        }
    }
}

/// `trash` can be undone from the Trash; `delete` is gone for good.
public enum RemovalMethod: String, Codable, Sendable { case delete, trash }

/// A command the engine runs, never through a shell.
public struct Command: Hashable, Codable, Sendable {
    public var argv: [String]
    public var cwd: String?
    public init(_ argv: [String], cwd: String? = nil) { self.argv = argv; self.cwd = cwd }
    /// What the confirm dialog shows, shell-quoted, e.g. `cd '/a b' && pod deintegrate`.
    public var display: String {
        let quoted = argv.map(Command.quote).joined(separator: " ")
        return cwd.map { "cd \(Command.quote($0)) && \(quoted)" } ?? quoted
    }
    static func quote(_ s: String) -> String {
        if !s.isEmpty, s.allSatisfy({ $0.isLetter || $0.isNumber || "@%+=:,./-_".contains($0) }) { return s }
        return "'" + s.replacingOccurrences(of: "'", with: "'\"'\"'") + "'"
    }
}

/// One row in the list.
public struct CleanItem: Identifiable, Hashable, Codable, Sendable {
    public var id: String
    public var group: GroupKey
    public var name: String
    public var source: Source
    /// One factual line under the name.
    public var detail: String
    /// What removing it does, in plain words ("Moves the app and its leftover files to the Trash").
    public var action: String
    public var paths: [String]
    /// Best-effort commands run first (stop a daemon); their failure doesn't fail the removal.
    public var preCommands: [Command]
    /// Commands that do the removal; a non-zero exit fails it.
    public var commands: [Command]
    public var method: RemovalMethod
    /// Bytes on disk.
    public var size: Int64

    public init(id: String, group: GroupKey, name: String, source: Source, detail: String, action: String,
                paths: [String] = [], preCommands: [Command] = [], commands: [Command] = [],
                method: RemovalMethod = .delete, size: Int64 = 0) {
        self.id = id; self.group = group; self.name = name; self.source = source; self.detail = detail
        self.action = action; self.paths = paths; self.preCommands = preCommands; self.commands = commands
        self.method = method; self.size = size
    }
}

public struct Settings: Codable, Equatable, Sendable {
    /// Where the user's projects live ("" = not set). Shared with the old clean script via ~/.cleanpc_config.
    public var projectsDirectory: String
    /// Project folder names never scanned or cleaned.
    public var neverTouch: [String]
    /// Leftovers smaller than this are not listed (LaunchAgents always are).
    public var leftoverMinimumMB: Int
    /// Hidden item ids → their name when hidden.
    public var hidden: [String: String]

    public init(projectsDirectory: String = "", neverTouch: [String] = ["codepush-cli-v1"],
                leftoverMinimumMB: Int = 1, hidden: [String: String] = [:]) {
        self.projectsDirectory = projectsDirectory; self.neverTouch = neverTouch
        self.leftoverMinimumMB = leftoverMinimumMB; self.hidden = hidden
    }
}

public struct RemovalResult: Sendable, Equatable {
    public var ok: Bool
    /// Commands run with their trimmed output, what was trashed/deleted, what couldn't be removed.
    public var log: String
    public var freedBytes: Int64
    public init(ok: Bool, log: String, freedBytes: Int64) { self.ok = ok; self.log = log; self.freedBytes = freedBytes }
}

public enum SettingsError: Error, Equatable, LocalizedError {
    case folderMissing, folderTooBroad, folderRequired
    public var errorDescription: String? {
        switch self {
        case .folderMissing: "That folder doesn't exist."
        case .folderRequired: "The projects folder can't be cleared. Choose another one instead."
        case .folderTooBroad: "That folder is too broad to use as a projects folder."
        }
    }
}

/// What the app talks to. `LiveEngine` touches the real Mac; `FixtureEngine` is sample data for
/// screenshots, demos and UI work, and never touches the disk.
public protocol CleaningEngine: Sendable {
    /// Hidden items are already left out. Only items returned by the latest scan can be removed.
    func scan(_ group: GroupKey) async -> [CleanItem]
    /// Removes an item from the latest scan; refuses anything else or anything protected.
    func remove(_ id: CleanItem.ID) async -> RemovalResult
    func loadSettings() async -> Settings
    /// Validates (projects folder exists and isn't too broad), saves and returns what was saved.
    func saveSettings(_ settings: Settings) async throws -> Settings
    /// Project folder names in the projects folder (never-touch ones included), for Settings.
    func projectNames() async -> [String]
}

public enum Engines {
    /// `EXORCIST_FIXTURES=1` (or `--fixtures`) gives the sample-data engine.
    public static func make(arguments: [String] = CommandLine.arguments,
                            environment: [String: String] = ProcessInfo.processInfo.environment) -> any CleaningEngine {
        if environment["EXORCIST_FIXTURES"] == "1" || arguments.contains("--fixtures") { return FixtureEngine() }
        return LiveEngine()
    }
}
