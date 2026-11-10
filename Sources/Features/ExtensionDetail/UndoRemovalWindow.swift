import AppKit
import SwiftUI

/// The five-second window to take a removal back. It floats above the app, closes
/// itself on the same clock as `ConversionHistory.scheduleCommit`, and commits the
/// removal on the way out — so the clock running out and the user dismissing the
/// panel end in the same place.
@MainActor
final class UndoRemovalWindow: NSPanel {
    private static var shared: UndoRemovalWindow?
    private static let contentSize = NSSize(width: 360, height: 96)
    /// How far the panel sits above the bottom of the screen.
    private static let bottomInset: CGFloat = 80

    /// Weak: the history owns the records, so the panel must not keep it alive.
    private weak var history: ConversionHistory?
    private var closeTask: Task<Void, Never>?

    /// Shows the panel for `name`, reusing the one already on screen. The history is
    /// held weakly; the panel only calls back into it.
    static func show(name: String, history: ConversionHistory) {
        // Tests drive `remove` directly; a floating panel would outlive the test
        // and sit on screen for its whole five seconds.
        guard !TestHost.isRunning else { return }
        let panel = shared ?? UndoRemovalWindow()
        shared = panel
        panel.history = history
        panel.present(name: name)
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

    private func present(name: String) {
        let root = UndoRemovalPanel(name: name) { [weak self] in self?.undo() }
        contentView = NSHostingView(rootView: root.withAppMode())
        setContentSize(Self.contentSize)
        position()
        orderFrontRegardless()
        closeTask?.cancel()
        closeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(ConversionHistory.undoWindow * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.close()
        }
    }

    /// Bottom-centre of the screen the user is looking at.
    private func position() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        let size = Self.contentSize
        setFrame(NSRect(x: visible.midX - size.width / 2,
                        y: visible.minY + Self.bottomInset,
                        width: size.width,
                        height: size.height),
                 display: false)
    }

    private func undo() {
        history?.undoRemoval()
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

/// The panel's content: what was removed, the hint that the wait is short, and the
/// one button that takes it back.
private struct UndoRemovalPanel: View {
    let name: String
    let undo: () -> Void

    var body: some View {
        HStack(spacing: Theme.Space.md) {
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                CopyText("undo.removal.title", name)
                    .font(Theme.Font.bodyStrong())
                    .foregroundStyle(Theme.Colors.ink)
                    .lineLimit(1)
                    .truncationMode(.middle)
                CopyText("undo.removal.hint")
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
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
