// The priest, alive: Exorcist's tiny, tired exorcist. Breathes, blinks every few seconds,
// swings his lantern, chants, sips tea. Slow on purpose: he's tired, never frantic.
//
// Drawn natively (see PriestFigure.swift) in the foreground style, so he is the text colour in
// dark and light. Animates at most 30 fps and only while on screen; with Reduce Motion he holds
// a still pose per mood and mood changes are a plain cross-fade.
import SwiftUI

struct PriestView: View {
    var mood: PriestMood
    var size: CGFloat

    init(mood: PriestMood, size: CGFloat = 96) {
        self.mood = mood
        self.size = size
        _shown = State(initialValue: mood)
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The mood being drawn; follows `mood` via onChange so a change always starts a blend.
    @State private var shown: PriestMood
    @State private var from: PriestPose?
    @State private var changedAt = Date.distantPast
    @State private var onScreen = false

    /// How long a mood change morphs.
    static let morph: TimeInterval = 0.28

    var body: some View {
        ZStack {
            if reduceMotion {
                PriestFigure(pose: .of(shown), time: 0, motion: false, size: size)
                    .id(shown)
                    .transition(.opacity)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !onScreen)) { timeline in
                    PriestFigure(
                        pose: pose(at: timeline.date),
                        time: timeline.date.timeIntervalSinceReferenceDate,
                        motion: true,
                        size: size)
                }
            }
        }
        .frame(width: size, height: size)
        .animation(reduceMotion ? .easeInOut(duration: Self.morph) : nil, value: shown)
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
        .onChange(of: mood) { _, new in
            let now = Date()
            from = pose(at: now)
            changedAt = now
            shown = new
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.label(for: shown))
        .accessibilityAddTraits(.isImage)
    }

    private func pose(at date: Date) -> PriestPose {
        let target = PriestPose.of(shown)
        guard let from else { return target }
        let x = min(1, max(0, date.timeIntervalSince(changedAt) / Self.morph))
        let eased = x * x * (3 - 2 * x)
        return from.blended(with: target, eased)
    }

    static func label(for mood: PriestMood) -> String {
        switch mood {
        case .idle: "The priest, waiting with his hands folded"
        case .scanning: "The priest, holding a lantern"
        case .worried: "The priest, clutching his book, sweating"
        case .ritual: "The priest, raising his book mid-ritual"
        case .triumphant: "The priest, raising a cup of tea"
        case .failed: "The priest, hat knocked askew, smudged with soot"
        case .resting: "The priest, resting with a cup of tea"
        }
    }
}
