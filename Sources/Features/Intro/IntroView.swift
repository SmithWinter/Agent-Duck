import SwiftUI
import AppKit

/// The Welcome (standard) / Mission Briefing (agent) window, drawn from
/// design/mockups/briefing-*: the mark, a title, three short points on one card,
/// and the primary action. Shown once after setup or an update, and on demand
/// from the menu. Agent mode adds the CLASSIFIED stamp under the subtitle.
struct IntroView: View {
    /// Closes the window that hosts the briefing.
    let dismiss: () -> Void

    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Flips once when the window's content appears. Each block keys its delay off
    /// its position, so the reveal runs top to bottom.
    @State private var shown = false

    private static let items: [IntroItem] = [
        IntroItem(symbol: "shippingbox.fill",
                  titleKey: "briefing.item1.title", detailKey: "briefing.item1.desc"),
        IntroItem(symbol: "building.2.fill",
                  titleKey: "briefing.item2.title", detailKey: "briefing.item2.desc"),
        IntroItem(symbol: "shield.lefthalf.filled",
                  titleKey: "briefing.item3.title", detailKey: "briefing.item3.desc"),
    ]

    var body: some View {
        VStack(spacing: Theme.Space.lg) {
            header
            card
            Button { dismiss() } label: {
                CopyText("briefing.action.cta").frame(maxWidth: .infinity)
            }
            .buttonStyle(.primary)
            .keyboardShortcut(.defaultAction)
            .modifier(Staggered(index: Self.items.count + 2, shown: shown, reduceMotion: reduceMotion))
        }
        .padding(Theme.Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.Colors.canvas)
        .onAppear { shown = true }
    }

    private var header: some View {
        VStack(spacing: Theme.Space.sm) {
            DuckMark(look: .followMode, size: 88)
                .padding(.bottom, Theme.Space.xs)
                .modifier(Staggered(index: 0, shown: shown, reduceMotion: reduceMotion))
            CopyText("briefing.header.title")
                .font(Theme.Font.displayLG())
                .foregroundStyle(Theme.Colors.ink)
                .multilineTextAlignment(.center)
                .modifier(Staggered(index: 1, shown: shown, reduceMotion: reduceMotion))
            CopyText("briefing.header.subtitle")
                .font(Theme.Font.body())
                .foregroundStyle(Theme.Colors.mute)
                .multilineTextAlignment(.center)
                .modifier(Staggered(index: 2, shown: shown, reduceMotion: reduceMotion))
            if mode == .agent {
                stamp
                    .modifier(Staggered(index: 3, shown: shown, reduceMotion: reduceMotion))
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// The CLASSIFIED stamp, tilted as if struck on the page.
    private var stamp: some View {
        CopyText("reveal.stamp.text")
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(Theme.Colors.primary)
            .padding(.horizontal, Theme.Space.md)
            .padding(.vertical, Theme.Space.xxs)
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.xs, style: .continuous)
                .strokeBorder(Theme.Colors.primary, lineWidth: 2))
            .rotationEffect(.degrees(-4))
            .padding(.top, Theme.Space.xs)
    }

    private var card: some View {
        VStack(spacing: 0) {
            ForEach(Self.items.indices, id: \.self) { index in
                if index > 0 {
                    Rectangle().fill(Theme.Colors.hairline).frame(height: 1)
                }
                itemRow(Self.items[index])
                    .modifier(Staggered(index: index + 1, shown: shown, reduceMotion: reduceMotion))
            }
        }
        .background(Theme.Colors.surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.lg, style: .continuous)
            .strokeBorder(Theme.Colors.hairline, lineWidth: 1))
    }

    private func itemRow(_ item: IntroItem) -> some View {
        HStack(alignment: .top, spacing: Theme.Space.md) {
            Image(systemName: item.symbol)
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(Theme.Colors.primary)
                .symbolRenderingMode(.hierarchical)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                CopyText(item.titleKey)
                    .font(Theme.Font.bodyStrong())
                    .foregroundStyle(Theme.Colors.ink)
                CopyText(item.detailKey)
                    .font(Theme.Font.caption())
                    .foregroundStyle(Theme.Colors.mute)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Theme.Space.lg)
        .padding(.vertical, Theme.Space.md)
    }
}

private struct IntroItem {
    let symbol: String
    let titleKey: String
    let detailKey: String
}

/// Fades a block in and lifts it 8 pt, one step after the block above it. Reduce
/// Motion keeps the fade and drops the lift.
private struct Staggered: ViewModifier {
    let index: Int
    let shown: Bool
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: (shown || reduceMotion) ? 0 : 8)
            .animation(reduceMotion ? Theme.Motion.fade : Theme.Motion.gentle.delay(0.06 * Double(index)),
                       value: shown)
    }
}

/// Owns the briefing window, built the same way as the Settings window. It opens
/// once, automatically, after setup or an update, and on demand from the menu.
@MainActor
final class IntroWindow: NSWindowController, NSWindowDelegate {
    /// The release that introduced the briefing. The automatic showing stops once a
    /// user has seen it at this version or later.
    static let introducedIn = "1.6.0"
    private static let seenVersionKey = "intro.seenVersion"
    private static var shared: IntroWindow?
    /// Content size is fixed: the scroll-less layout has no intrinsic height, so the
    /// hosting controller must not resize the window.
    private static let contentSize = NSSize(width: 560, height: 620)

    /// Shows the briefing automatically when it is due. It waits until setup is
    /// complete and no setup flow is on screen, so it never stacks on top of setup.
    static func showIfDue() {
        guard SetupFlow.shared.isComplete, !SetupFlow.shared.isActive else { return }
        let defaults = UserDefaults.standard
        let seen = defaults.string(forKey: seenVersionKey) ?? "0"
        guard CLIUpdater.semverLess(seen, introducedIn) else { return }
        defaults.set(introducedIn, forKey: seenVersionKey)
        show()
    }

    static func show() {
        if shared == nil { shared = IntroWindow() }
        // Closing windows leaves the app running with its Dock icon. This makes
        // sure the regular policy is set before the window opens.
        NSApp.setActivationPolicy(.regular)
        shared?.window?.title = T("briefing.window.title")
        shared?.showWindow(nil)
    }

    private init() {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: Self.contentSize),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false)
        // The controller owns the window; AppKit must not also release it on close,
        // or reopening after `shared = nil` would touch a freed window.
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
        // Keep the size it is given: the hosting controller must not shrink the window.
        let hosting = NSHostingController(
            rootView: IntroView(dismiss: { [weak window] in window?.close() })
                .tint(Theme.Colors.primary)
                .withAppMode())
        hosting.sizingOptions = []
        window.contentViewController = hosting
        window.setContentSize(Self.contentSize)
        window.center()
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
