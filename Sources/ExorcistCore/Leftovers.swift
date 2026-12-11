// Leftovers of apps you already removed: ~/Library entries no installed app seems to own.
import Foundation

struct OrphanInventory: Sendable {
    var ids: Set<String> = []
    var names: Set<String> = []
    var systemNames: Set<String> = []
    var agents: [String] = []
}

extension Scanner {
    static let lsregister = "System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Support/lsregister"

    static let orphanWhitelist: Set<String> = Set([
        "com.apple", "AddressBook", "Accounts", "AppStore", "AquaTerm", "Assistant", "Autosave Information",
        "CallHistoryDB", "CallHistoryTransactions", "CloudDocs", "ClassKit", "CrashReporter", "FaceTime",
        "FileProvider", "Fonts", "Group Containers", "Icons", "Knowledge", "MobileSync", "Notes", "SyncServices",
        "Safari", "Screen Time", "SharedFileList", "Sharing", "Spotlight", "Suggestions", "com.apple.TCC",
        "iCloud", "icdd", "Keychains", "Mail", "Messages", "zsh", "bash", "fish", "nano", "vim", "neovim",
        "tmux", "git", "gh", "op", "node", "npm", "npmrc", "nvm", "fnm", "pnpm", "yarn", "bun", "deno", "pip",
        "pip3", "pipx", "pyenv", "poetry", "uv", "Homebrew", "brew", "rbenv", "rvm", "gem", "bundler", "cargo",
        "rustup", "go", "golang", "java", "jenv", "sdkman", "composer", "php", "ruby", "python", "python3",
        "dotnet", "nuget", "maven", "gradle", "cocoapods", "pod", "fastlane", "watchman", "flutter", "dart",
        "gcloud", "google-cloud-sdk", "aws", "awscli", "azure", "kubectl", "helm", "terraform", "doctl",
        "vercel", "netlify", "firebase", "supabase", "heroku", "railway", "fly", "flyctl", "ngrok", "claude",
        "claude-code", ".claude", "JetBrains", "Code", "Cursor", "Windsurf", "codeium", "vscode",
        "vscode-insiders", "Continue", "ollama", "lmstudio", "Adobe", "Microsoft", "AddressBookSourceSync",
        "ByHost", "Caches", "Containers", "Logs", "Preferences", "Application Support", "CloudKit", "Trial",
        "Keybase", "Exorcist", "local.exorcist", "com.ybz.exorcist"].map { $0.lowercased() })

    static func norm(_ s: String) -> String {
        String(String.UnicodeScalarView(s.lowercased().unicodeScalars.filter {
            ($0 >= "a" && $0 <= "z") || ($0 >= "0" && $0 <= "9")
        }))
    }

    /// `value` of every "key: value" line in an lsregister dump.
    static func dumpValues(_ dump: String, key: String) -> [String] {
        var out: [String] = []
        let prefix = key + ":"
        dump.enumerateLines { line, _ in
            let t = line.drop(while: { $0 == " " || $0 == "\t" })
            guard t.hasPrefix(prefix) else { return }
            let v = t.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
            if !v.isEmpty { out.append(v) }
        }
        return out
    }

    /// The last part of every `com.apple.xxx` token in the dump.
    static func appleTokens(_ dump: String) -> [String] {
        var out: [String] = []
        let bytes = Array(dump.utf8), needle = Array("com.apple.".utf8)
        func ok(_ b: UInt8) -> Bool {
            (b >= 65 && b <= 90) || (b >= 97 && b <= 122) || (b >= 48 && b <= 57) || b == 46 || b == 95 || b == 45
        }
        var i = 0
        while i + needle.count <= bytes.count {
            if bytes[i] == 99 && Array(bytes[i..<i + needle.count]) == needle {
                var j = i + needle.count
                while j < bytes.count && ok(bytes[j]) { j += 1 }
                let token = String(decoding: bytes[i..<j], as: UTF8.self)
                out.append(String(token.split(separator: ".", omittingEmptySubsequences: false).last ?? ""))
                i = j
            } else {
                i += 1
            }
        }
        return out
    }

