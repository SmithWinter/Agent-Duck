import AppKit
import SwiftUI

/// Watches ⌘V in one window and hands the pasteboard text to `onPaste` when no
/// text field in that window has focus. The window is the one this view sits in,
/// so a sheet, the Settings window and other windows keep their own paste.
///
/// `onPaste` returns true when it took the paste. Otherwise the key event goes on
/// to the responder chain, so an ordinary paste of plain text is unchanged.
struct WebStorePasteCatcher: NSViewRepresentable {
    let onPaste: (String) -> Bool

    func makeNSView(context: Context) -> CatcherView {
        let view = CatcherView()
        view.onPaste = onPaste
        return view
    }

    func updateNSView(_ view: CatcherView, context: Context) {
        view.onPaste = onPaste
    }

    static func dismantleNSView(_ view: CatcherView, coordinator: ()) {
        view.stopMonitoring()
    }

    @MainActor
    final class CatcherView: NSView {
        var onPaste: ((String) -> Bool)?
        private var monitor: Any?
        private weak var hostWindow: NSWindow?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopMonitoring()
            hostWindow = window
            guard hostWindow != nil else { return }
            // The monitor is local to this app, and it runs on the main thread.
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                self?.handle(event) ?? event
            }
        }

        func stopMonitoring() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
            }
            monitor = nil
        }

        /// The event to pass on, or nil when the paste was taken here.
        private func handle(_ event: NSEvent) -> NSEvent? {
            guard let hostWindow, event.window === hostWindow,
                  hostWindow.attachedSheet == nil,
                  Self.isPaste(event),
                  !(hostWindow.firstResponder is NSText) else { return event }
            guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else { return event }
            return onPaste?(text) == true ? nil : event
        }

        private static func isPaste(_ event: NSEvent) -> Bool {
            event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command
                && event.charactersIgnoringModifiers == "v"
        }
    }
}

/// What a paste into the main window does with its text. Only a Chrome Web Store
/// address or a bare extension id is ours. Anything else is left to the normal paste.
enum WebStorePaste {
    enum Decision: Equatable {
        /// A store address with a valid id: install it.
        case install(WebStoreLink)
        /// A bare id. It names an install the user did not spell out as a link, so the
        /// window asks first.
        case confirm(ChromeExtensionID)
        /// A store address whose id is not valid. The window says so and changes nothing.
        case refuseInvalidLink
        /// Not a Chrome Web Store address or id.
        case ignore
    }

    static func decide(_ text: String) -> Decision {
        switch WebStoreLink.parse(text) {
        case let .success(link):
            return WebStoreLink.looksLikeAddress(text) ? .install(link) : .confirm(link.id)
        case .failure(.invalid) where WebStoreLink.looksLikeAddress(text):
            return .refuseInvalidLink
        case .failure:
            return .ignore
        }
    }
}
