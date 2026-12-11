import AppKit
import SwiftUI

/// The YBZ Design System (`YBZ-Design-System/DESIGN.md`) in SwiftUI, for a normal window: every
/// colour, type role, radius, spacing step and duration Exorcist draws with. Views use these
/// roles, never a one-off hex, size or duration. Ported from LiveIsland's `YBZ.swift`, with its
/// Liquid Glass layer replaced by YBZ's flat, luminance-stepped surfaces.
///
/// Black, white and grey only: `#ff3b30` means a destructive action or an error, nothing else.
enum YBZ {}

// MARK: - Colour

extension YBZ {
    /// Colour roles, each with YBZ's dark and light value. They resolve against the view's
    /// appearance, so the theme setting (and the snapshot's forced appearance) picks the column.
    enum Palette {
        static let bgPage = dynamic(dark: 0x000000, light: 0xF5F5F7)
        static let bgRecessed = dynamic(dark: 0x000000, light: 0xF5F5F7)
        static let surfaceChrome = dynamic(dark: 0x0A0A0A, light: 0xFFFFFF)
        static let surfaceCard = dynamic(dark: 0x111111, light: 0xFAFAFA)
        static let borderDefault = dynamic(dark: 0x1A1A1A, light: 0xD5D5D5)
        static let borderSubtle = dynamic(dark: 0x1E1E1E, light: 0xE5E5E5)
        static let borderInput = dynamic(dark: 0x2A2A2A, light: 0xC7C7C7)
        static let stateHover = dynamic(dark: 0x141414, light: 0xF0F0F2)
        static let stateActive = dynamic(dark: 0x1A1A1A, light: 0xE8E8ED)

        /// Headlines, values, input text.
        static let textPrimary = dynamic(dark: 0xFFFFFF, light: 0x1D1D1F)
        /// Result values, row names.
        static let textSecondary = dynamic(dark: 0xC7C7C7, light: 0x555555)
        /// Labels; readable text in dark only (light's value is not for essential text).
        static let textTertiary = dynamic(dark: 0x999999, light: 0x888888)
        /// Labels, metadata, helper text. Never on a hover or active fill.
        static let textMuted = dynamic(dark: 0x8A8A8A, light: 0x6E6E73)
        /// Inactive icons and non-essential chrome labels only: never text a person must read.
        static let textGhost = dynamic(dark: 0x6E6E6E, light: 0x8E8E93)
        static let textDisabled = dynamic(dark: 0x4A4A4A, light: 0xAEAEB2)
        static let textPlaceholder = dynamic(dark: 0x4A4A4A, light: 0xAEAEB2)

        /// The primary action: white on black in dark, near-black in light.
        static let actionBackground = dynamic(dark: 0xFFFFFF, light: 0x1D1D1F)
        static let actionText = dynamic(dark: 0x000000, light: 0xFFFFFF)

        /// The only hue: a destructive action's outline or an error. Never a highlight.
        static let error = Color(hex: 0xFF3B30)
        /// Error and destructive text: red in dark, near-black in light (red text fails contrast
        /// on white), always next to a red edge.
        static let errorText = dynamic(dark: 0xFF3B30, light: 0x1D1D1F)

        static let iconActive = dynamic(dark: 0xFFFFFF, light: 0x1D1D1F)
        static let iconInactive = dynamic(dark: 0x6E6E6E, light: 0x8E8E93)
        static let focusRing = dynamic(dark: 0xFFFFFF, light: 0x1D1D1F)
        /// Behind a dialog: black 60% in dark, 25% in light.
        static let scrim = Color(nsColor: NSColor(name: nil) { appearance in
            NSColor.black.withAlphaComponent(isDark(appearance) ? 0.6 : 0.25)
        })

        static func isDark(_ appearance: NSAppearance) -> Bool {
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        }

        static func ns(dark: UInt32, light: UInt32) -> NSColor {
            NSColor(name: nil) { NSColor(hex: isDark($0) ? dark : light) }
        }

