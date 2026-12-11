// Every word Exorcist says that isn't a button label. The priest's voice: dry, deadpan, short,
// exorcism vocabulary; YBZ's rules still hold (sentence case, no emoji, no exclamation marks,
// British spelling, " · " between facts). The personality never touches the confirm dialog's
// lists: those are literal commands and paths.
import Foundation
import ExorcistCore

enum Voice {
    // MARK: The priest's line (sidebar)

    /// The line under the priest: his character, from the priest's own lines.
    static func priestLine(for mood: PriestMood, seed: Int) -> String {
        PriestLines.line(for: mood, seed: seed)
    }

    // MARK: Header and window

    static let appName = "Exorcist"
    static let tagline = "Casts out what your Mac no longer uses, biggest first."

    /// The window subtitle and the header's status line.
    static func status(scanningLeft: Int, itemCount: Int, total: Int64, hasScanned: Bool) -> String {
        if scanningLeft > 0 {
            let rooms = scanningLeft == 1 ? "1 room left" : "\(scanningLeft) rooms left"
            return itemCount == 0 ? "Walking the halls. \(rooms)." : "Walking the halls. \(rooms). \(count(itemCount)) so far."
        }
        if hasScanned && itemCount == 0 { return "The house is quiet." }
        return "Reclaimable in \(count(itemCount)), biggest first."
    }

    static func count(_ n: Int) -> String { n == 1 ? "1 item" : "\(n) items" }

    static func stillScanning(_ groups: [GroupKey]) -> String {
        "Still scanning: " + groups.map(\.label).joined(separator: ", ") + "…"
    }

    // MARK: Empty and loading states

    static let emptyTitle = "Nothing left to cast out"
    static let emptyHelp = "Tea, then. Refresh when something moves back in."
    static let loadingTitle = "Walking the halls"
    static func loadingHelp(_ groups: [GroupKey]) -> String {
        "Looking in " + groups.map { $0.label.lowercased() }.joined(separator: ", ") + ". The list fills in as each room is done."
    }
    static func noMatchTitle(_ query: String) -> String { query.isEmpty ? "Nothing here" : "Nothing called “\(query)”" }
    static let noMatchHelp = "Try another name, or look in All."

    // MARK: Removal

    static func confirmTitle(_ items: [CleanItem]) -> String {
        if items.count == 1 { return "Remove \(items[0].name)?" }
        let total = items.reduce(0) { $0 + $1.size }
        return "Remove \(items.count) items" + (total > 0 ? " (\(Bytes.format(total)))?" : "?")
    }
    static let confirmLead = "Exactly what runs and what goes, in this order. Nothing else is touched."
    static func progressTitle(_ index: Int, of total: Int) -> String { "Removing \(index + 1) of \(total)…" }
    static func finishedTitle(freed: Int64, failed: Int, total: Int) -> String {
        if failed == total { return "Nothing removed" }
        return freed > 0 ? "Freed \(Bytes.format(freed))" : "Done"
    }
    static func finishedLine(freed: Int64, failed: Int, total: Int) -> String {
        if failed > 0 {
            return "Something held on. See below. \(failed) of \(total) couldn't be removed."
        }
        return "The house is quieter."
    }
    static func methodHeading(_ method: RemovalMethod) -> String {
        method == .trash ? "Paths, moved to the Trash" : "Paths, deleted for good"
    }
    static let preCommandsHeading = "Runs first (a failure here doesn't stop it)"
    static let commandsHeading = "Runs"

    // MARK: Settings

    static let projectsHelp = "Where your projects live. Used for project builds and unused images."
    static let neverTouchHelp = "Checked projects are never scanned or cleaned."
    static let noProjects = "No projects found in this folder."
    static let noFolder = "Choose a projects folder to list its projects."
    static let hiddenHelp = "Things you hid from the list. Unhide brings them back on the next scan."
    static let nothingHidden = "Nothing hidden."
    static let leftoverHelp = "Launch agents are always listed, whatever their size."
    static let minimumInvalid = "Enter a whole number of megabytes, 0 or more."

    // MARK: About

    static let aboutLine = "A tiny, tired exorcist. He finds what your Mac no longer uses, reads you the list, and casts it out."
    static let credit = "Made by Yassine Ben Zriouil"
    static let creditURL = URL(string: "https://ybz.vercel.app")!
}

/// Sizes as the old UI showed them: 1024-based, whole numbers below a megabyte, one decimal above
/// (none past 100).
enum Bytes {
    static func format(_ bytes: Int64) -> String {
        guard bytes > 0 else { return "0 B" }
        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = Double(bytes), index = 0
        while value >= 1024 && index < units.count - 1 { value /= 1024; index += 1 }
        let digits = index < 2 || value >= 100 ? 0 : 1
        return String(format: "%.\(digits)f %@", value, units[index])
    }
}
