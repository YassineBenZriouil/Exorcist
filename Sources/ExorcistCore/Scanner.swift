// What to scan on macOS: the port of platforms/macos.py (installed software and caches).
import Foundation

struct Scanner: Sendable {
    let env: EngineEnvironment
    let settings: Settings
    var runner: any ToolRunner { env.runner }

    func scan(_ group: GroupKey) -> [CleanItem] {
        switch group {
        case .installed: installed()
        case .caches: caches()
        case .leftovers: leftovers()
        case .projects: projectItems()
        case .images: imageItems()
        }
    }

    // MARK: Items and sizes

    static let unsized: Int64 = -1

    /// One row (util.item). Without `size` it's measured later with `du`, for all rows at once.
    func item(_ id: String, _ group: GroupKey, _ name: String, _ source: Source, _ detail: String,
              paths: [String] = [], cmds: [Command] = [], pre: [Command] = [], method: RemovalMethod = .delete,
              size: Int64? = nil, action: String? = nil) -> CleanItem {
        let paths = paths.filter { !$0.isEmpty }
        let action = action ?? (paths.isEmpty ? "" : method == .trash ? "Moves these to the Trash" : "Deletes these for good")
        return CleanItem(id: id, group: group, name: name, source: source, detail: detail, action: action,
                         paths: paths, preCommands: pre, commands: cmds, method: method, size: size ?? Scanner.unsized)
    }

    /// Fills in every unmeasured size, several `du` runs at a time.
    func sized(_ items: [CleanItem]) -> [CleanItem] {
        let sizes = parallelMap(items) { $0.size == Scanner.unsized ? FS.du($0.paths, runner: runner) : $0.size }
        return zip(items, sizes).map { var i = $0; i.size = $1; return i }
    }

    func du(_ paths: [String]) -> Int64 { FS.du(paths, runner: runner) }

    // MARK: Installed software

    static let npmCore: Set<String> = ["npm", "corepack"]  // removing these breaks npm itself
    /// Exorcist itself: the native app and the old Python one.
    static let selfBundleIDs: Set<String> = ["com.ybz.exorcist", "local.exorcist"]
    static let libraryDirs = ["Application Support", "Caches", "Preferences", "Containers", "Group Containers",
                              "Saved Application State", "Logs", "HTTPStorages", "WebKit", "LaunchAgents", "Cookies"]

    func installed() -> [CleanItem] {
        var brewItems: [CleanItem] = [], caskApps = Set<String>(), npmItems: [CleanItem] = []
        let group = DispatchGroup()
        DispatchQueue.global(qos: .userInitiated).async(group: group) {
            (brewItems, caskApps) = self.brew()
        }
        DispatchQueue.global(qos: .userInitiated).async(group: group) {
            npmItems = self.npm()
        }
        group.wait()
        return sized(brewItems + npmItems + apps(skipping: caskApps))
    }

    func brew() -> ([CleanItem], Set<String>) {
        guard runner.has("brew") else { return ([], []) }
        let info = runner.run(["brew", "info", "--json=v2", "--installed"])
        let data = info.code == 0 ? (try? JSONSerialization.jsonObject(with: Data(info.stdout.utf8))) as? [String: Any] : nil
        let leaves = Set(runner.run(["brew", "leaves"]).stdout.split(whereSeparator: \.isWhitespace).map(String.init))
        let cellarOut = runner.run(["brew", "--cellar"]).stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        let cellar = cellarOut.isEmpty ? "/opt/homebrew/Cellar" : cellarOut
        var items: [CleanItem] = [], caskApps = Set<String>()
        for f in data?["formulae"] as? [[String: Any]] ?? [] {
            guard let name = f["name"] as? String, leaves.contains(name) else { continue }  // a dependency of something else
            items.append(item("formula:\(name)", .installed, name, .homebrew, f["desc"] as? String ?? "",
                              cmds: [Command(["brew", "uninstall", name])], size: du([FS.join(cellar, name)])))
        }
        for c in data?["casks"] as? [[String: Any]] ?? [] {
            guard let token = c["token"] as? String else { continue }
            var apps: [String] = []
            for artifact in c["artifacts"] as? [Any] ?? [] {
                if let dict = artifact as? [String: Any], let list = dict["app"] as? [Any] {
                    apps += list.compactMap { $0 as? String }
                }
            }
            caskApps.formUnion(apps)
            let name = (c["name"] as? [Any])?.first.map { "\($0)" } ?? token
            items.append(item("cask:\(token)", .installed, name, .homebrewCask, c["desc"] as? String ?? "",
                              cmds: [Command(["brew", "uninstall", "--cask", "--zap", token])],
                              size: du(apps.map { env.sys("Applications/\($0)") }),
                              action: "Uninstalls the app and removes its settings and data (brew --zap)"))
        }
        return (items, caskApps)
    }