        private static func dynamic(dark: UInt32, light: UInt32) -> Color {
            Color(nsColor: ns(dark: dark, light: light))
        }
    }
}

// MARK: - Typography

extension YBZ {
    /// YBZ's type roles in points (1rem = 16pt). SF Pro through the system font; weights 400–700
    /// only; tracking tightened on display text, loosened on uppercase micro-labels.
    enum TextRole {
        case headline, heading, display, title, value, body, tab, caption, label, appTitle, micro
        case button, buttonGhost, input, code

        var size: CGFloat {
            switch self {
            case .headline: 32
            case .heading: 24
            case .display: 25.6
            case .title: 16
            case .value: 14.4
            case .body, .tab, .buttonGhost: 12.8
            case .caption, .code: 12
            case .label, .appTitle: 11.2
            case .micro: 10.4
            case .button: 14
            case .input: 14
            }
        }

        var weight: Font.Weight {
            switch self {
            case .headline, .heading, .display: .bold
            case .title, .appTitle, .micro, .button: .semibold
            case .tab, .label, .buttonGhost: .medium
            case .value, .body, .caption, .input, .code: .regular
            }
        }

        /// Tracking in em, as YBZ gives it.
        var trackingEm: CGFloat {
            switch self {
            case .headline, .heading: -0.04
            case .display: -0.03
            case .title, .tab, .button: -0.01
            case .label, .appTitle, .micro: 0.12
            default: 0
            }
        }

        /// Micro-labels are the only uppercase text (the source strings stay in sentence case).
        var isUppercase: Bool { self == .label || self == .appTitle || self == .micro }

        var font: Font {
            self == .code
                ? .system(size: size, weight: weight, design: .monospaced)
                : .system(size: size, weight: weight)
        }
    }
}

extension View {
    /// Sets a YBZ type role: size, weight, tracking and case. `numbers` turns on tabular figures.
    func ybzText(_ role: YBZ.TextRole, numbers: Bool = false) -> some View {
        font(numbers ? role.font.monospacedDigit() : role.font)
            .tracking(role.size * role.trackingEm)
            .textCase(role.isUppercase ? .uppercase : nil)
    }
}

// MARK: - Shape, space, motion

extension YBZ {
    /// Radii by role. Nothing rounder than `card`.
    enum Radius {
        static let chip: CGFloat = 6
        static let tab: CGFloat = 8
        static let control: CGFloat = 10
        static let card: CGFloat = 16
    }

    /// Every padding, margin and gap is a multiple of 4; 8 is the unit.
    enum Space {
        static let half: CGFloat = 2
        static let s1: CGFloat = 4
        static let s2: CGFloat = 8
        static let s3: CGFloat = 12
        static let s4: CGFloat = 16
        static let s5: CGFloat = 20
        static let s6: CGFloat = 24
        static let s8: CGFloat = 32
        static let s10: CGFloat = 40
        static let s12: CGFloat = 48
    }

    enum Size {
        static let iconSmall: CGFloat = 14
        static let iconButton: CGFloat = 16
        static let iconMedium: CGFloat = 18
        static let checkbox: CGFloat = 16
        static let control: CGFloat = 40
        static let compactControl: CGFloat = 28
        static let progress: CGFloat = 6
        static let hairline: CGFloat = 1
        static let focus: CGFloat = 2
        static let trackPadding: CGFloat = 3
        static let sidebar: CGFloat = 200
        static let panel: CGFloat = 400
        static let panelWide: CGFloat = 560
    }

    /// State opacities: a primary button's hover and press, and anything disabled. Never a way to
    /// fake a grey: text and icons use the palette's greys.
    enum Opacity {
        static let hover = 0.85
        static let pressed = 0.65
        static let disabled = 0.4
    }

    /// YBZ's durations. UI state changes take 300 ms at most and never bounce. Under Reduce Motion
    /// (and in snapshots) every one becomes instant.
    enum Timing {
        static let hover = Animation.easeInOut(duration: 0.15)
        static let focus = Animation.easeInOut(duration: 0.2)
        static let tab = Animation.easeOut(duration: 0.2)
        static let dialog = Animation.easeOut(duration: 0.25)
        static let layout = Animation.easeOut(duration: 0.3)

