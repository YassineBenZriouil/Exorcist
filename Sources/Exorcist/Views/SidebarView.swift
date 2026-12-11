// The 200pt sidebar: the priest and his line at the top, then the filters (All and each source
// on the list) with their summed sizes, and the version at the foot.
import SwiftUI
import ExorcistCore

struct SidebarView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Room for the window's traffic lights, which sit over the sidebar.
            Color.clear.frame(height: 36)

            VStack(alignment: .leading, spacing: YBZ.Space.s3) {
                PriestView(mood: model.mood, size: 96)
                    .foregroundStyle(YBZ.Palette.textPrimary)
                    .frame(maxWidth: .infinity)
                Text(model.priestLine)
                    .ybzText(.body)
                    .foregroundStyle(YBZ.Palette.textSecondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 36, alignment: .topLeading)
                    .accessibilityLabel("The priest says: \(model.priestLine)")
            }
            .padding(.horizontal, YBZ.Space.s4)
            .padding(.bottom, YBZ.Space.s5)

            YBZDivider(color: YBZ.Palette.borderDefault)

            Text("Sources")
                .ybzText(.micro)
                .foregroundStyle(YBZ.Palette.textMuted)
                .padding(.horizontal, YBZ.Space.s5)
                .padding(.top, YBZ.Space.s5)
                .padding(.bottom, YBZ.Space.s2)
                .accessibilityAddTraits(.isHeader)

            ScrollView {
                VStack(alignment: .leading, spacing: YBZ.Space.half) {
                    SidebarRow(title: "All", size: model.total, selected: model.filter == nil) {
                        model.filter = nil
                    }
                    ForEach(model.sources, id: \.source) { entry in
                        SidebarRow(title: entry.source.label, size: entry.size,
                                   selected: model.filter == entry.source) {
                            model.filter = entry.source
                        }
                    }
                    if model.items.isEmpty && !model.scanning.isEmpty {
                        ForEach(0..<4, id: \.self) { index in
                            SkeletonBar(width: [96, 72, 108, 64][index])
                                .padding(.horizontal, YBZ.Space.s3)
                                .frame(height: 32)
                        }
                    }
                }
                .padding(.horizontal, YBZ.Space.s2)
            }
            .scrollIndicators(.never)

            Spacer(minLength: 0)

            Text("Exorcist \(AppInfo.version)")
                .ybzText(.caption)
                .foregroundStyle(YBZ.Palette.textGhost)
                .padding(.horizontal, YBZ.Space.s5)
                .padding(.vertical, YBZ.Space.s4)
                .accessibilityHidden(true)
        }
        .frame(width: YBZ.Size.sidebar)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(YBZ.Palette.surfaceChrome)
    }
}

/// A sidebar row: label and summed size. Selected: `state-active` fill, primary text, 500.
private struct SidebarRow: View {
    let title: String
    let size: Int64
    let selected: Bool
    let action: () -> Void
    @StateObject private var hover = YBZHover()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text(title)
                    .font(.system(size: 12.8, weight: selected ? .medium : .regular))
                    .tracking(-0.13)
                    .lineLimit(1)
                    .foregroundStyle(selected ? YBZ.Palette.textPrimary
                                     : hover.isHovering ? YBZ.Palette.textSecondary : YBZ.Palette.textMuted)
                Spacer(minLength: YBZ.Space.s1)
                Text(size > 0 ? Bytes.format(size) : "")
                    .font(.system(size: 11).monospacedDigit())
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(selected ? YBZ.Palette.textSecondary : YBZ.Palette.textMuted)
            }
            .padding(.horizontal, YBZ.Space.s3)
            .frame(height: 32)
            .background(RoundedRectangle(cornerRadius: YBZ.Radius.tab, style: .continuous)
                .fill(selected ? YBZ.Palette.stateActive : hover.isHovering ? YBZ.Palette.stateHover : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.isHovering = $0 }
        .animation(YBZ.Timing.reduced(YBZ.Timing.hover, reduceMotion), value: hover.isHovering)
        .accessibilityLabel("\(title), \(Bytes.format(size))")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A static grey bar standing in for text that's on its way. No shimmer.
struct SkeletonBar: View {
    var width: CGFloat
    var height: CGFloat = 10
    var body: some View {
        RoundedRectangle(cornerRadius: height / 2, style: .continuous)
            .fill(YBZ.Palette.stateActive)
            .frame(width: width, height: height)
            .accessibilityHidden(true)
    }
}

enum AppInfo {
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    }
    static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }
}
