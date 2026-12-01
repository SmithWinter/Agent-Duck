import AppKit
import Combine
import SwiftUI

/// What the Dock icon shows for one batch state. `nil` means "the app's own
/// icon": nothing is queued or running, so there is nothing to report.
///
/// The numbers are the batch's, counted the way the panel counts them, so the
/// icon and the window never disagree.
struct DockTileState: Equatable {
    /// 0…1 of the batch that is done.
    let fraction: Double
    /// "finished/total", drawn by the Dock in its own badge style.
    let badge: String

    /// The state for a batch, or nil when there is nothing to show. Pure, so the
    /// rule is pinned without touching the Dock.
    static func state(isRunning: Bool, finished: Int, total: Int) -> DockTileState? {
        guard isRunning, total > 0 else { return nil }
        let done = min(max(finished, 0), total)
        return DockTileState(fraction: Double(done) / Double(total), badge: "\(done)/\(total)")
    }
}

/// Draws the batch's progress on the Dock icon while it runs: the app's icon with
/// a bar across the bottom, plus the finished/total badge. The icon goes back to
/// the app's own as soon as the batch ends, including when it ends in a failure or
/// a cancel — a stuck bar on the Dock reads as a stuck app.
@MainActor
final class DockProgress {
    static let shared = DockProgress()

    private let queue: ConversionQueue
    private var cancellables = Set<AnyCancellable>()
    /// What the Dock is currently showing, so an unchanged state never redraws.
    private var rendered: DockTileState?

    /// Injectable: a test can drive a queue of its own, and the app passes the one
    /// batch the window also reads.
    init(queue: ConversionQueue = .shared) {
        self.queue = queue
    }

    /// Starts following the queue. Idempotent: a second call does nothing, so the
    /// Dock is never driven twice. The test host skips it, so a test run never
    /// changes the shared Dock.
    func start() {
        guard !TestHost.isRunning, cancellables.isEmpty else { return }
        queue.$items
            .combineLatest(queue.$isRunning)
            .sink { [weak self] items, running in
                let finished = items.filter { $0.status.isFinished }.count
                let state = DockTileState.state(isRunning: running, finished: finished, total: items.count)
                Task { @MainActor in self?.render(state) }
            }
            .store(in: &cancellables)
    }

    /// Stops following the queue and puts the app's own icon back.
    func stop() {
        cancellables.removeAll()
        render(nil)
    }

    /// Puts `state` on the Dock, or clears it. Unchanged states are skipped: the
    /// Dock redraws its whole tile on every assignment.
    func render(_ state: DockTileState?) {
        guard state != rendered else { return }
        rendered = state
        guard let state else {
            NSApp.dockTile.badgeLabel = nil
            NSApp.dockTile.contentView = nil
            NSApp.dockTile.display()
            return
        }
        let tile = (NSApp.dockTile.contentView as? DockProgressTile)
            ?? DockProgressTile(frame: NSRect(x: 0, y: 0, width: 128, height: 128))
        tile.fraction = state.fraction
        tile.needsDisplay = true
        NSApp.dockTile.contentView = tile
        NSApp.dockTile.badgeLabel = state.badge
        NSApp.dockTile.display()
    }
}

/// The app icon with a progress bar drawn along its bottom edge.
private final class DockProgressTile: NSView {
    /// 0…1 of the batch that is done.
    var fraction: Double = 0

    override func draw(_ dirtyRect: NSRect) {
        NSApp.applicationIconImage?.draw(in: bounds)

        let barHeight = max(8, bounds.height * 0.08)
        let inset = bounds.width * 0.1
        let track = NSRect(x: inset, y: barHeight,
                           width: max(bounds.width - inset * 2, barHeight), height: barHeight)
        let radius = barHeight / 2
        NSColor(white: 0, alpha: 0.45).setFill()
        NSBezierPath(roundedRect: track, xRadius: radius, yRadius: radius).fill()

        let done = min(max(fraction, 0), 1)
        guard done > 0 else { return }
        // A sliver narrower than its own cap would draw as a distorted blob, so a
        // just-started batch shows one cap-width of fill.
        var fill = track
        fill.size.width = min(max(track.width * done, barHeight), track.width)
        NSColor(Theme.Colors.tealBright).setFill()
        NSBezierPath(roundedRect: fill, xRadius: radius, yRadius: radius).fill()
    }
}
