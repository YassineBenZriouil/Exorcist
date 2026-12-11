// `Exorcist --snapshot <dir>`: renders the README screens offscreen, with sample data only, at
// 1440 x 900 points and scale 2, in dark and light. Nothing is shown: the app is `.prohibited`
// (no Dock icon, no activation) and each screen is drawn from an `NSHostingView` in a borderless
// window that is never ordered front. It never touches the real disk: every engine here wraps
// `FixtureEngine`.
import AppKit
import SwiftUI
import ExorcistCore

@MainActor
enum Snapshot {
    static let size = NSSize(width: 1440, height: 900)
    static let scale: CGFloat = 2

    /// The README screens, then the extra states (scanning, failed, about) for review.
    enum Screen: String, CaseIterable {
        case main, selected, confirm, finished, settings, empty, scanning, failed, about
    }

    static func run(into folder: URL) async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for theme in [Theme.dark, Theme.light] {
            for screen in Screen.allCases {
                let model = try await prepare(screen, theme: theme)
                let url = folder.appendingPathComponent("\(screen.rawValue)-\(theme.rawValue).png")
                try await render(RootView(model: model), theme: theme, to: url)
                print("wrote \(url.path)")
            }
        }
    }

    /// Builds a model in the state the screen shows, by calling the same actions the app does.
    private static func prepare(_ screen: Screen, theme: Theme) async throws -> AppModel {
        let engine: SampleEngine
        switch screen {
        case .empty: engine = SampleEngine(empty: true)
        case .failed: engine = SampleEngine(failing: ["formula:imagemagick"])
        case .scanning: engine = SampleEngine(slow: [.caches, .leftovers, .images])
        default: engine = SampleEngine()
        }
        let model = AppModel(engine: engine, theme: theme, isSnapshot: true)

        if screen == .scanning {
            // Start the scan and render while three groups are still out.
            Task { await model.refresh() }
            for _ in 0..<50 where model.scanning.count > 3 || model.items.isEmpty {
                try await Task.sleep(nanoseconds: 20_000_000)
            }
            return model
        }
        await model.refresh()

        let byID = { (id: String) in model.items.first { $0.id == id } }
        let picks = ["project:/Users/sample/Projects/ledger-mobile", "cask:docker", "orphan:/Users/sample/Library/Application Support/Discord"]
        switch screen {
        case .main, .empty, .scanning:
            break
        case .selected:
            picks.forEach(model.toggle)
            model.toggle("sim-all")
        case .confirm:
            picks.forEach(model.toggle)
            model.confirmRemoval(of: model.selectedItems)
        case .finished:
            picks.forEach(model.toggle)
            model.confirmRemoval(of: model.selectedItems)
            await model.runRemoval()
        case .failed:
            let list = ["npm:eas-cli", "formula:imagemagick", "formula:ffmpeg"].compactMap(byID)
            model.confirmRemoval(of: list)
            await model.runRemoval()
        case .settings:
            model.openSettings()
            await model.settingsDraft.load()
        case .about:
            model.openAbout()
        }
        return model
    }

    /// Draws the view into a 2x bitmap without ever putting a window on screen.
    private static func render<V: View>(_ view: V, theme: Theme, to url: URL) async throws {
        let appearance = theme.appearance
        let hosting = NSHostingView(rootView: view.environment(\.colorScheme, theme == .light ? .light : .dark))
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.appearance = appearance

        let window = NSWindow(contentRect: NSRect(origin: NSPoint(x: -20000, y: -20000), size: size),
                              styleMask: [.borderless], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.appearance = appearance
        window.contentView = hosting
        // Let SwiftUI lay out and settle (lazy stacks, async loads); the window is never ordered front.
        for _ in 0..<6 {
            hosting.layoutSubtreeIfNeeded()
            try await Task.sleep(nanoseconds: 60_000_000)
        }

        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil,
                                            pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                                            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else {
            throw SnapshotError.bitmap
        }
        bitmap.size = size
        appearance?.performAsCurrentDrawingAppearance {
            hosting.cacheDisplay(in: hosting.bounds, to: bitmap)
        }
        guard let png = bitmap.representation(using: .png, properties: [:]) else { throw SnapshotError.png }
        try png.write(to: url)
        window.contentView = nil
        window.close()
    }

    enum SnapshotError: Error { case bitmap, png }
}

/// Sample data for snapshots: `FixtureEngine` with no delay, optionally empty, with failing
/// removals, or with some groups slow to scan. Never touches the disk.
actor SampleEngine: CleaningEngine {
    private let fixtures = FixtureEngine(delay: 0)
    private let empty: Bool
    private let failing: Set<String>
    private let slow: Set<GroupKey>

    init(empty: Bool = false, failing: Set<String> = [], slow: Set<GroupKey> = []) {
        self.empty = empty; self.failing = failing; self.slow = slow
    }

    func scan(_ group: GroupKey) async -> [CleanItem] {
        if slow.contains(group) { try? await Task.sleep(nanoseconds: 30_000_000_000) }
        return empty ? [] : await fixtures.scan(group)
    }

    func remove(_ id: CleanItem.ID) async -> RemovalResult {
        if failing.contains(id) {
            let name = id.split(separator: ":").last.map(String.init) ?? id
            return RemovalResult(ok: false,
                                 log: "$ brew uninstall \(name)\nError: Refusing to uninstall \(name)\nbecause it is required by ghostscript, which is currently installed.",
                                 freedBytes: 0)
        }
        return await fixtures.remove(id)
    }

    func loadSettings() async -> ExorcistCore.Settings { await fixtures.loadSettings() }
    func saveSettings(_ settings: ExorcistCore.Settings) async throws -> ExorcistCore.Settings { try await fixtures.saveSettings(settings) }
    func projectNames() async -> [String] { await fixtures.projectNames() }
}
