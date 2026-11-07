import AppKit
import SwiftUI

/// Reports whether the window hosting this view is on screen. A minimized,
/// hidden or fully covered window reports false, so an animation nobody can see
/// can stop. The value comes from `NSWindow.occlusionState`, which AppKit posts
/// whenever it changes.
struct WindowVisibilityReader: NSViewRepresentable {
    let onChange: (Bool) -> Void

    func makeNSView(context: Context) -> ReaderView {
        let view = ReaderView()
        view.onChange = onChange
        return view
    }

    func updateNSView(_ view: ReaderView, context: Context) {
        view.onChange = onChange
    }

    final class ReaderView: NSView {
        var onChange: ((Bool) -> Void)?
        private var observer: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopObserving()
            guard let window else {
                report(false)
                return
            }
            observer = NotificationCenter.default.addObserver(
                forName: NSWindow.didChangeOcclusionStateNotification,
                object: window,
                queue: .main
            ) { [weak self] notification in
                guard let window = notification.object as? NSWindow else { return }
                self?.report(window.occlusionState.contains(.visible))
            }
            report(window.occlusionState.contains(.visible))
        }

        deinit {
            stopObserving()
        }

        /// Attaching a window happens inside SwiftUI's update pass, so the
        /// callback runs on the next turn of the run loop to avoid changing
        /// state during a view update.
        private func report(_ visible: Bool) {
            DispatchQueue.main.async { [weak self] in
                self?.onChange?(visible)
            }
        }

        private func stopObserving() {
            if let observer {
                NotificationCenter.default.removeObserver(observer)
            }
            observer = nil
        }
    }
}
