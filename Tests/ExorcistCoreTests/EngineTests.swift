import Foundation
import Testing
@testable import ExorcistCore

// MARK: Safety

@Suite struct SafetyTests {
    @Test func protectedPathsAreRefused() {
        let t = TempDir(), home = t.dir("home")
        let s = Safety(home: home)
        for p in ["/", "/Applications", "/Users", "/System", "/private/tmp", "/tmp", home, "\(home)/Library",
                  "\(home)/Documents", "\(home)/.ssh", "\(home)/Library/Developer/Xcode", NSHomeDirectory()] {
            #expect(!s.isSafe(p), "\(p) should be refused")
        }
        #expect(s.isSafe("\(home)/Library/Caches/foo"))
        #expect(s.isSafe("\(home)/Library/Developer/Xcode/DerivedData/App-abc"))
    }

    @Test func ancestorsOfProtectedPathsAreRefused() {
        let t = TempDir(), home = t.dir("home")
        let s = Safety(home: home)
        #expect(!s.isSafe("\(home)/Library/Developer"))  // holds ~/Library/Developer/Xcode
        #expect(!s.isSafe(t.path))  // holds the home folder
        #expect(!s.isSafe(FS.parent(NSHomeDirectory()) + "/" + FS.name(NSHomeDirectory()) + "/Documents"))
    }

    @Test func comparisonIgnoresCase() {
        let t = TempDir(), home = t.dir("home")
        let s = Safety(home: home)
        #expect(!s.isSafe("/APPLICATIONS"))
        #expect(!s.isSafe("/users"))
        #expect(!s.isSafe(home.uppercased()))
        #expect(!s.isSafe("\(home)/library"))
        #expect(!s.isSafe("\(home)/library/DEVELOPER"))
    }

    @Test func relativeDotAndTrailingSlashFormsAreRefused() {
        let t = TempDir(), home = t.dir("home")
        let s = Safety(home: home)
        #expect(!s.isSafe("relative/path"))
        #expect(!s.isSafe(""))
        #expect(!s.isSafe("\(home)/../\(FS.name(home))"))
        #expect(!s.isSafe("\(home)/Library/Caches/../.."))
        #expect(!s.isSafe("\(home)/."))
        #expect(!s.isSafe("\(home)/"))  // trailing slash used to slip past the Python check
        #expect(!s.isSafe("\(FS.parent(home))//\(FS.name(home))"))
    }

    @Test func symlinkedParentIsResolved() throws {
        let t = TempDir(), home = t.dir("home")
        t.dir("home/Library")
        let link = t.url("link")
        try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: home)
        let s = Safety(home: home)
        #expect(!s.isSafe("\(link)/Library"))
        #expect(!s.isSafe("\(link)/Documents"))
        #expect(s.isSafe("\(link)/Library/Caches/foo"))
        // The last component is never followed: removing the link itself is fine.
        #expect(s.isSafe(link))
    }
}

// MARK: Deleting and trashing

@Suite struct RemoverTests {
    @Test func trashNamesNeverCollide() {
        let t = TempDir(), trash = t.dir("Trash")
        t.file("Trash/a.png"); t.file("Trash/a 1.png"); t.dir("Trash/Foo.app"); t.file("Trash/.zshrc")
        #expect(Remover.trashDestination(for: "a.png", in: trash) == "\(trash)/a 2.png")
        #expect(Remover.trashDestination(for: "Foo.app", in: trash) == "\(trash)/Foo 1.app")
        #expect(Remover.trashDestination(for: ".zshrc", in: trash) == "\(trash)/.zshrc 1")
        #expect(Remover.trashDestination(for: "new.txt", in: trash) == "\(trash)/new.txt")
    }

    @Test func trashMovesWithUniqueNames() {
        let t = TempDir(), env = testEnvironment(t)
        let first = t.file("a/logo.png", "one"), second = t.file("b/logo.png", "two")
        t.file("home/.Trash/logo.png", "old")
        let r = Remover(safety: Safety(home: env.home), trashDirectory: env.trashDirectory, runner: env.runner)
        #expect(r.trash([first, second]).isEmpty)
        #expect(!FS.lexists(first) && !FS.lexists(second))
        let names = Set(FS.children(env.trashDirectory).map(FS.name))
        #expect(names == ["logo.png", "logo 1.png", "logo 2.png"])
    }

