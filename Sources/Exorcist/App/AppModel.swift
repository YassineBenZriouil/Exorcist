// The app's state: what's on the list, what's scanning, what's selected, which dialog is open,
// how a removal is going. Views only read it and call its actions; the snapshot drives the same
// actions directly, so what it renders is what the app shows.
import AppKit
import Combine
import SwiftUI
import ExorcistCore

/// Dark, Light or Auto; persisted in UserDefaults under "theme" as dark | light | system.
enum Theme: String, CaseIterable, Identifiable {
    case dark, light, system
    var id: String { rawValue }
    var label: String { self == .system ? "Auto" : rawValue.capitalized }
    var colorScheme: ColorScheme? { self == .dark ? .dark : self == .light ? .light : nil }
    var appearance: NSAppearance? {
        self == .dark ? NSAppearance(named: .darkAqua) : self == .light ? NSAppearance(named: .aqua) : nil
    }
    static let defaultsKey = "theme"
    /// YBZ's default theme is dark.
    static var stored: Theme { UserDefaults.standard.string(forKey: defaultsKey).flatMap(Theme.init) ?? .dark }
}

/// One batch of removals, from the confirm dialog to its last result.
struct RemovalSession {
    enum Phase { case confirming, running, finished }
    var items: [CleanItem]
    var phase: Phase = .confirming
    var current = 0
    var results: [CleanItem.ID: RemovalResult] = [:]

    var freed: Int64 { results.values.reduce(0) { $0 + $1.freedBytes } }
    var failedCount: Int { results.values.filter { !$0.ok }.count }
    var total: Int64 { items.reduce(0) { $0 + $1.size } }
}

enum Overlay: Equatable { case confirm, settings, about }

@MainActor
final class AppModel: ObservableObject {
    let engine: any CleaningEngine
    /// Snapshots: no UserDefaults, no timers, no animation.
    let isSnapshot: Bool

    @Published private(set) var items: [CleanItem] = []
    @Published private(set) var scanning: Set<GroupKey> = []
    /// True once a full scan has finished: tells "empty" from "not looked yet".
    @Published private(set) var hasScanned = false
    @Published var filter: Source?
    @Published var search = ""
    @Published private(set) var selection: Set<CleanItem.ID> = []
    @Published var overlay: Overlay?
    @Published private(set) var removal: RemovalSession?
    /// What the priest feels after a batch: triumphant for a while, failed until the next action.
    @Published private(set) var afterglow: PriestMood?
    /// A problem outside any dialog (hiding an item couldn't be saved).
    @Published var notice: String?
    @Published var theme: Theme {
        didSet {
            guard !isSnapshot else { return }
            UserDefaults.standard.set(theme.rawValue, forKey: Theme.defaultsKey)
            NSApp.appearance = theme.appearance
        }
    }
    let settingsDraft: SettingsDraft

    /// Bumped by every refresh, so an old scan finishing late can't overwrite a newer one.
    private var generation = 0
    private var afterglowTask: Task<Void, Never>?
    /// Changes with each mood, so the priest doesn't repeat himself.
    @Published private(set) var lineSeed = 0
    private var lastMood: PriestMood = .idle

    init(engine: any CleaningEngine, theme: Theme, isSnapshot: Bool = false) {
        self.engine = engine
        self.theme = theme
        self.isSnapshot = isSnapshot
        self.settingsDraft = SettingsDraft(engine: engine)
    }

    // MARK: Derived

    var mood: PriestMood {
        if removal?.phase == .running { return .ritual }
        if let afterglow { return afterglow }
        if overlay == .confirm || !selection.isEmpty { return .worried }
        if !scanning.isEmpty { return .scanning }
        if hasScanned && items.isEmpty { return .resting }
        return .idle
    }

    var priestLine: String { Voice.priestLine(for: mood, seed: isSnapshot ? 0 : lineSeed) }

