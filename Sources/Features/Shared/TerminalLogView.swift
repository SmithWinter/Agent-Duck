import SwiftUI

/// The pure reveal arithmetic behind `TerminalLogView`, kept UI-free so tests pin
/// it: how many lines the view renders, and how a running log catches up.
enum TerminalReveal {
    /// Lines the view renders, taken from the end of the log so a long run stays cheap.
    static let window = 300
    /// Lines revealed per tick while a run is streaming, so the log visibly types
    /// itself instead of popping in whole.
    static let linesPerTick = 4
    /// How often a running log reveals the next batch.
    static let tickNanos: UInt64 = 50_000_000
    /// How close to the bottom the reader must be for new lines to pull the view
    /// along with them, in points.
    static let followThreshold: CGFloat = 24

    /// The next visible-line count after one tick: never past the end of the log.
    static func advance(visible: Int, total: Int) -> Int {
        min(total, visible + linesPerTick)
    }

    /// Whether the reveal still owes lines. The loop that types a running log stops
    /// here, so a caught-up log leaves no ticking task behind; a later append starts
    /// a fresh loop through the view's `onChange`.
    static func owesLines(visible: Int, total: Int) -> Bool {
        visible < total
    }

    /// The slice of `lines` the view renders: the last `window` lines, oldest first.
    static func window(of lines: [String]) -> [String] {
        Array(lines.suffix(window))
    }
}

/// A terminal-style log panel: dark chrome, monospaced lines, and a blinking block
/// cursor while `isRunning`. While a run streams, buffered lines are revealed a few
/// at a time (`TerminalReveal`), so the log reads as it is being typed rather than
/// appearing whole. With Reduce Motion every line is shown at once and the cursor
/// rests solid. Lines starting with "$" are command markers and render in the
/// accent colour, like a shell prompt.
struct TerminalLogView: View {
    let title: String
    let lines: [String]
    let isRunning: Bool
    /// The drawn title bar — three traffic-light dots and the title. A window that
    /// already has a real titlebar passes false, so the panel does not repeat its
    /// own name under a second set of dots.
    var showsHeader: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = 0
    @State private var revealTask: Task<Void, Never>?
    /// Whether the log still follows new lines. It starts true and turns false once
    /// the reader scrolls back, so a run cannot yank the view out from under them;
    /// returning to the bottom turns it back on.
    @State private var followsTheEnd = true

    var body: some View {
        let window = TerminalReveal.window(of: lines)
        let shown = reduceMotion ? window : Array(window.prefix(min(visible, window.count)))
        VStack(spacing: 0) {
            if showsHeader { header }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: Theme.Space.xxs) {
                        ForEach(Array(shown.enumerated()), id: \.offset) { index, line in
                            lineRow(line).id(index)
                        }
                        // The cursor carries the id the final reveal scrolls to,
                        // so it stays mounted even after the run ends —
                        // invisible, but still findable, or the last lines land
                        // below the fold.
                        Cursor(isSolid: reduceMotion)
                            .opacity(isRunning ? 1 : 0)
                            .accessibilityHidden(!isRunning)
                            .id(shown.count)
                    }
                    .padding(Theme.Space.sm)
                }
                // "Near the end" is generous on purpose: a line lands mid-scroll and
                // the reader has not moved yet.
                .onScrollGeometryChange(for: Bool.self) { geometry in
                    geometry.contentOffset.y + geometry.containerSize.height
                        >= geometry.contentSize.height - TerminalReveal.followThreshold
                } action: { _, nearEnd in
                    followsTheEnd = nearEnd
                }
                .onChange(of: shown.count) { _ in
                    guard followsTheEnd else { return }
                    withAnimation(Theme.Motion.pick(Theme.Motion.micro, reduceMotion: reduceMotion)) {
                        proxy.scrollTo(shown.count, anchor: .bottom)
                    }
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                .fill(Theme.Colors.surfaceElevated))
        // A hairline keeps the panel's edge legible in Light mode, where the
        // elevated fill sits close to the sheet behind it.
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous)
                .strokeBorder(Theme.Colors.hairline, lineWidth: 1))
        .onAppear { startRevealing() }
        .onChange(of: lines.count) { _ in startRevealing() }
        .onChange(of: isRunning) { _ in startRevealing() }
        .onDisappear { revealTask?.cancel() }
    }

    /// The terminal's title bar: three traffic-light dots and the title, so the
    /// panel reads as a window into a running process.
    private var header: some View {
        HStack(spacing: Theme.Space.xs) {
            Circle().fill(Theme.Colors.accentRed.opacity(0.85)).frame(width: 10, height: 10)
            Circle().fill(Theme.Colors.accentYellow.opacity(0.85)).frame(width: 10, height: 10)
            Circle().fill(Theme.Colors.accentGreen.opacity(0.85)).frame(width: 10, height: 10)
            Text(verbatim: title)
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
                .lineLimit(1)
                .padding(.leading, Theme.Space.xs)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.Space.sm)
        .padding(.vertical, Theme.Space.sm)
    }

    private func lineRow(_ line: String) -> some View {
        Text(verbatim: line.isEmpty ? " " : line)
            .font(Theme.Font.mono())
            .foregroundStyle(line.hasPrefix("$") ? Theme.Colors.primary : Theme.Colors.body)
            .textSelection(.enabled)
    }

    /// Drives the reveal: with Reduce Motion (or once the run is over) every buffered
    /// line shows at once; while running, a task reveals `linesPerTick` lines per tick
    /// until it has caught up with the buffer. It stops there rather than sleeping on,
    /// so a panel that is dismissed mid-run leaves no task ticking behind it; the next
    /// appended line starts a new one.
    private func startRevealing() {
        revealTask?.cancel()
        let total = TerminalReveal.window(of: lines).count
        if visible > total { visible = total }
        guard !reduceMotion, isRunning else {
            visible = total
            return
        }
        revealTask = Task { @MainActor in
            while !Task.isCancelled, TerminalReveal.owesLines(visible: visible, total: total) {
                visible = TerminalReveal.advance(visible: visible, total: total)
                try? await Task.sleep(nanoseconds: TerminalReveal.tickNanos)
            }
        }
    }
}