    @Test func trashRefusesProtectedPaths() {
        let t = TempDir(), env = testEnvironment(t)
        let r = Remover(safety: Safety(home: env.home), trashDirectory: env.trashDirectory, runner: env.runner)
        let errors = r.trash([FS.join(env.home, "Documents")])
        #expect(errors.count == 1 && errors[0].contains("refused"))
    }

    @Test func deleteRemovesTreesAndLinksWithoutFollowing() throws {
        let t = TempDir(), env = testEnvironment(t)
        let keep = t.file("keep/important.txt")
        t.file("junk/a/b/c.txt"); t.file("junk/d.txt")
        try FileManager.default.createSymbolicLink(atPath: t.url("junk/link"), withDestinationPath: t.url("keep"))
        let r = Remover(safety: Safety(home: env.home), trashDirectory: env.trashDirectory, runner: env.runner)
        #expect(r.delete([t.url("junk")]).isEmpty)
        #expect(!FS.lexists(t.url("junk")))
        #expect(FS.exists(keep))
    }

    @Test func deleteReportsRealFailures() throws {
        let t = TempDir(), env = testEnvironment(t)
        t.file("locked/inner/file.txt")
        let inner = t.url("locked/inner")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: inner)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: inner) }
        let r = Remover(safety: Safety(home: env.home), trashDirectory: env.trashDirectory, runner: env.runner)
        let errors = r.delete([t.url("locked"), env.home])
        #expect(errors.count == 2)
        #expect(errors[0].hasPrefix(t.url("locked") + ": ") && errors[0].contains("file.txt"))
        #expect(errors[1].contains("refused, protected folder"))
        #expect(FS.lexists(t.url("locked/inner/file.txt")))
    }
}

// MARK: App leftovers and orphans

@Suite struct LeftoverTests {
    @Test func bundleIDMatchesOnBoundariesOnly() {
        #expect(Scanner.containsBundleID("com.foo", "com.foo"))
        #expect(Scanner.containsBundleID("com.foo.plist", "com.foo"))
        #expect(Scanner.containsBundleID("group.com.foo", "com.foo"))
        #expect(Scanner.containsBundleID("abcde12345.com.foo.shared", "com.foo"))
        #expect(!Scanner.containsBundleID("com.foobar", "com.foo"))
        #expect(!Scanner.containsBundleID("com.foobar.plist", "com.foo"))
        #expect(!Scanner.containsBundleID("xcom.foo", "com.foo"))
        #expect(Scanner.containsBundleID("com.foobar.com.foo", "com.foo"))  // second occurrence counts
        #expect(!Scanner.containsBundleID("anything", ""))
    }

