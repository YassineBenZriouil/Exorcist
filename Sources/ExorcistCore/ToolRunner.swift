// Running command-line tools: PATH lookup and Process-free spawning (never through a shell).
import Darwin
import Foundation

/// The outcome of one command. 127 = not found, 124 = timed out (same codes as the old engine).
public struct ToolResult: Sendable, Equatable {
    public var code: Int32
    public var stdout: String
    public var stderr: String
    public init(code: Int32, stdout: String = "", stderr: String = "") {
        self.code = code; self.stdout = stdout; self.stderr = stderr
    }
}

/// Finds and runs tools. The live one uses the login shell's PATH; tests use a fake.
public protocol ToolRunner: Sendable {
    /// Full path of a tool on PATH, or nil (`shutil.which`).
    func which(_ name: String) -> String?
    /// Runs argv directly (no shell), stdin from /dev/null, output captured.
    func run(_ argv: [String], cwd: String?, timeout: TimeInterval) -> ToolResult
    /// A variable from the user's login environment (ANDROID_HOME, TMPDIR...).
    func environmentValue(_ key: String) -> String?
}

public extension ToolRunner {
    func run(_ argv: [String], cwd: String? = nil) -> ToolResult { run(argv, cwd: cwd, timeout: 1800) }
    func has(_ name: String) -> Bool { which(name) != nil }
}

/// Runs real processes with the user's login-shell environment.
public final class ProcessRunner: ToolRunner, @unchecked Sendable {
    /// The runner the app uses: environment from `zsh -ilc`, resolved once, on first use.
    public static let login = ProcessRunner(resolve: { LoginShell.environment })

    private let lock = NSLock()
    private let resolve: @Sendable () -> [String: String]
    private var resolved: [String: String]?
    private var whichCache: [String: String?] = [:]

    public init(environment: [String: String]) {
        resolve = { environment }
    }

    init(resolve: @escaping @Sendable () -> [String: String]) {
        self.resolve = resolve
    }

    public var environment: [String: String] {
        lock.lock(); defer { lock.unlock() }
        if let resolved { return resolved }
        let env = resolve()
        resolved = env
        return env
    }

    public func environmentValue(_ key: String) -> String? {
        guard let v = environment[key], !v.isEmpty else { return nil }
        return v
    }

    public func which(_ name: String) -> String? {
        lock.lock()
        if let hit = whichCache[name] { lock.unlock(); return hit }
        lock.unlock()
        let found = Self.lookup(name, path: environment["PATH"] ?? "")
        lock.lock(); whichCache[name] = found; lock.unlock()
        return found
    }

    public func run(_ argv: [String], cwd: String?, timeout: TimeInterval) -> ToolResult {
        guard let first = argv.first else { return ToolResult(code: 127, stderr: "nothing to run") }
        guard let exe = first.contains("/") ? first : which(first) else {
            return ToolResult(code: 127, stderr: "\(first) not found")
        }
        return Spawn.run(executable: exe, argv: argv, cwd: cwd, environment: environment, timeout: timeout)
    }

    /// `which`: the first executable file named `name` in the PATH folders.
    static func lookup(_ name: String, path: String) -> String? {
        guard !name.isEmpty else { return nil }
        if name.contains("/") { return FS.isExecutableFile(name) ? name : nil }
        for dir in path.split(separator: ":").map(String.init) where !dir.isEmpty {
            let candidate = FS.join(dir, name)
            if FS.isExecutableFile(candidate) { return candidate }
        }
        return nil
    }
}

/// The user's login-shell environment. A GUI app gets launchd's minimal PATH, but brew, npm, rg,
/// pod, uv and xcrun live in /opt/homebrew/bin, nvm folders and so on, so ask zsh once.
public enum LoginShell {
    public static let fallbackPath = ["/opt/homebrew/bin", "/opt/homebrew/sbin", "/usr/local/bin", "/usr/bin",
                                      "/bin", "/usr/sbin", "/sbin"]
    public static let environment: [String: String] = resolve()

    static let start = "__EXORCIST_ENV_START__", end = "__EXORCIST_ENV_END__"

    static func resolve(shell: String = "/bin/zsh", timeout: TimeInterval = 15) -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        // Interactive shells may print banners or prompts, so the variables sit between markers.
        let script = "printf '%s' '\(start)'; /usr/bin/env -0; printf '%s' '\(end)'"
        let r = Spawn.run(executable: shell, argv: [shell, "-ilc", script], cwd: nil, environment: env, timeout: timeout)
        if r.code == 0 || r.stdout.contains(end) {
            for (k, v) in parse(r.stdout) where !["PWD", "OLDPWD", "SHLVL", "_"].contains(k) { env[k] = v }
        }
        env["PATH"] = mergedPath(env["PATH"] ?? "")
        return env
    }

    /// Variables from `env -0` output between the markers.
    static func parse(_ output: String) -> [String: String] {
        guard let s = output.range(of: start), let e = output.range(of: end, range: s.upperBound..<output.endIndex)
        else { return [:] }
        var vars: [String: String] = [:]
        for entry in output[s.upperBound..<e.lowerBound].split(separator: "\0") {
            guard let eq = entry.firstIndex(of: "="), eq != entry.startIndex else { continue }
            vars[String(entry[..<eq])] = String(entry[entry.index(after: eq)...])
        }
        return vars
    }

    /// The given PATH with the usual tool folders appended when missing.
    static func mergedPath(_ path: String) -> String {
        var dirs = path.split(separator: ":").map(String.init).filter { !$0.isEmpty }
        for d in fallbackPath where !dirs.contains(d) { dirs.append(d) }
        return dirs.joined(separator: ":")
    }
}