        static func reduced(_ animation: Animation, _ reduceMotion: Bool) -> Animation? {
            reduceMotion ? nil : animation
        }
    }
}

// MARK: - Surfaces

extension View {
    /// A YBZ card: `surface-card`, 1px `border-subtle`, 16pt radius, 24pt padding, no shadow.
    func ybzCard(padding: CGFloat = YBZ.Space.s6, radius: CGFloat = YBZ.Radius.card) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return self.padding(padding)
            .background(YBZ.Palette.surfaceCard, in: shape)
            .overlay(shape.strokeBorder(YBZ.Palette.borderSubtle, lineWidth: YBZ.Size.hairline))
    }

    /// A recessed well (fields, code, lists inside a dialog): `bg-recessed` with the given edge.
    func ybzWell(radius: CGFloat = YBZ.Radius.control, edge: Color = YBZ.Palette.borderSubtle) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(YBZ.Palette.bgRecessed, in: shape)
            .overlay(shape.strokeBorder(edge, lineWidth: YBZ.Size.hairline))
    }

    /// A YBZ text field's ground: recessed, `border-input` edge (focus: `focus-ring`; error:
    /// `#ff3b30`). Pair with `.textFieldStyle(.plain)`.
    func ybzField(focused: Bool = false, error: Bool = false, radius: CGFloat = YBZ.Radius.control) -> some View {
        ybzWell(radius: radius, edge: error ? YBZ.Palette.error : focused ? YBZ.Palette.focusRing : YBZ.Palette.borderInput)
    }
}

/// Hover lives in an object: SwiftUI's `@State` is a macro in current SDKs, and its plugin ships
/// only with Xcode, so the app's views avoid it (PriestView is the one exception).
final class YBZHover: ObservableObject {
    @Published var isHovering = false
}

// MARK: - Buttons

/// YBZ's buttons. One primary per context; everything else is ghost; destructive is outlined in
/// error red, never filled. Presses only dim, never scale.
struct YBZButtonStyle: ButtonStyle {
    enum Kind { case primary, ghost, destructive, icon, link }
    var kind: Kind = .ghost
    /// Compact buttons sit inside list rows (28pt); regular ones in bars and dialogs (32pt).
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        YBZButtonBody(kind: kind, compact: compact, configuration: configuration)
    }
}

