// Settings: projects folder, never-touch projects, the leftover size floor, hidden items, theme.
// Engine settings are saved together with Save; the theme applies (and persists) at once.
import AppKit
import SwiftUI
import ExorcistCore

struct SettingsDialog: View {
    @ObservedObject var model: AppModel
    @ObservedObject var draft: SettingsDraft

    var body: some View {
        GeometryReader { proxy in
            DialogCard(title: "Settings") {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        section("Projects folder", help: Voice.projectsHelp) { folderRow }
                        YBZDivider().padding(.vertical, YBZ.Space.s5)
                        section("Never touch these projects", help: Voice.neverTouchHelp) { neverTouchList }
                        YBZDivider().padding(.vertical, YBZ.Space.s5)
                        section("Hide leftovers smaller than", help: Voice.leftoverHelp) { minimumRow }
                        YBZDivider().padding(.vertical, YBZ.Space.s5)
                        section("Hidden items", help: Voice.hiddenHelp) { hiddenList }
                        YBZDivider().padding(.vertical, YBZ.Space.s5)
                        HStack {
                            Text("Theme")
                                .ybzText(.label)
                                .foregroundStyle(YBZ.Palette.textMuted)
                            Spacer()
                            YBZSegmentedPicker(title: "Theme", selection: $model.theme,
                                               options: Theme.allCases.map { (value: $0, label: $0.label) })
                        }
                    }
                    .padding(.trailing, YBZ.Space.s2)
                }
                .frame(maxHeight: max(200, proxy.size.height - 200))
                .fixedSize(horizontal: false, vertical: true)
            } footer: {
                Spacer()
                Button("Cancel") { model.overlay = nil }
                    .buttonStyle(.ybzGhost)
                    .keyboardShortcut(.cancelAction)
                Button("Save") { Task { await model.saveSettings() } }
                    .buttonStyle(.ybzPrimary)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!draft.loaded || draft.saving)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func section<Content: View>(_ title: String, help: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: YBZ.Space.s2) {
            Text(title)
                .ybzText(.label)
                .foregroundStyle(YBZ.Palette.textMuted)
                .accessibilityAddTraits(.isHeader)
            Text(help)
                .ybzText(.caption)
                .foregroundStyle(YBZ.Palette.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            content()
                .padding(.top, YBZ.Space.s1)
        }
    }

    // MARK: Projects folder

    private var folderRow: some View {
        VStack(alignment: .leading, spacing: YBZ.Space.s2) {
            HStack(spacing: YBZ.Space.s2) {
                TextField("", text: $draft.projectsDirectory,
                          prompt: Text("/Users/you/Projects").foregroundStyle(YBZ.Palette.textPlaceholder))
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5, design: .monospaced))
                    .foregroundStyle(YBZ.Palette.textPrimary)
                    .padding(.horizontal, YBZ.Space.s3)
                    .frame(height: 32)
                    .ybzField(error: draft.folderError != nil)
                    .accessibilityLabel("Projects folder")
                Button("Choose…") { draft.chooseFolder(in: NSApp.keyWindow) }
                    .buttonStyle(.ybzGhost)
            }
            if let error = draft.folderError {
                ErrorLine(text: error)
            }
        }
    }

    // MARK: Never touch

    @ViewBuilder private var neverTouchList: some View {
        let names = draft.offeredProjects
        Group {
            if names.isEmpty {
                Text(draft.projectsDirectory.isEmpty ? Voice.noFolder : Voice.noProjects)
                    .ybzText(.body)
                    .foregroundStyle(YBZ.Palette.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)],
                              alignment: .leading, spacing: YBZ.Space.s3) {
                        ForEach(names, id: \.self) { name in
                            Toggle(isOn: Binding(get: { draft.neverTouch.contains(name) },
                                                 set: { on in
                                                     if on { draft.neverTouch.insert(name) } else { draft.neverTouch.remove(name) }
                                                 })) {
                                Text(name)
                                    .ybzText(.body)
                                    .foregroundStyle(draft.neverTouch.contains(name) ? YBZ.Palette.textPrimary : YBZ.Palette.textSecondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            .toggleStyle(.ybzCheckbox)
                        }
                    }
                }
                .frame(maxHeight: 112)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(YBZ.Space.s3)
        .ybzWell()
    }

    // MARK: Leftover minimum

    private var minimumRow: some View {
        VStack(alignment: .leading, spacing: YBZ.Space.s2) {
            HStack(spacing: YBZ.Space.s2) {
                TextField("", text: $draft.minimumMB)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13).monospacedDigit())
                    .multilineTextAlignment(.trailing)
                    .foregroundStyle(YBZ.Palette.textPrimary)
                    .padding(.horizontal, YBZ.Space.s3)
                    .frame(width: 88, height: 32)
                    .ybzField(error: draft.minimumError != nil)
                    .accessibilityLabel("Hide leftovers smaller than, in megabytes")
                Text("MB")
                    .ybzText(.body)
                    .foregroundStyle(YBZ.Palette.textMuted)
            }
            if let error = draft.minimumError { ErrorLine(text: error) }
        }
    }

    // MARK: Hidden

    @ViewBuilder private var hiddenList: some View {
        let entries = draft.hidden.sorted { $0.value.localizedStandardCompare($1.value) == .orderedAscending }
        VStack(spacing: 0) {
            if entries.isEmpty {
                Text(Voice.nothingHidden)
                    .ybzText(.body)
                    .foregroundStyle(YBZ.Palette.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(YBZ.Space.s3)
            } else {
                ForEach(Array(entries.enumerated()), id: \.element.key) { index, entry in
                    if index > 0 { YBZDivider() }
                    HStack(spacing: YBZ.Space.s3) {
                        Text(entry.value)
                            .ybzText(.body)
                            .foregroundStyle(YBZ.Palette.textSecondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button("Unhide") { draft.hidden.removeValue(forKey: entry.key) }
                            .buttonStyle(.ybz(.ghost, compact: true))
                            .accessibilityLabel("Unhide \(entry.value)")
                    }
                    .padding(.horizontal, YBZ.Space.s3)
                    .frame(height: 44)
                }
            }
        }
        .ybzWell()
    }
}

/// An inline error under a field: what happened, in `error-text`, with an outline icon.
struct ErrorLine: View {
    let text: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "exclamationmark.circle")
                .font(.system(size: 11))
                .foregroundStyle(YBZ.Palette.error)
            Text(text)
                .ybzText(.caption)
                .foregroundStyle(YBZ.Palette.errorText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - About

struct AboutDialog: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: YBZ.Space.s5) {
                PriestView(mood: .idle, size: 96)
                    .foregroundStyle(YBZ.Palette.textPrimary)
                VStack(alignment: .leading, spacing: YBZ.Space.s1) {
                    Text(Voice.appName)
                        .ybzText(.heading)
                        .foregroundStyle(YBZ.Palette.textPrimary)
                    Text("Version \(AppInfo.version) (\(AppInfo.build))")
                        .ybzText(.caption, numbers: true)
                        .foregroundStyle(YBZ.Palette.textMuted)
                }
            }
            Text(Voice.aboutLine)
                .ybzText(.body)
                .foregroundStyle(YBZ.Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, YBZ.Space.s5)
            HStack {
                Button(Voice.credit) { NSWorkspace.shared.open(Voice.creditURL) }
                    .buttonStyle(.ybzLink)
                Spacer()
                Button("Close") { model.closeOverlay() }
                    .buttonStyle(.ybzGhost)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.top, YBZ.Space.s6)
        }
        .frame(width: 440, alignment: .leading)
        .ybzCard()
        .accessibilityAddTraits(.isModal)
    }
}
