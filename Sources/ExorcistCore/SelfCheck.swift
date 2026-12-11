// `Exorcist --check`: scans every group on this Mac, removes nothing, checks the safety rules.
import Foundation

public enum SelfCheck {
    /// Per-group counts and sizes, then "ok", or "FAILED" with the failed checks.
    public static func run() async -> String { await run(engine: LiveEngine()) }

    static func run(engine: LiveEngine) async -> String {
        let results = await withTaskGroup(of: (GroupKey, [CleanItem]).self) { group in
            for g in GroupKey.allCases { group.addTask { (g, await engine.scan(g)) } }
            var all: [GroupKey: [CleanItem]] = [:]
            for await (g, items) in group { all[g] = items }
            return all
        }
        var lines: [String] = []
        for g in GroupKey.allCases {
            let items = results[g] ?? []
            let gb = Double(items.reduce(0) { $0 + $1.size }) / 1e9
            lines.append(g.rawValue.padding(toLength: 10, withPad: " ", startingAt: 0) + " "
                         + String(format: "%3d items  %6.1f GB", items.count, gb))
        }

        let home = engine.environment.home
        var failures: [String] = []
        func check(_ ok: Bool, _ what: String) { if !ok { failures.append(what) } }
        check(!(results[.installed] ?? []).isEmpty, "no installed apps found")
        check(!engine.isSafe(home), "home folder is not protected")
        check(!engine.isSafe("/Applications"), "/Applications is not protected")
        check(!engine.isSafe("/applications"), "protection is case-sensitive")
        check(!engine.isSafe("/Users"), "/Users is not protected")
        check(!engine.isSafe("\(home)/../\(FS.name(home))"), "`..` paths are allowed")
        check(!engine.isSafe("\(home)/Library/Developer"), "folders holding a protected folder are allowed")
        check(engine.isSafe("\(home)/Library/Caches/foo"), "an ordinary cache path is refused")
        check(results.values.allSatisfy { $0.allSatisfy { !$0.source.label.isEmpty && $0.size >= 0 } }, "an item has no source or size")
        // Every listed path must pass the removal check, or a row would list but refuse on Remove.
        for item in results.values.joined() {
            for path in item.paths where !engine.isSafe(path) { failures.append("listed but unsafe: \(path)") }
        }
        // Calculator is never listed (part of macOS), so removing it must be refused without touching it.
        let calculator = "app:/System/Applications/Calculator.app"
        if await engine.isListed(calculator) {
            failures.append("Calculator was listed")
        } else {
            check(await engine.remove(calculator).ok == false, "removing Calculator was not refused")
        }
        if failures.isEmpty {
            lines.append("ok")
        } else {
            lines.append("FAILED")
            lines += failures.map { "- \($0)" }
        }
        return lines.joined(separator: "\n")
    }
}
