import AppKit
import Combine
import SwiftUI

/// Runs the Agent mode switch: the suit-up or suit-down moment over the window
/// that holds the toggle, its sounds, and the Dock icon.
///
/// Wiring: call `start()` once at launch. It applies the saved mode's Dock icon
/// with no animation, then follows `ModeStore`. The Dock icon swaps at the
/// stamp beat of a normal run; a dismissed run applies the current mode's icon
/// at once, so the Dock never stays on the old mode.
@MainActor
final class AgentModeCoordinator {
    static let shared = AgentModeCoordinator()

    /// The scene's beats and times live in DuckScene; these are the sound and hold times.
    private enum Timing {
        /// Seconds into reveal.caf where its own hat-landing thunk sits.
        static let revealThunk: Double = 0.55
        /// How long the suit-up moment stays up after the stamp lands.
        static let hold: Double = 1.60
        /// How long the Reduce Motion suit-down stays up after its cross-fade.
        static let reducedSuitDownHold: Double = 1.00
    }

    /// Virtual key code for Escape (kVK_Escape).
    private static let escapeKeyCode: UInt16 = 53

    private var observation: AnyCancellable?
    private var current: AppMode?
    private var sequence: Task<Void, Never>?
    private var overlayPanel: NSPanel?
    /// Watches for Escape while the moment is up. The panel is not key, so the
    /// key event goes to the app through a local monitor instead.
    private var escapeMonitor: Any?

    private init() {}

    /// Applies the Dock icon for the saved mode (no animation), then follows mode changes.
    func start() {
        let mode = ModeStore.shared.mode
        current = mode
        applyDockIcon(for: mode)
        observation = ModeStore.shared.$mode
            .dropFirst()
            .sink { mode in
                Task { @MainActor in AgentModeCoordinator.shared.modeChanged(to: mode) }
            }
    }

    /// Removes the moment, if one is showing. Cancels a run still in progress and
    /// applies the Dock icon for the current mode, since the run's own swap may
    /// not have happened yet.
    func dismiss() {
        sequence?.cancel()
        sequence = nil
        removeEscapeMonitor()
        applyDockIcon(for: ModeStore.shared.mode)
        guard let panel = overlayPanel else { return }
        overlayPanel = nil
        // The moment has ended, so its fade-out must not take clicks meant for the window.
        panel.ignoresMouseEvents = true
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.18
            panel.animator().alphaValue = 0
        }, completionHandler: {
            // AppKit runs this completion on the main thread, where the panel lives.
            MainActor.assumeIsolated {
                panel.parent?.removeChildWindow(panel)
                panel.orderOut(nil)
            }
        })
    }

    // MARK: - Mode changes

    private func modeChanged(to mode: AppMode) {
        guard mode != current else { return }
        current = mode
        play(mode == .agent ? .suitUp : .suitDown, in: NSApp.keyWindow ?? NSApp.mainWindow)
    }

    private func play(_ transition: DuckTransition, in window: NSWindow?) {
        // Cancelling first stops the previous run's later sounds and swap. The
        // new run applies the current mode when it ends, so no swap is lost.
        sequence?.cancel()
        show(transition, in: window)
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        sequence = Task { @MainActor [weak self] in
            guard let self else { return }
            if reduceMotion {
                await self.playReduced(transition)
            } else {
                switch transition {
                case .suitUp:
                    // reveal.caf's thunk must fall on the hat landing, so the file starts
                    // its own lead time before the landing.
                    let revealStart = DuckScene.landing - Timing.revealThunk
                    await self.pause(revealStart)
                    guard !Task.isCancelled else { return }
                    SoundPlayer.play(.reveal)
                    await self.pause(DuckScene.stamp - revealStart)
                    guard !Task.isCancelled else { return }
                    self.applyDockIcon(for: .agent)
                    // The CLASSIFIED stamp lands as the transformation hands off.
                    SoundPlayer.play(.stamp)
                    await self.pause(Timing.hold)
                case .suitDown:
                    await self.pause(DuckScene.suitDownLift)
                    guard !Task.isCancelled else { return }
                    SoundPlayer.play(.suitDown)
                    await self.pause(DuckScene.suitDownEnd - DuckScene.suitDownLift)
                    guard !Task.isCancelled else { return }
                    self.applyDockIcon(for: .standard)
                }
            }
            guard !Task.isCancelled else { return }
            self.dismiss()
        }
    }

    /// Reduce Motion: the moment is a 150 ms cross-fade, and the sounds fire when it ends.
    private func playReduced(_ transition: DuckTransition) async {
        await pause(DuckScene.crossfade)
        guard !Task.isCancelled else { return }
        switch transition {
        case .suitUp:
            applyDockIcon(for: .agent)
            SoundPlayer.play(.stamp)
            await pause(Timing.hold)
        case .suitDown:
            SoundPlayer.play(.suitDown)
            applyDockIcon(for: .standard)
            await pause(Timing.reducedSuitDownHold)
        }
    }

    /// Hosts the moment over the window's content, so it sits on the window that
    /// holds the toggle. With no window, it floats on its own. A panel already
    /// showing is removed at once, so rapid toggles never stack fades.
    private func show(_ transition: DuckTransition, in window: NSWindow?) {
        if let old = overlayPanel {
            overlayPanel = nil
            old.parent?.removeChildWindow(old)
            old.orderOut(nil)
        }
        removeEscapeMonitor()
        let root = TransformationOverlay(transition: transition) {
            Task { @MainActor in AgentModeCoordinator.shared.dismiss() }
        }
        .withAppMode()
        let hosting = NSHostingView(rootView: root)
        // A transparent panel of its own, not a subview: SwiftUI-hosted windows
        // reorder their content's subviews on update, which buried an added
        // overlay under the Settings page. As a child window it stays above the
        // window that holds the toggle and moves with it.
        let frame = window.map { $0.contentRect(forFrameRect: $0.frame) }
            ?? NSRect(x: 0, y: 0, width: 520, height: 520)
        let panel = NSPanel(contentRect: frame,
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered,
                            defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.contentView = hosting
        if let window {
            window.addChildWindow(panel, ordered: .above)
        } else {
            panel.level = .floating
            panel.center()
        }
        panel.orderFrontRegardless()
        overlayPanel = panel
        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.keyCode == AgentModeCoordinator.escapeKeyCode else { return event }
            Task { @MainActor in AgentModeCoordinator.shared.dismiss() }
            return nil
        }
    }

    private func removeEscapeMonitor() {
        if let escapeMonitor {
            NSEvent.removeMonitor(escapeMonitor)
        }
        escapeMonitor = nil
    }

    private func applyDockIcon(for mode: AppMode) {
        // nil hands the Dock back to the bundled icon, which is the plain duck.
        NSApp.applicationIconImage = mode == .agent ? AgentMarks.dockIcon(hat: true) : nil
    }

    private func pause(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }
}

/// Loads the mark images from the bundle's Marks folder (Resources/Marks).
enum AgentMarks {
    static func url(_ name: String, _ ext: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Marks")
    }

    static func image(_ name: String) -> NSImage? {
        url(name, "png").flatMap { NSImage(contentsOf: $0) }
    }

    /// The 2x menu-bar silhouette, drawn at 18 pt.
    static func silhouette(hat: Bool) -> NSImage? {
        image(hat ? "menubar-hat@2x" : "menubar-plain@2x")
    }

    /// The 1024 px full-colour Dock image.
    static func dockIcon(hat: Bool) -> NSImage? {
        image(hat ? "dock-hat-1024" : "dock-plain-1024")
    }
}
