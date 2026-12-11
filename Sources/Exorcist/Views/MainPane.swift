// The main pane: header (filter, reclaimable size, status, search, Refresh, Settings), the list
// biggest first, and the bottom bar while something is selected.
import SwiftUI
import ExorcistCore

struct MainPane: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            HeaderView(model: model)
                .padding(.horizontal, YBZ.Space.s8)
                .padding(.top, YBZ.Space.s6)
                .padding(.bottom, YBZ.Space.s5)

            if let notice = model.notice {
                NoticeBar(text: notice) { model.notice = nil }
                    .padding(.horizontal, YBZ.Space.s8)
                    .padding(.bottom, YBZ.Space.s3)
            }

            ListArea(model: model)

            if !model.selection.isEmpty {
                SelectionBar(model: model)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(YBZ.Palette.bgPage)
    }
}

// MARK: - Header

private struct HeaderView: View {
    @ObservedObject var model: AppModel

    private var shownTotal: Int64 { model.filter == nil ? model.total : model.shown.reduce(0) { $0 + $1.size } }

    var body: some View {
        HStack(alignment: .top, spacing: YBZ.Space.s4) {
            VStack(alignment: .leading, spacing: YBZ.Space.s1) {
                Text(model.filter?.label ?? "Everything")
                    .ybzText(.label)
                    .foregroundStyle(YBZ.Palette.textMuted)
                Text(model.items.isEmpty && !model.hasScanned ? "…" : Bytes.format(shownTotal))
                    .ybzText(.headline, numbers: true)
                    .foregroundStyle(YBZ.Palette.textPrimary)
                    .accessibilityLabel("\(Bytes.format(shownTotal)) reclaimable")
                Text(model.status)
                    .ybzText(.body, numbers: true)
                    .foregroundStyle(YBZ.Palette.textMuted)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: YBZ.Space.s2) {
                SearchField(text: $model.search)
                    .frame(width: 220)
                Button { Task { await model.refresh() } } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.ybzIcon)
                    .help("Refresh (⌘R)")
                    .accessibilityLabel("Refresh")
                    .disabled(model.isRemoving)
                Button { model.openSettings() } label: { Image(systemName: "gearshape") }
                    .buttonStyle(.ybzIcon)
                    .help("Settings (⌘,)")
                    .accessibilityLabel("Settings")
            }
            .padding(.top, YBZ.Space.s2)
        }
    }
}

/// YBZ's search field: recessed, `border-input` edge that turns primary on focus, 8pt radius.
private struct SearchField: View {
    @Binding var text: String
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12))
                .foregroundStyle(YBZ.Palette.iconInactive)
            TextField("", text: $text, prompt: Text("Search…").foregroundStyle(YBZ.Palette.textPlaceholder))
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(YBZ.Palette.textPrimary)
                .focused($focused)
                .accessibilityLabel("Search the list")
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle").font(.system(size: 12))
                }
                .buttonStyle(.plain)
                .foregroundStyle(YBZ.Palette.textMuted)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .ybzField(focused: focused, radius: YBZ.Radius.tab)
    }
}

private struct NoticeBar: View {
    let text: String
    let dismiss: () -> Void
    var body: some View {
        HStack(spacing: YBZ.Space.s3) {
            Image(systemName: "exclamationmark.circle")
                .foregroundStyle(YBZ.Palette.errorText)
            Text(text)
                .ybzText(.body)
                .foregroundStyle(YBZ.Palette.errorText)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: dismiss) { Image(systemName: "xmark") }
                .buttonStyle(.ybz(.icon, compact: true))
                .accessibilityLabel("Dismiss")
        }
        .padding(.leading, YBZ.Space.s4)
        .padding(.trailing, YBZ.Space.s2)
        .padding(.vertical, YBZ.Space.s2)
        .overlay(RoundedRectangle(cornerRadius: YBZ.Radius.control, style: .continuous)
            .strokeBorder(YBZ.Palette.error, lineWidth: YBZ.Size.hairline))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - List

private struct ListArea: View {
    @ObservedObject var model: AppModel

