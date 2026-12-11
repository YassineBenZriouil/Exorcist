// Draws the Exorcist icon in the YBZ Design System: a flat black body on Apple's macOS icon
// grid (an 824 pt body centered on a 1024 pt canvas, 185 pt corners) with the priest's bust in
// white: hat, tired eyes, smirk and collar, his cassock running off the bottom edge.
// Black, white and greys only; no gradients, glows or shadows.
//
// It is the same drawing as the app's PriestView: MAKE-ICON.sh compiles this file (as main.swift)
// together with Sources/Exorcist/Priest/*.swift. Run it through the script:
//
//   scripts/MAKE-ICON.sh
import AppKit
import SwiftUI

struct ExorcistIcon: View {
    var body: some View {
        let unit: CGFloat = 10.5  // pixels per priest design unit
        ZStack(alignment: .topLeading) {
            Color.clear
            Color.black
                .frame(width: 824, height: 824)
                .overlay(alignment: .topLeading) {
                    PriestFigure(pose: .of(.idle), time: 0, motion: false, size: 100 * unit)
                        .foregroundStyle(.white)
                        // His face (design point 50, 41) a little above the middle; the cassock
                        // runs off the bottom edge.
                        .offset(x: 412 - 50 * unit, y: 418 - 41 * unit)
                }
                .clipShape(RoundedRectangle(cornerRadius: 185, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 185, style: .continuous)
                        .strokeBorder(Color(white: 0x2a / 255), lineWidth: 4))
                .offset(x: 100, y: 100)
        }
        .frame(width: 1024, height: 1024)
        .environment(\.colorScheme, .dark)
    }
}

MainActor.assumeIsolated {
    let output = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "icon-1024.png")
    let renderer = ImageRenderer(content: ExorcistIcon())
    renderer.scale = 1
    guard let image = renderer.cgImage,
        let destination = CGImageDestinationCreateWithURL(output as CFURL, "public.png" as CFString, 1, nil)
    else { fatalError("Couldn't render the icon") }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("Couldn't write \(output.path)") }
    print("Wrote \(output.path)")
}