    @Test func appLeftoversUseBoundariesAndName() {
        let t = TempDir(), env = testEnvironment(t)
        for p in ["Application Support/com.foo", "Application Support/com.foobar", "Preferences/com.foo.plist",
                  "Preferences/com.foobar.plist", "Group Containers/group.com.foo", "Application Support/Foo",
                  "Saved Application State/foo.savedState", "Caches/xcom.foo"] {
            t.dir("home/Library/\(p)")
        }
        let scanner = Scanner(env: env, settings: Settings())
        let found = Set(scanner.appLeftovers(bundleID: "com.Foo", name: "Foo").map { String($0.dropFirst(env.library.count + 1)) })
        #expect(found == ["Application Support/com.foo", "Preferences/com.foo.plist", "Group Containers/group.com.foo",
                          "Application Support/Foo", "Saved Application State/foo.savedState"])
    }

    @Test func installedAppsSkipExorcistAndMacOS() {
        let t = TempDir(), env = testEnvironment(t)
        t.plist("root/Applications/Exorcist.app/Contents/Info.plist", ["CFBundleIdentifier": "com.ybz.exorcist"])
        t.plist("root/Applications/Old Exorcist.app/Contents/Info.plist", ["CFBundleIdentifier": "local.exorcist"])
        t.plist("root/Applications/Safari.app/Contents/Info.plist", ["CFBundleIdentifier": "com.apple.Safari"])
        t.plist("root/Applications/Pages.app/Contents/Info.plist", ["CFBundleIdentifier": "com.apple.iWork.Pages",
                                                                   "CFBundleShortVersionString": "14.0"])
        t.file("root/Applications/Pages.app/Contents/_MASReceipt/receipt")
        t.plist("home/Documents/App/Splits.app/Contents/Info.plist", ["CFBundleIdentifier": "com.ybz.splits"])
        t.plist("home/Applications/Tool.app/Contents/Info.plist", ["CFBundleIdentifier": "com.tool"])
        let items = Scanner(env: env, settings: Settings()).installed()
        #expect(Set(items.map(\.name)) == ["Pages", "Splits", "Tool"])
        let pages = items.first { $0.name == "Pages" }!
        #expect(pages.source == .appStore && pages.method == .trash && pages.detail == "14.0 · com.apple.iWork.Pages")
        #expect(items.first { $0.name == "Splits" }!.source == .manualInstall)
    }

    @Test func caskActionIsHonestAndFormulaeAreLeavesOnly() {
        let t = TempDir()
        let json = #"{"formulae":[{"name":"ffmpeg","desc":"Video"},{"name":"libpng","desc":"dep"}],"casks":[{"token":"zoom","name":["Zoom"],"desc":"Meetings","artifacts":[{"app":["zoom.us.app"]}]}]}"#
        let runner = FakeRunner(tools: ["brew"]) { argv, _ in
            switch argv.dropFirst().first {
            case "info": ToolResult(code: 0, stdout: json)
            case "leaves": ToolResult(code: 0, stdout: "ffmpeg\n")
            default: ToolResult(code: 0, stdout: "")
            }
        }
        let env = testEnvironment(t, runner: runner)
        t.plist("root/Applications/zoom.us.app/Contents/Info.plist", ["CFBundleIdentifier": "us.zoom.xos"])
        let items = Scanner(env: env, settings: Settings()).installed()
        #expect(items.map(\.id).sorted() == ["cask:zoom", "formula:ffmpeg"])  // the cask's app isn't listed twice
        let zoom = items.first { $0.id == "cask:zoom" }!
        #expect(zoom.action == "Uninstalls the app and removes its settings and data (brew --zap)")
        #expect(zoom.commands == [Command(["brew", "uninstall", "--cask", "--zap", "zoom"])])
    }

    @Test func orphansAndLaunchAgents() {
        let t = TempDir(), env = testEnvironment(t)
        t.file("home/Library/Application Support/GoneApp/data.bin", String(repeating: "x", count: 2_000_000))
        t.file("home/Library/Application Support/TinyGone/data.bin", "x")
        t.file("home/Library/Application Support/Exorcist/settings.json", String(repeating: "x", count: 2_000_000))
        t.file("home/Library/Preferences/com.ybz.exorcist.plist", String(repeating: "x", count: 2_000_000))
        t.plist("home/Library/LaunchAgents/oldagent.plist", ["Program": "/nonexistent/bin/agent"])
        t.plist("home/Library/LaunchAgents/com.live.agent.plist", ["Program": t.file("bin/live")])
        t.plist("root/Applications/Live.app/Contents/Info.plist", ["CFBundleIdentifier": "com.installed.app"])
        t.dir("home/Library/Application Support/com.installed.app.helper")
        let items = Scanner(env: env, settings: Settings(leftoverMinimumMB: 1)).leftovers()
        // TinyGone is under 1 MB; the agent with a live program and the installed app's data are owned.
        #expect(Set(items.map(\.name)) == ["GoneApp", "oldagent.plist"])
        #expect(items.allSatisfy { $0.method == .trash && $0.source == .leftovers })
    }

    @Test func launchAgentIsNotItsOwnOwner() {
        let inv = OrphanInventory(agents: ["oldagent", "com.other.thing"])
        #expect(!Scanner.hasOwner("oldagent.plist", inv, selfAgent: "oldagent"))
        #expect(Scanner.hasOwner("oldagent", inv))  // a folder named like an agent still counts as owned
        #expect(Scanner.hasOwner("other", inv))
    }

    @Test func dumpParsing() {
        let dump = """
            path:          /Applications/Foo.app (0x1a2b)
            identifier:    com.foo.app
            name:   Foo
        bundle: com.apple.something.Helper and com.apple.dt.
        """
        #expect(Scanner.dumpValues(dump, key: "identifier") == ["com.foo.app"])
        #expect(Scanner.dumpValues(dump, key: "name") == ["Foo"])
        #expect(Scanner.appleTokens(dump) == ["Helper", ""])
        #expect(Scanner.norm("Foo-Bar_2.app") == "foobar2app")
    }
}

