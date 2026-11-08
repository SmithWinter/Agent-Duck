import SwiftUI

extension View {
    /// Esc runs `close`. A hidden button carries the cancel shortcut, so Esc works
    /// whichever control in the sheet has focus, with no text field needed.
    func closesOnEscape(_ close: @escaping () -> Void) -> some View {
        background(
            Button(action: close) { EmptyView() }
                .keyboardShortcut(.cancelAction)
                .frame(width: 0, height: 0)
                .opacity(0)
                .accessibilityHidden(true)
        )
    }
}