    func npm() -> [CleanItem] {
        guard runner.has("npm") else { return [] }
        let out = runner.run(["npm", "ls", "-g", "--depth=0", "--json"]).stdout
        let rootOut = runner.run(["npm", "root", "-g"]).stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        let root = rootOut.isEmpty ? "/nonexistent" : rootOut
        let json = (try? JSONSerialization.jsonObject(with: Data(out.utf8))) as? [String: Any]
        let deps = json?["dependencies"] as? [String: Any] ?? [:]
        return deps.keys.sorted().filter { !Scanner.npmCore.contains($0) }.map { n in
            let version = (deps[n] as? [String: Any])?["version"] as? String ?? ""
            return item("npm:\(n)", .installed, n, .npmGlobal, version,
                        cmds: [Command(["npm", "uninstall", "-g", n])], size: du([FS.join(root, n)]))
        }
    }

    static func bundleInfo(_ app: String) -> [String: Any] {
        guard let data = FileManager.default.contents(atPath: FS.join(app, "Contents/Info.plist")) else { return [:] }
        return (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any] ?? [:]
    }

    func apps(skipping caskApps: Set<String>) -> [CleanItem] {
        var items: [CleanItem] = []
        for dir in env.appDirectories {
            for app in FS.glob(dir, "*.app") {
                if FS.isSymlink(app) || caskApps.contains(FS.name(app)) { continue }  // casks are listed under Homebrew
                let info = Scanner.bundleInfo(app)
                let bid = info["CFBundleIdentifier"] as? String ?? ""
                let fromStore = FS.lexists(FS.join(app, "Contents/_MASReceipt"))
                if (bid.hasPrefix("com.apple.") && !fromStore) || Scanner.selfBundleIDs.contains(bid.lowercased()) {
                    continue  // part of macOS, or Exorcist itself
                }
                let version = info["CFBundleShortVersionString"].map { "\($0)" } ?? ""
                let name = FS.stem(app)
                items.append(item("app:\(app)", .installed, name, fromStore ? .appStore : .manualInstall,
                                  [version, bid].filter { !$0.isEmpty }.joined(separator: " · "),
                                  paths: [app] + appLeftovers(bundleID: bid, name: name), method: .trash,
                                  action: "Moves the app and its leftover files to the Trash"))
            }
        }
        return items
    }

    /// `bid` appears in `name` as whole dot-separated components ("com.foo" in "group.com.foo.plist",
    /// not in "com.foobar").
    static func containsBundleID(_ name: String, _ bid: String) -> Bool {
        guard !bid.isEmpty else { return false }
        var search = name.startIndex..<name.endIndex
        while let r = name.range(of: bid, range: search) {
            let leftOK = r.lowerBound == name.startIndex || name[name.index(before: r.lowerBound)] == "."
            let rightOK = r.upperBound == name.endIndex || name[r.upperBound] == "."
            if leftOK && rightOK { return true }
            search = name.index(after: r.lowerBound)..<name.endIndex
        }
        return false
    }