// MARK: Caches

@Suite struct CacheTests {
    @Test func cacheRowsAndClaimedPaths() {
        let t = TempDir()
        let runner = FakeRunner(tools: ["xcrun"])
        let env = testEnvironment(t, runner: runner)
        t.file("home/Library/Developer/Xcode/Archives/2026-01-01/App.xcarchive/Info.plist")
        t.file("home/Library/Developer/Xcode/DerivedData/App-abc/x.o")
        t.file("home/Library/Caches/com.apple.dt.Xcode/cache.db")
        t.file("home/Library/Caches/com.spotify.client/data")
        t.file("home/Library/Caches/com.apple.Safari/history")
        t.file("home/Library/Caches/1Password-agent/x")
        t.file("home/Library/Android/sdk/platforms/android-28/x")
        t.file("home/Library/Android/sdk/platforms/android-33-ext4/x")
        t.file("home/Library/Android/sdk/build-tools/34.0.0/x")
        t.file("home/Library/Android/sdk/build-tools/29.0.3/x")
        let items = Scanner(env: env, settings: Settings()).caches()
        let byID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        #expect(byID["xcode-archives"]?.method == .trash)
        #expect(byID["xcode-archives"]?.action == "Moves these to the Trash")
        #expect(byID["xcode-derived"]?.method == .delete)
        #expect(byID["library-caches"]?.paths == [t.url("home/Library/Caches/com.spotify.client")])
        #expect(byID["android-sdk-old"]?.paths.filter(FS.lexists).sorted()
                == [t.url("home/Library/Android/sdk/build-tools/29.0.3"), t.url("home/Library/Android/sdk/platforms/android-28")])
        #expect(byID["sim-all"] != nil && byID["xcode-device"]?.commands.isEmpty == false)  // rows with commands stay
        #expect(byID["gradle"] == nil)  // nothing to free, no commands
        #expect(items.allSatisfy { $0.size > 0 || !$0.commands.isEmpty })
        // Scanning ran nothing but lookups: no pkill, no simctl.
        #expect(runner.calls.isEmpty)
    }
}

// MARK: Projects and images

@Suite struct ProjectTests {
    func setUp(_ t: TempDir) {
        t.file("Projects/app/package.json", "{}")
        t.file("Projects/app/node_modules/x/index.js")
        t.file("Projects/app/ios/Podfile")
        t.file("Projects/app/ios/Pods/p.h")
        t.file("Projects/app/android/app/build/out.apk")
        t.file("Projects/notaproject/README.md")
        t.file("Projects/skipme/package.json")
        t.file("Projects/skipme/node_modules/y.js")
        t.file("Projects/.hidden/package.json")
        t.file("Projects/.hidden/node_modules/y.js")
        t.file("Projects/clean/Cargo.toml")
    }

    @Test func junkDiscovery() {
        let t = TempDir(); setUp(t)
        let env = testEnvironment(t, runner: FakeRunner(tools: ["pod"]))
        let s = Settings(projectsDirectory: t.url("Projects"), neverTouch: ["skipme"])
        let scanner = Scanner(env: env, settings: s)
        #expect(scanner.allProjects().map(FS.name) == ["app", "clean", "skipme"])
        let items = scanner.projectItems()
        #expect(items.count == 1)
        let app = items[0]
        #expect(app.id == "project:\(t.url("Projects/app"))" && app.source == .projectBuilds && app.method == .delete)
        #expect(app.paths == ["node_modules", "android/app/build", "ios/Pods"].map { t.url("Projects/app/\($0)") })
        #expect(app.commands == [Command(["pod", "deintegrate"], cwd: t.url("Projects/app/ios"))])
        #expect(app.size > 0)
    }

