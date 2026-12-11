// Every mood at a few sizes, frozen at one moment, with a line under each. A design tool for
// rendering the priest headlessly (ImageRenderer); the app doesn't need it.
import SwiftUI

struct PriestGallery: View {
    /// The moment to freeze (seconds), so the swinging, steam and blinks can be inspected.
    var time: Double = 1.2
    var motion = true
    var sizes: [CGFloat] = [32, 64, 96, 180]

    var body: some View {
        Grid(alignment: .bottom, horizontalSpacing: 28, verticalSpacing: 18) {
            ForEach(PriestMood.allCases, id: \.self) { mood in
                GridRow {
                    Text(mood.rawValue)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 80, alignment: .leading)
                    ForEach(sizes, id: \.self) { size in
                        PriestFigure(pose: .of(mood), time: time, motion: motion, size: size)
                    }
                    Text(PriestLines.line(for: mood, seed: 0))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .frame(width: 230, alignment: .leading)
                }
            }
        }
        .padding(24)
    }
}