private struct YBZButtonBody: View {
    let kind: YBZButtonStyle.Kind
    let compact: Bool
    let configuration: ButtonStyleConfiguration
    @StateObject private var hover = YBZHover()
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        styled
            .contentShape(Rectangle())
            .onHover { hover.isHovering = $0 }
            .animation(YBZ.Timing.reduced(YBZ.Timing.hover, reduceMotion), value: hover.isHovering)
            .animation(YBZ.Timing.reduced(YBZ.Timing.hover, reduceMotion), value: configuration.isPressed)
    }

    private var height: CGFloat { compact ? YBZ.Size.compactControl : 32 }

    @ViewBuilder private var styled: some View {
        switch kind {
        case .primary:
            let shape = RoundedRectangle(cornerRadius: YBZ.Radius.control, style: .continuous)
            configuration.label
                .ybzText(.button)
                .lineLimit(1)
                .foregroundStyle(YBZ.Palette.actionText)
                .padding(.horizontal, YBZ.Space.s4)
                .frame(height: height)
                .background(isEnabled ? YBZ.Palette.actionBackground : YBZ.Palette.textDisabled, in: shape)
                .opacity(configuration.isPressed ? YBZ.Opacity.pressed : hover.isHovering ? YBZ.Opacity.hover : 1)
        case .ghost, .destructive:
            let shape = RoundedRectangle(cornerRadius: YBZ.Radius.tab, style: .continuous)
            let destructive = kind == .destructive
            let active = hover.isHovering || configuration.isPressed
            configuration.label
                .ybzText(.buttonGhost)
                .lineLimit(1)
                .foregroundStyle(!isEnabled ? YBZ.Palette.textDisabled
                                 : destructive ? YBZ.Palette.errorText
                                 : active ? YBZ.Palette.textPrimary : YBZ.Palette.textSecondary)
                .padding(.horizontal, YBZ.Space.s3)
                .frame(height: height)
                .background(configuration.isPressed ? YBZ.Palette.stateActive : hover.isHovering ? YBZ.Palette.stateHover : .clear,
                            in: shape)
                .overlay(shape.strokeBorder(!isEnabled ? YBZ.Palette.borderInput
                                            : destructive ? YBZ.Palette.error
                                            : active ? YBZ.Palette.textPrimary : YBZ.Palette.borderInput,
                                            lineWidth: YBZ.Size.hairline))
        case .icon:
            let shape = RoundedRectangle(cornerRadius: YBZ.Radius.tab, style: .continuous)
            configuration.label
                .font(.system(size: YBZ.Size.iconButton, weight: .regular))
                .foregroundStyle(!isEnabled ? YBZ.Palette.textDisabled
                                 : hover.isHovering || configuration.isPressed ? YBZ.Palette.iconActive
                                 : YBZ.Palette.textMuted)
                .frame(width: height, height: height)
                .background(configuration.isPressed ? YBZ.Palette.stateActive : hover.isHovering ? YBZ.Palette.stateHover : .clear,
                            in: shape)
                .overlay(shape.strokeBorder(YBZ.Palette.borderInput, lineWidth: YBZ.Size.hairline))
        case .link:
            configuration.label
                .ybzText(.body)
                .underline(hover.isHovering)
                .foregroundStyle(!isEnabled ? YBZ.Palette.textDisabled
                                 : hover.isHovering || configuration.isPressed ? YBZ.Palette.textPrimary
                                 : YBZ.Palette.textSecondary)
        }
    }
}

extension ButtonStyle where Self == YBZButtonStyle {
    static var ybzPrimary: YBZButtonStyle { YBZButtonStyle(kind: .primary) }
    static var ybzGhost: YBZButtonStyle { YBZButtonStyle(kind: .ghost) }
    static var ybzDestructive: YBZButtonStyle { YBZButtonStyle(kind: .destructive) }
    static var ybzIcon: YBZButtonStyle { YBZButtonStyle(kind: .icon) }
    static var ybzLink: YBZButtonStyle { YBZButtonStyle(kind: .link) }
    static func ybz(_ kind: YBZButtonStyle.Kind, compact: Bool) -> YBZButtonStyle { YBZButtonStyle(kind: kind, compact: compact) }
}

// MARK: - Small components

/// A YBZ badge: a 6pt-radius outlined chip with muted caption text. Monochrome: the source is the
/// word, never a hue. `isError` outlines it in red.
struct YBZBadge: View {
    let text: String
    var isError = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: YBZ.Radius.chip, style: .continuous)
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(isError ? YBZ.Palette.errorText : YBZ.Palette.textMuted)
            .padding(.horizontal, 6)
            .frame(height: 18)
            .overlay(shape.strokeBorder(isError ? YBZ.Palette.error : YBZ.Palette.borderInput,
                                        lineWidth: YBZ.Size.hairline))
    }
}

/// YBZ's divider: one 1pt hairline in `border-subtle`.
struct YBZDivider: View {
    var vertical = false
    var color: Color = YBZ.Palette.borderSubtle
    var body: some View {
        Rectangle().fill(color)
            .frame(width: vertical ? YBZ.Size.hairline : nil, height: vertical ? nil : YBZ.Size.hairline)
    }
}

/// YBZ's progress bar: a 6pt pill, a chrome track, a primary fill.
struct YBZProgressBar: View {
    var value: Double
    var isError = false

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(YBZ.Palette.surfaceChrome)
                    .overlay(Capsule().strokeBorder(YBZ.Palette.borderSubtle, lineWidth: YBZ.Size.hairline))
                Capsule().fill(isError ? YBZ.Palette.error : YBZ.Palette.textPrimary)
                    .frame(width: max(YBZ.Size.progress, proxy.size.width * min(max(value, 0), 1)))
                    .opacity(value > 0 ? 1 : 0)
            }
        }
        .frame(height: YBZ.Size.progress)
    }
}

