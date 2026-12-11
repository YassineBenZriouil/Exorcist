// The window's content: the sidebar with the priest, the main pane, and the in-window dialogs
// (confirm, settings, about) on a scrim. Dialogs live in the window rather than in sheets so the
// app and its snapshots draw exactly the same thing.
import SwiftUI
import ExorcistCore

struct RootView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                SidebarView(model: model)
                YBZDivider(vertical: true, color: YBZ.Palette.borderDefault)
                MainPane(model: model)
            }
            .allowsHitTesting(model.overlay == nil)
            .accessibilityHidden(model.overlay != nil)

            if let overlay = model.overlay {
                DialogLayer(onScrimTap: overlay == .about ? { model.closeOverlay() } : nil) {
                    switch overlay {
                    case .confirm: ConfirmDialog(model: model)
                    case .settings: SettingsDialog(model: model, draft: model.settingsDraft)
                    case .about: AboutDialog(model: model)
                    }
                }
            }
        }
        .frame(minWidth: 760, minHeight: 520)
        .background(YBZ.Palette.bgPage)
        .preferredColorScheme(model.isSnapshot ? nil : model.theme.colorScheme)
        .transaction { transaction in
            if model.isSnapshot { transaction.animation = nil; transaction.disablesAnimations = true }
        }
    }
}

/// The scrim and a centred dialog card that never outgrows the window (its body scrolls).
struct DialogLayer<Content: View>: View {
    var onScrimTap: (() -> Void)?
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            YBZ.Palette.scrim
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { onScrimTap?() }
            content
                .padding(YBZ.Space.s8)
        }
    }
}

/// A YBZ dialog: card surface, 24pt padding, heading title, body, right-aligned footer.
struct DialogCard<Body: View, Footer: View>: View {
    let title: String
    var subtitle: String?
    var width: CGFloat = YBZ.Size.panelWide
    @ViewBuilder var content: Body
    @ViewBuilder var footer: Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: YBZ.Space.s2) {
                Text(title)
                    .ybzText(.heading)
                    .foregroundStyle(YBZ.Palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle)
                        .ybzText(.body)
                        .foregroundStyle(YBZ.Palette.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.bottom, YBZ.Space.s5)
            content
            HStack(spacing: YBZ.Space.s2) { footer }
                .padding(.top, YBZ.Space.s6)
        }
        .frame(width: width, alignment: .leading)
        .ybzCard()
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}
