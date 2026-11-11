import AppKit

/// A ring buffer of menu-bar events. A report of "clicking the icon does
/// nothing" has two very different causes — the click never reached the status
/// item, or the menu opened and closed at once — and only the order of these
/// events tells them apart. Nothing is written to disk; the diagnostics export
/// reads the buffer.
@MainActor
final class MenuBarDiagnostics {
    static let shared = MenuBarDiagnostics()

    struct Event {
        let at: Date
        let text: String
    }

    /// Where a mouse-down landed, in coarse terms.
    ///
    /// A raw screen coordinate is close to identifying: it narrows the Mac to a
    /// screen size and a window position, and two of them pin a window. The
    /// report is meant to be handed to someone else, so the buffer keeps the
    /// coarse region and whether the click hit the status item, and nothing
    /// finer.
    enum Region: String {
        /// The menu bar strip at the top of the screen holding the click.
        case menuBar = "menu bar"
        /// Anywhere else: the app's own windows, another app, the Dock.
        case elsewhere = "elsewhere"
    }

    /// One mouse-down the app received, reduced to what the report may carry.
    struct Click: Equatable {
        /// Whether the click fell inside the status item's own window frame.
        let insideStatusItem: Bool
        let region: Region
    }

    /// Which button went down. A right-click on the status item is a different
    /// path from a left-click, so the report says which one it saw.
    enum Button: String {
        case left
        case right
    }

    /// Enough to cover a click and what followed it, without growing.
    private static let capacity = 40

    private(set) var events: [Event] = []
    private var observers: [NSObjectProtocol] = []
    private var monitor: Any?

    init() {}

    /// Whether the event monitor and the notification observers are installed.
    var isRecording: Bool { monitor != nil || !observers.isEmpty }

    /// Starts recording into `shared`. Idempotent: a second call does nothing,
    /// so the event monitor is never installed twice.
    static func start() {
        shared.startRecording()
    }

    /// Stops recording and removes the event monitor. Safe when not recording.
    static func stop() {
        shared.stopRecording()
    }

    func startRecording() {
        guard !isRecording else { return }

        let center = NotificationCenter.default
        let names: [(Notification.Name, String)] = [
            (NSMenu.didBeginTrackingNotification, "menu began tracking"),
            (NSMenu.didEndTrackingNotification, "menu ended tracking"),
            (NSApplication.didBecomeActiveNotification, "app became active"),
        ]
        for (name, text) in names {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.record(text) }
            })
        }

        // A click on the status item never reaches this monitor: with
        // `item.menu` assigned, the status bar window runs its own tracking
        // loop and the event stays out of this app's dispatch. So the buffer
        // cannot say the click arrived — only the menu's own begin/end tracking
        // notifications above can, and those are what a report of "the menu
        // does not open" is read from. The mouse-downs recorded here are the
        // ones that did reach the app, which is what tells a click that missed
        // the item apart from one that hit it and opened nothing.
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            MainActor.assumeIsolated { self?.recordMouseDown(event) }
            return event
        }
    }

    func stopRecording() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        let center = NotificationCenter.default
        observers.forEach(center.removeObserver)
        observers.removeAll()
    }

    func record(_ text: String) {
        events.append(Event(at: Date(), text: text))
        if events.count > Self.capacity {
            events.removeFirst(events.count - Self.capacity)
        }
    }

    /// Records one mouse-down, reduced to where it landed.
    func record(click: Click, button: Button) {
        let place = click.insideStatusItem ? "inside status item" : "outside status item"
        record("\(button.rawValue) mouse down \(place) (\(click.region.rawValue))")
    }

    /// Oldest first, each with how long before `now` it happened.
    func lines(now: Date = Date()) -> [String] {
        events.map { String(format: "%.1fs ago  %@", now.timeIntervalSince($0.at), $0.text) }
    }

    /// Classifies a mouse-down without keeping its coordinates.
    ///
    /// `statusItemFrame` is the status item's window frame in screen
    /// coordinates, or nil when the item has no window on screen. `menuBarBand`
    /// is the menu bar strip of the screen holding the click, or nil when no
    /// screen does.
    static func classify(point: CGPoint, statusItemFrame: CGRect?, menuBarBand: CGRect?) -> Click {
        Click(insideStatusItem: statusItemFrame?.contains(point) ?? false,
              region: menuBarBand?.contains(point) == true ? .menuBar : .elsewhere)
    }

    /// The status item's window frame in screen coordinates, or nil when the
    /// item has no window on screen.
    ///
    /// The app owns the status item (see `StatusItemController`), so its frame
    /// is exact. The level-based fallback covers the case where the controller
    /// has not installed yet: AppKit keeps the item's window at the status-bar
    /// level, which nothing else in this app uses, while the menu the item opens
    /// sits at the menu levels instead.
    static func statusItemFrame(in windows: [NSWindow]? = nil) -> CGRect? {
        if let owned = StatusItemController.shared.statusItemFrame { return owned }
        return (windows ?? NSApp.windows).first { $0.level == .statusBar && !$0.frame.isEmpty }?.frame
    }

    /// The menu bar strip of the screen holding `point`, in screen coordinates.
    /// The strip is the part of the screen above `visibleFrame`, which is where
    /// AppKit puts the menu bar; `NSStatusBar.system.thickness` is the floor,
    /// for a screen whose menu bar auto-hides and so is not reserved.
    static func menuBarBand(containing point: CGPoint, screens: [NSScreen] = NSScreen.screens) -> CGRect? {
        guard let screen = screens.first(where: { $0.frame.contains(point) }) else { return nil }
        let height = max(NSStatusBar.system.thickness, screen.frame.maxY - screen.visibleFrame.maxY)
        return CGRect(x: screen.frame.minX,
                      y: screen.frame.maxY - height,
                      width: screen.frame.width,
                      height: height)
    }

    /// Records one mouse-down the app received.
    ///
    /// `NSEvent.mouseLocation` is the pointer in screen coordinates, which is
    /// where the click landed. The event's own location is in its window's
    /// coordinates, and a click on the status item can arrive with no window at
    /// all, so it is not the one to measure against.
    private func recordMouseDown(_ event: NSEvent) {
        let point = NSEvent.mouseLocation
        let click = Self.classify(point: point,
                                  statusItemFrame: Self.statusItemFrame(),
                                  menuBarBand: Self.menuBarBand(containing: point))
        record(click: click, button: event.type == .rightMouseDown ? .right : .left)
    }
}
