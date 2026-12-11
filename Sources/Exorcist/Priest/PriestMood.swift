// The contract between the app and the priest. The priest agent owns this folder; the app only
// uses `PriestMood` and `PriestView(mood:size:)`.
import SwiftUI

/// What the priest is doing; the app sets it from its own state.
enum PriestMood: String, CaseIterable, Sendable {
    case idle        // nothing selected, list on screen
    case scanning    // groups still scanning
    case worried     // something is selected (bigger selection, more worried is fine)
    case ritual      // removal in progress
    case triumphant  // removal finished, space freed
    case failed      // a removal failed
    case resting     // the list is empty: nothing left to exorcise
}
