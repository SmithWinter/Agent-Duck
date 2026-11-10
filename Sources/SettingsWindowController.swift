import AppKit
import Combine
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
        // Closing windows leaves the app running with its Dock icon. This makes
        // sure the regular policy is set before the window opens.
        NSApp.setActivationPolicy(.regular)
        shared?.showWindow(nil)
    }

    private init(vm: ConverterViewModel) {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: CGSize(width: 720, height: 580)),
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
        window.minSize = NSSize(width: 680, height: 520)
        window.center()
        window.delegate = self
        window.contentViewController = NSHostingController(
            rootView: SettingsView(vm: vm).tint(Theme.Colors.primary).withAppMode())
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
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

    /// Brings the main window up, whether it is closed, minimized or buried.
    /// `openWindow` does nothing for a window that already exists, and
    /// activating the app does not un-minimize one, so a minimized window is
    /// restored here. The action is optional because the menu-bar label is the
    /// only place that can supply it, and it may not have appeared yet.
    static func show(using openWindow: OpenWindowAction?) {
        MenuBarDiagnostics.shared.record("open main window")
        NSApp.setActivationPolicy(.regular)
        openWindow?(id: "main")
        NSApp.activate(ignoringOtherApps: true)
        // Off this pass, so a window the scene still has to create is included.
        DispatchQueue.main.async {
            for window in NSApp.windows where window.isMiniaturized {
                window.deminiaturize(nil)
            }
        }
    }

    static func show() { show(using: openAction) }
}

extension View {
    /// The sidebar toggle hides the page list, which Settings never wants.
    @ViewBuilder
    func removingSidebarToggle() -> some View {
        if #available(macOS 14.0, *) {
            toolbar(removing: .sidebarToggle)
        } else {
            self
        }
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
