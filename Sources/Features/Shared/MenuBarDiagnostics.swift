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

    /// Enough to cover a click and what followed it, without growing.
    private static let capacity = 40

    private(set) var events: [Event] = []
    private var observers: [NSObjectProtocol] = []

    init() {}

    /// Records menu tracking into `shared`. Idempotent.
    static func start() {
        guard shared.observers.isEmpty else { return }
        let center = NotificationCenter.default
        let names: [(Notification.Name, String)] = [
            (NSMenu.didBeginTrackingNotification, "menu began tracking"),
            (NSMenu.didEndTrackingNotification, "menu ended tracking"),
        ]
        for (name, text) in names {
            shared.observers.append(center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { shared.record(text) }
            })
        }
    }

    func record(_ text: String) {
        events.append(Event(at: Date(), text: text))
        if events.count > Self.capacity {
            events.removeFirst(events.count - Self.capacity)
        }
    }

    /// Oldest first, each with how long before `now` it happened.
    func lines(now: Date = Date()) -> [String] {
        events.map { String(format: "%.1fs ago  %@", now.timeIntervalSince($0.at), $0.text) }
    }
}