    @Test func tooBroadProjectsFolderScansNothing() {
        let t = TempDir(), env = testEnvironment(t)
        t.file("home/proj/package.json")
        #expect(Scanner(env: env, settings: Settings(projectsDirectory: env.home)).allProjects().isEmpty)
    }

    func imageProject(_ t: TempDir) {
        t.file("Projects/site/package.json", "{}")
        t.file("Projects/site/src/App.js", "require('./img/logo.png'); icon.png")
        for n in ["logo@2x.png", "icon.png", "unused.png", "notes.txt"] { t.file("Projects/site/src/img/\(n)") }
        t.file("Projects/site/src/two/a.png"); t.file("Projects/site/src/two/b.png")  // < 3: not an image folder
    }

    @Test func unusedImagesWithFakeRg() {
        let t = TempDir(); imageProject(t)
        let seenArgs = Locked<[String]>([]), seenPatterns = Locked<String>(""), seenCwd = Locked<String?>(nil)
        let runner = FakeRunner(tools: ["rg"]) { argv, cwd in
            seenArgs.set(argv); seenCwd.set(cwd)
            if let i = argv.firstIndex(of: "-f") { seenPatterns.set((try? String(contentsOfFile: argv[i + 1], encoding: .utf8)) ?? "") }
            return ToolResult(code: 0, stdout: "logo.png\nicon.png\n")
        }
        let env = testEnvironment(t, runner: runner)
        let items = Scanner(env: env, settings: Settings(projectsDirectory: t.url("Projects"))).imageItems()
        #expect(items.count == 1)
        #expect(items.first?.paths == [t.url("Projects/site/src/img/unused.png")])
        #expect(items.first?.name == "site: 1 unused images")
        #expect(items.first?.method == .trash)
        let patterns = Set(seenPatterns.get().split(separator: "\n").map(String.init))
        #expect(patterns == ["logo@2x.png", "logo.png", "icon.png", "unused.png"])
        #expect(seenArgs.get().contains("--glob=!ios/Pods"))
        #expect(!seenArgs.get().contains { $0.contains("src/img") })  // image folders stay searched
        #expect(seenCwd.get() == t.url("Projects/site"))  // so rg applies the path globs
        #expect(seenArgs.get().last == t.url("Projects/site"))
    }

    @Test func noMatchesMeansUnused() {
        let t = TempDir(); imageProject(t)
        let env = testEnvironment(t, runner: FakeRunner(tools: ["rg"]) { _, _ in ToolResult(code: 1) })
        let items = Scanner(env: env, settings: Settings(projectsDirectory: t.url("Projects"))).imageItems()
        #expect(items.first?.paths.count == 3)
    }

    @Test(arguments: [Int32(2), 127, 134, 124])
    func failedSearchSkipsProject(code: Int32) {
        let t = TempDir(); imageProject(t)
        let env = testEnvironment(t, runner: FakeRunner(tools: ["rg"]) { _, _ in ToolResult(code: code, stderr: "boom") })
        #expect(Scanner(env: env, settings: Settings(projectsDirectory: t.url("Projects"))).imageItems().isEmpty)
    }

    @Test func missingRgScansNothing() {
        let t = TempDir(); imageProject(t)
        let runner = FakeRunner()
        let env = testEnvironment(t, runner: runner)
        #expect(Scanner(env: env, settings: Settings(projectsDirectory: t.url("Projects"))).imageItems().isEmpty)
        #expect(runner.calls.isEmpty)
    }

    @Test func retinaSuffixIsStripped() {
        #expect(Scanner.baseImageName("logo@2x.png") == "logo.png")
        #expect(Scanner.baseImageName("logo@1.5x.webp") == "logo.webp")
        #expect(Scanner.baseImageName("me@2xhome.png") == "me@2xhome.png")
    }
}

final class Locked<T>: @unchecked Sendable {
    private var value: T
    private let lock = NSLock()
    init(_ v: T) { value = v }
    func get() -> T { lock.lock(); defer { lock.unlock() }; return value }
    func set(_ v: T) { lock.lock(); value = v; lock.unlock() }
}