    var body: some View {
        let shown = model.shown
        VStack(spacing: 0) {
            HStack(spacing: YBZ.Space.s3) {
                Text(listStatus(count: shown.count))
                    .ybzText(.caption, numbers: true)
                    .foregroundStyle(YBZ.Palette.textMuted)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: YBZ.Space.s2)
                if !shown.isEmpty {
                    Button("Select all shown") { model.selectAllShown() }
                        .buttonStyle(.ybzLink)
                        .disabled(model.allShownSelected)
                }
            }
            .frame(height: 24)
            .padding(.horizontal, YBZ.Space.s8)
            .padding(.bottom, YBZ.Space.s2)

            if shown.isEmpty {
                stateView
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .padding(.horizontal, YBZ.Space.s8)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(shown.enumerated()), id: \.element.id) { index, item in
                            if index > 0 { YBZDivider().padding(.leading, 44) }
                            ItemRow(item: item, selected: model.isSelected(item.id),
                                    toggle: { model.toggle(item.id) },
                                    hide: { Task { await model.hide(item) } },
                                    remove: { model.confirmRemoval(of: [item]) })
                        }
                    }
                    .background(YBZ.Palette.surfaceCard)
                    .clipShape(RoundedRectangle(cornerRadius: YBZ.Radius.card, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: YBZ.Radius.card, style: .continuous)
                        .strokeBorder(YBZ.Palette.borderSubtle, lineWidth: YBZ.Size.hairline))
                    .padding(.horizontal, YBZ.Space.s8)
                    .padding(.bottom, YBZ.Space.s6)
                }
            }
        }
    }

    /// Only what the header doesn't already say: how many of the list are shown, what's still scanning.
    private func listStatus(count: Int) -> String {
        var parts: [String] = []
        if model.filter != nil || !model.search.isEmpty, !model.items.isEmpty {
            parts.append("\(count) of \(model.items.count) shown")
        }
        if !model.scanning.isEmpty { parts.append(Voice.stillScanning(model.scanningGroups)) }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private var stateView: some View {
        if model.items.isEmpty && !model.scanning.isEmpty {
            LoadingState(groups: model.scanningGroups)
        } else if model.items.isEmpty {
            StateCard(title: Voice.emptyTitle, help: Voice.emptyHelp) {
                Button("Refresh") { Task { await model.refresh() } }.buttonStyle(.ybzGhost)
            }
        } else {
            StateCard(title: Voice.noMatchTitle(model.search.trimmingCharacters(in: .whitespaces)), help: Voice.noMatchHelp) {
                if !model.search.isEmpty { Button("Clear search") { model.search = "" }.buttonStyle(.ybzGhost) }
                if model.filter != nil { Button("Show all") { model.filter = nil }.buttonStyle(.ybzGhost) }
            }
        }
    }
}

/// One row: checkbox, name with a monochrome source badge, detail, size, Hide, Remove.
private struct ItemRow: View {
    let item: CleanItem
    let selected: Bool
    let toggle: () -> Void
    let hide: () -> Void
    let remove: () -> Void
    @StateObject private var hover = YBZHover()

