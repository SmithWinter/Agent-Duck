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
    /// How long a bring-to-front may hold the policy up before it is presumed to
    /// have failed. Long enough for the window server round trip, short enough
    /// that a window which never appears cannot leave the app `.regular`.
    private static let presentationHold: TimeInterval = 3

    /// When the bring-to-front in flight stops holding the policy, or nil when
    /// none is.
    private static var presentationDeadline: Date?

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
        // A presentation releases its hold once it has landed — the app is
        // active with a window on screen — or once its deadline passes, so every
        // state after it is judged on the real window set.
        if presentationInFlight, NSApp.isActive, hasWindow(in: NSApp.windows) {
            presentationDeadline = nil
        }
        if let deadline = presentationDeadline, deadline <= Date() { presentationDeadline = nil }
        setPolicy(policy(for: NSApp.windows, isActive: NSApp.isActive,
                         presenting: presentationInFlight))
    }

    /// Registers a window the app is about to hand the user from outside itself —
    /// the status menu, the Dock, a notification, a `vibeduck://` link — and
    /// raises the policy to `.regular` for it.
    ///
    /// It has to be registered before the window is ordered front. Ordering it
    /// front makes it key, and activating the app, and both post a notification
    /// whose `refresh()` runs a pass later — while the activation is still with
    /// the window server (`isActive` is still false) and the window may not be on
    /// screen yet. Judged then the state looks like the menu-bar state, so the
    /// policy went back to `.accessory` in the middle of the presentation and the
    /// activation it interrupted was left unfinished: the window came up behind
    /// the app the user was in.
    ///
    /// The hold is also a deadline. A presentation whose window never comes up
    /// must not keep the app `.regular`, or the status menu stops opening over
    /// another app's full-screen Space — the reason this policy exists. The
    /// follow-up `refresh()` clears it even when nothing else changes state.
    static func beginPresentation() {
        guard !TestHost.isRunning else { return }
        setPolicy(.regular)
        // A window the app hands over while the user is already in it — a busy
        // conversion asking for the main window, a flow that keeps the window it
        // has — starts in the state the hold is there to reach, so it takes none.
        // The hold would outlive it: releasing needs the app active with a window
        // on screen again, and no notification fires while the window is already
        // key. Leaving the app, or closing that window, inside the hold then kept
        // the app `.regular` until the deadline — Dock icon and all, with the
        // status menu no longer opening over another app's full-screen Space.
        guard needsHold(for: NSApp.windows, isActive: NSApp.isActive) else { return }
        presentationDeadline = Date().addingTimeInterval(presentationHold)
        DispatchQueue.main.asyncAfter(deadline: .now() + presentationHold) {
            MainActor.assumeIsolated { refresh() }
        }
    }

    /// Whether a bring-to-front still has to hold the policy up: it does while the
    /// state on its own reads as the menu-bar state. Pure, so a test can hold it.
    static func needsHold(for windows: [NSWindow], isActive: Bool) -> Bool {
        // The same rule `refresh()` applies at the end, so the hold can never
        // disagree with the policy it holds up.
        policy(for: windows, isActive: isActive, presenting: false) == .accessory
    }

    /// Hands `window` to the user: `.regular`, front and key. Every window the
    /// app opens from outside its scenes goes through here, so no `refresh()`
    /// that runs while the activation is in flight can undo it.
    ///
    /// The order-front and the activation go on the next pass: a status-menu
    /// item's action runs with its menu still tracking, and activating the app
    /// from there is unreliable. The next pass runs after the menu has closed.
    static func present(_ window: NSWindow?) {
        beginPresentation()
        DispatchQueue.main.async {
            window?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    /// Whether a bring-to-front is still waiting to land.
    private static var presentationInFlight: Bool {
        guard let presentationDeadline else { return false }
        return Date() < presentationDeadline
    }

    private static func setPolicy(_ wanted: NSApplication.ActivationPolicy) {
        guard NSApp.activationPolicy() != wanted else { return }
        NSApp.setActivationPolicy(wanted)
    }

    /// The policy a given state calls for. Pure, so a test can hold it.
    ///
    /// `presenting` is a window the app is handing the user from outside: its
    /// activation and its ordering front have not landed, so the rest of the
    /// state still reads as the menu-bar state and must not be taken for it.
    static func policy(for windows: [NSWindow], isActive: Bool,
                       presenting: Bool) -> NSApplication.ActivationPolicy {
        presenting || (isActive && hasWindow(in: windows)) ? .regular : .accessory
    }

    /// Whether a window the user can see is among `windows`.
    private static func hasWindow(in windows: [NSWindow]) -> Bool {
        windows.contains(where: countsAsWindow)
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