    static func stripDataSuffix(_ s: String) -> String {
        var s = s
        for suffix in [".plist", ".savedstate", ".binarycookies"] where s.hasSuffix(suffix) { s.removeLast(suffix.count) }
        return s
    }

    func appLeftovers(bundleID: String, name: String) -> [String] {
        let bid = bundleID.lowercased(), name = name.lowercased()
        var found: [String] = []
        for d in Scanner.libraryDirs {
            for e in FS.children(env.lib(d)) {
                let n = FS.name(e).lowercased()
                if Scanner.containsBundleID(n, bid) || Scanner.stripDataSuffix(n) == name { found.append(e) }
            }
        }
        return found
    }

    // MARK: Caches

    /// Inside ~/Library/Caches, never touch these (data-loss risk or non-cache state).
    static let protectedCachePrefixes = [
        "com.apple.keychainaccess", "com.apple.iCloudHelper", "com.apple.bird", "com.apple.cloudd",
        "com.apple.Mail", "com.apple.mail", "com.apple.MobileSync", "com.apple.AddressBook", "com.apple.Notes",
        "com.apple.Photos", "com.apple.PhotoBoothApp", "com.apple.Music", "com.apple.Safari", "com.apple.WebKit",
        "com.apple.Messages", "com.apple.imessage", "com.apple.passd", "com.apple.akd",
        "com.apple.identityservicesd", "com.apple.appleaccount", "com.apple.AppleAccountService", "1Password",
        "com.1password", "com.agilebits", "com.bitwarden", "Bitwarden", "Backups", "Backup", "License",
        "Licenses", "Credentials"]
    // Oldest supported React Native = 0.65; NDK / build-tools versions its templates use.
    static let keepNDK: Set<String> = ["21.4.7075529", "23.1.7779620", "25.1.8937393", "26.1.10909125", "27.1.12297006"]
    static let keepBuildTools: Set<String> = ["30.0.2", "31.0.0", "33.0.0", "34.0.0"]