// MARK: Settings

@Suite struct SettingsTests {
    @Test func readsOldPythonFiles() throws {
        let t = TempDir(), env = testEnvironment(t)
        t.dir("Projects")
        t.file("home/Library/Application Support/Exorcist/settings.json",
               #"{"never_touch": ["a", "b"], "leftover_min_mb": 5, "hidden": {"cask:zoom": "Zoom"}}"#)
        t.file("home/.cleanpc_config", t.url("Projects") + "\n")
        let s = SettingsStore(env: env).load()
        #expect(s == Settings(projectsDirectory: t.url("Projects"), neverTouch: ["a", "b"], leftoverMinimumMB: 5,
                              hidden: ["cask:zoom": "Zoom"]))
    }

    @Test func defaultsWhenNothingSaved() {
        let t = TempDir(), env = testEnvironment(t)
        #expect(SettingsStore(env: env).load() == Settings())
    }

    @Test func roundTripKeepsPythonKeys() throws {
        let t = TempDir(), env = testEnvironment(t)
        let projects = t.dir("Projects")
        let store = SettingsStore(env: env)
        let saved = try store.save(Settings(projectsDirectory: projects, neverTouch: ["x"], leftoverMinimumMB: 250_000,
                                            hidden: ["npm:a": "a"]))
        #expect(saved == Settings(projectsDirectory: projects, neverTouch: ["x"], leftoverMinimumMB: 100_000, hidden: ["npm:a": "a"]))
        let raw = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: env.settingsFile))) as! [String: Any]
        #expect(Set(raw.keys) == ["never_touch", "leftover_min_mb", "hidden"])
        #expect(try String(contentsOfFile: env.projectsConfig, encoding: .utf8) == projects + "\n")
        #expect(try store.save(Settings(projectsDirectory: projects, leftoverMinimumMB: -4)).leftoverMinimumMB == 0)
    }

    @Test func tildeIsExpandedAgainstHome() throws {
        let t = TempDir(), env = testEnvironment(t)
        t.dir("home/Code")
        #expect(try SettingsStore(env: env).save(Settings(projectsDirectory: "~/Code")).projectsDirectory == t.url("home/Code"))
    }

    @Test func validation() throws {
        let t = TempDir(), env = testEnvironment(t)
        let store = SettingsStore(env: env)
        #expect(throws: SettingsError.folderMissing) { try store.save(Settings(projectsDirectory: t.url("nope"))) }
        #expect(throws: SettingsError.folderTooBroad) { try store.save(Settings(projectsDirectory: env.home)) }
        #expect(throws: SettingsError.folderTooBroad) { try store.save(Settings(projectsDirectory: "/")) }
        #expect(throws: SettingsError.folderTooBroad) { try store.save(Settings(projectsDirectory: "/APPLICATIONS")) }
        #expect(!FS.lexists(env.projectsConfig))
        // Nothing set yet: an empty folder is fine. Once set, it can't be cleared.
        #expect(try store.save(Settings(projectsDirectory: "")).projectsDirectory == "")
        t.dir("home/Code")
        _ = try store.save(Settings(projectsDirectory: t.url("home/Code")))
        #expect(throws: SettingsError.folderRequired) { try store.save(Settings(projectsDirectory: "  ")) }
        #expect(try store.load().projectsDirectory == t.url("home/Code"))
    }

    @Test func unchangedMissingFolderStillSaves() throws {
        let t = TempDir(), env = testEnvironment(t)
        let gone = t.url("moved-away")
        t.file("home/.cleanpc_config", gone + "\n")
        let s = try SettingsStore(env: env).save(Settings(projectsDirectory: gone, hidden: ["x": "X"]))
        #expect(s.hidden == ["x": "X"] && s.projectsDirectory == gone)
    }
}

// MARK: The engine: SEEN, hidden items, removal

@Suite struct EngineTests {
    @Test func refusesItemsNotFromTheLatestScan() async {
        let t = TempDir()
        let engine = LiveEngine(environment: testEnvironment(t))
        let r = await engine.remove("app:/System/Applications/Calculator.app")
        #expect(!r.ok && r.log == "Not found. Refresh and try again." && r.freedBytes == 0)
    }

