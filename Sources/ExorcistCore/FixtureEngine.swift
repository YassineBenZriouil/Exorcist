// Sample data for screenshots, the demo and UI work. Never reads or writes the real disk.
import Foundation

public actor FixtureEngine: CleaningEngine {
    private var settings = Settings(projectsDirectory: "/Users/sample/Projects", neverTouch: ["client-archive"],
                                    leftoverMinimumMB: 1, hidden: ["cask:zoom": "Zoom"])
    private var removed = Set<String>()
    /// Seconds a scan takes per group, so the scanning state is visible; 0 for snapshots.
    private let delay: Double

    public init(delay: Double = 0.6) { self.delay = delay }

    public func scan(_ group: GroupKey) async -> [CleanItem] {
        if delay > 0 { try? await Task.sleep(nanoseconds: UInt64(delay * Double(GroupKey.allCases.firstIndex(of: group)! + 1) * 1e9)) }
        return FixtureEngine.items.filter { $0.group == group && !removed.contains($0.id) && settings.hidden[$0.id] == nil }
    }

    public func remove(_ id: CleanItem.ID) async -> RemovalResult {
        guard let item = FixtureEngine.items.first(where: { $0.id == id }), !removed.contains(id) else {
            return RemovalResult(ok: false, log: "Not found. Scan again and retry.", freedBytes: 0)
        }
        if delay > 0 { try? await Task.sleep(nanoseconds: UInt64(delay * 1.5e9)) }
        removed.insert(id)
        let verb = item.method == .trash ? "Moved to Trash" : "Deleted"
        var log = item.commands.map { "$ \($0.display)" }
        if !item.paths.isEmpty { log.append("\(verb): \(item.paths.count) of \(item.paths.count)") }
        return RemovalResult(ok: true, log: log.joined(separator: "\n\n"), freedBytes: item.size)
    }

    public func loadSettings() async -> Settings { settings }
    public func saveSettings(_ s: Settings) async throws -> Settings { settings = s; return s }
    public func projectNames() async -> [String] { ["atlas-web", "client-archive", "ledger-mobile", "north-api", "studio-site"] }

    static let gb: Int64 = 1_073_741_824, mb: Int64 = 1_048_576
    public static let items: [CleanItem] = {
        let h = "/Users/sample"
        func app(_ name: String, _ bid: String, _ v: String, _ size: Int64, store: Bool = false) -> CleanItem {
            CleanItem(id: "app:/Applications/\(name).app", group: .installed, name: name,
                      source: store ? .appStore : .manualInstall, detail: "\(v) · \(bid)",
                      action: "Moves the app and its leftover files to the Trash",
                      paths: ["/Applications/\(name).app", "\(h)/Library/Application Support/\(name)",
                              "\(h)/Library/Preferences/\(bid).plist", "\(h)/Library/Caches/\(bid)"],
                      method: .trash, size: size)
        }
        func cache(_ id: String, _ name: String, _ src: Source, _ detail: String, _ paths: [String],
                   _ size: Int64, cmds: [Command] = []) -> CleanItem {
            CleanItem(id: id, group: .caches, name: name, source: src, detail: detail,
                      action: "Deletes these for good", paths: paths, commands: cmds, size: size)
        }
        return [
            app("Final Cut Pro", "com.apple.FinalCut", "11.1", 6 * gb + 410 * mb, store: true),
            app("Unity Hub", "com.unity3d.unityhub", "3.11.0", 1 * gb + 220 * mb),
            app("Sketch", "com.bohemiancoding.sketch3", "101.2", 640 * mb),
            app("Blender", "org.blenderfoundation.blender", "4.4.1", 1 * gb + 870 * mb),
            CleanItem(id: "cask:docker", group: .installed, name: "Docker Desktop", source: .homebrewCask,
                      detail: "App to build and share containerised applications and microservices",
                      action: "Uninstalls the app and removes its settings and data (brew --zap)",
                      commands: [Command(["brew", "uninstall", "--cask", "--zap", "docker"])], size: 2 * gb + 100 * mb),
            CleanItem(id: "formula:ffmpeg", group: .installed, name: "ffmpeg", source: .homebrew,
                      detail: "Play, record, convert, and stream audio and video",
                      action: "", commands: [Command(["brew", "uninstall", "ffmpeg"])], size: 58 * mb),
            CleanItem(id: "formula:imagemagick", group: .installed, name: "imagemagick", source: .homebrew,
                      detail: "Tools and libraries to manipulate images in many formats",
                      action: "", commands: [Command(["brew", "uninstall", "imagemagick"])], size: 34 * mb),
            CleanItem(id: "npm:typescript", group: .installed, name: "typescript", source: .npmGlobal, detail: "5.9.3",
                      action: "", commands: [Command(["npm", "uninstall", "-g", "typescript"])], size: 23 * mb),
            CleanItem(id: "npm:eas-cli", group: .installed, name: "eas-cli", source: .npmGlobal, detail: "16.4.0",
                      action: "", commands: [Command(["npm", "uninstall", "-g", "eas-cli"])], size: 112 * mb),
            cache("xcode-derived", "Xcode DerivedData", .devCaches, "Rebuilt on next build.",
                  ["\(h)/Library/Developer/Xcode/DerivedData/Atlas-bqzv", "\(h)/Library/Developer/Xcode/DerivedData/Ledger-fkdq"], 14 * gb + 300 * mb),
            cache("python-cache", "pip & uv caches", .devCaches, "uv is often 20–60 GB.",
                  ["\(h)/Library/Caches/pip", "\(h)/.cache/uv"], 21 * gb + 700 * mb, cmds: [Command(["uv", "cache", "clean"])]),
            cache("npm-cache", "npm / yarn / pnpm / bun caches", .devCaches, "Downloaded packages; re-fetched when needed.",
                  ["\(h)/.npm/_cacache", "\(h)/Library/Caches/Yarn"], 4 * gb + 900 * mb,
                  cmds: [Command(["npm", "cache", "clean", "--force"])]),
            cache("gradle", "Gradle caches", .devCaches, "Version + dependency caches. Keeps wrapper, init.d, gradle.properties.",
                  ["\(h)/.gradle/caches/modules-2", "\(h)/.gradle/daemon"], 7 * gb + 200 * mb),
            cache("trash", "Empty the Trash", .systemCaches, "Everything currently in your Trash.",
                  ["\(h)/.Trash/old-export.mov", "\(h)/.Trash/Screenshot 2026-11-02.png"], 1 * gb + 600 * mb),
            cache("library-caches", "~/Library/Caches", .systemCaches, "App caches. Passwords, mail, iCloud, Photos are protected.",
                  ["\(h)/Library/Caches/com.spotify.client", "\(h)/Library/Caches/Google"], 3 * gb + 400 * mb),
            cache("sim-all", "All iOS simulators & runtimes", .heavyCleanup, "Xcode re-downloads them when needed.",
                  ["\(h)/Library/Developer/CoreSimulator/Caches"], 18 * gb + 800 * mb,
                  cmds: [Command(["xcrun", "simctl", "delete", "all"]), Command(["xcrun", "simctl", "runtime", "delete", "all"])]),
            CleanItem(id: "orphan:\(h)/Library/Application Support/Discord", group: .leftovers, name: "Discord",
                      source: .leftovers, detail: "In Application Support. No installed app seems to own this (best guess).",
                      action: "Moves these to the Trash", paths: ["\(h)/Library/Application Support/Discord"],
                      method: .trash, size: 890 * mb),
            CleanItem(id: "orphan:\(h)/Library/LaunchAgents/com.oldvpn.helper.plist", group: .leftovers,
                      name: "com.oldvpn.helper.plist", source: .leftovers,
                      detail: "In LaunchAgents. No installed app seems to own this (best guess).",
                      action: "Moves these to the Trash", paths: ["\(h)/Library/LaunchAgents/com.oldvpn.helper.plist"],
                      method: .trash, size: 4096),
            CleanItem(id: "project:\(h)/Projects/atlas-web", group: .projects, name: "atlas-web", source: .projectBuilds,
                      detail: "node_modules, Pods and build folders. Restore with npm install / pod install.",
                      action: "Deletes these for good", paths: ["\(h)/Projects/atlas-web/node_modules"], size: 912 * mb),
            CleanItem(id: "project:\(h)/Projects/ledger-mobile", group: .projects, name: "ledger-mobile", source: .projectBuilds,
                      detail: "node_modules, Pods and build folders. Restore with npm install / pod install.",
                      action: "Deletes these for good",
                      paths: ["\(h)/Projects/ledger-mobile/node_modules", "\(h)/Projects/ledger-mobile/ios/Pods",
                              "\(h)/Projects/ledger-mobile/android/app/build"],
                      commands: [Command(["pod", "deintegrate"], cwd: "\(h)/Projects/ledger-mobile/ios")], size: 2 * gb + 450 * mb),
            CleanItem(id: "images:\(h)/Projects/studio-site", group: .images, name: "studio-site: 7 unused images",
                      source: .unusedImages, detail: "Images no file in the project mentions by name.",
                      action: "Moves these to the Trash",
                      paths: (1...7).map { "\(h)/Projects/studio-site/public/img/hero-v\($0).png" }, method: .trash, size: 18 * mb),
        ]
    }()
}