    func caches() -> [CleanItem] {
        let has = { (tool: String) in runner.has(tool) }
        let h = env.home
        func home(_ p: String) -> String { FS.join(h, p) }
        func lib(_ p: String) -> String { env.lib(p) }
        let x = lib("Developer/Xcode"), sdk = env.androidSDK
        func xc(_ p: String) -> String { FS.join(x, p) }
        func sdkp(_ p: String) -> String { FS.join(sdk, p) }
        let dev = Source.devCaches, sysc = Source.systemCaches, heavy = Source.heavyCleanup
        func c(_ argv: String...) -> Command { Command(argv) }

        var items: [CleanItem] = [
            item("gradle", .caches, "Gradle caches", dev, "Version + dependency caches. Keeps wrapper, init.d, gradle.properties.",
                 paths: FS.glob(home(".gradle"), "caches/[0-9]*", "caches/modules-2", "caches/transforms-*",
                                "caches/build-cache-*", "caches/jars-*", "caches/journal-*", "caches/kotlin-dsl",
                                "daemon", "workers"),
                 pre: [c("pkill", "-f", "GradleDaemon")] + (has("gradle") ? [c("gradle", "--stop")] : [])),
            item("xcode-derived", .caches, "Xcode DerivedData", dev, "Rebuilt on next build.",
                 paths: FS.children(xc("DerivedData"))),
            item("xcode-cache", .caches, "Xcode app cache", dev, "", paths: [lib("Caches/com.apple.dt.Xcode")]),
            item("xcode-device", .caches, "Xcode device support & simulator junk", dev,
                 "DeviceSupport is re-made when you plug in a device.",
                 paths: ["iOS", "watchOS", "tvOS", "xrOS"].flatMap { FS.children(xc("\($0) DeviceSupport")) }
                     + [lib("Developer/CoreSimulator/Caches")] + FS.children(xc("iOS Device Logs")),
                 cmds: has("xcrun") ? [c("xcrun", "simctl", "delete", "unavailable")] : []),
            item("rn-temp", .caches, "Watchman & Metro temp", dev, "React Native bundler caches.",
                 paths: FS.glob(env.tempDirectory, "react-*", "metro-*", "haste-map-*"),
                 pre: has("watchman") ? [c("watchman", "watch-del-all")] : []),
            item("npm-cache", .caches, "npm / yarn / pnpm / bun caches", dev, "",
                 paths: [home(".npm/_cacache"), home(".npm/_npx"), home(".npm/_logs"), lib("Caches/Yarn"),
                         home(".yarn/berry/cache"), lib("pnpm/store"), home(".pnpm-store"), home(".bun/install/cache")],
                 cmds: (has("npm") ? [c("npm", "cache", "clean", "--force")] : [])
                     + (has("yarn") ? [c("yarn", "cache", "clean")] : [])
                     + (has("pnpm") ? [c("pnpm", "store", "prune")] : [])),
            item("pods-cache", .caches, "CocoaPods & Carthage caches", dev, "",
                 paths: [lib("Caches/CocoaPods"), lib("Caches/org.carthage.CarthageKit")],
                 cmds: has("pod") ? [c("pod", "cache", "clean", "--all")] : []),
            item("python-cache", .caches, "pip & uv caches", dev, "uv is often 20–60 GB.",
                 paths: [lib("Caches/pip"), home(".cache/uv")],
                 // claude-mem's chroma-mcp holds the uv cache lock for its whole life
                 cmds: has("uv") ? [c("uv", "cache", "clean")] : [],
                 pre: has("uv") ? [c("pkill", "-f", "chroma-mcp")] : []),
            item("swiftpm", .caches, "SwiftPM caches", dev, "",
                 paths: [lib("Caches/org.swift.swiftpm"), lib("org.swift.swiftpm")]),
            item("brew-cache", .caches, "Homebrew old versions & downloads", dev, "",
                 paths: has("brew") ? [runner.run(["brew", "--cache"]).stdout.trimmingCharacters(in: .whitespacesAndNewlines)] : [],
                 cmds: has("brew") ? [c("brew", "cleanup", "-s")] : []),
            item("android-studio", .caches, "Android Studio & JetBrains caches", dev, "Also Java heap dumps in your home folder.",
                 paths: [home(".android/build-cache"), home(".android/cache")] + FS.glob(lib("Caches/Google"), "AndroidStudio*")
                     + [lib("Caches/JetBrains")] + FS.glob(h, "*.hprof")),
            item("editors", .caches, "VS Code & Cursor caches", dev, "Caches only, never settings or extensions.",
                 paths: ["Code", "Code - Insiders", "Cursor"].flatMap { app in
                     ["Cache", "CachedData", "Code Cache", "GPUCache", "DawnGraphiteCache", "DawnWebGPUCache", "logs"]
                         .map { lib("Application Support/\(app)/\($0)") }
                 } + [lib("Caches/com.microsoft.VSCode.ShipIt")]),
            item("trash", .caches, "Empty the Trash", sysc, "Everything currently in your Trash.",
                 paths: FS.children(env.trashDirectory)),
            item("logs", .caches, "Logs & crash reports", sysc, "",
                 paths: FS.children(lib("Logs")) + FS.children(lib("Application Support/CrashReporter")),
                 cmds: has("qlmanage") ? [c("qlmanage", "-r", "cache")] : []),
            item("media-analysis", .caches, "Media Analysis cache", sysc, "Photos' face/scene analysis cache.",
                 paths: [lib("Containers/com.apple.mediaanalysisd/Data")]),
            item("go-cargo", .caches, "Go & Cargo module caches", heavy, "Re-downloaded on next build.",
                 paths: [home(".cargo/registry/cache"), home(".cargo/registry/src")],
                 cmds: has("go") ? [c("go", "clean", "-cache", "-modcache", "-fuzzcache")] : []),
            item("brew-prune", .caches, "Homebrew: every cached download", heavy, "",
                 cmds: has("brew") ? [c("brew", "cleanup", "-s", "--prune=all")] : []),
            // Archives hold the builds and dSYMs you shipped, so they go to the Trash, not away for good.
            item("xcode-archives", .caches, "Xcode Archives", heavy, "Old app builds you archived for the App Store.",
                 paths: FS.children(xc("Archives")), method: .trash),
            item("android-emulator", .caches, "Android emulator, system images & AVDs", heavy,
                 "Skipped while an emulator is running.",
                 paths: [sdkp("emulator"), sdkp("system-images"), sdkp("skins"), home(".android/avd")]),
            item("android-sdk-old", .caches, "Old Android NDKs, build-tools & platforms", heavy,
                 "Versions no React Native ≥ 0.65 template uses.", paths: oldAndroidSDK()),
            item("core-device", .caches, "CoreDevice service cache", heavy, "",
                 paths: [lib("Containers/com.apple.CoreDevice.CoreDeviceService/Data/Library/Caches")]),
        ]
        if has("xcrun") {
            items.append(item("sim-all", .caches, "All iOS simulators & runtimes", heavy, "Xcode re-downloads them when needed.",
                              paths: [lib("Developer/CoreSimulator/Caches"), xc("UserData/Previews")],
                              cmds: [c("xcrun", "simctl", "delete", "all"), c("xcrun", "simctl", "runtime", "delete", "all")],
                              pre: [c("xcrun", "simctl", "shutdown", "all")],
                              size: du([lib("Developer/CoreSimulator")])))
        }
        if has("docker") && runner.run(["docker", "info"], cwd: nil, timeout: 20).code == 0 {
            items.append(item("docker", .caches, "Docker build cache & unused images", dev, "Volumes are kept.",
                              cmds: [c("docker", "builder", "prune", "-af"), c("docker", "system", "prune", "-af")]))
        }
        // ~/Library/Caches last, without anything another row already covers or the protected list.
        let claimed = Set(items.flatMap(\.paths))
        items.append(item("library-caches", .caches, "~/Library/Caches", sysc, "App caches. Passwords, mail, iCloud, Photos are protected.",
                          paths: FS.children(lib("Caches")) { p in
                              let n = FS.name(p)
                              return !claimed.contains(p) && !Scanner.protectedCachePrefixes.contains { pre in
                                  n == pre || n.hasPrefix(pre + ".") || n.hasPrefix(pre + "-")
                              }
                          }))
        return sized(items).filter { $0.size > 0 || !$0.commands.isEmpty }
    }