/// posix_spawn in its own process group, so a timeout can stop the tool and anything it started.
enum Spawn {
    static func run(executable: String, argv: [String], cwd: String?, environment: [String: String],
                    timeout: TimeInterval) -> ToolResult {
        var outPipe: [Int32] = [-1, -1], errPipe: [Int32] = [-1, -1]
        guard pipe(&outPipe) == 0 else { return ToolResult(code: 127, stderr: "pipe failed") }
        guard pipe(&errPipe) == 0 else {
            close(outPipe[0]); close(outPipe[1])
            return ToolResult(code: 127, stderr: "pipe failed")
        }

        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_adddup2(&actions, outPipe[1], 1)
        posix_spawn_file_actions_adddup2(&actions, errPipe[1], 2)
        if let cwd { posix_spawn_file_actions_addchdir_np(&actions, cwd) }

        var attr: posix_spawnattr_t?
        posix_spawnattr_init(&attr)
        defer { posix_spawnattr_destroy(&attr) }
        var noSignals = sigset_t(), allSignals = sigset_t()
        sigemptyset(&noSignals); sigfillset(&allSignals)
        posix_spawnattr_setsigmask(&attr, &noSignals)
        posix_spawnattr_setsigdefault(&attr, &allSignals)
        posix_spawnattr_setpgroup(&attr, 0)
        posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_SETSIGMASK |
                                              POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_CLOEXEC_DEFAULT))

        let cArgs: [UnsafeMutablePointer<CChar>?] = argv.map { strdup($0) } + [nil]
        let cEnv: [UnsafeMutablePointer<CChar>?] = environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer { cArgs.forEach { free($0) }; cEnv.forEach { free($0) } }

        var pid: pid_t = 0
        let spawned = posix_spawn(&pid, executable, &actions, &attr, cArgs, cEnv)
        close(outPipe[1]); close(errPipe[1])
        guard spawned == 0 else {
            close(outPipe[0]); close(errPipe[0])
            return ToolResult(code: 127, stderr: "\(argv.first ?? executable): \(String(cString: strerror(spawned)))")
        }
        for fd in [outPipe[0], errPipe[0]] { _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK) }

        var out = Data(), err = Data()
        var fds = [pollfd(fd: outPipe[0], events: Int16(POLLIN), revents: 0),
                   pollfd(fd: errPipe[0], events: Int16(POLLIN), revents: 0)]
        var open = 2, exited = false, status: Int32 = 0, timedOut = false
        var exitTime: Date?, killAt: Date?
        let deadline = Date().addingTimeInterval(timeout)
        var buffer = [UInt8](repeating: 0, count: 65536)

        while true {
            if !exited {
                var st: Int32 = 0
                let r = waitpid(pid, &st, WNOHANG)
                if r == pid { exited = true; status = st; exitTime = Date() }
                else if r == -1 && errno != EINTR { exited = true; exitTime = Date() }
            }
            if exited && open == 0 { break }
            // A background child that kept the pipe open: don't wait for it.
            if exited, let t = exitTime, Date().timeIntervalSince(t) > 2 { break }
            if !exited {
                if !timedOut && Date() > deadline {
                    timedOut = true
                    kill(-pid, SIGTERM)
                    killAt = Date().addingTimeInterval(3)
                } else if let k = killAt, Date() > k {
                    kill(-pid, SIGKILL)
                    killAt = nil
                }
            }
            let ready = poll(&fds, nfds_t(fds.count), open == 0 ? 5 : 100)
            guard ready > 0 else { continue }
            for i in fds.indices where fds[i].fd >= 0 && fds[i].revents != 0 {
                let n = read(fds[i].fd, &buffer, buffer.count)
                if n > 0 {
                    if i == 0 { out.append(buffer, count: n) } else { err.append(buffer, count: n) }
                } else if n == 0 || (errno != EAGAIN && errno != EINTR) {
                    close(fds[i].fd); fds[i].fd = -1; open -= 1
                }
            }
        }
        for f in fds where f.fd >= 0 { close(f.fd) }

        let stdout = String(decoding: out, as: UTF8.self), stderr = String(decoding: err, as: UTF8.self)
        if timedOut { return ToolResult(code: 124, stdout: stdout, stderr: stderr + "timed out") }
        let signal = status & 0x7f
        let code: Int32 = signal == 0 ? (status >> 8) & 0xff : 128 + signal
        return ToolResult(code: code, stdout: stdout, stderr: stderr)
    }
}