    var body: some View {
        HStack(spacing: YBZ.Space.s3) {
            Toggle(isOn: Binding(get: { selected }, set: { _ in toggle() })) { EmptyView() }
                .toggleStyle(.ybzCheckbox)
                .accessibilityLabel("Select \(item.name)")
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: YBZ.Space.s2) {
                    Text(item.name)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(YBZ.Palette.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .layoutPriority(1)
                    YBZBadge(text: item.source.label)
                }
                Text(item.detail)
                    .ybzText(.caption)
                    .foregroundStyle(YBZ.Palette.textMuted)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(Bytes.format(item.size))
                .font(.system(size: 13.5).monospacedDigit())
                .foregroundStyle(YBZ.Palette.textSecondary)
                .lineLimit(1)
                .frame(width: 76, alignment: .trailing)
            HStack(spacing: YBZ.Space.s2) {
                Button("Hide", action: hide)
                    .buttonStyle(.ybz(.ghost, compact: true))
                    .help("Don't list this again (undo in Settings)")
                    .accessibilityLabel("Hide \(item.name)")
                Button("Remove", action: remove)
                    .buttonStyle(.ybz(.destructive, compact: true))
                    .accessibilityLabel("Remove \(item.name)…")
            }
        }
        .padding(.horizontal, YBZ.Space.s4)
        .frame(minHeight: 60)
        .background(hover.isHovering ? YBZ.Palette.stateHover : .clear)
        .contentShape(Rectangle())
        .onTapGesture(perform: toggle)
        .onHover { hover.isHovering = $0 }
        .accessibilityElement(children: .contain)
    }
}

// MARK: - States

/// Empty and no-match: a plain title, one line of help, at most a couple of actions. Left-aligned,
/// no illustration (the priest in the sidebar does the feeling).
private struct StateCard<Actions: View>: View {
    let title: String
    let help: String
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: YBZ.Space.s2) {
            Text(title)
                .ybzText(.title)
                .foregroundStyle(YBZ.Palette.textPrimary)
            Text(help)
                .ybzText(.body)
                .foregroundStyle(YBZ.Palette.textMuted)
                .frame(maxWidth: 460, alignment: .leading)
            HStack(spacing: YBZ.Space.s2) { actions }
                .padding(.top, YBZ.Space.s2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .ybzCard()
        .accessibilityElement(children: .contain)
    }
}

/// Nothing back yet: the state line, then grey rows where the list will be.
private struct LoadingState: View {
    let groups: [GroupKey]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: YBZ.Space.s2) {
                Text(Voice.loadingTitle)
                    .ybzText(.title)
                    .foregroundStyle(YBZ.Palette.textPrimary)
                Text(Voice.loadingHelp(groups))
                    .ybzText(.body)
                    .foregroundStyle(YBZ.Palette.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(YBZ.Space.s6)
            ForEach(0..<5, id: \.self) { index in
                YBZDivider()
                HStack(spacing: YBZ.Space.s3) {
                    RoundedRectangle(cornerRadius: 4).strokeBorder(YBZ.Palette.borderInput, lineWidth: 1)
                        .frame(width: 16, height: 16)
                    VStack(alignment: .leading, spacing: 6) {
                        SkeletonBar(width: [180, 140, 220, 120, 160][index], height: 10)
                        SkeletonBar(width: [300, 240, 340, 200, 260][index], height: 8)
                    }
                    Spacer()
                    SkeletonBar(width: 56, height: 10)
                }
                .padding(.horizontal, YBZ.Space.s4)
                .frame(height: 60)
            }
        }
        .background(YBZ.Palette.surfaceCard)
        .clipShape(RoundedRectangle(cornerRadius: YBZ.Radius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: YBZ.Radius.card, style: .continuous)
            .strokeBorder(YBZ.Palette.borderSubtle, lineWidth: YBZ.Size.hairline))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Selection bar

private struct SelectionBar: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            YBZDivider(color: YBZ.Palette.borderDefault)
            HStack(spacing: YBZ.Space.s2) {
                Text("\(model.selection.count) selected · \(Bytes.format(model.selectedSize))")
                    .ybzText(.value, numbers: true)
                    .foregroundStyle(YBZ.Palette.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button("Clear") { model.clearSelection() }
                    .buttonStyle(.ybzGhost)
                Button("Remove selected") { model.confirmRemoval(of: model.selectedItems) }
                    .buttonStyle(.ybzDestructive)
            }
            .padding(.horizontal, YBZ.Space.s8)
            .padding(.vertical, YBZ.Space.s3)
        }
        .background(YBZ.Palette.surfaceChrome)
    }
}
