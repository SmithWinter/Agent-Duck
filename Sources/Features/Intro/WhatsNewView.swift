import SwiftUI
import AppKit

/// What's New for upgraders from 1.x: five notes on 2.0, in the intro window's
/// style. It is shown once after the upgrade and on demand from the Help menu.
struct WhatsNewView: View {
    /// Closes the window that hosts the notes.
    let dismiss: () -> Void
    /// Opens the in-app changelog, or the releases page when it is not bundled.
    let openChangelog: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    private static let items: [IntroItem] = [
        IntroItem(symbol: "sparkles",
                  titleKey: "whatsnew.item1.title", detailKey: "whatsnew.item1.desc"),
        IntroItem(symbol: "safari.fill",
                  titleKey: "whatsnew.item2.title", detailKey: "whatsnew.item2.desc"),
        IntroItem(symbol: "link",
                  titleKey: "whatsnew.item3.title", detailKey: "whatsnew.item3.desc"),
        IntroItem(symbol: "clock.arrow.circlepath",
                  titleKey: "whatsnew.item4.title", detailKey: "whatsnew.item4.desc"),
        IntroItem(symbol: "gearshape.2.fill",
                  titleKey: "whatsnew.item5.title", detailKey: "whatsnew.item5.desc"),
    ]

    var body: some View {
        VStack(spacing: Theme.Space.lg) {
            IntroHeader(titleKey: "whatsnew.header.title",
                        subtitleKey: "whatsnew.header.subtitle",
                        markSize: 64, shown: shown)
            // Five rows can outgrow the fixed window in Vietnamese, so the card scrolls.
            ScrollView {
                IntroItemCard(items: Self.items, shown: shown, firstIndex: 1)
            }
            .frame(maxHeight: .infinity)
            VStack(spacing: Theme.Space.sm) {
                Button(action: openChangelog) {
                    CopyText("whatsnew.action.changelog").frame(maxWidth: .infinity)
                }
                .buttonStyle(.secondary)
                .modifier(Staggered(index: Self.items.count + 2, shown: shown, reduceMotion: reduceMotion))
                IntroCloseButton(titleKey: "whatsnew.action.cta", shown: shown,
                                 index: Self.items.count + 3, action: dismiss)
            }
        }
        .padding(Theme.Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.Colors.canvas)
        .onAppear { shown = true }
    }
}

/// Owns the What's New window. `IntroWindow.showIfDue` shows it once to an
/// upgrader, and the Help menu reopens it at any time.
@MainActor
final class WhatsNewWindow: NSWindowController, NSWindowDelegate {
    private static var shared: WhatsNewWindow?
    /// Fits a 1280 × 800 display below the menu bar. The notes scroll in the list
    /// when they run taller, and the close button stays in view.
    private static let contentSize = NSSize(width: 560, height: 680)

    static func show() {
        if shared == nil { shared = WhatsNewWindow() }
        // Closing windows leaves the app running with its Dock icon. This makes
        // sure the regular policy is set before the window opens.
        NSApp.setActivationPolicy(.regular)
        shared?.window?.title = T("whatsnew.window.title")
        shared?.showWindow(nil)
    }

    private init() {
        let window = IntroWindowChrome.makeWindow(size: Self.contentSize)
        super.init(window: window)
        window.delegate = self
        IntroWindowChrome.host(
            WhatsNewView(
                dismiss: { [weak window] in window?.close() },
                openChangelog: { Self.openChangelog() }),
            in: window, size: Self.contentSize)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// The in-app changelog lives on the About page of Settings. When the build has
    /// no changelog for the active mode, the releases page is the only place the
    /// changes are listed.
    private static func openChangelog() {
        if Changelog.releases(mode: ModeStore.shared.mode) != nil {
            HealthNotifications.openSettings(.about)
        } else {
            NSWorkspace.shared.open(VibeduckLinks.troubleshooting)
        }
    }

    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        Self.shared = nil
    }
}
