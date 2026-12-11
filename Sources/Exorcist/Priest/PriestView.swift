// Placeholder so the app compiles; the priest agent replaces it.
import SwiftUI

struct PriestView: View {
    var mood: PriestMood
    var size: CGFloat = 96
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.2).stroke(.primary, lineWidth: 2)
            .frame(width: size, height: size)
            .accessibilityLabel("The priest, \(mood.rawValue)")
    }
}
