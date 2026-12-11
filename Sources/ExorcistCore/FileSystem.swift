// Small filesystem helpers, the Swift side of util.py (children, glob, du).
import Darwin
import Foundation

enum FS {
    /// Exists without following a final symlink (os.path.lexists).
    static func lexists(_ path: String) -> Bool {
        var st = stat()
        return lstat(path, &st) == 0
    }

    /// Exists, following symlinks (Path.exists).
    static func exists(_ path: String) -> Bool {
        var st = stat()
        return stat(path, &st) == 0
    }

    /// A folder, following symlinks (Path.is_dir).
    static func isDir(_ path: String) -> Bool {
        var st = stat()
        return stat(path, &st) == 0 && (st.st_mode & S_IFMT) == S_IFDIR
    }

    static func isSymlink(_ path: String) -> Bool {
        var st = stat()
        return lstat(path, &st) == 0 && (st.st_mode & S_IFMT) == S_IFLNK
    }

    static func isExecutableFile(_ path: String) -> Bool {
        var st = stat()
        return stat(path, &st) == 0 && (st.st_mode & S_IFMT) != S_IFDIR && access(path, X_OK) == 0
    }

    /// `a/b` without doubled slashes; `b` may hold several components.
    static func join(_ base: String, _ parts: String...) -> String {
        var out = base
        for part in parts where !part.isEmpty {
            while out.count > 1 && out.hasSuffix("/") { out.removeLast() }
            let p = part.hasPrefix("/") ? String(part.drop(while: { $0 == "/" })) : part
            out = out == "/" ? "/" + p : out + "/" + p
        }
        while out.count > 1 && out.hasSuffix("/") { out.removeLast() }
        return out
    }

    static func name(_ path: String) -> String { (path as NSString).lastPathComponent }
    static func parent(_ path: String) -> String { (path as NSString).deletingLastPathComponent }

    /// Path.stem / Path.suffix: "a.tar.gz" → ("a.tar", ".gz"), ".zshrc" → (".zshrc", "").
    static func stemAndSuffix(_ name: String) -> (stem: String, suffix: String) {
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex, name.index(after: dot) != name.endIndex
        else { return (name, "") }
        return (String(name[..<dot]), String(name[dot...]))
    }

    static func stem(_ path: String) -> String { stemAndSuffix(name(path)).stem }

    /// The entries of a folder as full paths, sorted; [] when it can't be read.
    static func children(_ dir: String, _ keep: (String) -> Bool = { _ in true }) -> [String] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir) else { return [] }
        return names.map { join(dir, $0) }.filter(keep).sorted()
    }

    /// Path(base).glob(pattern) for simple patterns ("caches/[0-9]*", "*.hprof"), sorted and unique.
    static func glob(_ base: String, _ patterns: String...) -> [String] { glob(base, patterns) }

    static func glob(_ base: String, _ patterns: [String]) -> [String] {
        var found = Set<String>()
        for pattern in patterns {
            var level = [base]
            let parts = pattern.split(separator: "/").map(String.init)
            for (i, part) in parts.enumerated() {
                let last = i == parts.count - 1
                var next: [String] = []
                for dir in level {
                    if part.contains(where: { "*?[".contains($0) }) {
                        for child in children(dir) where fnmatch(part, name(child), 0) == 0 {
                            if last || isDir(child) { next.append(child) }
                        }
                    } else {
                        let child = join(dir, part)
                        if last ? lexists(child) : isDir(child) { next.append(child) }
                    }
                }
                level = next
            }
            found.formUnion(level)
        }
        return found.sorted()
    }

    /// realpath, or nil when the path doesn't exist.
    static func realpath(_ path: String) -> String? {
        guard let r = Darwin.realpath(path, nil) else { return nil }
        defer { free(r) }
        return String(cString: r)
    }

    /// Total size in bytes with `du -skx`, few calls (fast). Missing paths count 0.
    static func du(_ paths: [String], runner: any ToolRunner) -> Int64 {
        let existing = paths.filter { !$0.isEmpty && lexists($0) }
        var total: Int64 = 0
        var start = 0
        while start < existing.count {
            let chunk = Array(existing[start..<min(start + 500, existing.count)])
            start += chunk.count
            let out = runner.run(["du", "-skx"] + chunk, cwd: nil, timeout: 1800).stdout
            for line in out.split(separator: "\n") {
                guard let first = line.first, first.isNumber,
                      let kb = Int64(line.prefix(while: { $0.isNumber })) else { continue }
                total += kb * 1024
            }
        }
        return total
    }
}