    @Test func removesScannedProjectJunkOnce() async throws {
        let t = TempDir()
        t.file("Projects/app/package.json"); t.file("Projects/app/node_modules/a.js", String(repeating: "x", count: 10_000))
        let env = testEnvironment(t)
        let engine = LiveEngine(environment: env)
        _ = try await engine.saveSettings(Settings(projectsDirectory: t.url("Projects")))
        #expect(await engine.projectNames() == ["app"])
        let items = await engine.scan(.projects)
        #expect(items.count == 1)
        let r = await engine.remove(items[0].id)
        #expect(r.ok && r.log == "Deleted: 1 of 1" && r.freedBytes == items[0].size)
        #expect(!FS.lexists(t.url("Projects/app/node_modules")) && FS.lexists(t.url("Projects/app/package.json")))
        #expect(await engine.remove(items[0].id).ok == false)  // gone from SEEN
    }

    @Test func hiddenItemsAreNotListedOrRemovable() async throws {
        let t = TempDir()
        t.file("Projects/app/package.json"); t.file("Projects/app/node_modules/a.js")
        let engine = LiveEngine(environment: testEnvironment(t))
        let id = "project:\(t.url("Projects/app"))"
        _ = try await engine.saveSettings(Settings(projectsDirectory: t.url("Projects"), hidden: [id: "app"]))
        #expect(await engine.scan(.projects).isEmpty)
        #expect(await engine.remove(id).ok == false)
        #expect(FS.lexists(t.url("Projects/app/node_modules")))
    }

    @Test func rescanDropsItemsThatDisappeared() async throws {
        let t = TempDir()
        t.file("Projects/app/package.json"); t.file("Projects/app/node_modules/a.js")
        let engine = LiveEngine(environment: testEnvironment(t))
        _ = try await engine.saveSettings(Settings(projectsDirectory: t.url("Projects")))
        let id = await engine.scan(.projects)[0].id
        try FileManager.default.removeItem(atPath: t.url("Projects/app/node_modules"))
        #expect(await engine.scan(.projects).isEmpty)
        #expect(await engine.isListed(id) == false)
    }

    func item(_ id: String, _ t: TempDir, paths: [String] = [], pre: [Command] = [], cmds: [Command] = [],
              method: RemovalMethod = .delete) -> CleanItem {
        CleanItem(id: id, group: .caches, name: id, source: .devCaches, detail: "", action: "", paths: paths,
                  preCommands: pre, commands: cmds, method: method, size: 1)
    }

    @Test func commandsMustSucceedAndPreIsBestEffort() {
        let t = TempDir()
        let runner = FakeRunner(tools: ["tool"]) { argv, _ in
            argv.last == "fail" ? ToolResult(code: 3, stdout: "out", stderr: "bad") : ToolResult(code: 0, stdout: "fine")
        }
        let env = testEnvironment(t, runner: runner)
        let junk = t.file("junk/file")
        let removal = Removal(environment: env, safety: Safety(home: env.home))
        let (ok, log) = removal.remove(item("x", t, paths: [t.url("junk")], pre: [Command(["pkill", "-f", "Daemon"])],
                                            cmds: [Command(["tool", "go"]), Command(["tool", "fail"])]))
        #expect(!ok)
        #expect(log == "$ tool go\nfine\n\n$ tool fail\noutbad\n\nDeleted: 1 of 1")
        #expect(!FS.lexists(junk))
        // pkill was only offered to the fake runner, which doesn't know it.
        #expect(runner.calls.first == ["pkill", "-f", "Daemon"])
    }

    @Test func emulatorRunningBlocksRemoval() {
        let t = TempDir()
        let runner = FakeRunner { argv, _ in ToolResult(code: argv.first == "pgrep" ? 0 : 1) }
        let env = testEnvironment(t, runner: runner)
        let avd = t.file("home/.android/avd/x.avd/config.ini")
        let (ok, log) = Removal(environment: env, safety: Safety(home: env.home)).remove(item("android-emulator", t, paths: [avd]))
        #expect(!ok && log == "An Android emulator is running. Close it and try again.")
        #expect(FS.lexists(avd))
    }

