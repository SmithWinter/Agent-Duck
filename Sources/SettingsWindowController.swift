import AppKit
import Combine
import QuartzCore
import SwiftUI

/// Owns the Settings window. Built in AppKit rather than as a SwiftUI
/// `Settings` scene because the window needs `.fullSizeContentView` from the
/// start, which is what gives the sidebar macOS 26's glass chrome; SwiftUI
/// scenes don't expose the style mask.
@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private static var shared: SettingsWindowController?

    /// Keeps the title in step with the Standard and Agent copy.
    private var modeTitle: AnyCancellable?

    static func show(vm: ConverterViewModel) {
        if shared == nil { shared = SettingsWindowController(vm: vm) }
        shared?.showWindow(nil)
    }

    private init(vm: ConverterViewModel) {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: CGSize(width: 820, height: 580)),
            styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false)
        super.init(window: window)
        // The published value is read from the sink, not from the store: the store
        // publishes before it stores, so reading it there would give the old mode.
        modeTitle = ModeStore.shared.$mode.sink { mode in
            window.title = settingsWindowTitle(for: mode)
        }
        window.toolbarStyle = .automatic
        // The test host keeps no frame or restoration state: it would reach the real preferences.
        if TestHost.isRunning {
            window.isRestorable = false
        } else {
            window.setFrameAutosaveName("SettingsWindow")
        }
        // Wide enough that an extension row keeps icon + name + pills on one
        // line (sidebar 190 + page padding 48 + row needs ~420); below this the
        // name column would truncate into a sliver.
        window.minSize = NSSize(width: 720, height: 520)
        window.center()
        window.delegate = self
        window.contentViewController = NSHostingController(
            rootView: SettingsView(vm: vm).tint(Theme.Colors.primary).withAppMode())
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        // `.regular`, front and key, with the policy held up until the
        // activation lands: closing windows leaves the app running in the menu
        // bar, so this window is always opened from outside a scene.
        ActivationPolicy.present(window)
    }

    func windowWillClose(_ notification: Notification) {
        Self.shared = nil
    }
}

/// The Settings window title in the given mode. A free function, because inside the
/// window controller `copy` would resolve to `NSObject.copy()`.
@MainActor
private func settingsWindowTitle(for mode: AppMode) -> String {
    copy("settings.window.title", mode: mode)
}

/// Brings up the main window from places that aren't inside a SwiftUI scene
/// (the AppKit-hosted Settings window). The action is captured from the first
/// scene view that appears.
@MainActor
enum MainWindow {
    static var openAction: OpenWindowAction?

    /// The identifier SwiftUI gives the window of the `Window(id: "main")` scene.
    static let mainWindowIdentifier = "main"

    /// Brings the main window up, whether it is closed, minimized or buried.
    /// `openWindow` does nothing for a window that already exists, and
    /// activating the app does not un-minimize one, so a minimized window is
    /// restored here. The action is optional because the menu-bar label is the
    /// only place that can supply it, and it may not have appeared yet: without
    /// it the scene's window is found and ordered front directly, and when the
    /// app has no window at all the system is asked to reopen it.
    static func show(using openWindow: OpenWindowAction?) {
        MenuBarDiagnostics.shared.record("open main window")
        // Before anything moves: ordering the window front and activating the app
        // each post a notification whose `refresh()` runs a pass later, while the
        // activation is still with the window server. Without the hold the policy
        // went back to `.accessory` mid-presentation, which cancelled the
        // activation and left the window up but never front.
        ActivationPolicy.beginPresentation()
        openWindow?(id: "main")
        // Off this pass, so a window the scene still has to create is included,
        // and so the activation is not asked for while a menu is tracking: a
        // status-menu item's action runs with its menu up, and activating the app
        // from there is unreliable.
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            guard let window = mainWindow() else {
                // Nothing to order front and no action that could create one, so
                // the reopen path is the only way back to a window.
                if openWindow == nil { reopen() }
                return
            }
            // The open animation plays only when the window was not on screen:
            // re-focusing an already visible window must not flash it.
            let wasOnScreen = window.isVisible && !window.isMiniaturized
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
            if !wasOnScreen { Self.animateOpen(of: window) }
        }
    }

    /// The window's entrance: a quick fade plus a slight settle of the content
    /// from 97% scale. Transform and opacity only, so both stay on the GPU.
    /// Skipped under Reduce Motion and in the test host.
    private static func animateOpen(of window: NSWindow) {
        guard !TestHost.isRunning,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        window.alphaValue = 0
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            context.allowsImplicitAnimation = true
            window.animator().alphaValue = 1
        }
        let content = window.contentView
        content?.wantsLayer = true
        if let layer = content?.layer {
            let anim = CABasicAnimation(keyPath: "transform.scale")
            anim.fromValue = 0.97
            anim.toValue = 1
            anim.duration = 0.22
            anim.timingFunction = CAMediaTimingFunction(name: .easeOut)
            anim.isRemovedOnCompletion = true
            layer.add(anim, forKey: "openSettle")
        }
    }

    static func show() { show(using: openAction) }

    /// The main window, when the app has one.
    static func mainWindow() -> NSWindow? { mainWindow(among: NSApp.windows) }

    /// The main window among `windows`: the one SwiftUI named after the scene's
    /// id, preferring a visible window over one the scene has closed but not
    /// released. Pure, so a test can hold it.
    static func mainWindow(among windows: [NSWindow]) -> NSWindow? {
        let candidates = windows.filter { $0.identifier?.rawValue == mainWindowIdentifier }
        return candidates.first { $0.isVisible } ?? candidates.first
    }

    /// Asks the system to reopen the app. That is the path a closed SwiftUI
    /// window comes back through: the reopen event reaches the app delegate,
    /// which leaves the window to AppKit's default handling.
    private static func reopen() {
        // The test host must never launch the app it is running inside.
        guard !TestHost.isRunning else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL,
                                           configuration: configuration) { _, error in
            guard let error else { return }
            NSLog("MainWindow: reopening the app failed: \(error.localizedDescription)")
        }
    }
}

extension View {
    /// The sidebar toggle hides the page list, which Settings never wants.
    func removingSidebarToggle() -> some View {
        toolbar(removing: .sidebarToggle)
    }

    /// macOS 26's soft blur where content scrolls under the toolbar.
    @ViewBuilder
    func softScrollEdges() -> some View {
        if #available(macOS 26.0, *) {
            scrollEdgeEffectStyle(.soft, for: .all)
        } else {
            self
        }
    }
}
