// The contract between the app and the priest. The priest agent owns this folder; the app only
// uses `PriestMood`, `PriestView(mood:size:)` and `PriestLines.line(for:seed:)`.
import SwiftUI

/// What the priest is doing; the app sets it from its own state.
enum PriestMood: String, CaseIterable, Sendable {
    /// Nothing selected, list on screen: hands folded, heavy-lidded, waiting.
    case idle
    /// Groups still scanning: holds up a swinging lantern and peers at it.
    case scanning
    /// Something is selected: clutches his book, brows up, a sweat drop.
    case worried
    /// Removal in progress: raises the book and signs the air with a small cross.
    case ritual
    /// Removal finished, space freed: happy closed eyes, raises a cup of tea.
    case triumphant
    /// A removal failed: hat knocked askew, a soot smudge, a puff of smoke.
    case failed
    /// The list is empty, nothing left to exorcise: sleepy, tea in hand.
    case resting
}
