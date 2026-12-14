import AppKit
import SwiftUI

/// The window to take a removal back. It floats above the app, closes itself on
/// the same clock as `ConversionHistory.scheduleCommit`, and commits the removal
/// on the way out — so the clock running out and the user dismissing the panel
/// end in the same place.
@MainActor
final class UndoRemovalWindow: NSPanel {
    private static var shared: UndoRemovalWindow?
    /// The panel's size for an ordinary removal.
    private static let contentSize = NSSize(width: 360, height: 96)
    /// Taller, for the removal that finished an earlier one: the extra line says
    /// so, and the panel grows upward from the same bottom edge.
    private static let supersededContentSize = NSSize(width: 360, height: 132)
    /// How far the panel sits above the bottom of the screen.
    private static let bottomInset: CGFloat = 80

    /// Weak: the history owns the records, so the panel must not keep it alive.
    private weak var history: ConversionHistory?
    private var closeTask: Task<Void, Never>?

    /// Shows the panel for `notice`, reusing the one already on screen. The history
    /// is held weakly; the panel only calls back into it.
    static func show(_ notice: ConversionHistory.UndoRemovalNotice, history: ConversionHistory) {
        // Tests drive `remove` directly; a floating panel would outlive the test
        // and sit on screen for its whole window.
        guard !TestHost.isRunning else { return }
        let panel = shared ?? UndoRemovalWindow()
        shared = panel
        panel.history = history
        panel.present(notice)
    }

    private init() {
        super.init(contentRect: NSRect(origin: .zero, size: Self.contentSize),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered,
                   defer: false)
        // The panel is reused for every removal, so AppKit must not release it on close.
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        hidesOnDeactivate = false
        // Clicking Undo must not pull key status away from the window the user is in.
        becomesKeyOnlyIfNeeded = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// What VoiceOver reads when the panel appears: the same title and hint the
    /// panel draws, plus the line about an earlier removal that just became final.
    /// Pure, so the sentence can be checked without a panel on screen.
    static func announcement(for notice: ConversionHistory.UndoRemovalNotice,
                             mode: AppMode) -> String {
        // Qualified: this class is an NSPanel, whose own `copy()` shadows the
        // global lookup.
        var text = Vibeduck.copy("undo.removal.title", mode: mode, args: [notice.name])
            + ". " + Vibeduck.copy("undo.removal.hint", mode: mode)
        if let supersededName = notice.supersededName {
            // The hint ends in a full stop, so the supersede line starts a new one.
            text += " " + Vibeduck.copy("undo.removal.superseded", mode: mode, args: [supersededName])
        }
        return text
    }

    /// The confirmation for a removal that really was taken back.
    static func undoneAnnouncement(for name: String, mode: AppMode) -> String {
        Vibeduck.copy("undo.removal.undone", mode: mode, args: [name])
    }

    private func present(_ notice: ConversionHistory.UndoRemovalNotice) {
        let root = UndoRemovalPanel(notice: notice) { [weak self] in self?.undo() }
        contentView = NSHostingView(rootView: root.withAppMode())
        let size = notice.supersededName == nil ? Self.contentSize : Self.supersededContentSize
        setContentSize(size)
        position(size)
        orderFrontRegardless()
        // A .nonactivatingPanel never takes focus, so VoiceOver would not learn the
        // panel opened. Announcing here, not in the content's onAppear, covers the
        // second removal that reuses this panel: onAppear fires only once.
        Announcer.say(Self.announcement(for: notice, mode: ModeStore.shared.mode))
        closeTask?.cancel()
        closeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(ConversionHistory.undoWindow * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.close()
        }
    }

    /// Bottom-centre of the screen the user is looking at. The bottom edge stays
    /// put, so a taller panel grows upward.
    private func position(_ size: NSSize) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        setFrame(NSRect(x: visible.midX - size.width / 2,
                        y: visible.minY + Self.bottomInset,
                        width: size.width,
                        height: size.height),
                 display: false)
    }

    private func undo() {
        // Only a removal that really came back earns the confirmation: the 15
        // seconds can run out between the click and this call, and then there is
        // nothing to announce.
        if let name = history?.undoRemoval() {
            Announcer.say(Self.undoneAnnouncement(for: name, mode: ModeStore.shared.mode))
        }
        close()
    }

    override func close() {
        closeTask?.cancel()
        closeTask = nil
        super.close()
        // The panel going away ends the wait, whether the user dismissed it or the
        // clock ran out. A no-op when Undo already took the record back.
        history?.commitPendingRemoval()
    }
}

/// The panel's content: what was removed, the hint that the wait is short, the
/// line that says an earlier removal is now final when this one replaced it, and
/// the one button that takes it back.
private struct UndoRemovalPanel: View {
    let notice: ConversionHistory.UndoRemovalNotice
    let undo: () -> Void

    var body: some View {
        HStack(spacing: Theme.Space.md) {
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                CopyText("undo.removal.title", notice.name)
                    .font(Theme.Font.bodyStrong())
                    .foregroundStyle(Theme.Colors.ink)
                    .lineLimit(1)
                    .truncationMode(.middle)
                CopyText("undo.removal.hint")
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if let supersededName = notice.supersededName {
                    CopyText("undo.removal.superseded", supersededName)
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.mute)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            Button(action: undo) {
                CopyText("undo.removal.action")
            }
            .buttonStyle(.primary)
        }
        .padding(Theme.Space.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
                .fill(Theme.Colors.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
                        .strokeBorder(Theme.Colors.hairline, lineWidth: 1))
        )
    }
}
