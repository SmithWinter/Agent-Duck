import SwiftUI

/// The small label every extension row carries, classifying the extension into
/// one of four origins: this app's own bundled extension, one this app converted,
/// one from the Mac App Store, or someone else's native extension. Converted
/// rows read as this app's work (teal, conversion arrows); the others are
/// distinguished by receipt and bundle id — the same split `ExtensionOrigin`
/// computes.
struct OriginLabel: View {
    let origin: ExtensionOrigin
    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            switch origin {
            case .own:
                chip(text: copy(Self.textKey(for: .own), mode: mode),
                     symbol: Self.symbol(for: .own),
                     tint: Theme.Colors.accentGreen, textTint: Theme.Colors.accentGreenText)
            case .converted:
                chip(text: copy(Self.textKey(for: .converted), mode: mode),
                     symbol: Self.symbol(for: .converted),
                     tint: Theme.Colors.primary, textTint: Theme.Colors.primaryText)
            case .appStore:
                chip(text: copy(Self.textKey(for: .appStore), mode: mode),
                     symbol: Self.symbol(for: .appStore),
                     tint: Theme.Colors.accentBlue, textTint: Theme.Colors.accentBlueText)
            case .native:
                chip(text: copy(Self.textKey(for: .native), mode: mode),
                     symbol: Self.symbol(for: .native),
                     tint: Theme.Colors.mute, textTint: Theme.Colors.body)
            }
        }
        // The group is read from the installed app, so it changes when the user
        // replaces a converted extension with the App Store build. Cross-fading it
        // keeps the row from swapping its pill with a jump cut.
        .contentTransition(.opacity)
        .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion), value: origin)
    }

    /// The copy key that names this origin. The rows put it in their spoken value,
    /// where the chip's own text would otherwise be replaced by the row's label.
    static func textKey(for origin: ExtensionOrigin) -> String {
        switch origin {
        case .own: return "settings.extensions.origin.own"
        case .converted: return "settings.extensions.origin.converted"
        case .appStore: return "settings.extensions.origin.appstore"
        case .native: return "settings.extensions.status.native"
        }
    }

    /// The chip's glyph, or nil for a text-only chip. Native gets none: the
    /// safari compass reads as a health mark next to the row, and a native
    /// app is not this app's to judge — the text alone says what it is.
    static func symbol(for origin: ExtensionOrigin) -> String? {
        switch origin {
        case .own: return "app.badge"
        case .converted: return "arrow.triangle.2.circlepath"
        case .appStore: return "bag"
        case .native: return nil
        }
    }

    /// `tint` paints the capsule behind the words and the glyph; `textTint` is
    /// the matching text variant. They are separate because a fill that reads as
    /// an accent is often too light to carry 12 pt text.
    private func chip(text: String, symbol: String?, tint: Color, textTint: Color) -> some View {
        let label = Text(verbatim: text)
            .foregroundStyle(textTint)
            .font(Theme.Font.caption())
        return Group {
            if let symbol {
                Label { label } icon: {
                    Image(systemName: symbol)
                        .foregroundStyle(tint)
                }
                .labelStyle(.titleAndIcon)
            } else {
                label
            }
        }
        .padding(.horizontal, Theme.Space.sm)
        .frame(height: 18)
        // An opaque ground under the tint, so the chip reads the same on every
        // surface it lands on. The tint alone borrowed whatever was behind it, and
        // the App Store chip dropped to 4.35:1 on the main window's dark glass
        // fallback; on `surface`, where a list row already paints it, the look does
        // not change.
        .background {
            Capsule()
                .fill(Theme.Colors.surface)
                .overlay(Capsule().fill(tint.opacity(0.12)))
        }
        .fixedSize()
        // The text crossfades on origin change (above); ease the capsule's width
        // too, so the pill does not snap wider/narrower under the fading text.
        .animation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion), value: text)
    }
}

extension ExtensionListFilter.OriginFilter {
    /// The filter menu's label for this group, reusing the row pill's copy so
    /// the filter reads exactly like what it narrows.
    @MainActor func label(mode: AppMode) -> String {
        switch self {
        case .all: return copy("search.extensions.origin.all", mode: mode)
        case .converted: return copy("settings.extensions.origin.converted", mode: mode)
        case .own: return copy("settings.extensions.origin.own", mode: mode)
        case .appStore: return copy("settings.extensions.origin.appstore", mode: mode)
        case .native: return copy("settings.extensions.status.native", mode: mode)
        }
    }
}

extension ExtensionOrigin {
    /// The section header key for this group in an extension list. The native
    /// group reuses the existing native-section copy; the other three get their
    /// own count-bearing headers.
    var sectionKey: String {
        switch self {
        case .own: return "settings.extensions.section.own"
        case .converted: return "settings.extensions.section.converted"
        case .appStore: return "settings.extensions.section.appstore"
        case .native: return "settings.extensions.native.section"
        }
    }
}

/// A compact menu that narrows an extension list to one origin group. Sits next
/// to the search field and the "needs attention" toggle above the rows.
struct OriginFilterPicker: View {
    @Binding var selection: ExtensionListFilter.OriginFilter
    @Environment(\.appMode) private var mode

    var body: some View {
        Picker(selection: $selection) {
            ForEach(ExtensionListFilter.OriginFilter.allCases) { option in
                Text(verbatim: option.label(mode: mode)).tag(option)
            }
        } label: {
            Label(selection.label(mode: mode), systemImage: "line.3.horizontal.decrease.circle")
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .controlSize(.small)
        .fixedSize()
    }
}

/// The origin filter as count chips when there is horizontal room, falling back
/// to the menu picker on narrow windows. The counts come from the list's current
/// sections, so they narrow with the search query too; "all" shows the total.
struct OriginFilterBar: View {
    @Binding var selection: ExtensionListFilter.OriginFilter
    let counts: [ExtensionListFilter.OriginFilter: Int]
    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.Space.xs) {
                ForEach(ExtensionListFilter.OriginFilter.allCases) { option in
                    let selected = selection == option
                    Button {
                        withAnimation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion)) {
                            selection = option
                        }
                    } label: {
                        Text(verbatim: "\(option.label(mode: mode)) \(counts[option] ?? 0)")
                            .font(Theme.Font.caption())
                            // The selected chip carries words on a 12% primary
                            // tint — `primaryText` is the pair for that; plain
                            // `primary` drops below AA on its own tint.
                            .foregroundStyle(selected ? Theme.Colors.primaryText : Theme.Colors.body)
                            .padding(.horizontal, Theme.Space.sm)
                            .frame(height: 22)
                            .background(Capsule().fill(
                                (selected ? Theme.Colors.primary : Theme.Colors.mute).opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(option.label(mode: mode))
                    .accessibilityValue("\(counts[option] ?? 0)")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            OriginFilterPicker(selection: $selection)
        }
    }
}