/// YBZ's checkbox: a 16pt box, recessed ground, a `text-muted` edge (`text-primary` on hover),
/// filled with the action colour and a tick when checked. `mixed` draws a dash.
struct YBZCheckboxStyle: ToggleStyle {
    var mixed = false
    func makeBody(configuration: Configuration) -> some View {
        YBZCheckboxBody(configuration: configuration, mixed: mixed)
    }
}

private struct YBZCheckboxBody: View {
    let configuration: ToggleStyleConfiguration
    let mixed: Bool
    @StateObject private var hover = YBZHover()
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
        let on = configuration.isOn || mixed
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 10) {
                ZStack {
                    shape.fill(on ? YBZ.Palette.actionBackground : YBZ.Palette.bgRecessed)
                    shape.strokeBorder(on ? YBZ.Palette.actionBackground
                                       : hover.isHovering ? YBZ.Palette.textPrimary : YBZ.Palette.textMuted,
                                       lineWidth: YBZ.Size.hairline)
                    if on {
                        Image(systemName: mixed && !configuration.isOn ? "minus" : "checkmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(YBZ.Palette.actionText)
                    }
                }
                .frame(width: YBZ.Size.checkbox, height: YBZ.Size.checkbox)
                configuration.label
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.isHovering = $0 }
        .opacity(isEnabled ? 1 : YBZ.Opacity.disabled)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

extension ToggleStyle where Self == YBZCheckboxStyle {
    static var ybzCheckbox: YBZCheckboxStyle { YBZCheckboxStyle() }
}

/// YBZ's segmented control for 2 to 5 short options: words on a recessed track, the chosen one on
/// the active pill. Used instead of the system's `.segmented` picker.
struct YBZSegmentedPicker<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [(value: Value, label: String)]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                YBZSegment(title: option.label, selected: option.value == selection) { selection = option.value }
            }
        }
        .padding(YBZ.Size.trackPadding)
        .background(YBZ.Palette.bgRecessed, in: RoundedRectangle(cornerRadius: YBZ.Radius.control, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: YBZ.Radius.control, style: .continuous)
            .strokeBorder(YBZ.Palette.borderSubtle, lineWidth: YBZ.Size.hairline))
        .fixedSize()
        .accessibilityRepresentation {
            Picker(title, selection: $selection) {
                ForEach(options.indices, id: \.self) { index in
                    Text(options[index].label).tag(options[index].value)
                }
            }
        }
    }
}

private struct YBZSegment: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    @StateObject private var hover = YBZHover()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            Text(title)
                .ybzText(.tab)
                .foregroundStyle(selected ? YBZ.Palette.textPrimary
                                 : hover.isHovering ? YBZ.Palette.textSecondary : YBZ.Palette.textMuted)
                .padding(.horizontal, YBZ.Space.s4)
                .frame(height: 26)
                .background(RoundedRectangle(cornerRadius: YBZ.Radius.tab, style: .continuous)
                    .fill(selected ? YBZ.Palette.stateActive : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.isHovering = $0 }
        .animation(YBZ.Timing.reduced(YBZ.Timing.tab, reduceMotion), value: selected)
    }
}

/// A key hint (`⌘R`): outlined, muted, 20pt tall. Decorative: the shortcut lives on the control.
struct YBZKeyHint: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 10.4, weight: .medium))
            .foregroundStyle(YBZ.Palette.textMuted)
            .padding(.horizontal, 6)
            .frame(height: 20)
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(YBZ.Palette.borderInput, lineWidth: YBZ.Size.hairline))
            .accessibilityHidden(true)
    }
}

// MARK: - Hex

extension Color {
    init(hex: UInt32) { self.init(nsColor: NSColor(hex: hex)) }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