    /// Biggest first, then by name.
    var shown: [CleanItem] {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        return items
            .filter { filter == nil || $0.source == filter }
            .filter { query.isEmpty || ($0.name + " " + $0.detail).lowercased().contains(query) }
            .sorted { $0.size != $1.size ? $0.size > $1.size : $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Sources present, in the contract's order, with their summed size.
    var sources: [(source: Source, size: Int64, count: Int)] {
        Source.allCases.compactMap { source in
            let list = items.filter { $0.source == source }
            return list.isEmpty ? nil : (source, list.reduce(0) { $0 + $1.size }, list.count)
        }
    }

    var total: Int64 { items.reduce(0) { $0 + $1.size } }
    var selectedItems: [CleanItem] { shownSorted(items.filter { selection.contains($0.id) }) }
    var selectedSize: Int64 { selectedItems.reduce(0) { $0 + $1.size } }
    var scanningGroups: [GroupKey] { GroupKey.allCases.filter(scanning.contains) }
    var isRemoving: Bool { removal?.phase == .running }

    var status: String {
        Voice.status(scanningLeft: scanning.count, itemCount: items.count, total: total, hasScanned: hasScanned)
    }

    private func shownSorted(_ list: [CleanItem]) -> [CleanItem] {
        list.sorted { $0.size != $1.size ? $0.size > $1.size : $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    // MARK: Scanning

    /// Scans every group at once; the list fills in as each finishes.
    func refresh() async {
        guard !isRemoving else { return }
        generation += 1
        let current = generation
        interacted()
        items = []
        selection = []
        hasScanned = false
        scanning = Set(GroupKey.allCases)
        moodMayHaveChanged()
        let engine = self.engine
        await withTaskGroup(of: (GroupKey, [CleanItem]).self) { group in
            for key in GroupKey.allCases {
                group.addTask { (key, await engine.scan(key)) }
            }
            for await (key, list) in group {
                guard current == generation else { continue }
                items.removeAll { $0.group == key }
                items.append(contentsOf: list)
                scanning.remove(key)
                if let filter, !items.contains(where: { $0.source == filter }), scanning.isEmpty { self.filter = nil }
                moodMayHaveChanged()
            }
        }
        guard current == generation else { return }
        hasScanned = true
        moodMayHaveChanged()
    }

    // MARK: Selection

    func toggle(_ id: CleanItem.ID) {
        interacted()
        if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
        moodMayHaveChanged()
    }

    func isSelected(_ id: CleanItem.ID) -> Bool { selection.contains(id) }

    func selectAllShown() {
        interacted()
        selection.formUnion(shown.map(\.id))
        moodMayHaveChanged()
    }

    func clearSelection() {
        interacted()
        selection = []
        moodMayHaveChanged()
    }

    var allShownSelected: Bool { !shown.isEmpty && shown.allSatisfy { selection.contains($0.id) } }

    // MARK: Hide

    /// Hides an item from future scans (undo in Settings).
    func hide(_ item: CleanItem) async {
        interacted()
        var settings = await engine.loadSettings()
        settings.hidden[item.id] = item.name
        do {
            _ = try await engine.saveSettings(settings)
            items.removeAll { $0.id == item.id }
            selection.remove(item.id)
            notice = nil
        } catch {
            notice = "Couldn't hide \(item.name). \(error.localizedDescription)"
        }
        moodMayHaveChanged()
    }

    // MARK: Removal

    func confirmRemoval(of list: [CleanItem]) {
        guard !list.isEmpty, !isRemoving else { return }
        interacted()
        removal = RemovalSession(items: shownSorted(list))
        overlay = .confirm
        moodMayHaveChanged()
    }

    /// Removes the confirmed items one at a time; each result shows as it arrives.
    func runRemoval() async {
        guard var session = removal, session.phase == .confirming else { return }
        session.phase = .running
        removal = session
        moodMayHaveChanged()
        for (index, item) in session.items.enumerated() {
            session.current = index
            removal = session
            let result = await engine.remove(item.id)
            session.results[item.id] = result
            if result.ok {
                items.removeAll { $0.id == item.id }
                selection.remove(item.id)
            }
            removal = session
        }
        session.phase = .finished
        session.current = session.items.count
        removal = session
        afterglow = session.failedCount > 0 ? .failed : session.freed > 0 ? .triumphant : nil
        moodMayHaveChanged()
    }

    func closeOverlay() {
        guard !isRemoving else { return }
        let wasFinished = removal?.phase == .finished
        overlay = nil
        removal = nil
        if wasFinished, afterglow == .triumphant, !isSnapshot {
            afterglowTask?.cancel()
            afterglowTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 6_000_000_000)
                guard !Task.isCancelled else { return }
                self?.afterglow = nil
                self?.moodMayHaveChanged()
            }
        }
        moodMayHaveChanged()
    }

    // MARK: Settings and About

    func openSettings() {
        guard overlay == nil else { return }
        overlay = .settings
        Task { await settingsDraft.load() }
    }

    /// Saves the draft; on success closes Settings and scans again with the new rules.
    func saveSettings() async {
        if await settingsDraft.save() {
            overlay = nil
            await refresh()
        }
    }

    func openAbout() {
        guard overlay == nil else { return }
        overlay = .about
    }

    // MARK: Mood bookkeeping

    /// Any action ends the afterglow of the last batch.
    private func interacted() {
        afterglowTask?.cancel()
        afterglow = nil
    }

    private func moodMayHaveChanged() {
        let now = mood
        if now != lastMood { lastMood = now; lineSeed += 1 }
    }
}

/// Settings while the dialog is open. Nothing reaches the engine until Save.
@MainActor
final class SettingsDraft: ObservableObject {
    let engine: any CleaningEngine
    @Published var projectsDirectory = ""
    @Published var neverTouch: Set<String> = []
    @Published var minimumMB = "1"
    @Published var hidden: [String: String] = [:]
    @Published private(set) var projectNames: [String] = []
    @Published private(set) var loaded = false
    @Published var folderError: String?
    @Published var minimumError: String?
    @Published private(set) var saving = false
    private var original = ExorcistCore.Settings()

    init(engine: any CleaningEngine) { self.engine = engine }

    func load() async {
        loaded = false
        folderError = nil
        minimumError = nil
        let settings = await engine.loadSettings()
        original = settings
        projectsDirectory = settings.projectsDirectory
        neverTouch = Set(settings.neverTouch)
        minimumMB = String(settings.leftoverMinimumMB)
        hidden = settings.hidden
        projectNames = await engine.projectNames()
        loaded = true
    }

    /// Project names to offer: the folder's, plus never-touch names that aren't there any more.
    var offeredProjects: [String] {
        Array(Set(projectNames).union(neverTouch)).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    func save() async -> Bool {
        folderError = nil
        minimumError = nil
        guard let minimum = Int(minimumMB.trimmingCharacters(in: .whitespaces)), minimum >= 0 else {
            minimumError = Voice.minimumInvalid
            return false
        }
        var settings = original
        settings.projectsDirectory = projectsDirectory.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.neverTouch = neverTouch.sorted()
        settings.leftoverMinimumMB = minimum
        settings.hidden = hidden
        saving = true
        defer { saving = false }
        do {
            original = try await engine.saveSettings(settings)
            return true
        } catch {
            folderError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            return false
        }
    }

    func chooseFolder(in window: NSWindow?) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        panel.message = "Choose the folder where your projects live"
        if !projectsDirectory.isEmpty { panel.directoryURL = URL(fileURLWithPath: projectsDirectory) }
        let done: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard response == .OK, let path = panel.url?.path else { return }
            self?.projectsDirectory = path
            self?.folderError = nil
        }
        if let window { panel.beginSheetModal(for: window, completionHandler: done) } else { done(panel.runModal()) }
    }
}
