// The app's window and menus. AppKit owns the window (frame autosave, minimum size, a full-height
// sidebar under the traffic lights); SwiftUI draws everything inside it.
import AppKit
import Combine
import SwiftUI
import ExorcistCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow!
    private var model: AppModel!
    private var subscriptions = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let theme = Theme.stored
        NSApp.appearance = theme.appearance
        model = AppModel(engine: Engines.make(), theme: theme)

        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 720),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
        window.title = Voice.appName
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.backgroundColor = YBZ.Palette.ns(dark: 0x000000, light: 0xF5F5F7)
        window.minSize = NSSize(width: 760, height: 520)
        window.contentView = NSHostingView(rootView: RootView(model: model))
        window.delegate = self
        window.center()
        window.setFrameAutosaveName("Exorcist main window")
        window.isReleasedWhenClosed = false

        // The subtitle carries the priest's status (Window menu, Mission Control, VoiceOver).
        model.objectWillChange
            .debounce(for: .milliseconds(100), scheduler: RunLoop.main)
            .sink { [weak self] in
                guard let self, let model = self.model else { return }
                self.window.subtitle = model.status
            }
            .store(in: &subscriptions)

        buildMenu()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        Task { await model.refresh() }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// Never quit halfway through a removal.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if model?.isRemoving == true { NSSound.beep(); return .terminateCancel }
        return .terminateNow
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if model.isRemoving { NSSound.beep(); return false }
        return true
    }

    // MARK: Menu actions

    @objc func showAbout(_ sender: Any?) { model.openAbout() }
    @objc func showSettings(_ sender: Any?) { model.openSettings() }
    @objc func refresh(_ sender: Any?) {
        guard model.overlay == nil else { return }
        Task { await model.refresh() }
    }

    // MARK: Menu

    private func buildMenu() {
        let main = NSMenu()

        let appMenu = NSMenu(title: Voice.appName)
        appMenu.addItem(item("About Exorcist", #selector(showAbout(_:)), ""))
        appMenu.addItem(.separator())
        appMenu.addItem(item("Settings…", #selector(showSettings(_:)), ","))
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide Exorcist", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let others = appMenu.addItem(withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)),
                                     keyEquivalent: "h")
        others.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Exorcist", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        main.addItem(submenu(appMenu))

        // Edit: so copy, paste and select all work in the search and settings fields, and copy
        // works on the selectable commands and paths in the confirm dialog.
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        main.addItem(submenu(edit))

        let view = NSMenu(title: "View")
        view.addItem(item("Refresh", #selector(refresh(_:)), "r"))
        main.addItem(submenu(view))

        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        main.addItem(submenu(windowMenu))
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = main
    }

    private func item(_ title: String, _ action: Selector, _ key: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    private func submenu(_ menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
        item.submenu = menu
        return item
    }
}