/// A sheet-ready wrapper around `TerminalLogView` with a button row underneath:
/// an optional cancel while the run is in flight, and a done button that is only
/// enabled once the run has finished. Used for the app-update install scene and
/// the extension-update log.
struct TerminalLogPanel: View {
    let title: String
    let lines: [String]
    let isRunning: Bool
    let cancelTitle: String?
    let onCancel: (() -> Void)?
    let onDone: () -> Void
    /// Passed through to `TerminalLogView`. False inside a titled `NSPanel`.
    var showsHeader: Bool = true

    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: Theme.Space.sm) {
            TerminalLogView(title: title, lines: lines, isRunning: isRunning,
                            showsHeader: showsHeader)
                .frame(height: 260)
            HStack(spacing: Theme.Space.sm) {
                if isRunning, let cancelTitle, let onCancel {
                    Button(cancelTitle, action: onCancel)
                        .buttonStyle(.raycastTertiary)
                        // The cancel appears with the run and leaves with it; fading
                        // it keeps the done button from jumping sideways.
                        .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .leading)))
                }
                Spacer(minLength: 0)
                Button(copy("updates.ok", mode: mode), action: onDone)
                    .buttonStyle(.raycastPrimary)
                    .disabled(isRunning && onCancel == nil)
            }
            .animation(Theme.Motion.pick(Theme.Motion.fade, reduceMotion: reduceMotion), value: isRunning)
        }
        .padding(Theme.Space.md)
        // Sheets sit on the flat canvas — only the main window and setup keep
        // the aurora — so the update-log sheet paints its own ground instead of
        // leaving the default sheet material behind the log.
        .background(Theme.Colors.canvas)
        // The panel gives in before the parent window does: 420 is the narrowest
        // the line grid and the button row still read at, 600 the width it had.
        .frame(minWidth: 420, idealWidth: 600, maxWidth: 600)
    }
}

/// The blinking block cursor. `TimelineView` only ticks while the view is on
/// screen, and the cursor renders only while a run is in flight, so nothing
/// blinks idle. Reduce Motion keeps it solid.
private struct Cursor: View {
        let isSolid: Bool

        var body: some View {
            if isSolid {
                block
            } else {
                TimelineView(.animation(minimumInterval: 0.6)) { context in
                    block.opacity(context.date.timeIntervalSince1970
                                  .truncatingRemainder(dividingBy: 1.2) < 0.6 ? 1 : 0.15)
                }
            }
        }

        private var block: some View {
            Rectangle()
                .fill(Theme.Colors.primary)
                .frame(width: 7, height: 13)
        }
}