    func orphanInventory() -> OrphanInventory {
        var inv = OrphanInventory()
        let ls = env.sys(Scanner.lsregister)
        let dump = FS.exists(ls) ? runner.run([ls, "-dump"]).stdout : ""
        inv.ids = Set(Scanner.dumpValues(dump, key: "identifier").map { $0.lowercased() })
        let lpaths = Scanner.dumpValues(dump, key: "path").map {
            $0.replacingOccurrences(of: #" \(0x[0-9a-f]*\)$"#, with: "", options: .regularExpression)
        }
        inv.names = Set(lpaths.filter { $0.hasSuffix(".app") }.map { Scanner.norm(FS.stem($0)) })
        for d in env.appDirectories + ["Applications/Utilities", "System/Applications", "System/Applications/Utilities"].map(env.sys) {
            for a in FS.glob(d, "*.app") {
                inv.names.insert(Scanner.norm(FS.stem(a)))
                if let bid = Scanner.bundleInfo(a)["CFBundleIdentifier"] as? String { inv.ids.insert(bid.lowercased()) }
            }
        }
        // macOS ships thousands of headless services whose ~/Library data looks ownerless.
        var sysraw: [String] = []
        for d in ["System/Library/PrivateFrameworks", "System/Library/Frameworks"] {
            sysraw += FS.children(env.sys(d)).map { FS.name($0).removingSuffix(".framework") }
        }
        for d in ["usr/libexec", "usr/sbin", "usr/bin", "sbin", "bin"] { sysraw += FS.children(env.sys(d)).map(FS.name) }
        sysraw += FS.children(env.sys("System/Library/CoreServices")).map { FS.name($0).removingSuffix(".app") }
        for d in ["System/Library/LaunchAgents", "System/Library/LaunchDaemons"] {
            sysraw += FS.children(env.sys(d)).map { FS.name($0).removingSuffix(".plist") }
        }
        sysraw += lpaths.map {
            String($0.split(separator: "/", omittingEmptySubsequences: false).last ?? "")
                .replacingOccurrences(of: #"\.[A-Za-z]*$"#, with: "", options: .regularExpression)
        }
        sysraw += Scanner.dumpValues(dump, key: "name")
        sysraw += Scanner.appleTokens(dump)
        inv.systemNames = Set(sysraw.map(Scanner.norm))
        for d in [env.lib("LaunchAgents"), env.sys("Library/LaunchAgents"), env.sys("Library/LaunchDaemons")] {
            inv.agents += FS.children(d).map { FS.name($0).removingSuffix(".plist").lowercased() }
        }
        return inv
    }

    /// Best guess whether an installed app or the system owns a ~/Library entry. `selfAgent` is the
    /// entry's own name when it is itself a LaunchAgent, so it doesn't count as its own owner.
    static func hasOwner(_ name: String, _ inv: OrphanInventory, selfAgent: String? = nil) -> Bool {
        let nl = stripDataSuffix(name.lowercased())
        if nl.contains(".") {
            if inv.ids.contains(nl) || inv.ids.contains(where: { $0.hasPrefix(nl + ".") }) { return true }
            var parent = nl
            while let dot = parent.lastIndex(of: ".") {
                parent = String(parent[..<dot])
                if inv.ids.contains(parent) { return true }
            }
            let vendor = nl.split(separator: ".", omittingEmptySubsequences: false).prefix(2).joined(separator: ".") + "."
            if inv.ids.contains(where: { $0.hasPrefix(vendor) }) { return true }
        }
        let n = norm(nl)
        var skippedSelf = false
        let agentMatch = inv.agents.contains { a in
            if let s = selfAgent, !skippedSelf, a == s { skippedSelf = true; return false }
            return a.contains(n)
        }
        if n.count < 3 || inv.names.contains(n) || inv.systemNames.contains(n) || agentMatch { return true }
        return n.count >= 5 && (inv.names.contains(where: { $0.contains(n) }) || inv.ids.contains(where: { $0.hasSuffix("." + n) }))
    }

    func whitelisted(_ name: String) -> Bool {
        let nl = name.lowercased()
        if nl.contains("apple") || nl.hasPrefix(".") || nl.hasPrefix("group.") || nl.hasPrefix("systemgroup.")
            || nl.hasSuffix(".lockfile") || nl.hasSuffix(".sock") { return true }
        // claude-cli-nodejs → claude, node-gyp → node
        let first = String(name.prefix(while: { !"-_. ".contains($0) }))
        // Also without .plist/.savedState, so Exorcist's own com.ybz.exorcist.plist is never a leftover.
        return Scanner.orphanWhitelist.contains(nl) || Scanner.orphanWhitelist.contains(Scanner.stripDataSuffix(nl))
            || runner.which(name) != nil
            || (first.count >= 3 && runner.which(first) != nil)
    }

    /// A LaunchAgent whose program is still installed (e.g. Homebrew's watchman) is not a leftover.
    static func agentProgramExists(_ plist: String) -> Bool {
        guard let data = FileManager.default.contents(atPath: plist),
              let dict = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
        else { return false }
        let program = (dict["Program"] as? String) ?? ((dict["ProgramArguments"] as? [Any])?.first as? String) ?? ""
        return !program.isEmpty && FS.exists(program)
    }

    func leftovers() -> [CleanItem] {
        let inv = orphanInventory()
        let minBytes = Int64(settings.leftoverMinimumMB) * 1024 * 1024
        var candidates: [(label: String, path: String)] = []
        for label in Scanner.libraryDirs {
            for e in FS.children(env.lib(label)) {
                let name = FS.name(e)
                let selfAgent = label == "LaunchAgents" ? name.lowercased().removingSuffix(".plist") : nil
                if whitelisted(name) || Scanner.hasOwner(name, inv, selfAgent: selfAgent) { continue }
                if label == "LaunchAgents" && Scanner.agentProgramExists(e) { continue }
                candidates.append((label, e))
            }
        }
        let sizes = parallelMap(candidates) { du([$0.path]) }
        return zip(candidates, sizes).compactMap { c, size in
            // LaunchAgents are always shown: an orphan agent still runs
            if c.label != "LaunchAgents" && size < minBytes { return nil }
            return item("orphan:\(c.path)", .leftovers, FS.name(c.path), .leftovers,
                        "In \(c.label). No installed app seems to own this (best guess).",
                        paths: [c.path], method: .trash, size: size)
        }
    }
}

extension String {
    func removingSuffix(_ s: String) -> String { hasSuffix(s) ? String(dropLast(s.count)) : self }
}
