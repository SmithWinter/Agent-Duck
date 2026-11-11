import AppKit

/// Keeps the app `.accessory` unless it is the app being used.
///
/// macOS will not present a `.regular` app's status menu over another app's
/// full-screen Space. The click is delivered and the menu is prepared —
/// `menuNeedsUpdate` and `menuWillOpen` both run — but no menu window is ever
/// created, so the click looks dead. The click also activates a `.regular` app,
/// which switches to the Space its window is on, so the user is pulled away from
/// what they were looking at. An `.accessory` app's menu is presented where the
/// user already is, and the click does not activate it.
///
/// The activation happens in the window server, on mouse-down, before any of
/// this app's code runs: switching policy from the button's action is too late,
/// and so is switching it from `menuWillOpen`. The app has to be `.accessory`
/// before the click, which means whenever the user is not in it.
///
/// So the policy follows the app being active, not the window set. `.regular`
/// while the user is in the app, which is what keeps the Dock icon and the
/// Cmd-Tab entry; `.accessory` the moment they leave it, which is what makes the
/// status menu work from anywhere.
@MainActor
enum ActivationPolicy {
    /// Starts following window and activation changes. Call once, at launch.
    static func start() {
        guard !TestHost.isRunning else { return }
        let center = NotificationCenter.default
        for name in [NSWindow.didBecomeKeyNotification,
                     NSWindow.didDeminiaturizeNotification,
                     NSWindow.didMiniaturizeNotification,
                     NSWindow.willCloseNotification,
                     NSApplication.didBecomeActiveNotification,
                     NSApplication.didResignActiveNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated {
                    // Off this pass, so the change the notification is about has
                    // already landed.
                    DispatchQueue.main.async { refresh() }
                }
            }
        }
        refresh()
    }

    /// Applies the policy the current state calls for.
    static func refresh() {
        guard !TestHost.isRunning else { return }
        let wanted = policy(for: NSApp.windows, isActive: NSApp.isActive)
        guard NSApp.activationPolicy() != wanted else { return }
        NSApp.setActivationPolicy(wanted)
    }

    /// The policy a given state calls for. Pure, so a test can hold it.
    static func policy(for windows: [NSWindow],
                       isActive: Bool) -> NSApplication.ActivationPolicy {
        isActive && windows.contains(where: countsAsWindow) ? .regular : .accessory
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
