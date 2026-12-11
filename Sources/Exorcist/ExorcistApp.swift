// Placeholder entry point; the UI agent replaces it.
import SwiftUI
import ExorcistCore

@main
struct ExorcistApp: App {
    var body: some Scene { WindowGroup { PriestView(mood: .idle) } }
}
