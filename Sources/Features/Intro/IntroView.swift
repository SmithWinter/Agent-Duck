import SwiftUI
import AppKit

/// The Welcome (standard) / Mission Briefing (agent) window, drawn from
/// design/mockups/briefing-*: the mark, a title, three short points on one card,
/// and the primary action. A fresh install sees it once after setup; upgraders
/// get What's New instead (see `WhatsNewView`). It can also be opened from the
/// Help menu. Agent mode adds the CLASSIFIED stamp under the subtitle.
struct IntroView: View {
    /// Closes the window that hosts the briefing.
    let dismiss: () -> Void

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
            IntroHeader(titleKey: "briefing.header.title",
                        subtitleKey: "briefing.header.subtitle",
                        markSize: 88, shown: shown)
            IntroItemCard(items: Self.items, shown: shown, firstIndex: 1)
            IntroCloseButton(titleKey: "briefing.action.cta", shown: shown,
                             index: Self.items.count + 2, action: dismiss)
        }
        .padding(Theme.Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.Colors.canvas)
        .onAppear { shown = true }
    }
}

/// One symbol-led row of an intro card.
struct IntroItem {
    let symbol: String
    let titleKey: String
    let detailKey: String
}

/// The mark, title and subtitle, plus the CLASSIFIED stamp in agent mode. Shared by
/// both intro windows, so they reveal in the same order.
struct IntroHeader: View {
    let titleKey: String
    let subtitleKey: String
    let markSize: CGFloat
    let shown: Bool

    @Environment(\.appMode) private var mode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: Theme.Space.sm) {
            DuckMark(look: .followMode, size: markSize)
                .padding(.bottom, Theme.Space.xs)
                .accessibilityHidden(true)
                .modifier(Staggered(index: 0, shown: shown, reduceMotion: reduceMotion))
            CopyText(titleKey)
                .font(Theme.Font.displayLG())
                .foregroundStyle(Theme.Colors.ink)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
                .modifier(Staggered(index: 1, shown: shown, reduceMotion: reduceMotion))
            CopyText(subtitleKey)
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
}

/// The rounded card of symbol-led rows. Each row reveals one step after the one above.
struct IntroItemCard: View {
    let items: [IntroItem]
    let shown: Bool
    /// The stagger index of the first row. Each later row adds one.
    let firstIndex: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { index in
                if index > 0 {
                    Rectangle().fill(Theme.Colors.hairline).frame(height: 1)
                }
                itemRow(items[index])
                    .modifier(Staggered(index: firstIndex + index, shown: shown, reduceMotion: reduceMotion))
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
                .accessibilityHidden(true)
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
        .accessibilityElement(children: .combine)
    }
}

/// The primary action that closes an intro window. Return and Esc both close it.
struct IntroCloseButton: View {
    let titleKey: String
    let shown: Bool
    let index: Int
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            CopyText(titleKey).frame(maxWidth: .infinity)
        }
        .buttonStyle(.primary)
        .keyboardShortcut(.defaultAction)
        // A button takes one shortcut, so Esc gets an invisible twin that only carries it.
        .background(
            Button(action: action) { EmptyView() }
                .keyboardShortcut(.cancelAction)
                .opacity(0)
                .accessibilityHidden(true)
        )
        .modifier(Staggered(index: index, shown: shown, reduceMotion: reduceMotion))
    }
}

/// Fades a block in and lifts it 8 pt, one step after the block above it. Reduce
/// Motion keeps the fade and drops the lift.
struct Staggered: ViewModifier {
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

/// The window chrome both intro windows share. The window keeps the size it is
/// given, because the scroll-less layout has no intrinsic height and the hosting
/// controller must not resize the window.
@MainActor
enum IntroWindowChrome {
    static func makeWindow(size: NSSize) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false)
        // The controller owns the window; AppKit must not also release it on close,
        // or reopening after `shared = nil` would touch a freed window.
        window.isReleasedWhenClosed = false
        return window
    }

    static func host<Content: View>(_ root: Content, in window: NSWindow, size: NSSize) {
        let hosting = NSHostingController(rootView: root.tint(Theme.Colors.primary).withAppMode())
        hosting.sizingOptions = []
        window.contentViewController = hosting
        window.setContentSize(size)
        window.center()
    }
}

/// Owns the Welcome window, built the same way as the Settings window. A fresh
/// install sees it once after setup; it can also be opened from the Help menu.
@MainActor
final class IntroWindow: NSWindowController, NSWindowDelegate {
    private static var shared: IntroWindow?
    private static let contentSize = NSSize(width: 560, height: 620)

    /// The running build's version. A missing value reads as 0.0.0, which keeps What's New hidden.
    private static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    }

    /// Records how this install came to be. Call it once per launch, before setup
    /// runs: setup marks an existing install done, which would hide that it was an
    /// upgrade. Only the first launch of this build writes the value.
    static func recordLaunchLineage(hasHistory: Bool) {
        let defaults = UserDefaults.standard
        guard defaults.string(forKey: IntroKeys.lineage) == nil else { return }
        let lineage = IntroDecision.lineage(
            setupMarked: SetupFlow.shared.isComplete,
            hasHistory: hasHistory,
            welcomeSeen: defaults.string(forKey: IntroKeys.welcomeSeen) != nil)
        defaults.set(lineage.rawValue, forKey: IntroKeys.lineage)
    }

    /// Shows the intro window that is due, if any. It waits until setup is complete
    /// and no setup flow is on screen, so it never stacks on top of setup. The
    /// shown version is recorded before the window opens, so each one shows once.
    static func showIfDue() {
        let defaults = UserDefaults.standard
        // Recorded on this launch by recordLaunchLineage. Without it there is no
        // basis for a decision, so nothing shows.
        guard let raw = defaults.string(forKey: IntroKeys.lineage),
              let lineage = InstallLineage(rawValue: raw) else { return }
        let presentation = IntroDecision.decide(
            lineage: lineage,
            appVersion: appVersion,
            setupReady: SetupFlow.shared.isComplete && !SetupFlow.shared.isActive,
            welcomeSeen: defaults.string(forKey: IntroKeys.welcomeSeen),
            whatsNewSeen: defaults.string(forKey: IntroKeys.whatsNewSeen))
        switch presentation {
        case .none:
            return
        case .welcome:
            defaults.set(IntroDecision.welcomeVersion, forKey: IntroKeys.welcomeSeen)
            show()
        case .whatsNew:
            defaults.set(appVersion, forKey: IntroKeys.whatsNewSeen)
            WhatsNewWindow.show()
        }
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
        let window = IntroWindowChrome.makeWindow(size: Self.contentSize)
        super.init(window: window)
        window.delegate = self
        IntroWindowChrome.host(
            IntroView(dismiss: { [weak window] in window?.close() }),
            in: window, size: Self.contentSize)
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
