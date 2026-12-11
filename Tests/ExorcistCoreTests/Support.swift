// Test helpers: temp folders and a fake tool runner. Tests never touch the real home or run real tools
// (only `du` on temp folders goes to the real /usr/bin/du).
import Foundation
@testable import ExorcistCore

/// A fresh folder under the test process's temp dir, symlinks resolved; removed when the test ends.
final class TempDir {
    let path: String
    init() {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("exorcist-tests-\(UUID().uuidString)").path
        try! FileManager.default.createDirectory(atPath: base, withIntermediateDirectories: true)
        path = FS.realpath(base)!
    }
    deinit { try? FileManager.default.removeItem(atPath: path) }

    func url(_ p: String) -> String { FS.join(path, p) }

    @discardableResult
    func dir(_ p: String) -> String {
        let full = url(p)
        try! FileManager.default.createDirectory(atPath: full, withIntermediateDirectories: true)
        return full
    }

    @discardableResult
    func file(_ p: String, _ content: String = "x") -> String {
        let full = url(p)
        try! FileManager.default.createDirectory(atPath: FS.parent(full), withIntermediateDirectories: true)
        try! Data(content.utf8).write(to: URL(fileURLWithPath: full))
        return full
    }

    func plist(_ p: String, _ dict: [String: Any]) {
        let data = try! PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0)
        file(p, String(decoding: data, as: UTF8.self))
    }
}

/// Knows the tools it's told about, answers with `handler`, records every call.
final class FakeRunner: ToolRunner, @unchecked Sendable {
    private let lock = NSLock()
    private var _calls: [[String]] = []
    let tools: Set<String>
    let handler: @Sendable ([String], String?) -> ToolResult
    private let realDu = ProcessRunner(environment: ["PATH": "/usr/bin:/bin"])

    init(tools: Set<String> = [], handler: @escaping @Sendable ([String], String?) -> ToolResult = { _, _ in ToolResult(code: 0) }) {
        self.tools = tools; self.handler = handler
    }

    var calls: [[String]] { lock.lock(); defer { lock.unlock() }; return _calls }

    func which(_ name: String) -> String? { tools.contains(name) ? "/fake/bin/\(name)" : nil }
    func environmentValue(_ key: String) -> String? { nil }

    func run(_ argv: [String], cwd: String?, timeout: TimeInterval) -> ToolResult {
        if argv.first == "du" { return realDu.run(argv, cwd: cwd, timeout: 60) }  // sizes of temp folders
        lock.lock(); _calls.append(argv); lock.unlock()
        guard let first = argv.first, tools.contains(first) || first == "osascript" || first == "pgrep" else {
            return ToolResult(code: 127, stderr: "\(argv.first ?? "") not found")
        }
        return handler(argv, cwd)
    }
}

/// An environment where every root is inside `t`.
func testEnvironment(_ t: TempDir, runner: any ToolRunner = FakeRunner()) -> EngineEnvironment {
    let home = t.dir("home")
    t.dir("home/.Trash")
    return EngineEnvironment(home: home, systemRoot: t.dir("root"), androidSDK: t.url("home/Library/Android/sdk"),
                             tempDirectory: t.dir("tmp"), runner: runner)
}
