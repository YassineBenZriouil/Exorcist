// Entry point. Arguments are read before anything touches AppKit:
//   --check            prints the engine's self-check and exits; no window, no Dock icon.
//   --snapshot <dir>   renders the README screens offscreen with sample data and exits; no window,
//                      no Dock icon, no focus taken.
//   (none)             the app.
// A malformed flag exits with an error rather than falling through to the real app, whose engine
// deletes real files.
import AppKit
import ExorcistCore

@main
enum ExorcistMain {
    static func main() {
        let arguments = CommandLine.arguments

        if arguments.contains("--check") {
            Task {
                print(await SelfCheck.run())
                exit(0)
            }
            dispatchMain()
        }

        if let flag = arguments.firstIndex(of: "--snapshot") {
            guard flag + 1 < arguments.count, !arguments[flag + 1].hasPrefix("--") else {
                FileHandle.standardError.write(Data("usage: Exorcist --snapshot <output folder>\n".utf8))
                exit(64)
            }
            let folder = URL(fileURLWithPath: arguments[flag + 1], isDirectory: true)
            let app = NSApplication.shared
            app.setActivationPolicy(.prohibited)
            Task { @MainActor in
                do {
                    try await Snapshot.run(into: folder)
                    exit(0)
                } catch {
                    FileHandle.standardError.write(Data("snapshot failed: \(error)\n".utf8))
                    exit(1)
                }
            }
            app.run()
            exit(0)
        }

        if let unknown = arguments.dropFirst().first(where: { $0.hasPrefix("--") && $0 != "--fixtures" }) {
            FileHandle.standardError.write(Data("Exorcist: unknown option \(unknown)\n".utf8))
            exit(64)
        }

        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }
}
