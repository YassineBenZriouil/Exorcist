// Project build folders and unused images, in the projects folder from Settings.
import Foundation

extension Scanner {
    static let projectMarkers = ["package.json", "android/build.gradle", "android/settings.gradle", "ios/Podfile",
                                 "pubspec.yaml", "Cargo.toml"]
    static let projectJunk = ["node_modules", "android/app/build", "android/build", "android/.gradle", "android/.cxx",
                              "ios/build", "ios/Pods", "ios/DerivedData"]
    static let imageExtensions: Set<String> = [".png", ".jpg", ".jpeg", ".gif", ".webp", ".svg", ".bmp", ".heic", ".avif"]
    static let imageSkipDirs: Set<String> = ["node_modules", ".git", "Pods", "build", ".gradle", "ios", "android",
                                             ".next", "dist", ".expo"]

    /// Every project in the projects folder, never-touch ones included.
    func allProjects() -> [String] {
        let root = settings.projectsDirectory.isEmpty ? "/nonexistent" : settings.projectsDirectory
        guard FS.isDir(root), let resolved = FS.realpath(root), !SettingsStore(env: env).isTooBroad(resolved) else { return [] }
        return FS.children(root) { p in
            FS.isDir(p) && !FS.name(p).hasPrefix(".") && Scanner.projectMarkers.contains { FS.exists(FS.join(p, $0)) }
        }
    }

    func projects() -> [String] {
        let never = Set(settings.neverTouch)
        return allProjects().filter { !never.contains(FS.name($0)) }
    }

    func projectItems() -> [CleanItem] {
        let hasPod = runner.has("pod")
        let items: [CleanItem] = projects().compactMap { p in
            let junk = Scanner.projectJunk.map { FS.join(p, $0) }.filter(FS.exists)
            guard !junk.isEmpty else { return nil }
            let pods = FS.exists(FS.join(p, "ios/Podfile")) && FS.exists(FS.join(p, "ios/Pods")) && hasPod
            return item("project:\(p)", .projects, FS.name(p), .projectBuilds,
                        "node_modules, Pods and build folders. Restore with npm install / pod install.",
                        paths: junk, cmds: pods ? [Command(["pod", "deintegrate"], cwd: FS.join(p, "ios"))] : [])
        }
        return sized(items)
    }

    /// "logo@2x.png" → "logo.png": React Native loads logo@2x.png when the code says logo.png.
    static func baseImageName(_ name: String) -> String {
        name.replacingOccurrences(of: #"@\d(\.\d+)?x(?=\.[^.]+$)"#, with: "", options: .regularExpression)
    }

    /// Image folders (3+ images, same rule as the old script) and their images, like os.walk without
    /// following folder symlinks.
    static func findImages(in project: String) -> (images: [String], dirs: [String]) {
        var images: [String] = [], dirs: [String] = []
        var stack = [project]
        while let dir = stack.popLast() {
            guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir) else { continue }
            var found: [String] = []
            for n in names.sorted() {
                let path = FS.join(dir, n)
                if FS.isDir(path) {
                    if !imageSkipDirs.contains(n) && !FS.isSymlink(path) { stack.append(path) }
                } else if imageExtensions.contains(FS.stemAndSuffix(n).suffix.lowercased()) {
                    found.append(path)
                }
            }
            if found.count >= 3 { images += found; dirs.append(dir) }
        }
        return (images, dirs)
    }

    func imageItems() -> [CleanItem] {
        guard runner.has("rg") else { return [] }
        return sized(projects().compactMap(unusedImages(in:)))
    }

    /// Images no file in the project mentions by name, or nil. If the search fails the project is
    /// skipped: no output because of an error must never mean "unused".
    func unusedImages(in p: String) -> CleanItem? {
        let images = Scanner.findImages(in: p).images
        guard !images.isEmpty else { return nil }
        let keys = images.map { img -> Set<String> in let n = FS.name(img); return [n, Scanner.baseImageName(n)] }
        var args = ["rg", "-o", "-F", "--no-filename", "--no-line-number"]
        // rg matches globs with a "/" against paths relative to its working folder, so it runs inside
        // the project (in Python it didn't, and ios/Pods, android/build... were searched anyway).
        // Image folders stay searched, unlike the old intent: an assets/images/index.js that requires
        // every image lives inside the image folder, and excluding it would call those images unused.
        args += ["--glob=!node_modules", "--glob=!ios/Pods", "--glob=!ios/build", "--glob=!android/build",
                 "--glob=!android/app/build", "--glob=!android/.gradle", "--glob=!.git", "--glob=!*.lock",
                 "--glob=!package-lock.json", "--glob=!yarn.lock"]
        let patterns = Set(keys.flatMap { $0 }).sorted().joined(separator: "\n") + "\n"
        let patternFile = FS.join(NSTemporaryDirectory(), "exorcist-rg-\(UUID().uuidString).txt")
        guard (try? Data(patterns.utf8).write(to: URL(fileURLWithPath: patternFile))) != nil else { return nil }
        defer { try? FileManager.default.removeItem(atPath: patternFile) }
        let r = runner.run(args + ["-f", patternFile, p], cwd: p, timeout: 600)
        guard r.code == 0 || r.code == 1 else { return nil }  // 1 = nothing matched; anything else is an error
        let used = Set(r.stdout.split(separator: "\n").map(String.init))
        let unused = zip(images, keys).filter { $0.1.isDisjoint(with: used) }.map(\.0).sorted()
        guard !unused.isEmpty else { return nil }
        return item("images:\(p)", .images, "\(FS.name(p)): \(unused.count) unused images", .unusedImages,
                    "Images no file in the project mentions by name.", paths: unused, method: .trash)
    }
}
