// Where the engine looks and what it runs. Tests point every root at temp folders and use a fake runner.
import Foundation

public struct EngineEnvironment: Sendable {
    /// The user's home folder.
    public var home: String
    /// Prefix for system folders (/Applications, /System, /Library, /usr...). "/" on a real Mac.
    public var systemRoot: String
    /// Folders scanned for .app bundles.
    public var appDirectories: [String]
    /// Android SDK; nil = ANDROID_HOME / ANDROID_SDK_ROOT from the login shell, else ~/Library/Android/sdk.
    public var androidSDKOverride: String?
    /// Temp folder for the Metro/Watchman row; nil = TMPDIR from the login shell, else /tmp/.
    public var tempDirectoryOverride: String?
    public var runner: any ToolRunner

    public init(home: String, systemRoot: String = "/", appDirectories: [String]? = nil,
                androidSDK: String? = nil, tempDirectory: String? = nil, runner: any ToolRunner) {
        self.home = home
        self.systemRoot = systemRoot
        self.appDirectories = appDirectories ?? [FS.join(systemRoot, "Applications"), FS.join(home, "Applications"),
                                                 FS.join(home, "Documents/App")]
        self.androidSDKOverride = androidSDK
        self.tempDirectoryOverride = tempDirectory
        self.runner = runner
    }

    /// The real Mac: the user's home and the login-shell tools. Cheap; the shell is asked on first use.
    public static func live() -> EngineEnvironment {
        EngineEnvironment(home: NSHomeDirectory(), runner: ProcessRunner.login)
    }

    /// A system path under `systemRoot`.
    func sys(_ path: String) -> String { FS.join(systemRoot, path) }
    func home(_ path: String) -> String { FS.join(home, path) }
    var library: String { home("Library") }
    func lib(_ path: String) -> String { FS.join(library, path) }

    var androidSDK: String {
        androidSDKOverride ?? runner.environmentValue("ANDROID_HOME") ?? runner.environmentValue("ANDROID_SDK_ROOT")
            ?? lib("Android/sdk")
    }
    var tempDirectory: String { tempDirectoryOverride ?? runner.environmentValue("TMPDIR") ?? "/tmp/" }
    var trashDirectory: String { home(".Trash") }
    var settingsFile: String { lib("Application Support/Exorcist/settings.json") }
    /// Shared with the old clean script, which reads the projects folder from here.
    var projectsConfig: String { home(".cleanpc_config") }
}
