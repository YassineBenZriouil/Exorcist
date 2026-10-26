// Exorcist.app: a native window around server.py + index.html (bundled in Resources).
import Cocoa
import WebKit

final class AppDelegate: NSObject, NSApplicationDelegate, WKScriptMessageHandler {
    var window: NSWindow!
    lazy var web: WKWebView = {
        let config = WKWebViewConfiguration()
        config.userContentController.add(self, name: "pickFolder")  // Settings → "Choose…"
        return WKWebView(frame: .zero, configuration: config)
    }()
    let server = Process()
    var loaded = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 760),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "Exorcist"
        window.minSize = NSSize(width: 640, height: 480)
        window.contentView = web
        window.center()
        window.setFrameAutosaveName("Exorcist")
        window.makeKeyAndOrderFront(nil)
        showMessage("Summoning…")
        startServer()
        NSApp.activate(ignoringOtherApps: true)
    }

    func startServer() {
        let script = Bundle.main.url(forResource: "server", withExtension: "py")!.path
        // Login + interactive zsh so brew, nvm and PATH match what you get in Terminal.
        server.executableURL = URL(fileURLWithPath: "/bin/zsh")
        server.arguments = ["-ilc", "exec python3 \"$0\" --port 0", script]
        server.standardInput = FileHandle.nullDevice
        server.standardError = FileHandle.nullDevice
        let pipe = Pipe()
        server.standardOutput = pipe
        // Keep draining stdout (so the server never blocks on a full pipe); load the page once the URL shows up.
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let text = String(decoding: handle.availableData, as: UTF8.self)
            guard let range = text.range(of: #"EXORCIST_URL=\S+"#, options: .regularExpression),
                  let url = URL(string: String(text[range].dropFirst("EXORCIST_URL=".count))) else { return }
            DispatchQueue.main.async {
                self?.loaded = true
                self?.web.load(URLRequest(url: url))
            }
        }
        server.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async {
                if self?.loaded == false { self?.showMessage("Could not start the backend (is python3 installed?)") }
            }
        }
        do { try server.run() } catch { showMessage("Could not start the backend: \(error.localizedDescription)") }
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Choose"
        panel.message = "Choose the folder where your projects live"
        if let current = message.body as? String, !current.isEmpty {
            panel.directoryURL = URL(fileURLWithPath: current)
        }
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let path = panel.url?.path,
                  let json = try? JSONSerialization.data(withJSONObject: [path]),
                  let arg = String(data: json, encoding: .utf8) else { return }
            self?.web.evaluateJavaScript("window.folderPicked(\(arg)[0])")
        }
    }

    func showMessage(_ text: String) {
        web.loadHTMLString("""
            <body style="margin:0;height:100vh;display:grid;place-items:center;background:#020617;\
            color:#94a3b8;font:15px -apple-system">\(text)</body>
            """, baseURL: nil)
    }

    func buildMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        appItem.submenu = NSMenu()
        appItem.submenu!.addItem(withTitle: "Quit Exorcist", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        main.addItem(appItem)
        // Edit menu so ⌘C / ⌘V / ⌘A work inside the web view.
        let editItem = NSMenuItem()
        editItem.submenu = NSMenu(title: "Edit")
        editItem.submenu!.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editItem.submenu!.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editItem.submenu!.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        main.addItem(editItem)
        let viewItem = NSMenuItem()
        viewItem.submenu = NSMenu(title: "View")
        viewItem.submenu!.addItem(withTitle: "Reload", action: #selector(WKWebView.reload(_:)), keyEquivalent: "r")
        main.addItem(viewItem)
        NSApp.mainMenu = main
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) {
        if server.isRunning { server.terminate() }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
