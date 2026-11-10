import AppKit

/// Keeps the app `.accessory` while it has no window on screen.
///
/// macOS will not present a `.regular` app's status menu over another app's
/// full-screen Space. The click is delivered and the menu is prepared —
/// `menuNeedsUpdate` and `menuWillOpen` both run — but no menu window is ever
/// created, so the click looks dead. An `.accessory` app's menu is presented
/// there normally. Switching policy inside `menuWillOpen` is too late: the
/// decision has already been made, so the app has to be `.accessory` before the
/// click, which means whenever it has no window.
///
/// `.regular` comes back as soon as a window is on screen, so the app keeps its
/// Dock icon and its place in Cmd-Tab while it is being used as a windowed app.
@MainActor
enum ActivationPolicy {
    /// Starts following window visibility. Call once, at launch.
    static func start() {
        guard !TestHost.isRunning else { return }
        let center = NotificationCenter.default
        for name in [NSWindow.didBecomeKeyNotification,
                     NSWindow.didDeminiaturizeNotification,
                     NSWindow.didMiniaturizeNotification,
                     NSWindow.willCloseNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated {
                    // Off this pass, so the window change the notification is
                    // about has already landed.
                    DispatchQueue.main.async { refresh() }
                }
            }
        }
        refresh()
    }

    /// Applies the policy the current window set calls for.
    static func refresh() {
        guard !TestHost.isRunning else { return }
        let wanted = policy(for: NSApp.windows)
        guard NSApp.activationPolicy() != wanted else { return }
        NSApp.setActivationPolicy(wanted)
    }

    /// The policy a given window set calls for. Pure, so a test can hold it.
    static func policy(for windows: [NSWindow]) -> NSApplication.ActivationPolicy {
        windows.contains(where: countsAsWindow) ? .regular : .accessory
    }

    /// Whether a window the user can see is on screen. Panels, the status item's
    /// own window and anything floating above the normal level do not count.
    private static func countsAsWindow(_ window: NSWindow) -> Bool {
        window.isVisible
            && !window.isMiniaturized
            && window.level == .normal
            && window.canBecomeMain
    }
}
