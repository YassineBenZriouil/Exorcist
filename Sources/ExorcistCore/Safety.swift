// The safety rules carried over from clean.sh, plus trashing and deleting.
import Darwin
import Foundation

public struct Safety: Sendable {
    /// Lowercased (APFS is case-insensitive), with symlinked forms resolved (/tmp → /private/tmp).
    let protected: Set<String>

    public init(home: String) {
        var homes = [home]
        let realHome = NSHomeDirectory()
        if realHome != home { homes.append(realHome) }  // the real home stays protected even in tests
        var paths = ["/", "/Users", "/System", "/Library", "/Applications", "/private", "/etc", "/var", "/usr",
                     "/bin", "/sbin", "/opt", "/tmp", "/Volumes", "/opt/homebrew", "/usr/local"]
        for h in homes {
            paths += [h] + ["Documents", "Desktop", "Downloads", "Library", ".ssh", ".gnupg", ".aws", ".config",
                            ".gradle", ".gradle/wrapper", ".android", ".m2", ".npm", ".cocoapods",
                            "Library/Developer/Xcode", "Applications", "Documents/App", ".Trash"].map { FS.join(h, $0) }
        }
        var all = Set<String>()
        for p in paths {
            all.insert(Safety.key(p))
            if let r = FS.realpath(p) { all.insert(Safety.key(r)) }
        }
        protected = all
    }

    static func key(_ path: String) -> String { path.precomposedStringWithCanonicalMapping.lowercased() }

    /// Absolute, no `.`/`..`, not a protected folder and not a folder that contains one, also after
    /// resolving symlinks in the parent folders. The last component is never followed: removing a
    /// symlink removes the link.
    public func isSafe(_ path: String) -> Bool {
        guard path.hasPrefix("/") else { return false }
        let parts = path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        if parts.contains(where: { $0 == ".." || $0 == "." }) { return false }
        guard let last = parts.last else { return false }  // "/"
        let normal = "/" + parts.joined(separator: "/")
        let parent = FS.parent(normal)
        let resolved = FS.join(FS.realpath(parent) ?? parent, last)
        for candidate in Set([normal, resolved]).map(Safety.key) {
            if protected.contains(candidate) { return false }
            let prefix = candidate + "/"
            if protected.contains(where: { $0.hasPrefix(prefix) }) { return false }
        }
        return true
    }
}

/// Moving to the Trash and deleting for good. Both refuse unsafe paths and report every failure.
struct Remover: Sendable {
    let safety: Safety
    let trashDirectory: String
    let runner: any ToolRunner

    /// Permanently deletes. Keeps going past errors (like rmtree) and reports what's still there.
    func delete(_ paths: [String]) -> [String] {
        var errors: [String] = []
        for p in paths {
            guard safety.isSafe(p) else { errors.append("\(p): refused, protected folder"); continue }
            var firstError: String?
            Remover.removeTree(p, firstError: &firstError)
            if FS.lexists(p) { errors.append("\(p): \(firstError ?? "in use or no permission")") }
        }
        return errors
    }

    /// Deletes a file, a symlink (never followed) or a folder and everything in it.
    static func removeTree(_ path: String, firstError: inout String?) {
        var st = stat()
        guard lstat(path, &st) == 0 else { return }
        if (st.st_mode & S_IFMT) == S_IFDIR {
            if let names = try? FileManager.default.contentsOfDirectory(atPath: path) {
                for n in names { removeTree(FS.join(path, n), firstError: &firstError) }
            }
            if rmdir(path) != 0, firstError == nil { firstError = "\(path): \(String(cString: strerror(errno)))" }
        } else if unlink(path) != 0, firstError == nil {
            firstError = "\(path): \(String(cString: strerror(errno)))"
        }
    }

    /// Where `name` goes in the Trash: "a.png", then "a 1.png", "a 2.png"...
    static func trashDestination(for name: String, in trash: String) -> String {
        var dest = FS.join(trash, name)
        let (stem, suffix) = FS.stemAndSuffix(name)
        var n = 1
        while FS.lexists(dest) {
            dest = FS.join(trash, "\(stem) \(n)\(suffix)")
            n += 1
        }
        return dest
    }

    /// Renames into ~/.Trash (no prompts). Items we may not move (root-owned App Store apps) or that
    /// live on another volume go through Finder, which asks for a password when needed.
    func trash(_ paths: [String]) -> [String] {
        var errors: [String] = [], finder: [String] = []
        for p in paths {
            guard safety.isSafe(p) else { errors.append("\(p): refused, protected folder"); continue }
            let dest = Remover.trashDestination(for: FS.name(p), in: trashDirectory)
            if rename(p, dest) == 0 { continue }
            let e = errno
            if e == EACCES || e == EPERM || e == EXDEV {
                finder.append(p)
            } else {
                errors.append("\(p): \(String(cString: strerror(e)))")
            }
        }
        if !finder.isEmpty {
            let r = finderTrash(finder)
            // One error line per path still in place, with Finder's reason when it gave one.
            let lines = r.stderr.split(separator: "\n").map(String.init)
            for p in finder where FS.lexists(p) {
                let reason = lines.first(where: { $0.contains(p + ": ") }).map {
                    String($0[$0.range(of: p + ": ")!.upperBound...])
                }
                errors.append("\(p): \(reason ?? "Finder couldn't move it to the Trash")")
            }
        }
        return errors
    }

    /// One path at a time, so one failure doesn't stop the rest.
    func finderTrash(_ paths: [String]) -> ToolResult {
        let script = ["on run argv", "set failed to \"\"", "repeat with p in argv", "try",
                      "set f to (POSIX file (p as text)) as alias",  // Finder can't take a raw POSIX path
                      "tell application \"Finder\" to delete f",
                      "on error e", "set failed to failed & p & \": \" & e & linefeed", "end try", "end repeat",
                      "if failed is not \"\" then error failed", "end run"]
        return runner.run(["osascript"] + script.flatMap { ["-e", $0] } + paths)
    }
}
