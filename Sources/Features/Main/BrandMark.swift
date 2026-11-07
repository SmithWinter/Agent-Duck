import SwiftUI

/// The Vibeduck logo mark in the main window: the plain duck in Standard, the
/// fedora duck in Agent mode. Every call site goes through this one view.
struct BrandMark: View {
    var size: CGFloat = 40

    var body: some View {
        DuckMark(look: .followMode, size: size)
            .accessibilityHidden(true)
    }
}
