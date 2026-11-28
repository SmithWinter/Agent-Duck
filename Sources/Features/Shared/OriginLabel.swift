import SwiftUI

/// The small label every extension row carries, classifying the extension as one
/// this app converted or a native Safari extension this app only lists. Converted
/// rows read as this app's own work (teal, conversion arrows); native rows read as
/// Safari's own (mute, Safari mark) — the same split `ExtensionOrigin` computes.
struct OriginLabel: View {
    let origin: ExtensionOrigin
    @Environment(\.appMode) private var mode

    var body: some View {
        switch origin {
        case .converted:
            chip(text: copy("settings.extensions.origin.converted", mode: mode),
                 symbol: "arrow.triangle.2.circlepath",
                 tint: Theme.Colors.primary)
        case .native:
            chip(text: copy("settings.extensions.status.native", mode: mode),
                 symbol: "safari",
                 tint: Theme.Colors.mute)
        }
    }

    private func chip(text: String, symbol: String, tint: Color) -> some View {
        Label {
            Text(verbatim: text)
                .foregroundStyle(tint)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(tint)
        }
        .font(Theme.Font.caption())
        .labelStyle(.titleAndIcon)
        .padding(.horizontal, Theme.Space.sm)
        .frame(height: 18)
        .background(Capsule().fill(tint.opacity(0.12)))
        .fixedSize()
    }
}
