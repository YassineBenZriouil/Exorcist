// What the priest says: dry, tired, one line at a time. The app has its own status copy with
// the numbers; these are just his character. Each line is at most 48 characters.
import Foundation

enum PriestLines {
    /// A line for the mood, picked by `seed` (same seed, same line). Any Int works.
    static func line(for mood: PriestMood, seed: Int) -> String {
        let pool = lines(for: mood)
        let count = pool.count
        return pool[((seed % count) + count) % count]
    }

    /// Every line for a mood.
    static func lines(for mood: PriestMood) -> [String] {
        switch mood {
        case .idle:
            [
                "Point me at the haunted ones.",
                "I'll wait. I'm good at waiting.",
                "Pick what goes. I'll do the rest.",
                "Long night. Show me the list.",
                "Haunted, or just untidy?",
                "Say the word.",
            ]
        case .scanning:
            [
                "Lantern's lit. Checking the cellar.",
                "Something's rattling in Library.",
                "Looking under every cache.",
                "Mind the cobwebs.",
                "Counting the ghosts. Slowly.",
                "Down to the cellar, then.",
            ]
        case .worried:
            [
                "Those? You're sure?",
                "That's quite a lot of spirits.",
                "I'll need more tea for this.",
                "Mm. Bold choice.",
                "Look twice. I'll wait.",
                "Once they're gone, they're gone.",
            ]
        case .ritual:
            [
                "In nomine cache, begone.",
                "Out. Out, all of you.",
                "Begone, leftovers. Begone.",
                "Hold still, this is the long bit.",
                "Reciting. Don't interrupt.",
                "Away with you, derived data.",
            ]
        case .triumphant:
            [
                "Quieter already. Kettle's on.",
                "Cast out. Every one of them.",
                "Lighter. You can feel it.",
                "Done. I'll take that tea now.",
                "The house is at peace. For now.",
            ]
        case .failed:
            [
                "Something held on.",
                "That one fought back.",
                "Stubborn. I'll need a bigger book.",
                "Not everything wants to leave.",
                "Singed my hat. Once more?",
            ]
        case .resting:
            [
                "Nothing left to cast out. Tea, then.",
                "All quiet. Suspiciously quiet.",
                "Clean as a chapel.",
                "Wake me if anything creaks.",
                "No ghosts. Just tea.",
            ]
        }
    }
}
