import SwiftUI
import AppKit

/// An extension's own icon, or its first letter on a tile when it has none.
/// Shared by the import sheet and the batch queue.
struct ExtensionGlyph: View {
    let iconData: Data?
    let monogram: String

    var body: some View {
        Group {
            if let iconData, let image = NSImage(data: iconData) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
            } else {
                RoundedRectangle(cornerRadius: Theme.Radius.sm, style: .continuous)
                    .fill(Theme.Colors.surfaceCard)
                    .overlay(
                        Text(verbatim: monogram)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.Colors.mute))
            }
        }
        .frame(width: 26, height: 26)
        .accessibilityHidden(true)
    }

    /// The first letter of a name, upper-cased, for the tile fallback.
    static func monogram(for name: String) -> String {
        name.first.map { String($0).uppercased() } ?? "?"
    }
}