    @Test func trashMethodLogsAndFailuresAreReported() {
        let t = TempDir(), env = testEnvironment(t)
        let a = t.file("x/a.png")
        let removal = Removal(environment: env, safety: Safety(home: env.home))
        let (ok, log) = removal.remove(item("images", t, paths: [a, FS.join(env.home, "Documents")], method: .trash))
        t.dir("home/Documents")
        #expect(ok)  // Documents didn't exist yet, so only a.png counted
        #expect(log == "Moved to Trash: 1 of 1")
        let (ok2, log2) = removal.remove(item("images", t, paths: [FS.join(env.home, "Documents")], method: .trash))
        #expect(!ok2 && log2.hasPrefix("Moved to Trash: 0 of 1\n\nCouldn't remove:\n") && log2.contains("refused"))
    }
}

// MARK: Running tools

@Suite struct RunnerTests {
    @Test func runsWithoutShellAndCapturesOutput() {
        let t = TempDir()
        let r = ProcessRunner(environment: ["PATH": "/usr/bin:/bin"])
        #expect(r.which("echo") == "/bin/echo")
        #expect(r.which("definitely-not-a-tool-xyz") == nil)
        let out = r.run(["echo", "$HOME", "a b"], cwd: nil, timeout: 10)
        #expect(out == ToolResult(code: 0, stdout: "$HOME a b\n", stderr: ""))
        #expect(r.run(["pwd"], cwd: t.path, timeout: 10).stdout == t.path + "\n")
        #expect(r.run(["cat"], cwd: nil, timeout: 10).code == 0)  // stdin is /dev/null, so it ends
        #expect(r.run(["false"], cwd: nil, timeout: 10).code == 1)
        #expect(r.run(["nope-xyz"], cwd: nil, timeout: 10).code == 127)
        #expect(r.run(["ls", "/nonexistent-xyz"], cwd: nil, timeout: 10).stderr.contains("No such file"))
    }

    @Test func timesOut() {
        let r = ProcessRunner(environment: ["PATH": "/usr/bin:/bin"])
        let start = Date()
        let out = r.run(["sleep", "30"], cwd: nil, timeout: 0.5)
        #expect(out.code == 124)
        #expect(Date().timeIntervalSince(start) < 10)
    }

    @Test func largeOutputDoesNotDeadlock() {
        let r = ProcessRunner(environment: ["PATH": "/usr/bin:/bin"])
        let out = r.run(["head", "-c", "3000000", "/dev/zero"], cwd: nil, timeout: 30)
        #expect(out.code == 0 && out.stdout.utf8.count == 3_000_000)
    }

    @Test func loginEnvironmentParsing() {
        let output = "banner\n__EXORCIST_ENV_START__PATH=/opt/homebrew/bin:/usr/bin\0ANDROID_HOME=/sdk\0EQ=a=b\0__EXORCIST_ENV_END__bye"
        #expect(LoginShell.parse(output) == ["PATH": "/opt/homebrew/bin:/usr/bin", "ANDROID_HOME": "/sdk", "EQ": "a=b"])
        #expect(LoginShell.parse("no markers") == [:])
        #expect(LoginShell.mergedPath("/x:/usr/bin").hasPrefix("/x:/usr/bin:/opt/homebrew/bin"))
    }

    @Test func globAndPathHelpers() {
        let t = TempDir()
        t.file("g/caches/8.5/x"); t.file("g/caches/modules-2/x"); t.file("g/caches/other/x"); t.file("g/a.hprof")
        #expect(FS.glob(t.url("g"), "caches/[0-9]*", "caches/modules-2", "*.hprof", "missing")
                == [t.url("g/a.hprof"), t.url("g/caches/8.5"), t.url("g/caches/modules-2")])
        #expect(FS.join("/tmp/", "a") == "/tmp/a" && FS.join("/", "a") == "/a" && FS.join("/a", "b/c/") == "/a/b/c")
        #expect(FS.stemAndSuffix("a.tar.gz") == ("a.tar", ".gz") && FS.stemAndSuffix(".zshrc") == (".zshrc", ""))
    }
}
