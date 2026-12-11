// "Remove X?": for every item, the action sentence and the literal pre-commands, commands and
// paths, monospaced and selectable. Then the queue runs one item at a time in the same dialog,
// each row turning Removed or Failed with its log, and the freed total at the end.
// No jokes in here: this is the one place the user reads exactly what will be deleted.
import SwiftUI
import ExorcistCore

struct ConfirmDialog: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if let session = model.removal {
            GeometryReader { proxy in
                DialogCard(title: title(session), subtitle: subtitle(session)) {
                    ScrollViewReader { reader in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(Array(session.items.enumerated()), id: \.element.id) { index, item in
                                    if index > 0 { YBZDivider().padding(.vertical, YBZ.Space.s4) }
                                    if session.phase == .confirming {
                                        ItemPlan(item: item)
                                    } else {
                                        ItemProgress(item: item, state: state(of: item, at: index, in: session))
                                            .id(item.id)
                                    }
                                }
                            }
                            .padding(YBZ.Space.s4)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: max(160, proxy.size.height - 240))
                        .fixedSize(horizontal: false, vertical: true)
                        .ybzWell()
                        .onChange(of: session.current) { _, current in
                            guard current < session.items.count, !model.isSnapshot else { return }
                            reader.scrollTo(session.items[current].id, anchor: .bottom)
                        }
                    }
                } footer: {
                    footer(session)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func title(_ session: RemovalSession) -> String {
        switch session.phase {
        case .confirming: Voice.confirmTitle(session.items)
        case .running: Voice.progressTitle(session.current, of: session.items.count)
        case .finished: Voice.finishedTitle(freed: session.freed, failed: session.failedCount, total: session.items.count)
        }
    }

    private func subtitle(_ session: RemovalSession) -> String? {
        switch session.phase {
        case .confirming: Voice.confirmLead
        case .running: nil
        case .finished: Voice.finishedLine(freed: session.freed, failed: session.failedCount, total: session.items.count)
        }
    }

    private func state(of item: CleanItem, at index: Int, in session: RemovalSession) -> ItemProgress.State {
        if let result = session.results[item.id] { return result.ok ? .removed(result) : .failed(result) }
        return session.phase == .running && index == session.current ? .running : .waiting
    }

    @ViewBuilder private func footer(_ session: RemovalSession) -> some View {
        switch session.phase {
        case .confirming:
            Text(methodSummary(session.items))
                .ybzText(.caption)
                .foregroundStyle(YBZ.Palette.textMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Cancel") { model.closeOverlay() }
                .buttonStyle(.ybzGhost)
                .keyboardShortcut(.cancelAction)
            Button(session.items.count == 1 ? "Remove" : "Remove \(session.items.count) items") {
                Task { await model.runRemoval() }
            }
            .buttonStyle(.ybzDestructive)
        case .running:
            YBZProgressBar(value: Double(session.current) / Double(max(session.items.count, 1)))
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Removed \(session.current) of \(session.items.count)")
        case .finished:
            Text("\(session.items.count - session.failedCount) of \(session.items.count) removed")
                .ybzText(.caption, numbers: true)
                .foregroundStyle(YBZ.Palette.textMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Close") { model.closeOverlay() }
                .buttonStyle(.ybzPrimary)
                .keyboardShortcut(.defaultAction)
        }
    }

    /// Whether any of it can come back from the Trash, said plainly.
    private func methodSummary(_ items: [CleanItem]) -> String {
        let trash = items.contains { $0.method == .trash && !$0.paths.isEmpty }
        let delete = items.contains { $0.method == .delete && !$0.paths.isEmpty }
        switch (trash, delete) {
        case (true, false): return "Paths go to the Trash."
        case (false, true): return "Paths are deleted for good."
        case (true, true): return "Some paths go to the Trash, some are deleted for good."
        default: return "Only the commands above run."
        }
    }
}

/// What removing one item does, literally.
private struct ItemPlan: View {
    let item: CleanItem

    var body: some View {
        VStack(alignment: .leading, spacing: YBZ.Space.s2) {
            HStack(alignment: .firstTextBaseline, spacing: YBZ.Space.s2) {
                Text(item.name)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(YBZ.Palette.textPrimary)
                YBZBadge(text: item.source.label)
                Spacer(minLength: YBZ.Space.s2)
                Text(Bytes.format(item.size))
                    .font(.system(size: 13).monospacedDigit())
                    .foregroundStyle(YBZ.Palette.textSecondary)
            }
            if !item.action.isEmpty {
                Text(item.action + ".")
                    .ybzText(.body)
                    .foregroundStyle(YBZ.Palette.textSecondary)
            }
            if !item.preCommands.isEmpty {
                Literal(heading: Voice.preCommandsHeading, lines: item.preCommands.map { "$ " + $0.display })
            }
            if !item.commands.isEmpty {
                Literal(heading: Voice.commandsHeading, lines: item.commands.map { "$ " + $0.display })
            }
            if !item.paths.isEmpty {
                Literal(heading: Voice.methodHeading(item.method), lines: item.paths)
            }
        }
        .accessibilityElement(children: .contain)
    }
}

/// A heading and literal lines: monospaced, wrapped (never truncated), selectable as one block.
private struct Literal: View {
    let heading: String
    let lines: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: YBZ.Space.s1) {
            Text(heading)
                .ybzText(.micro)
                .foregroundStyle(YBZ.Palette.textMuted)
            Text(lines.joined(separator: "\n"))
                .ybzText(.code)
                .lineSpacing(3)
                .foregroundStyle(YBZ.Palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
        }
        .padding(.top, YBZ.Space.s1)
    }
}

/// One item while the queue runs: waiting, removing, removed or failed, then its log.
private struct ItemProgress: View {
    enum State { case waiting, running, removed(RemovalResult), failed(RemovalResult) }
    let item: CleanItem
    let state: State

    var body: some View {
        VStack(alignment: .leading, spacing: YBZ.Space.s2) {
            HStack(spacing: YBZ.Space.s3) {
                Image(systemName: icon)
                    .font(.system(size: YBZ.Size.iconSmall, weight: .medium))
                    .foregroundStyle(iconColor)
                    .frame(width: YBZ.Size.iconMedium)
                Text(item.name)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(isWaiting ? YBZ.Palette.textMuted : YBZ.Palette.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: YBZ.Space.s2)
                statusBadge
                Text(Bytes.format(sizeShown))
                    .font(.system(size: 13).monospacedDigit())
                    .foregroundStyle(YBZ.Palette.textSecondary)
                    .frame(minWidth: 64, alignment: .trailing)
            }
            if let log, !log.isEmpty {
                Text(log)
                    .ybzText(.code)
                    .lineSpacing(3)
                    .foregroundStyle(YBZ.Palette.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(.leading, YBZ.Size.iconMedium + YBZ.Space.s3)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var isWaiting: Bool { if case .waiting = state { true } else { false } }

    private var icon: String {
        switch state {
        case .waiting: "circle"
        case .running: "circle.dotted"
        case .removed: "checkmark.circle"
        case .failed: "xmark.circle"
        }
    }

    private var iconColor: Color {
        switch state {
        case .waiting: YBZ.Palette.iconInactive
        case .running, .removed: YBZ.Palette.iconActive
        case .failed: YBZ.Palette.error
        }
    }

    @ViewBuilder private var statusBadge: some View {
        switch state {
        case .waiting: YBZBadge(text: "Waiting")
        case .running: YBZBadge(text: "Removing")
        case .removed: YBZBadge(text: "Removed")
        case .failed: YBZBadge(text: "Failed", isError: true)
        }
    }

    private var sizeShown: Int64 {
        if case .removed(let result) = state { return result.freedBytes }
        return item.size
    }

    private var log: String? {
        switch state {
        case .removed(let result), .failed(let result): result.log
        default: nil
        }
    }
}
