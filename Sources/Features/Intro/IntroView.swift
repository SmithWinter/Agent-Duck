import SwiftUI
import AppKit

/// The mission briefing: what Agent Duck does, in four short groups. Shown once
/// after setup or an update, and on demand from Help and About.
struct IntroView: View {
    /// Closes the window that hosts the briefing.
    let dismiss: () -> Void

    /// Flips once when the window's content appears. Each block keys its
    /// stagger delay off its position, so the reveal runs top to bottom.
    @State private var shown = false
    private let stagger: Double = 0.06

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.lg) {
                header
                    .modifier(RevealIn(shown: shown, dy: 0))
                ForEach(IntroGroup.all.indices, id: \.self) { index in
                    let group = IntroGroup.all[index]
                    SettingsSection(title: group.title, symbol: group.symbol) {
                        VStack(alignment: .leading, spacing: Theme.Space.md) {
                            ForEach(group.items.indices, id: \.self) { itemIndex in
                                IntroItemRow(item: group.items[itemIndex])
                            }
                        }
                    }
                    .modifier(RevealIn(shown: shown, delay: Double(index + 1) * stagger))
                }
                // Signing is the one thing the briefing cannot do for the user,
                // so it is stated plainly here as well as in the setup flow.
                HStack(alignment: .top, spacing: Theme.Space.sm) {
                    Image(systemName: "exclamationmark.shield")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.Colors.accentYellow)
                    Text("One thing I can't bring along: Xcode. Install the full Xcode, then sign in under Xcode → Settings → Accounts so your extensions get proper papers.")
                        .font(Theme.Font.caption())
                        .foregroundStyle(Theme.Colors.mute)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .modifier(RevealIn(shown: shown, delay: Double(IntroGroup.all.count + 1) * stagger))
                Button("Let's go") { dismiss() }
                    .buttonStyle(.raycastPrimary)
                    .keyboardShortcut(.defaultAction)
                    .frame(maxWidth: .infinity)
                    .modifier(RevealIn(shown: shown, delay: Double(IntroGroup.all.count + 2) * stagger))
            }
            .padding(Theme.Space.xl)
        }
        .frame(minWidth: 520, idealWidth: 560, minHeight: 560, idealHeight: 640)
        .background(Theme.Colors.canvas)
        .onAppear { shown = true }
    }

    private var header: some View {
        VStack(spacing: Theme.Space.sm) {
            Image(nsImage: NSImage(named: NSImage.applicationIconName) ?? NSImage())
                .resizable()
                .frame(width: 96, height: 96)
            Text("I live inside Safari and move things nobody needs to know about. Mostly your Chrome extensions.")
                .font(Theme.Font.caption())
                .foregroundStyle(Theme.Colors.mute)
                .multilineTextAlignment(.center)
            Text("Agent D, reporting in.")
                .font(Theme.Font.displayLG())
                .foregroundStyle(Theme.Colors.ink)
                .multilineTextAlignment(.center)
            // A single subtle stamp, landing just after the title.
            Text("CLASSIFIED")
                .font(Theme.Font.caption())
                .tracking(1.2)
                .foregroundStyle(Theme.Colors.primary)
                .padding(.horizontal, Theme.Space.sm)
                .padding(.vertical, 2)
                .overlay(Capsule().stroke(Theme.Colors.primary, lineWidth: 1))
                .modifier(StampIn(shown: shown, from: 1.15, delay: 0.3))
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, Theme.Space.sm)
    }
}

private struct IntroItemRow: View {
    let item: IntroItem

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.md) {
            Image(systemName: item.symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.Colors.primary)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                Text(item.detail)
                    .font(Theme.Font.body())
                    .foregroundStyle(Theme.Colors.body)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct IntroItem {
    let symbol: String
    let detail: LocalizedStringKey
}

private struct IntroGroup {
    let title: LocalizedStringKey
    let symbol: String
    let items: [IntroItem]

    static let all: [IntroGroup] = [
        IntroGroup(title: "The job", symbol: "shippingbox.fill", items: [
            IntroItem(symbol: "tray.and.arrow.down.fill",
                      detail: "Toss me a .crx, .zip or .xpi, a folder, or a Chrome Web Store link. I'll take it from there."),
            IntroItem(symbol: "square.and.arrow.down.on.square.fill",
                      detail: "Got a whole collection in Chrome, Brave, Arc, Edge, Vivaldi or Opera? I'll bring the lot over in one trip."),
            IntroItem(symbol: "gearshape.2",
                      detail: "Their settings come too, so you won't be setting anything up twice."),
            IntroItem(symbol: "safari.fill",
                      detail: "There's an Add to Safari button waiting for you on the Chrome Web Store."),
            IntroItem(symbol: "checkmark.seal",
                      detail: "Before we leave, I check whether Safari will play along."),
        ]),
        IntroGroup(title: "After the drop", symbol: "shield.lefthalf.filled", items: [
            IntroItem(symbol: "stethoscope",
                      detail: "When you open the app, and every 6 hours after, I check on everything I've delivered and tell you if Safari stops loading something."),
            IntroItem(symbol: "wrench.and.screwdriver.fill",
                      detail: "One click on Fix all patches up whatever broke."),
            IntroItem(symbol: "signature",
                      detail: "No forged papers. Everything gets signed with your own Apple Development certificate."),
            IntroItem(symbol: "bell.badge",
                      detail: "A month before your certificate runs out, you'll hear from me."),
            IntroItem(symbol: "trash",
                      detail: "Remove an extension and it's gone without a trace."),
        ]),
        IntroGroup(title: "Gadgets", symbol: "wrench.and.screwdriver.fill", items: [
            IntroItem(symbol: "ladybug",
                      detail: "Debug builds, with logs a human can actually read."),
            IntroItem(symbol: "sidebar.right",
                      detail: "Side-panel query overrides and page scripts for the stubborn ones."),
        ]),
        IntroGroup(title: "Cover story", symbol: "theatermasks.fill", items: [
            IntroItem(symbol: "character.bubble",
                      detail: "Speaks English and Tiếng Việt."),
            IntroItem(symbol: "shippingbox",
                      detail: "Brings its own Node, so there's nothing for you to install. The engine keeps itself up to date."),
            IntroItem(symbol: "arrow.down.app",
                      detail: "New versions turn up quietly, through Sparkle."),
        ]),
    ]
}

/// Owns the briefing window, built the same way as the Settings window. It opens
/// once, automatically, after setup or an update, and on demand from Help and About.
@MainActor
final class IntroWindow: NSWindowController, NSWindowDelegate {
    /// The release that introduced the briefing. The automatic showing stops once a
    /// user has seen it at this version or later.
    static let introducedIn = "1.6.0"
    private static let seenVersionKey = "intro.seenVersion"
    private static var shared: IntroWindow?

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
        // Quitting to the menu bar drops the Dock icon; a window needs it back.
        NSApp.setActivationPolicy(.regular)
        shared?.showWindow(nil)
    }

    private init() {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: CGSize(width: 560, height: 640)),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false)
        // The controller owns the window; AppKit must not also release it on close,
        // or reopening after `shared = nil` would touch a freed window.
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.title = String(localized: "Mission Briefing")
        window.delegate = self
        // A ScrollView has no intrinsic height, so letting the hosting controller
        // size the window shrinks it to nothing. Keep the size it is given.
        let hosting = NSHostingController(
            rootView: IntroView(dismiss: { [weak window] in window?.close() })
                .tint(Theme.Colors.primary))
        hosting.sizingOptions = []
        window.contentViewController = hosting
        window.setContentSize(NSSize(width: 560, height: 640))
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