    func oldAndroidSDK() -> [String] {
        let sdk = env.androidSDK
        // Leading digits, so "android-33-ext4" counts as 33 (Python read it as 0 and called it old).
        func major(_ v: String) -> Int { Int(v.prefix(while: { $0.isASCII && $0.isNumber })) ?? 0 }
        var found = FS.children(FS.join(sdk, "ndk")) { FS.isDir($0) && !Scanner.keepNDK.contains(FS.name($0)) && major(FS.name($0)) < 28 }
        found += [FS.join(sdk, "ndk-bundle"), FS.join(sdk, "sources")]
        found += FS.children(FS.join(sdk, "build-tools")) { d in
            let n = FS.name(d)
            return FS.isDir(d) && (n.contains("-rc") || (!Scanner.keepBuildTools.contains(n) && major(n) < 35))
        }
        found += FS.glob(FS.join(sdk, "platforms"), "android-*").filter { d in
            let v = String(FS.name(d).dropFirst("android-".count))
            return major(v) < 30 && (v.first?.isNumber ?? false)
        }
        return found
    }
}

/// Map in parallel (a few `du` runs at once), keeping order.
func parallelMap<T, R>(_ items: [T], _ transform: (T) -> R) -> [R] {
    guard items.count > 1 else { return items.map(transform) }
    var results = [R?](repeating: nil, count: items.count)
    let lock = NSLock()
    DispatchQueue.concurrentPerform(iterations: items.count) { i in
        let r = transform(items[i])
        lock.lock(); results[i] = r; lock.unlock()
    }
    return results.map { $0! }
}
